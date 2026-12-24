#!/usr/bin/env python3
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys

from artifact_cache import cache_matches, cache_record, fingerprint
from bootstrap_build import download, safe_unpack, validate_sha256
from toolchain_flags import codegen_flags

VERSION = '3.5.9'
URL = 'https://github.com/openssl/openssl/releases/download/openssl-' + VERSION + '/openssl-' + VERSION + '.tar.gz'
SHA256 = '603f5602e2eef00d77fbd429d34dcd5822bb301757a1bc9cdb24c670f1eb859a'
TARGETS = {
    'armv6': {'bn_ops': 'BN_LLONG RC4_CHAR', 'asm_arch': 'armv4', 'perlasm_scheme': 'ios32',
              'lib_cppflags': '-DBROKEN_CLANG_ATOMICS'},
    'armv7': {'bn_ops': 'BN_LLONG RC4_CHAR', 'asm_arch': 'armv4', 'perlasm_scheme': 'ios32',
              'lib_cppflags': '-DBROKEN_CLANG_ATOMICS'},
    'arm64': {'bn_ops': 'SIXTY_FOUR_BIT_LONG RC4_CHAR', 'asm_arch': 'aarch64', 'perlasm_scheme': 'ios64'},
}
OPTIONS = ['no-shared', 'no-module', 'no-dso', 'no-engine', 'no-apps', 'no-tests', 'no-ui-console', 'no-docs',
           'no-quic', 'no-sm2', 'no-sm3', 'no-sm4', 'no-aria', 'no-camellia', 'no-idea', 'no-seed', 'no-whirlpool', 'no-mdc2',
           'no-rc2', 'no-rc5', 'no-srp', 'no-cmp', 'no-cms', 'no-ts', 'no-ct', 'no-ml-dsa', 'no-slh-dsa', 'no-gost', 'no-ec2m',
           'no-ssl-trace', 'no-sctp']
LIBRARIES = ('libssl.a', 'libcrypto.a')
XLATE_EXTERN = '''my $extern = sub {
    &$globl(@_);
    return;	# return nothing
};'''
XLATE_EXTERN_IOS32 = '''my $extern = sub {
    my $name = shift;
    my $ret;

    if ($flavour =~ /ios32/ && $name eq "OPENSSL_armcap_P")	{
	$ret = ".non_lazy_symbol_pointer\\n";
	$ret .= "$name:\\n";
	$ret .= ".indirect_symbol\\t_$name\\n";
	$ret .= ".long\\t0";
    }
    &$globl($name);
    $ret;
};'''
REQUIRED_SYMBOLS = ('_TLS_client_method', '_SSL_CTX_set_ciphersuites', '_OSSL_DECODER_CTX_new_for_pkey', '_EVP_PKEY_Q_keygen')


def tool(tools, *names):
    for name in names:
        path = tools / name
        if path.is_file():
            return str(path)
    raise SystemExit('Missing toolchain tool: ' + ' or '.join(str(tools / name) for name in names))


def environment():
    env = os.environ.copy()
    for name in ('MAKEFLAGS', 'GNUMAKEFLAGS', 'MFLAGS', 'MAKELEVEL', 'MAKE', 'CC', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS',
                 'AR', 'ARFLAGS', 'RANLIB', 'CROSS_COMPILE', 'CROSS_TOP', 'CROSS_SDK', 'OPENSSL_LOCAL_CONFIG_DIR'):
        env.pop(name, None)
    return env


def run(command, cwd, env, log):
    with open(log, 'a') as output:
        output.write('$ ' + ' '.join(str(part) for part in command) + '\n')
        output.flush()
        result = subprocess.run([str(part) for part in command], cwd=str(cwd), env=env, stdout=output, stderr=subprocess.STDOUT)
    if result.returncode != 0:
        sys.stderr.write(Path(log).read_text(errors='replace')[-6000:])
        raise SystemExit('OpenSSL build step failed: ' + ' '.join(str(part) for part in command))


def source(out):
    archives = out / 'dependency-sources'
    archives.mkdir(parents=True, exist_ok=True)
    archive = archives / ('openssl-' + VERSION + '.tar.gz')
    if not archive.is_file():
        partial = archive.with_name(archive.name + '.part')
        download(URL, partial)
        partial.replace(archive)
    validate_sha256(archive, SHA256)
    root = out / 'openssl-source'
    tree = root / ('openssl-' + VERSION)
    marker = root / ('openssl-' + VERSION + '.sha256')
    identity = SHA256 + '\n' + hashlib.sha256(XLATE_EXTERN_IOS32.encode()).hexdigest()
    if not (tree.is_dir() and marker.is_file() and marker.read_text() == identity):
        if root.exists():
            shutil.rmtree(root)
        root.mkdir(parents=True)
        safe_unpack(archive, root)
        patch(tree)
        marker.write_text(identity)
    return tree


def patch(tree):
    xlate = tree / 'crypto' / 'perlasm' / 'arm-xlate.pl'
    text = xlate.read_text(encoding='latin-1')
    if text.count(XLATE_EXTERN) != 1:
        raise SystemExit('OpenSSL ' + VERSION + ' arm-xlate.pl extern handler changed: ' + str(xlate))
    xlate.write_text(text.replace(XLATE_EXTERN, XLATE_EXTERN_IOS32), encoding='latin-1')


def compiler(arch, deployment, sdk, tools):
    flags = ['-target', arch + '-apple-ios' + deployment, '-isysroot', str(sdk), '-miphoneos-version-min=' + deployment,
             '-fno-common', '-O2', '-D_DARWIN_C_SOURCE', '-Werror=unguarded-availability',
             '-Werror=unguarded-availability-new', '-Werror=partial-availability'] + codegen_flags(arch)
    return [tool(tools, 'clang')] + flags


def configuration(arch):
    definition = TARGETS[arch]
    return ('my %targets = (\n    "onegram-ios-' + arch + '" => {\n        inherit_from => [ "ios-common" ],\n' +
            ''.join('        ' + key + ' => "' + value + '",\n' for key, value in sorted(definition.items())) +
            '    },\n);\n')


def verify(arch, prefix, tools, env, log):
    lipo = tool(tools, 'lipo')
    nm = tool(tools, 'llvm-nm', 'nm')
    for name in LIBRARIES:
        run([lipo, prefix / 'lib' / name, '-verify_arch', arch], prefix, env, log)
    symbols = subprocess.run([nm, '-g', '-j', str(prefix / 'lib' / 'libssl.a'), str(prefix / 'lib' / 'libcrypto.a')],
                             check=True, capture_output=True, text=True, env=env).stdout.split()
    missing = [symbol for symbol in REQUIRED_SYMBOLS if symbol not in symbols]
    if missing:
        raise SystemExit('OpenSSL ' + VERSION + ' build for ' + arch + ' lacks ' + ', '.join(missing))
    header = (prefix / 'include' / 'openssl' / 'opensslv.h').read_text()
    if '# define OPENSSL_VERSION_STR "' + VERSION + '"' not in header:
        raise SystemExit('OpenSSL headers do not match ' + VERSION)


def build_openssl(out, arch, deployment, sdk, toolchain, jobs):
    tools = Path(toolchain) / 'bin'
    prefix = out / 'openssl'
    build = out / ('openssl-build-' + arch)
    stamp = prefix / 'openssl-state.json'
    log = out / ('openssl-build-' + arch + '.log')
    command = compiler(arch, deployment, sdk, tools)
    conf = configuration(arch)
    archiver = tool(tools, 'llvm-ar', 'ar')
    ranlib = tool(tools, 'ranlib')
    system = Path(sdk) / 'usr/lib/libSystem.tbd'
    inputs = [Path(__file__), system if system.is_file() else Path(sdk) / 'usr/lib/libSystem.dylib']
    signature = fingerprint(inputs, values=[VERSION, SHA256, XLATE_EXTERN_IOS32, conf, OPTIONS, command, archiver, ranlib])
    outputs = [prefix / 'lib' / name for name in LIBRARIES] + [prefix / 'include' / 'openssl']
    env = environment()
    if not cache_matches(stamp, signature, outputs):
        tree = source(out)
        for directory in (build, prefix):
            if directory.exists():
                shutil.rmtree(directory)
        build.mkdir(parents=True)
        if log.exists():
            log.unlink()
        definition = build / 'onegram-ios.conf'
        definition.write_text(conf)
        run(['perl', tree / 'Configure', 'onegram-ios-' + arch, '--config=' + str(definition), '--prefix=' + str(prefix),
             '--openssldir=/var/empty', '--libdir=lib'] + OPTIONS +
            ['CC=' + ' '.join(command), 'AR=' + archiver, 'RANLIB=' + ranlib], build, env, log)
        run(['make', '-j' + str(max(1, jobs)), 'build_libs'], build, env, log)
        run(['make', 'install_dev'], build, env, log)
        verify(arch, prefix, tools, env, log)
        cache_record(stamp, signature, outputs)
    products = out / 'products'
    products.mkdir(parents=True, exist_ok=True)
    for name in LIBRARIES:
        built = prefix / 'lib' / name
        destination = products / name
        if destination.is_symlink():
            destination.unlink()
        if not destination.is_file() or destination.read_bytes() != built.read_bytes():
            shutil.copyfile(built, destination)
    return prefix
