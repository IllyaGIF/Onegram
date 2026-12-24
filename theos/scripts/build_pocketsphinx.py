import re

from bootstrap_build import download, safe_unpack, validate_sha256
from build_pst import build_pst


POCKETSPHINX_VERSION = '5.0.4'
POCKETSPHINX_URL = 'https://github.com/cmusphinx/pocketsphinx/archive/refs/tags/v5.0.4.tar.gz'
POCKETSPHINX_SHA256 = '9acd63cfdc76bbc85b7b6c6610b7a9cf30c79d5b36a31de7dc2f969e962653d7'
POCKETSPHINX_ARCHIVE = 'pocketsphinx-5.0.4.tar.gz'
POCKETSPHINX_DIRECTORY = 'pocketsphinx-5.0.4'


def pocketsphinx_root(out):
    downloads = out / 'dependency-sources'
    downloads.mkdir(parents=True, exist_ok=True)
    archive = downloads / POCKETSPHINX_ARCHIVE
    if not archive.is_file():
        download(POCKETSPHINX_URL, archive)
    validate_sha256(archive, POCKETSPHINX_SHA256)
    root = downloads / POCKETSPHINX_DIRECTORY
    if not (root / 'src' / 'CMakeLists.txt').is_file():
        safe_unpack(archive, downloads)
    return root


def pocketsphinx_sources(root):
    text = (root / 'src' / 'CMakeLists.txt').read_text()
    match = re.search(r'add_library\(pocketsphinx\s+(.*?)\)', text, re.S)
    if match is None:
        raise SystemExit('PocketSphinx source list not found')
    sources = [root / 'src' / name for name in match[1].split() if name.endswith('.c')]
    if not sources or any(not source.is_file() for source in sources):
        raise SystemExit('PocketSphinx source list changed')
    if len({source.stem for source in sources}) != len(sources):
        raise SystemExit('PocketSphinx object names collide')
    return sources


def pocketsphinx_configuration(fixed_point, long_size):
    values = ['#define HAVE_LONG_LONG 1', '#define HAVE_STDINT_H 1', '#define SIZEOF_LONG ' + str(long_size), '#define SIZEOF_LONG_LONG 8']
    if fixed_point:
        values += ['#define FIXED_POINT 1', '#define DEFAULT_RADIX 12']
    sphinx = '\n'.join(values) + '\n'
    config = sphinx + '\n'.join([
        '#define HAVE_SNPRINTF 1',
        '#define HAVE_SYS_STAT_H 1',
        '#define HAVE_SYS_TYPES_H 1',
        '#define HAVE_UNISTD_H 1',
        '#define HAVE_INTTYPES_H 1',
        '#define PACKAGE_NAME "pocketsphinx"',
        '#define PACKAGE_VERSION "' + POCKETSPHINX_VERSION + '"',
        '#define PACKAGE_STRING "pocketsphinx ' + POCKETSPHINX_VERSION + '"',
        '#define PACKAGE_TARNAME "pocketsphinx-' + POCKETSPHINX_VERSION + '"',
    ]) + '\n'
    return config, sphinx


def pocketsphinx_symbol_renames(root):
    identifiers = set()
    macros = set()
    for path in sorted((root / 'src').rglob('*')):
        if path.suffix not in ('.c', '.h'):
            continue
        text = path.read_text(errors='replace')
        identifiers.update(re.findall(r'\b(k?WebRtc[A-Za-z0-9_]*)\b', text))
        macros.update(re.findall(r'^\s*#\s*define\s+(k?WebRtc[A-Za-z0-9_]*)', text, re.M))
    names = sorted(identifiers - macros)
    if not names:
        raise SystemExit('PocketSphinx WebRTC symbols not found')
    return ''.join('#define ' + name + ' OnegramPocketSphinx_' + name + '\n' for name in names)


def write_if_changed(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.is_file() or path.read_text() != text:
        path.write_text(text)


def pocketsphinx_prepare(out, architecture, fixed_point, long_size):
    root = pocketsphinx_root(out)
    generated = out / ('pocketsphinx-config-' + architecture)
    config, sphinx = pocketsphinx_configuration(fixed_point, long_size)
    write_if_changed(generated / 'config.h', config)
    write_if_changed(generated / 'pocketsphinx' / 'sphinx_config.h', sphinx)
    renames = generated / 'onegram_pocketsphinx_symbols.h'
    write_if_changed(renames, pocketsphinx_symbol_renames(root))
    flags = ['-std=gnu99', '-O2', '-Wno-everything', '-DHAVE_CONFIG_H', '-include', str(renames),
             '-I' + str(generated), '-I' + str(root / 'src'), '-I' + str(root / 'include')]
    inputs = [generated / 'config.h', generated / 'pocketsphinx' / 'sphinx_config.h', renames, root / 'src' / 'CMakeLists.txt']
    return root, pocketsphinx_sources(root), flags, inputs


def build_pocketsphinx(out, compiler, libtool, lipo, architecture, fixed_point=False):
    long_size = 8 if architecture == 'arm64' else 4
    root, sources, flags, inputs = pocketsphinx_prepare(out, architecture, fixed_point, long_size)
    products = out / 'products'
    products.mkdir(parents=True, exist_ok=True)
    build_pst(sources, compiler + flags, libtool, lipo, architecture,
              products / 'libpocketsphinx.a', out / ('pocketsphinx-' + architecture), inputs)
