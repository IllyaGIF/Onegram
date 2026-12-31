#!/usr/bin/env python3
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tarfile

from artifact_cache import cache_matches, cache_record, fingerprint
from bootstrap_build import download, safe_unpack
from build_material import (LLVM_SOURCES, TOOLCHAIN_FILE, build_cxx_runtime, cross_options, prepare_llvm, shared_stages,
                            source_state)

ROOT = Path(__file__).resolve().parents[2]
PACKAGE = ROOT / 'Matterhorn/third_party/v8'
VERSION = '12.4.254.21'
GOOGLESOURCE = 'https://chromium.googlesource.com/'
ARCHIVES = {
    '': ('v8-' + VERSION, GOOGLESOURCE + 'v8/v8/+archive/refs/tags/' + VERSION + '.tar.gz',
         'dbe900281e63747e555800dfe846b75ed4c13480507d981698c0ad167f7a3129'),
    'third_party/abseil-cpp': ('v8-abseil-b3ae305fd5db',
                               GOOGLESOURCE + 'chromium/src/third_party/abseil-cpp/+archive/b3ae305fd5dbc6ad41eed9add26768c29181219f.tar.gz',
                               '44ed6033d9e25699918d26ceae30981c830839fcb9c9447bf4a2284db5e40c19'),
    'third_party/fp16/src': ('v8-fp16-0a92994d729f',
                             GOOGLESOURCE + 'external/github.com/Maratyszcza/FP16/+archive/0a92994d729ff76a58f692d3028ca1b64b145d91.tar.gz',
                             '911d198b6294cb5b1748a9b6cf748e71701a8230d6e875a62d4bd49990fcb31d'),
    'base/trace_event/common': ('v8-trace-event-29ac73db5205',
                                GOOGLESOURCE + 'chromium/src/base/trace_event/common/+archive/29ac73db520575590c3aceb0a6f1f58dda8934f6.tar.gz',
                                'b66f04499bf7dbfcce57398457f94a797691cf1560c85e95e4ed565fb8219029'),
}
HOST_SYSROOT_SHA1 = 'de629dcc11a6ab1b11e6d66c4180a959c6290097'
HOST_SYSROOT_URL = ('https://commondatastorage.googleapis.com/chrome-linux-sysroot/toolchain/' + HOST_SYSROOT_SHA1 +
                    '/debian_bullseye_i386_sysroot.tar.xz')
DEFINITIONS = [
    'V8_TYPED_ARRAY_MAX_SIZE_IN_HEAP=64', 'V8_ATOMIC_OBJECT_FIELD_WRITES', 'V8_ENABLE_LAZY_SOURCE_POSITIONS',
    'V8_SHARED_RO_HEAP', 'V8_ENABLE_REGEXP_INTERPRETER_THREADED_DISPATCH', 'V8_ENABLE_SPARKPLUG', 'V8_ENABLE_TURBOFAN',
    'V8_ENABLE_MAGLEV', 'V8_ALLOCATION_FOLDING', 'V8_ALLOCATION_SITE_TRACKING', 'V8_ADVANCED_BIGINT_ALGORITHMS', 'NDEBUG',
    'V8_EMBEDDER_STRING=""', 'V8_CONCURRENT_MARKING', 'CPPGC_ALLOW_ALLOCATIONS_IN_PREFINALIZERS',
]
SNAPSHOT_FLAGS = ['--turbo_instruction_scheduling', '--target_os=ios', '--embedded_variant', 'Default',
                  '--no-native-code-counters']
PROFILE_FLAGS = ['--turbo-profiling-input=' + str(PACKAGE / 'builtins.profile'), '--warn-about-builtin-profile-data',
                 '--reorder-builtins']
ARCHITECTURES = {
    'armv7': {
        'definitions': ['V8_TARGET_ARCH_ARM', 'CAN_USE_ARMV7_INSTRUCTIONS', 'CAN_USE_VFP3_INSTRUCTIONS', 'CAN_USE_VFP32DREGS',
                        'CAN_USE_NEON'],
        'host': ['-m32', '--target=i686-linux-gnu'],
        'host_flags': ['-msse2', '-mfpmath=sse', '-DUSE_EABI_HARDFLOAT=0'],
        'snapshot': ['--target_arch=arm'] + PROFILE_FLAGS,
        'device': ['-mcpu=cortex-a9', '-mfpu=neon'],
        'instructions': ['-mthumb'],
        'assembler': 'armv7-apple-ios5.0',
    },
    'arm64': {
        'definitions': ['V8_TARGET_ARCH_ARM64'],
        'host': ['--target=x86_64-linux-gnu'],
        'host_flags': [],
        'snapshot': ['--target_arch=arm64'],
        'device': [],
        'instructions': [],
        'assembler': 'arm64-apple-ios7.0',
    },
}
RUNTIME_SOURCES = ('ios.cc', 'jit_region.cc')
FAILURE_LINES = 40


def content_digest(archive):
    digest = hashlib.sha256()
    with tarfile.open(archive) as package:
        members = sorted((member for member in package if member.isfile() or member.issym()), key=lambda member: member.name)
        for member in members:
            digest.update(member.name.encode() + b'\0')
            digest.update(member.linkname.encode() if member.issym() else package.extractfile(member).read())
            digest.update(b'\0')
    return digest.hexdigest()


def file_digest(path, algorithm):
    digest = hashlib.new(algorithm)
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(block)
    return digest.hexdigest()


def fetch(url, archive, verify):
    if not archive.is_file():
        archive.parent.mkdir(parents=True, exist_ok=True)
        partial = archive.with_name(archive.name + '.part')
        download(url, partial)
        partial.replace(archive)
    if not verify(archive):
        raise SystemExit('Checksum mismatch for ' + str(archive) + ' from ' + url)


def original_digests():
    lines = (PACKAGE / 'originals.sha256').read_text().splitlines()
    return {name: digest for digest, name in (line.split('  ', 1) for line in lines)}


def changed_files():
    tree = PACKAGE / 'source'
    return sorted(path.relative_to(tree).as_posix() for path in tree.rglob('*') if path.is_file())


def verify_originals(source):
    originals = original_digests()
    changed = changed_files()
    missing = sorted(set(originals) - set(changed))
    if missing:
        raise SystemExit('originals.sha256 lists files that are not in third_party/v8/source: ' + ', '.join(missing))
    for name in changed:
        original = source / name
        if name not in originals:
            if original.exists():
                raise SystemExit('V8 ' + VERSION + ' already contains ' + name + ', add its checksum to originals.sha256')
        elif not original.is_file() or file_digest(original, 'sha256') != originals[name]:
            raise SystemExit('third_party/v8/source/' + name + ' was made for another V8 version than ' + VERSION)


def copy_changed(origin, destination):
    if destination.is_file() and destination.read_bytes() == origin.read_bytes():
        return
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(origin, destination)


def prepare_source(archives, source):
    marker = source.with_name('source.json')
    identity = json.dumps([ARCHIVES, original_digests(), changed_files()], sort_keys=True)
    if not (source.is_dir() and marker.is_file() and marker.read_text() == identity):
        if marker.exists():
            marker.unlink()
        if source.exists():
            shutil.rmtree(source)
        for location, (name, url, digest) in ARCHIVES.items():
            archive = archives / (name + '.tar.gz')
            fetch(url, archive, lambda path, expected=digest: content_digest(path) == expected)
            destination = source / location
            destination.mkdir(parents=True, exist_ok=True)
            safe_unpack(archive, destination)
        verify_originals(source)
        marker.write_text(identity)
    for name in changed_files():
        copy_changed(PACKAGE / 'source' / name, source / name)


def prepare_host_sysroot(archives, sysroot):
    marker = sysroot.with_name('host-sysroot.sha1')
    if sysroot.is_dir() and marker.is_file() and marker.read_text() == HOST_SYSROOT_SHA1:
        return
    archive = archives / 'debian_bullseye_i386_sysroot.tar.xz'
    fetch(HOST_SYSROOT_URL, archive, lambda path: file_digest(path, 'sha1') == HOST_SYSROOT_SHA1)
    if sysroot.exists():
        shutil.rmtree(sysroot)
    sysroot.mkdir(parents=True)
    safe_unpack(archive, sysroot)
    marker.write_text(HOST_SYSROOT_SHA1)


def host_compiler():
    if platform.system() != 'Linux' or platform.machine() != 'x86_64':
        raise SystemExit('The V8 snapshot generator only runs on x86_64 Linux. '
                         'Build with ONEGRAM_WEB_APPS=0 on this system.')
    compiler = shutil.which('clang++')
    if compiler is None or shutil.which('ld.lld') is None:
        raise SystemExit('V8 needs clang++ and ld.lld of the build system')
    return compiler


def run(command, cwd, failure):
    result = subprocess.run([str(part) for part in command], cwd=str(cwd), stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    output = result.stdout.decode(errors='replace')
    if result.returncode != 0:
        lines = output.splitlines()
        errors = [line for line in lines if 'error:' in line] or lines[-FAILURE_LINES:]
        sys.stderr.write('\n'.join(errors[:FAILURE_LINES]) + '\n')
        raise SystemExit(failure)
    return output


def dependencies(path, directory):
    text = path.read_text().replace('\\\n', ' ')
    return [directory / name for name in text.split(': ', 1)[1].split()]


def architecture_sources(arch):
    sources = json.loads((PACKAGE / 'sources.json').read_text())
    replacements = sources.pop('replacements').get(arch, {})
    return {group: [name for listed in names for name in replacements.get(listed, [listed])] for group, names in sources.items()}


class V8Build:
    def __init__(self, work, host, arch, sdk, toolchain, jobs):
        settings = ARCHITECTURES[arch]
        self.work = work
        self.arch = arch
        self.source = host / 'source'
        self.tools = host / arch
        self.generated = self.tools / 'generated'
        self.jobs = max(1, jobs)
        self.toolchain = Path(toolchain)
        self.sources = architecture_sources(arch)
        definitions = ['-D' + name for name in settings['definitions'] + DEFINITIONS]
        include = ['-I.', '-Iinclude', '-Ithird_party/abseil-cpp', '-Ithird_party/fp16/src/include', '-I../' + arch + '/generated']
        self.host_link = [host_compiler()] + settings['host']
        if arch == 'armv7':
            self.host_link.append('--sysroot=' + str(host / 'host-sysroot'))
        self.host = self.host_link + settings['host_flags'] + [
            '-std=c++17', '-O1', '-fno-exceptions', '-fno-rtti', '-D_GNU_SOURCE',
            '-include', str(PACKAGE / 'runtime/host.h')] + definitions + include + ['-w']
        self.snapshot_flags = settings['snapshot'] + SNAPSHOT_FLAGS
        self.assembler = settings['assembler']
        self.configuration = ['-target', arch + '-apple-ios9.0'] + settings['device'] + [
            '-femulated-tls', '-faligned-allocation', '-nostdinc++', '-isystem', str(self.toolchain / 'include/c++/v1'),
            '-D_LIBCPP_DISABLE_AVAILABILITY', '-fvisibility=hidden', '-include', str(PACKAGE / 'runtime/ios.h')] + definitions
        self.device = [str(self.toolchain / 'bin/clang++'), '-isysroot', str(sdk)] + settings['instructions'] + [
            '-std=c++17', '-O2', '-fno-exceptions', '-fno-rtti', '-ffunction-sections'] + self.configuration + include + ['-w']

    def source_path(self, name):
        if name.startswith('generated/'):
            return self.tools / name
        return self.source / name

    def compile(self, command, path, output):
        record = output.with_name(output.name + '.json')
        depfile = output.with_name(output.name + '.d')
        command = command + ['-MMD', '-MF', str(depfile), '-c', os.path.relpath(path, self.source), '-o', str(output)]
        if output.is_file() and record.is_file() and depfile.is_file() and json.loads(record.read_text()) == command:
            built = output.stat().st_mtime_ns
            if all(item.is_file() and item.stat().st_mtime_ns <= built for item in dependencies(depfile, self.source)):
                return
        output.parent.mkdir(parents=True, exist_ok=True)
        if record.exists():
            record.unlink()
        run(command, self.source, 'V8 source failed to compile: ' + str(path))
        record.write_text(json.dumps(command))

    def compile_all(self, command, names, directory, options=None):
        objects = [directory / (name + '.o') for name in names]
        with ThreadPoolExecutor(self.jobs) as executor:
            list(executor.map(lambda item: self.compile(command + (options(item[0]) if options else []),
                                                        self.source_path(item[0]), item[1]), zip(names, objects)))
        return objects

    def host_tool(self, name, group):
        exceptions = set(self.sources['torque_exceptions'])
        objects = self.compile_all(self.host, self.sources[group], self.tools / 'objects',
                                   lambda item: ['-fexceptions', '-frtti'] if item in exceptions else [])
        tool = self.tools / 'tools' / name
        if tool.is_file() and all(item.stat().st_mtime_ns <= tool.stat().st_mtime_ns for item in objects):
            return tool
        tool.parent.mkdir(parents=True, exist_ok=True)
        listing = tool.with_name(name + '.objects')
        listing.write_text('\n'.join(str(item) for item in objects))
        linkage = ['-static'] if self.arch == 'armv7' else []
        run(self.host_link + ['-fuse-ld=lld'] + linkage + ['-o', tool, '@' + str(listing), '-Wl,--whole-archive', '-lpthread',
                              '-Wl,--no-whole-archive', '-lrt', '-ldl'], self.tools, 'V8 host tool failed to link: ' + name)
        return tool

    def generate_sources(self):
        bytecodes = self.host_tool('bytecodes', 'bytecodes')
        staging = self.tools / 'generated-bytecodes'
        run([bytecodes, staging], self.tools, 'V8 bytecode list was not generated')
        copy_changed(staging, self.generated / 'builtins-generated/bytecodes-builtins-list.h')
        torque = self.host_tool('torque', 'torque')
        definitions = self.sources['torque_definitions']
        output = self.generated / 'torque-generated'
        for definition in definitions:
            (output / definition).parent.mkdir(parents=True, exist_ok=True)
        run([torque, '-o', output, '-v8-root', self.source] + definitions, self.tools, 'V8 Torque definitions failed to compile')
        generated = {name for group in ('snapshot', 'library') for name in self.sources[group] if name.startswith('generated/')}
        missing = sorted(name for name in generated if not self.source_path(name).is_file())
        if missing:
            raise SystemExit('V8 Torque did not generate ' + ', '.join(missing[:FAILURE_LINES]))

    def generate_snapshot(self):
        generator = self.host_tool('mksnapshot', 'snapshot')
        snapshot = self.generated / 'snapshot.cc'
        embedded = self.generated / 'embedded.S'
        output = run([generator, '--embedded_src', embedded, '--startup_src', snapshot] + self.snapshot_flags, self.tools,
                     'V8 snapshot was not generated')
        rejected = [line for line in output.splitlines() if 'Rejected' in line]
        if rejected:
            raise SystemExit('builtins.profile does not match the V8 sources:\n' + '\n'.join(rejected[:FAILURE_LINES]))

    def prepare_host(self):
        products = [self.generated / 'snapshot.cc', self.generated / 'embedded.S']
        stamp = self.tools / 'build-state.json'
        signature = fingerprint([PACKAGE, Path(__file__)], values=[VERSION, self.arch])
        self.tools.mkdir(parents=True, exist_ok=True)
        with shared_stages(self.tools):
            if not cache_matches(stamp, signature, products):
                self.generate_sources()
                self.generate_snapshot()
                cache_record(stamp, signature, products)
        return products

    def build_cxx_library(self, tools, sdk, deployment):
        cmake = shutil.which('cmake')
        if cmake is None or shutil.which('ninja') is None:
            raise SystemExit('V8 needs cmake and ninja to build libc++')
        tools.mkdir(parents=True, exist_ok=True)
        with shared_stages(tools):
            llvm = prepare_llvm(tools)
        runtime = self.work / 'cxx-runtime'
        build_cxx_runtime(cmake, cross_options(llvm, self.toolchain / 'bin', sdk, self.arch, deployment), '__1',
                          self.work / 'cxx-build', runtime, self.jobs)
        return runtime / 'lib/libc++.a'

    def build(self, library, cxx_library):
        snapshot, embedded = self.prepare_host()
        directory = self.work / 'objects'
        objects = self.compile_all(self.device, self.sources['library'], directory)
        startup = directory / 'snapshot.o'
        self.compile(self.device, snapshot, startup)
        code = directory / 'embedded.o'
        run([self.toolchain / 'bin/clang', '-target', self.assembler, '-c', embedded, '-o', code], self.work,
            'V8 built-in code failed to assemble')
        for name in RUNTIME_SOURCES:
            output = directory / 'runtime' / (name + '.o')
            self.compile(self.device, PACKAGE / 'runtime' / name, output)
            objects.append(output)
        listing = self.work / 'library.objects'
        listing.write_text('\n'.join(str(item) for item in objects + [startup, code, cxx_library]) + '\n')
        if library.exists():
            library.unlink()
        run([self.toolchain / 'bin/libtool', '-static', '-no_warning_for_no_symbols', '-filelist', listing, '-o', library],
            self.work, 'V8 library was not created')

    def write_configuration(self, path, library):
        values = {'V8_SOURCE': str(self.source), 'V8_GENERATED': str(self.generated), 'V8_LIBRARY': str(library),
                  'V8_CONFIGURATION': ' '.join("'" + flag + "'" for flag in
                                               self.configuration + ['-isystem', str(self.source / 'third_party/abseil-cpp')])}
        path.write_text(''.join(name + ' := ' + value + '\n' for name, value in values.items()))


def build_v8(out, host, arch, sdk, toolchain, deployment, tools, jobs):
    work = out / 'v8'
    library = work / 'libv8.a'
    configuration = work / 'v8.mk'
    stamp = work / 'build-state.json'
    signature = fingerprint([PACKAGE, Path(__file__)], values=[VERSION, arch, str(host), str(sdk), str(toolchain), deployment,
                                                                    source_state(LLVM_SOURCES, TOOLCHAIN_FILE)])
    if cache_matches(stamp, signature, [library, configuration]):
        return configuration
    work.mkdir(parents=True, exist_ok=True)
    build = V8Build(work, host, arch, sdk, toolchain, jobs)
    host.mkdir(parents=True, exist_ok=True)
    with shared_stages(host):
        prepare_source(host / 'archives', host / 'source')
        if arch == 'armv7':
            prepare_host_sysroot(host / 'archives', host / 'host-sysroot')
    build.build(library, build.build_cxx_library(tools, sdk, deployment))
    build.write_configuration(configuration, library)
    cache_record(stamp, signature, [library, configuration])
    return configuration


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--toolchain', required=True, type=Path)
    parser.add_argument('--arch', required=True, choices=sorted(ARCHITECTURES))
    parser.add_argument('--deployment', required=True)
    parser.add_argument('--host', required=True, type=Path)
    parser.add_argument('--tools', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--jobs', type=int, default=os.cpu_count() or 4)
    args = parser.parse_args()
    print(build_v8(args.output.resolve(), args.host.resolve(), args.arch, args.sdk.resolve(), args.toolchain.resolve(),
                   args.deployment, args.tools.resolve(), args.jobs))


if __name__ == '__main__':
    main()
