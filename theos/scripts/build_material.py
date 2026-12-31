#!/usr/bin/env python3
"""Build the Material 3 interface style for one slice of Onegram.

Stages, each skipped while its inputs are unchanged:

  llvm     the pinned LLVM toolchain (clang, llvm-ar, llvm-ranlib)
  qt-host  Qt tools for the build machine (moc, rcc, qsb, qmlcachegen, ...)
  runtime  libc++, libc++abi and the compiler-rt builtins from thirdparty/llvm
  qt-ios   static Qt for the slice from thirdparty/qt
  module   OnegramMaterial.bundle: the interface, loaded by Telegraph at run
           time; linked against the SDK of the slice for its deployment
           target, so every newer API it uses is weakly imported and guarded

The first two stages are shared by all slices and live in --tools; the rest
in --output. The first build compiles Qt twice and takes a long time; later
builds reuse it.
"""
import argparse
import contextlib
import fcntl
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tarfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MATERIAL = ROOT / 'OnegramMaterial'
QT_SOURCES = ROOT / 'thirdparty/qt'
LLVM_SOURCES = ROOT / 'thirdparty/llvm'
TOOLCHAIN_FILE = MATERIAL / 'Toolchain/ios.cmake'

LLVM_VERSION = '23.1.7'
LLVM_ARCHIVES = {
    'x86_64': ('LLVM-23.1.7-Linux-X64',
               '18d3b71c62d87d2593e10fb8043b2c7484f3467fd2628c0055ff4629bfe48d78'),
}
LLVM_URL = 'https://github.com/llvm/llvm-project/releases/download/llvmorg-{version}/{name}.tar.xz'
LLVM_MEMBERS = ('bin/clang', 'bin/clang++', 'bin/clang-23', 'bin/llvm-ar', 'bin/llvm-ranlib', 'lib/clang/23/include/')

QT_HOST_OPTIONS = [
    '-DFEATURE_widgets=OFF', '-DINPUT_opengl=no', '-DFEATURE_xcb=OFF', '-DFEATURE_wayland=OFF',
    '-DFEATURE_dbus=OFF', '-DFEATURE_sql=OFF', '-DFEATURE_printsupport=OFF', '-DFEATURE_concurrent=OFF',
    '-DFEATURE_openssl=OFF', '-DFEATURE_glib=OFF', '-DFEATURE_icu=OFF', '-DFEATURE_fontconfig=OFF',
    '-DFEATURE_system_freetype=OFF', '-DFEATURE_system_harfbuzz=OFF', '-DFEATURE_system_pcre2=OFF',
    '-DINPUT_libpng=qt', '-DINPUT_libjpeg=qt', '-DFEATURE_system_zlib=OFF',
]
QT_TARGET_BASE_OPTIONS = [
    '-DFEATURE_framework=OFF', '-DFEATURE_widgets=OFF', '-DINPUT_opengl=es2', '-DFEATURE_vulkan=OFF',
    '-DFEATURE_metal=OFF', '-DFEATURE_dbus=OFF', '-DFEATURE_sql=OFF', '-DFEATURE_printsupport=OFF',
    '-DFEATURE_concurrent=OFF', '-DFEATURE_network=OFF', '-DFEATURE_testlib=OFF', '-DFEATURE_xml=OFF',
    '-DFEATURE_permissions=OFF', '-DFEATURE_async_io=OFF', '-DFEATURE_tabletevent=OFF',
    '-DINPUT_libpng=qt', '-DINPUT_libjpeg=qt', '-DFEATURE_system_zlib=OFF', '-DINPUT_pcre=qt',
    '-DFEATURE_harfbuzz=ON', '-DFEATURE_system_harfbuzz=OFF',
]
QT_TARGET_DECLARATIVE_OPTIONS = ['-DFEATURE_' + feature + '=OFF' for feature in (
    'qml_debug', 'qml_profiler', 'qml_preview', 'quick_designer', 'qml_xmllistmodel', 'quick_particles',
    'quick_vectorimage', 'qmlcontextpropertydump', 'quick_dialogs', 'qml_designsupport',
    'quickcontrols2_basic', 'quickcontrols2_fusion', 'quickcontrols2_imagine', 'quickcontrols2_material',
    'quickcontrols2_universal', 'quickcontrols2_fluentwinui3', 'quickcontrols2_stylekit',
    'quickcontrols2_macos', 'quickcontrols2_ios', 'quickcontrols2_windows')]


def report(message):
    print('Material 3: ' + message, flush=True)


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


JOB_MEMORY = 3 << 28


def default_jobs():
    """Every hardware thread, as far as the free memory carries the compilers."""
    threads = os.cpu_count() or 4
    try:
        with open('/proc/meminfo') as meminfo:
            fields = dict(line.split(':', 1) for line in meminfo)
        available = int(fields['MemAvailable'].split()[0]) * 1024
    except (OSError, KeyError, ValueError):
        return threads, None
    return max(2, min(threads, available // JOB_MEMORY)), available


@contextlib.contextmanager
def shared_stages(tools):
    """Slices built side by side wait here for each other instead of building the shared stages twice."""
    with open(tools / 'lock', 'w') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield


def cmake_build(cmake, source, build, options, jobs, install=True):
    run([cmake, '-G', 'Ninja', '-S', source, '-B', build, '-DCMAKE_BUILD_TYPE=Release'] + options)
    run([cmake, '--build', build, '--parallel', jobs, '--', '-l', str(os.cpu_count() or 4)])
    if install:
        run([cmake, '--install', build])


def cross_options(llvm, toolchain, sdk, arch, deployment):
    return ['-DCMAKE_TOOLCHAIN_FILE=' + str(TOOLCHAIN_FILE), '-DONEGRAM_LLVM_ROOT=' + str(llvm),
            '-DONEGRAM_IOS_TOOLCHAIN=' + str(toolchain), '-DONEGRAM_IOS_SDK=' + str(sdk),
            '-DONEGRAM_IOS_ARCH=' + arch, '-DONEGRAM_IOS_DEPLOYMENT_TARGET=' + deployment]


def build_cxx_runtime(cmake, cross, namespace, build, runtime, jobs):
    cmake_build(cmake, LLVM_SOURCES / 'runtimes', build, cross + [
        '-DCMAKE_INSTALL_PREFIX=' + str(runtime), '-DLLVM_INCLUDE_TESTS=OFF',
        '-DLLVM_ENABLE_RUNTIMES=libcxx;libcxxabi',
        '-DLIBCXX_ENABLE_SHARED=OFF', '-DLIBCXXABI_ENABLE_SHARED=OFF', '-DLIBCXX_ENABLE_STATIC_ABI_LIBRARY=ON',
        '-DLIBCXX_ENABLE_FILESYSTEM=OFF', '-DLIBCXX_ABI_NAMESPACE=' + namespace, '-DLIBCXX_INCLUDE_TESTS=OFF',
        '-DLIBCXX_INCLUDE_BENCHMARKS=OFF', '-DLIBCXXABI_INCLUDE_TESTS=OFF', '-DLIBCXX_INCLUDE_DOCS=OFF',
        '-DLIBCXXABI_USE_LLVM_UNWINDER=OFF', '-DLIBCXX_HARDENING_MODE=none'], jobs)


def prepare_llvm(output):
    machine = os.uname().machine
    if sys.platform != 'linux' or machine not in LLVM_ARCHIVES:
        raise SystemExit('Material 3 build: the LLVM ' + LLVM_VERSION + ' toolchain is pinned for Linux on '
                         + ', '.join(LLVM_ARCHIVES) + ' only; build with ONEGRAM_MATERIAL=0 here')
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
            raise SystemExit('Material 3 build: checksum mismatch for ' + url)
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


def live_output():
    """Write straight into the pipe of build.sh: make --output-sync would hold hours of output until the end."""
    descriptor = os.environ.get('ONEGRAM_LIVE_FD', '')
    if not descriptor.isdigit():
        return
    try:
        os.fstat(int(descriptor))
    except OSError:
        return
    sys.stdout.flush()
    sys.stderr.flush()
    os.dup2(int(descriptor), 1)
    os.dup2(int(descriptor), 2)


def main():
    live_output()
    parser = argparse.ArgumentParser()
    parser.add_argument('--arch', required=True, choices=('armv7', 'arm64'))
    parser.add_argument('--deployment', required=True, help='oldest iOS the slice runs on')
    parser.add_argument('--sdk', required=True, type=Path, help='SDK of the slice')
    parser.add_argument('--toolchain', required=True, type=Path, help='iOS toolchain with ld64 and cctools')
    parser.add_argument('--arclite', type=Path, help='libarclite_iphoneos.a, needed before iOS 5')
    parser.add_argument('--tools', required=True, type=Path, help='directory for the stages shared by all slices')
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--jobs', default='auto', help='parallel jobs, or auto: every thread the free memory allows')
    parser.add_argument('--share', type=int, default=1, help='slices built side by side, splitting auto jobs')
    args = parser.parse_args()
    if args.jobs == 'auto':
        jobs, available = default_jobs()
        jobs = max(2, jobs // max(1, args.share))
        print('Material 3 runs %d parallel jobs: %d threads%s' % (jobs, os.cpu_count() or 4,
              '' if available is None else ', %.1f GB of memory free' % (available / (1 << 30))), flush=True)
        args.jobs = str(jobs)

    cmake = shutil.which('cmake')
    if cmake is None or shutil.which('ninja') is None:
        raise SystemExit('Material 3 build: cmake and ninja are required')
    tools = args.tools.resolve()
    output = args.output.resolve()
    for directory in (tools, output):
        directory.mkdir(parents=True, exist_ok=True)
    sdk = args.sdk.resolve()
    ios_tools = (args.toolchain / 'bin').resolve()
    for required in (sdk / 'SDKSettings.plist', ios_tools / 'ld'):
        if not required.exists():
            raise SystemExit('Material 3 build: missing ' + str(required))
    arclite = []
    if [int(part) for part in args.deployment.split('.')] < [5, 0]:
        if args.arclite is None or not args.arclite.is_file():
            raise SystemExit('Material 3 build: ARC before iOS 5 needs --arclite')
        arclite = ['-DONEGRAM_ARCLITE=' + str(args.arclite.resolve())]

    with shared_stages(tools):
        llvm = prepare_llvm(tools)
    qt_host = tools / 'qt-host'
    runtime = output / 'runtime'
    qt_ios = output / 'qt-ios'
    build = output / 'build'
    cross = cross_options(llvm, ios_tools, sdk, args.arch, args.deployment)
    llvm_key = Stage(tools, 'llvm', []).stamp.read_text().strip()

    stage = Stage(output, 'runtime', [llvm_key, cross[2:], source_state(LLVM_SOURCES, MATERIAL / 'Runtime',
                                                                        TOOLCHAIN_FILE)])
    if not stage.current():
        report('building the C++ runtime')
        build_cxx_runtime(cmake, cross, '__og', build / 'runtimes', runtime, args.jobs)
        cmake_build(cmake, MATERIAL / 'Runtime', build / 'builtins', cross + [
            '-DCMAKE_INSTALL_PREFIX=' + str(runtime), '-DONEGRAM_LLVM_SOURCE_DIR=' + str(LLVM_SOURCES)], args.jobs)
        stage.done()
    runtime_key = stage.key

    host_compilers = ['-DCMAKE_C_COMPILER=' + str(llvm / 'bin/clang'), '-DCMAKE_CXX_COMPILER=' + str(llvm / 'bin/clang++')]
    host_common = host_compilers + ['-DQT_BUILD_TESTS=OFF', '-DQT_BUILD_EXAMPLES=OFF',
                                    '-DCMAKE_INSTALL_PREFIX=' + str(qt_host), '-DCMAKE_PREFIX_PATH=' + str(qt_host)]
    with shared_stages(tools):
        stage = Stage(tools, 'qt-host', [llvm_key, QT_HOST_OPTIONS, source_state(
            QT_SOURCES / 'qtbase', QT_SOURCES / 'qtshadertools', QT_SOURCES / 'qtdeclarative')])
        if not stage.current():
            report('building the Qt tools for this machine (this takes a while the first time)')
            cmake_build(cmake, QT_SOURCES / 'qtbase', tools / 'build/qtbase', host_common + QT_HOST_OPTIONS, args.jobs)
            cmake_build(cmake, QT_SOURCES / 'qtshadertools', tools / 'build/qtshadertools', host_common, args.jobs)
            cmake_build(cmake, QT_SOURCES / 'qtdeclarative', tools / 'build/qtdeclarative', host_common, args.jobs)
            stage.done()
        host_key = stage.key

    target_common = ['-DQT_HOST_PATH=' + str(qt_host), '-DBUILD_SHARED_LIBS=OFF', '-DQT_BUILD_TESTS=OFF',
                     '-DQT_BUILD_EXAMPLES=OFF', '-DCMAKE_INSTALL_PREFIX=' + str(qt_ios),
                     '-DONEGRAM_CXX_RUNTIME=' + str(runtime), '-DPython_EXECUTABLE=' + sys.executable]
    stage = Stage(output, 'qt-ios', [runtime_key, host_key, QT_TARGET_BASE_OPTIONS, QT_TARGET_DECLARATIVE_OPTIONS,
                                     source_state(QT_SOURCES / 'qtbase', QT_SOURCES / 'qtdeclarative')])
    if not stage.current():
        report('building Qt for ' + args.arch + ' / iOS ' + args.deployment)
        cmake_build(cmake, QT_SOURCES / 'qtbase', build / 'ios-qtbase',
                    cross + target_common + QT_TARGET_BASE_OPTIONS, args.jobs)
        qt_toolchain = ['-DCMAKE_TOOLCHAIN_FILE=' + str(qt_ios / 'lib/cmake/Qt6/qt.toolchain.cmake')] + cross[1:]
        cmake_build(cmake, QT_SOURCES / 'qtdeclarative', build / 'ios-qtdeclarative',
                    qt_toolchain + target_common + ['-DCMAKE_PREFIX_PATH=' + str(qt_ios)]
                    + QT_TARGET_DECLARATIVE_OPTIONS, args.jobs)
        stage.done()

    report('building OnegramMaterial')
    qt_toolchain = ['-DCMAKE_TOOLCHAIN_FILE=' + str(qt_ios / 'lib/cmake/Qt6/qt.toolchain.cmake')] + cross[1:]
    cmake_build(cmake, MATERIAL, build / 'module', qt_toolchain + arclite + [
        '-DQT_HOST_PATH=' + str(qt_host), '-DCMAKE_PREFIX_PATH=' + str(qt_ios),
        '-DONEGRAM_CXX_RUNTIME=' + str(runtime), '-DONEGRAM_MATERIAL_OUTPUT=' + str(output)], args.jobs)
    report('bundle ready: ' + str(output / 'OnegramMaterial.bundle'))
    return 0


if __name__ == '__main__':
    sys.exit(main())
