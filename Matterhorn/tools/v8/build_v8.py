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
from support import (LLVM_SOURCES, TOOLCHAIN_FILE, build_cxx_runtime, cross_options, download, prepare_llvm, safe_unpack,
                     shared_stages, source_state)

ROOT = Path(__file__).resolve().parents[2]
PACKAGE = ROOT / 'third_party/v8'
VERSION = '15.9.128.74'
GOOGLESOURCE = 'https://chromium.googlesource.com/'
GITHUB_MIRROR = GOOGLESOURCE + 'external/github.com/'
ARCHIVES = {
    '': ('v8-' + VERSION, GOOGLESOURCE + 'v8/v8/+archive/refs/tags/' + VERSION + '.tar.gz',
         'e6d3e5dee0a8fced31579c44fa2e65b554a87a702929dbd6a828b9f251bcca75'),
    'third_party/abseil-cpp': ('v8-abseil-d8ad4495323e',
                               GOOGLESOURCE + 'chromium/src/third_party/abseil-cpp/+archive/d8ad4495323e7b20443e7129fcbfd7ee78282818.tar.gz',
                               '1b6c7f78d48d65157b0061f37f756e609b70516a95066dc7181cfd33327c9143'),
    'third_party/fp16/src': ('v8-fp16-0a92994d729f',
                             GITHUB_MIRROR + 'Maratyszcza/FP16/+archive/0a92994d729ff76a58f692d3028ca1b64b145d91.tar.gz',
                             '911d198b6294cb5b1748a9b6cf748e71701a8230d6e875a62d4bd49990fcb31d'),
    'third_party/fast_float/src': ('v8-fast-float-dbeabeeb3e67',
                                   GITHUB_MIRROR + 'fastfloat/fast_float/+archive/dbeabeeb3e6791cb96994c2a7a084c36e62ccfb2.tar.gz',
                                   'a3d28c3227cd8c7339e6cdb6585d32dffa40a24ca8e8c77b915e008e446634ed'),
    'third_party/highway/src': ('v8-highway-2607d3b5b011',
                                GITHUB_MIRROR + 'google/highway/+archive/2607d3b5b0113992fe84d3848859eae13b3b52c1.tar.gz',
                                'e98adbc6e61e142b124ada98d058d31bbe3461615a2ce7732081be8e516f4d51'),
    'third_party/simdutf': ('v8-simdutf-f7356eed293f',
                            GOOGLESOURCE + 'chromium/src/third_party/simdutf/+archive/f7356eed293f8208c40b3c1b344a50bd70971983.tar.gz',
                            '183ddbcc916bd60a26f54187a77047093786cdb696209458f25fad1079bfc2b2'),
    'third_party/dragonbox/src': ('v8-dragonbox-beeeef91cf6f',
                                  GITHUB_MIRROR + 'jk-jeon/dragonbox/+archive/beeeef91cf6fef89a4d4ba5e95d47ca64ccb3a44.tar.gz',
                                  '25aeff59c3340499f7ed7bb2e80423f64b5a1dd3f0686fe349e05397ec4c7163'),
}
HOST_SYSROOT_SHA1 = 'de629dcc11a6ab1b11e6d66c4180a959c6290097'
HOST_SYSROOT_URL = ('https://commondatastorage.googleapis.com/chrome-linux-sysroot/toolchain/' + HOST_SYSROOT_SHA1 +
                    '/debian_bullseye_i386_sysroot.tar.xz')
DEFINITIONS = [
    'V8_TYPED_ARRAY_MAX_SIZE_IN_HEAP=64', 'V8_LOGGING_LEVEL=0', 'V8_USE_METAGEN=0', 'BUILTIN_BLOCK_POSITION',
    'V8_ATOMIC_OBJECT_FIELD_WRITES', 'V8_ENABLE_LAZY_SOURCE_POSITIONS', 'V8_ENABLE_REGEXP_INTERPRETER_THREADED_DISPATCH',
    'V8_ENABLE_SPARKPLUG', 'V8_ENABLE_MAGLEV', 'V8_ENABLE_TURBOFAN', 'V8_ENABLE_CONTINUATION_PRESERVED_EMBEDDER_DATA',
    'V8_ALLOCATION_FOLDING', 'V8_ALLOCATION_SITE_TRACKING', 'V8_ADVANCED_BIGINT_ALGORITHMS', 'V8_ENABLE_TDZ_HOLE',
    'V8_ENABLE_MAGLEV_KNA_BTREE', 'V8_ENABLE_EXTENSIBLE_RO_SNAPSHOT', 'V8_ENABLE_BLACK_ALLOCATED_PAGES',
    'V8_ENABLE_UNDEFINED_DOUBLE', 'V8_ARRAY_BUFFER_INTERNAL_FIELD_COUNT=0', 'V8_ARRAY_BUFFER_VIEW_INTERNAL_FIELD_COUNT=0',
    'V8_PROMISE_INTERNAL_FIELD_COUNT=0', 'V8_USE_DEFAULT_HASHER_SECRET=true', 'V8_EMBEDDER_STRING=""', 'V8_HAVE_TARGET_OS',
    'V8_TARGET_OS_IOS', 'CPPGC_SLIM_WRITE_BARRIER', 'CPPGC_ALLOW_ALLOCATIONS_IN_PREFINALIZERS', 'LIBC_NAMESPACE=__llvm_libc_v8',
    'NDEBUG',
]
INCLUDES = [
    '.', 'include', 'third_party/abseil-cpp', 'third_party/fp16/src/include', 'third_party/highway/src', 'third_party/simdutf',
    'third_party/dragonbox/src/include', 'third_party/fast_float/src/include',
]
LIBC_SOURCES = LLVM_SOURCES / 'libc'
SNAPSHOT_FLAGS = ['--turbo_instruction_scheduling', '--target_os=ios', '--embedded_variant', 'Default', '--predictable',
                  '--no-use-ic', '--turbo-elide-frames']
PROFILE_FLAGS = ['--turbo-profiling-input=' + str(PACKAGE / 'builtins.profile'), '--warn-about-builtin-profile-data',
                 '--reorder-builtins']
LIBRARY_PROFILE = PACKAGE / 'library.profile'
LIBRARY_PROFILE_FLAGS = ['-fprofile-use=' + str(LIBRARY_PROFILE), '-Wno-profile-instr-unprofiled',
                         '-Wno-profile-instr-out-of-date', '-Wno-backend-plugin']
ARCHITECTURES = {
    'armv7': {
        'definitions': ['V8_TARGET_ARCH_ARM', 'CAN_USE_ARMV7_INSTRUCTIONS', 'CAN_USE_VFP3_INSTRUCTIONS', 'CAN_USE_VFP32DREGS',
                        'CAN_USE_NEON'],
        'host': ['-m32', '--target=i686-linux-gnu'],
        'host_flags': ['-msse4.2', '-mfpmath=sse', '-DUSE_EABI_HARDFLOAT=0', '-DV8_USE_HOST_CPU_ARM_FEATURES'],
        'host_libraries': [],
        'snapshot': ['--target_arch=arm'] + PROFILE_FLAGS,
        'device': ['-mcpu=cortex-a9', '-mfpu=neon'],
        'instructions': ['-mthumb'],
        'profile': LIBRARY_PROFILE_FLAGS,
        'assembler': 'armv7-apple-ios5.0',
    },
    'arm64': {
        'definitions': ['V8_TARGET_ARCH_ARM64'],
        'host': ['--target=x86_64-linux-gnu'],
        'host_flags': [],
        'host_libraries': ['-latomic'],
        'snapshot': ['--target_arch=arm64'],
        'device': [],
        'instructions': [],
        'profile': [],
        'assembler': 'arm64-apple-ios7.0',
    },
}
RUNTIME_SOURCES = ('ios.cc', 'jit_region.cc', 'heap_region.cc')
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
    identity = json.dumps([ARCHIVES, str(LIBC_SOURCES), original_digests(), changed_files()], sort_keys=True)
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
        libc = source / 'third_party/llvm-libc/src'
        libc.symlink_to(LIBC_SOURCES, target_is_directory=True)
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
        raise SystemExit('The V8 snapshot generator only runs on x86_64 Linux.')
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
    def __init__(self, work, host, arch, sdk, toolchain, compiler, runtime, jobs):
        settings = ARCHITECTURES[arch]
        self.work = work
        self.arch = arch
        self.source = host / 'source'
        self.tools = host / arch
        self.generated = self.tools / 'generated'
        self.jobs = max(1, jobs)
        self.toolchain = Path(toolchain)
        self.sources = architecture_sources(arch)
        self.profile = settings['profile']
        self.profiled = set(self.sources['profiled'])
        definitions = ['-D' + name for name in settings['definitions'] + DEFINITIONS]
        include = ['-I' + name for name in INCLUDES + ['third_party/llvm-libc/src', '../' + arch + '/generated']]
        self.host_link = [host_compiler()] + settings['host']
        if arch == 'armv7':
            self.host_link.append('--sysroot=' + str(host / 'host-sysroot'))
        self.host_runtime = host / 'host-runtime'
        self.host_libraries = settings['host_libraries']
        runtime_include = []
        if arch == 'armv7':
            runtime_include = ['-nostdinc++', '-isystem', str(self.host_runtime / 'include/c++/v1')]
            self.host_libraries = ['-nostdlib++', str(self.host_runtime / 'lib/libc++.a')]
        self.host = self.host_link + settings['host_flags'] + runtime_include + [
            '-std=c++20', '-O1', '-fno-exceptions', '-fno-rtti', '-D_GNU_SOURCE',
            '-include', str(PACKAGE / 'runtime/host.h')] + definitions + include + ['-w']
        self.snapshot_flags = settings['snapshot'] + SNAPSHOT_FLAGS
        self.assembler = settings['assembler']
        self.configuration = ['-target', arch + '-apple-ios9.0'] + settings['device'] + [
            '-femulated-tls', '-faligned-allocation', '-nostdinc++', '-isystem', str(runtime / 'include/c++/v1'),
            '-D_LIBCPP_DISABLE_AVAILABILITY', '-fvisibility=hidden', '-include', str(PACKAGE / 'runtime/ios.h')] + definitions
        self.device = [str(compiler), '-isysroot', str(sdk)] + settings['instructions'] + [
            '-std=c++20', '-O2', '-fno-exceptions', '-fno-rtti', '-ffunction-sections'] + self.configuration + include + ['-w']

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
            inputs = list(dependencies(depfile, self.source))
            if self.profile and self.profile[0] in command:
                inputs.append(LIBRARY_PROFILE)
            if all(item.is_file() and item.stat().st_mtime_ns <= built for item in inputs):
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

    def profile_options(self, name):
        return self.profile if name in self.profiled else []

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
        run(self.host_link + ['-fuse-ld=lld'] + linkage + ['-o', tool, '@' + str(listing)] + self.host_libraries + [
                              '-Wl,--whole-archive', '-lpthread',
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

    def build(self, library, cxx_library):
        snapshot, embedded = self.prepare_host()
        directory = self.work / 'objects'
        objects = self.compile_all(self.device, self.sources['library'], directory, self.profile_options)
        startup = directory / 'snapshot.o'
        self.compile(self.device, snapshot, startup)
        code = directory / 'embedded.o'
        run([self.toolchain / 'bin/clang', '-target', self.assembler, '-c', embedded, '-o', code], self.work,
            'V8 built-in code failed to assemble')
        for name in RUNTIME_SOURCES:
            output = directory / 'runtime' / (name + '.o')
            self.compile(self.device + self.profile_options('runtime/' + name), PACKAGE / 'runtime' / name, output)
            objects.append(output)
        listing = self.work / 'library.objects'
        listing.write_text('\n'.join(str(item) for item in objects + [startup, code, cxx_library]) + '\n')
        if library.exists():
            library.unlink()
        run([self.toolchain / 'bin/libtool', '-static', '-no_warning_for_no_symbols', '-filelist', listing, '-o', library],
            self.work, 'V8 library was not created')

    def write_configuration(self, path, library):
        values = {'V8_SOURCE': str(self.source), 'V8_GENERATED': str(self.generated), 'V8_LIBRARY': str(library),
                  'V8_COMPILER': self.device[0],
                  'V8_CONFIGURATION': ' '.join("'" + flag + "'" for flag in
                                               self.configuration + ['-isystem' + str(self.source / name) for name in INCLUDES[2:]])}
        path.write_text(''.join(name + ' := ' + value + '\n' for name, value in values.items()))


def host_runtime_options(host):
    flags = ' '.join(ARCHITECTURES['armv7']['host'] + ['--sysroot=' + str(host / 'host-sysroot')])
    return ['-DCMAKE_C_COMPILER=clang', '-DCMAKE_CXX_COMPILER=clang++', '-DCMAKE_C_FLAGS=' + flags, '-DCMAKE_CXX_FLAGS=' + flags,
            '-DCMAKE_EXE_LINKER_FLAGS=-fuse-ld=lld', '-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY',
            '-DLLVM_DEFAULT_TARGET_TRIPLE=i686-linux-gnu', '-DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF']


def build_runtime(runtime, options, jobs, file_system=False):
    if (runtime / 'lib/libc++.a').is_file():
        return
    cmake = shutil.which('cmake')
    if cmake is None or shutil.which('ninja') is None:
        raise SystemExit('V8 needs cmake and ninja to build libc++')
    build_cxx_runtime(cmake, options, '__1', runtime.with_name(runtime.name + '-build'), runtime, jobs, file_system)


def enable_file_streams(runtime):
    settings = runtime / 'include/c++/v1/__config_site'
    text = settings.read_text()
    enabled = text.replace('#define _LIBCPP_HAS_FILESYSTEM 0', '#define _LIBCPP_HAS_FILESYSTEM 1')
    if enabled != text:
        settings.write_text(enabled)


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
    host.mkdir(parents=True, exist_ok=True)
    with shared_stages(host):
        prepare_source(host / 'archives', host / 'source')
        if arch == 'armv7':
            prepare_host_sysroot(host / 'archives', host / 'host-sysroot')
            build_runtime(host / 'host-runtime', host_runtime_options(host), jobs, True)
    tools.mkdir(parents=True, exist_ok=True)
    with shared_stages(tools):
        llvm = prepare_llvm(tools)
    runtime = work / 'cxx-runtime'
    build_runtime(runtime, cross_options(llvm, toolchain / 'bin', sdk, arch, deployment), jobs)
    enable_file_streams(runtime)
    build = V8Build(work, host, arch, sdk, toolchain, llvm / 'bin/clang++', runtime, jobs)
    build.build(library, runtime / 'lib/libc++.a')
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
