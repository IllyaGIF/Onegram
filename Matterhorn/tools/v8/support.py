import contextlib
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import sys
import tarfile
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[2]
LLVM_SOURCES = ROOT / 'third_party/llvm'
TOOLCHAIN_FILE = Path(__file__).resolve().with_name('ios.cmake')

LLVM_VERSION = '23.1.7'
LLVM_ARCHIVES = {
    'x86_64': ('LLVM-23.1.7-Linux-X64',
               '18d3b71c62d87d2593e10fb8043b2c7484f3467fd2628c0055ff4629bfe48d78'),
}
LLVM_URL = 'https://github.com/llvm/llvm-project/releases/download/llvmorg-{version}/{name}.tar.xz'
LLVM_MEMBERS = ('bin/clang', 'bin/clang++', 'bin/clang-23', 'bin/llvm-ar', 'bin/llvm-ranlib', 'lib/clang/23/include/')


def report(message):
    print('V8: ' + message, flush=True)


def run(command, **kwargs):
    subprocess.run([str(part) for part in command], check=True, **kwargs)


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, 'rb') as source:
        for block in iter(lambda: source.read(1 << 20), b''):
            digest.update(block)
    return digest.hexdigest()


def source_state(*paths):
    """Committed tree of each path plus any uncommitted change to it."""
    state = []
    for path in paths:
        relative = str(Path(path).resolve().relative_to(ROOT))
        tree = subprocess.run(['git', '-C', str(ROOT), 'rev-parse', 'HEAD:' + relative],
                              capture_output=True, text=True).stdout.strip()
        changes = subprocess.run(['git', '-C', str(ROOT), 'status', '--porcelain', '--untracked-files=all',
                                  '--', relative], capture_output=True, text=True, check=True).stdout
        dirty = []
        for line in changes.splitlines():
            changed = ROOT / line[3:].split(' -> ')[-1]
            dirty.append([line, sha256_file(changed) if changed.is_file() else None])
        state.append([relative, tree, dirty])
    return state


class Stage:
    def __init__(self, output, name, inputs):
        self.stamp = output / 'stamps' / name
        self.key = hashlib.sha256(json.dumps(inputs, sort_keys=True).encode()).hexdigest()

    def current(self):
        return self.stamp.is_file() and self.stamp.read_text().strip() == self.key

    def done(self):
        self.stamp.parent.mkdir(parents=True, exist_ok=True)
        self.stamp.write_text(self.key + '\n')


@contextlib.contextmanager
def shared_stages(tools):
    """Slices built side by side wait here for each other instead of building the shared stages twice."""
    with open(tools / 'lock', 'w') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield


def download(url, output):
    if not url.startswith('https://'):
        raise RuntimeError('Only HTTPS downloads are supported: ' + url)
    report('Downloading ' + url)
    request = urllib.request.Request(url, headers={'User-Agent': 'Matterhorn-build'})
    with urllib.request.urlopen(request, timeout=120) as response, output.open('wb') as destination:
        shutil.copyfileobj(response, destination)


def contained(path, root):
    try:
        path.resolve().relative_to(root.resolve())
        return True
    except ValueError:
        return False


def check_member(name, destination, link=None):
    path = PurePosixPath(name)
    if not name or path.is_absolute() or '..' in path.parts or not contained(destination / name, destination):
        raise RuntimeError('Unsafe archive entry: ' + name)
    if link:
        target = (destination / name).parent / link
        if PurePosixPath(link).is_absolute() or not contained(target, destination):
            raise RuntimeError('Unsafe archive link: ' + name)


def safe_unpack(archive, destination):
    if tarfile.is_tarfile(archive):
        with tarfile.open(archive, 'r:*') as handle:
            members = handle.getmembers()
            selected = []
            for member in members:
                if not (member.isdir() or member.isfile() or member.issym() or member.islnk()):
                    raise RuntimeError('Unexpected archive member type: ' + member.name)
                if member.islnk():
                    check_member(member.name, destination)
                    check_member(member.linkname, destination)
                else:
                    check_member(member.name, destination, member.linkname if member.issym() else None)
                selected.append(member)
            links = {PurePosixPath(item.name) for item in selected if item.issym()}
            for member in selected:
                path = PurePosixPath(member.name)
                if any(parent in links for parent in path.parents):
                    raise RuntimeError('Archive entry traverses a symbolic link: ' + member.name)
            ordinary = [member for member in selected if member.isfile() or member.isdir()]
            hardlinks = [member for member in selected if member.islnk()]
            symlinks = [member for member in selected if member.issym()]
            handle.extractall(destination, members=ordinary)
            handle.extractall(destination, members=hardlinks)
            handle.extractall(destination, members=symlinks)
    elif zipfile.is_zipfile(archive):
        with zipfile.ZipFile(archive) as handle:
            ordinary = []
            symlinks = []
            for member in handle.infolist():
                check_member(member.filename, destination)
                mode = (member.external_attr >> 16) & 0o170000
                if mode == 0o120000:
                    if member.file_size > 4096:
                        raise RuntimeError('Oversized ZIP symbolic link: ' + member.filename)
                    link = handle.read(member).decode('utf-8', 'surrogateescape')
                    if not link or '\x00' in link:
                        raise RuntimeError('Invalid ZIP symbolic link: ' + member.filename)
                    check_member(member.filename, destination, link)
                    symlinks.append((member, link))
                elif mode in (0, 0o100000, 0o040000):
                    ordinary.append(member)
                else:
                    raise RuntimeError('Unexpected ZIP member type: ' + member.filename)
            link_paths = {PurePosixPath(member.filename) for member, _ in symlinks}
            for member in handle.infolist():
                path = PurePosixPath(member.filename)
                if any(parent in link_paths for parent in path.parents):
                    raise RuntimeError('ZIP entry traverses a symbolic link: ' + member.filename)
            handle.extractall(destination, members=ordinary)
            for member, link in symlinks:
                path = destination / member.filename
                path.parent.mkdir(parents=True, exist_ok=True)
                check_member(member.filename, destination, link)
                os.symlink(link, path)
    else:
        raise RuntimeError('Unsupported archive format: ' + str(archive))


def cmake_build(cmake, source, build, options, jobs, install=True):
    run([cmake, '-G', 'Ninja', '-S', source, '-B', build, '-DCMAKE_BUILD_TYPE=Release'] + options)
    run([cmake, '--build', build, '--parallel', jobs, '--', '-l', str(os.cpu_count() or 4)])
    if install:
        run([cmake, '--install', build])


def cross_options(llvm, toolchain, sdk, arch, deployment):
    return ['-DCMAKE_TOOLCHAIN_FILE=' + str(TOOLCHAIN_FILE), '-DMATTERHORN_LLVM_ROOT=' + str(llvm),
            '-DMATTERHORN_IOS_TOOLCHAIN=' + str(toolchain), '-DMATTERHORN_IOS_SDK=' + str(sdk),
            '-DMATTERHORN_IOS_ARCH=' + arch, '-DMATTERHORN_IOS_DEPLOYMENT_TARGET=' + deployment]


def build_cxx_runtime(cmake, cross, namespace, build, runtime, jobs, file_system=False):
    cmake_build(cmake, LLVM_SOURCES / 'runtimes', build, cross + [
        '-DCMAKE_INSTALL_PREFIX=' + str(runtime), '-DLLVM_INCLUDE_TESTS=OFF',
        '-DLLVM_ENABLE_RUNTIMES=libcxx;libcxxabi',
        '-DLIBCXX_ENABLE_SHARED=OFF', '-DLIBCXXABI_ENABLE_SHARED=OFF', '-DLIBCXX_ENABLE_STATIC_ABI_LIBRARY=ON',
        '-DLIBCXX_ENABLE_FILESYSTEM=' + ('ON' if file_system else 'OFF'), '-DLIBCXX_ABI_NAMESPACE=' + namespace, '-DLIBCXX_INCLUDE_TESTS=OFF',
        '-DLIBCXX_INCLUDE_BENCHMARKS=OFF', '-DLIBCXXABI_INCLUDE_TESTS=OFF', '-DLIBCXX_INCLUDE_DOCS=OFF',
        '-DLIBCXXABI_USE_LLVM_UNWINDER=OFF', '-DLIBCXX_HARDENING_MODE=none'], jobs)


def prepare_llvm(output):
    machine = os.uname().machine
    if sys.platform != 'linux' or machine not in LLVM_ARCHIVES:
        raise SystemExit('V8 build: the LLVM ' + LLVM_VERSION + ' toolchain is pinned for Linux on '
                         + ', '.join(LLVM_ARCHIVES) + ' only; build with MATTERHORN_MATERIAL=0 here')
    name, sha256 = LLVM_ARCHIVES[machine]
    root = output / 'llvm'
    stage = Stage(output, 'llvm', [name, sha256, LLVM_MEMBERS])
    if stage.current():
        return root
    archive = output / 'downloads' / (name + '.tar.xz')
    if not archive.is_file() or sha256_file(archive) != sha256:
        archive.parent.mkdir(parents=True, exist_ok=True)
        partial = archive.with_name(archive.name + '.partial')
        url = LLVM_URL.format(version=LLVM_VERSION, name=name)
        report('downloading ' + url)
        with urllib.request.urlopen(url, timeout=300) as response, open(partial, 'wb') as target:
            shutil.copyfileobj(response, target, 1 << 20)
        if sha256_file(partial) != sha256:
            partial.unlink()
            raise SystemExit('V8 build: checksum mismatch for ' + url)
        os.replace(partial, archive)
    report('extracting the LLVM toolchain')
    shutil.rmtree(root, ignore_errors=True)
    prefix = name + '/'
    with tarfile.open(archive) as source:
        members = [member for member in source.getmembers()
                   if any(member.name == prefix + wanted.rstrip('/') or
                          (wanted.endswith('/') and member.name.startswith(prefix + wanted))
                          for wanted in LLVM_MEMBERS)]
        for member in members:
            member.name = member.name[len(prefix):]
        source.extractall(root, members=members, filter='tar')
    stage.done()
    return root
