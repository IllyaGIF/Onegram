import re

from bootstrap_build import download, safe_unpack, validate_sha256
from build_pst import build_pst


OPUS_URL = 'https://archive.mozilla.org/pub/opus/opus-1.0.3.tar.gz'
OPUS_SHA256 = '191a089c92dbc403de6980463dd3604b65beb12d283c607e246c8076363cb49c'
OPUS_SOURCE_LISTS = (
    ('silk_sources.mk', 'SILK_SOURCES'),
    ('silk_sources.mk', 'SILK_SOURCES_FLOAT'),
    ('celt_sources.mk', 'CELT_SOURCES'),
    ('opus_sources.mk', 'OPUS_SOURCES'),
)


def opus_sources(root):
    sources = []
    for makefile, variable in OPUS_SOURCE_LISTS:
        text = (root / makefile).read_text().replace('\\\n', ' ')
        match = re.search(r'^' + variable + r'\s*=(.*)$', text, re.M)
        if match is None:
            raise SystemExit('Opus source list not found: ' + variable)
        sources += [root / name for name in match[1].split()]
    if len({source.stem for source in sources}) != len(sources):
        raise SystemExit('Opus object names collide')
    return sources


def build_opus(out, compiler, libtool, lipo, architecture):
    downloads = out / 'dependency-sources'
    downloads.mkdir(parents=True, exist_ok=True)
    archive = downloads / 'opus-1.0.3.tar.gz'
    if not archive.is_file():
        download(OPUS_URL, archive)
    validate_sha256(archive, OPUS_SHA256)
    root = downloads / 'opus-1.0.3'
    if not (root / 'opus_sources.mk').is_file():
        safe_unpack(archive, downloads)
    flags = ['-std=gnu99', '-Os', '-Wno-everything', '-DOPUS_BUILD', '-DPACKAGE_VERSION="1.0.3"', '-DVAR_ARRAYS', '-DHAVE_LRINT', '-DHAVE_LRINTF']
    flags += ['-I' + str(root / name) for name in ('include', 'silk', 'silk/float', 'celt')]
    products = out / 'products'
    products.mkdir(parents=True, exist_ok=True)
    build_pst(opus_sources(root), compiler + flags, libtool, lipo, architecture,
              products / 'libopus.a', out / ('opus-' + architecture),
              [root / makefile for makefile, _ in OPUS_SOURCE_LISTS])
