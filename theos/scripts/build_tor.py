import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile

from artifact_cache import cache_matches, cache_record, fingerprint
from bootstrap_build import download, safe_unpack, validate_sha256
from build_openssl import compiler, environment, run, tool


SODIUM = ('https://download.libsodium.org/libsodium/releases/libsodium-1.0.22.tar.gz',
          'adbdd8f16149e81ac6078a03aca6fc03b592b89ef7b5ed83841c086191be3349')
TOR = ('https://dist.torproject.org/tor-0.4.9.18.tar.gz',
       'd40321e3b9fadd8783e2c9d1606586592f2c65184b1c6e81d1fbe3fd586cdc59')
EVENT = ('https://github.com/libevent/libevent/releases/download/release-2.1.12-stable/libevent-2.1.12-stable.tar.gz',
         '92e6de1be9ec176428fd2367677e61ceffc2ee1cb119035037a27d346b0403bb')


def extract(package, out, work):
    url, digest = package
    archive = out / 'dependency-sources' / url.rsplit('/', 1)[1]
    archive.parent.mkdir(parents=True, exist_ok=True)
    if not archive.is_file():
        partial = archive.with_suffix('.part')
        download(url, partial)
        validate_sha256(partial, digest)
        partial.replace(archive)
    validate_sha256(archive, digest)
    safe_unpack(archive, work)
    return work / archive.name[:-7]


def build_tor(out, arch, deployment, sdk, toolchain, jobs):
    out = out.resolve()
    tools = toolchain.resolve() / 'bin'
    openssl = out / 'openssl'
    products = out / 'products'
    include = out / 'tor-include'
    include.mkdir(parents=True, exist_ok=True)
    headers = ['core.h', 'crypto_secretbox.h', 'crypto_secretbox_xsalsa20poly1305.h', 'crypto_stream_xsalsa20.h', 'export.h']
    (include / 'sodium').mkdir(exist_ok=True)
    outputs = [products / 'libtor.a', products / 'libevent.a', include / 'tor_api.h',
               products / 'LICENSE.tor', products / 'LICENSE.libevent', products / 'libsodium.a', products / 'LICENSE.libsodium',
               products / 'tor-geoip']
    outputs.extend(include / 'sodium' / name for name in headers)
    command = compiler(arch, deployment, sdk.resolve(), tools)
    signature = fingerprint([Path(__file__), openssl / 'openssl-state.json'],
                            values=[TOR, EVENT, SODIUM, command])
    stamp = out / 'tor-state.json'
    if cache_matches(stamp, signature, outputs):
        return
    env = environment()
    for key in ('CONFIG_SITE', 'LIBS', 'CXXFLAGS', 'PKG_CONFIG_PATH', 'PKG_CONFIG_SYSROOT_DIR'):
        env.pop(key, None)
    env.update(CC=shlex.join(command), AR=tool(tools, 'llvm-ar', 'ar'),
               RANLIB=tool(tools, 'ranlib', 'llvm-ranlib'), NM=tool(tools, 'nm', 'llvm-nm'),
               PATH=str(tools) + os.pathsep + env['PATH'], PKG_CONFIG_LIBDIR='/var/empty',
               CFLAGS='-Os -fPIC', ac_cv_func_getentropy='no', ac_cv_func_getrandom='no',
               ac_cv_func_clock_gettime='no', ac_cv_func_clock_getres='no',
               ac_cv_func_explicit_bzero='no', ac_cv_func_arc4random_buf='no',
               ac_cv_func_arc4random_uniform='no', ac_cv_func_memset_s='no',
               ac_cv_func_pthread_setname_np='no', ac_cv_func_getdelim='no',
               ac_cv_func_getline='no', ac_cv_func_mach_approximate_time='no')
    host = 'aarch64-apple-darwin' if arch == 'arm64' else 'arm-apple-darwin'
    log = out / ('tor-build-' + arch + '.log')
    log.write_text('')
    make = ['make', '-j' + str(max(1, jobs))]
    with tempfile.TemporaryDirectory(dir=out, prefix='tor-build-') as directory:
        work = Path(directory)
        tor = extract(TOR, out, work)
        event = extract(EVENT, out, work)
        prefix = work / 'event'
        machine = subprocess.check_output(['sh', str(tor / 'config.guess')], env=env, text=True).strip()
        configure = ['sh', './configure', '--build=' + machine, '--host=' + host]
        run(configure + ['--prefix=' + str(prefix), '--disable-shared', '--enable-static',
                         '--disable-openssl', '--disable-samples', '--disable-libevent-regress'],
            event, env, log)
        run(make + ['install'], event, env, log)
        sodium = extract(SODIUM, out, work)
        run(configure + ['--prefix=' + str(prefix), '--disable-shared', '--enable-static',
                         '--disable-asm', '--disable-pie', '--enable-minimal'], sodium, env, log)
        run(make + ['install'], sodium, env, log)
        if not (sdk / 'usr/include/crt_externs.h').is_file():
            (prefix / 'include/crt_externs.h').write_text('extern char ***_NSGetEnviron(void);\n')
        env['CPPFLAGS'] = shlex.join(['-I' + str(prefix / 'include'), '-I' + str(openssl / 'include')])
        env['LDFLAGS'] = shlex.join(['-L' + str(prefix / 'lib'), '-L' + str(openssl / 'lib')])
        run(configure + ['--disable-tool-name-check', '--disable-module-relay', '--disable-module-pow',
                         '--disable-unittests', '--disable-asciidoc', '--disable-manpage',
                         '--disable-system-torrc', '--disable-lzma', '--disable-zstd', '--enable-pic',
                         '--with-libevent-dir=' + str(prefix), '--with-openssl-dir=' + str(openssl)],
            tor, env, log)
        run(make + ['libtor.a'], tor, env, log)
        sources = [tor / 'libtor.a', prefix / 'lib/libevent.a', tor / 'src/feature/api/tor_api.h',
                   tor / 'LICENSE', event / 'LICENSE', prefix / 'lib/libsodium.a', sodium / 'LICENSE',
                   tor / 'src/config/geoip']
        sources.extend(prefix / 'include/sodium' / name for name in headers)
        for source, destination in zip(sources, outputs):
            shutil.copyfile(source, destination)
    cache_record(stamp, signature, outputs)
