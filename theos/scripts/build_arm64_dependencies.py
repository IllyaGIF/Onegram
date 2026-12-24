#!/usr/bin/env python3
import argparse
import os
from pathlib import Path
from generate import OUT
from xcode_graph import ROOT
from build_openssl import build_openssl
from build_tor import build_tor
from build_pst import build_pst
from build_opus import build_opus
from build_pocketsphinx import build_pocketsphinx
from build_webp_demux import build_webp_demux, plugins_enabled


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--toolchain', required=True, type=Path)
    parser.add_argument('--deployment', required=True)
    args = parser.parse_args()
    tools = args.toolchain / 'bin'
    clang = str(tools / 'clang')
    libtool = str(tools / 'libtool')
    lipo = str(tools / 'lipo')
    compiler = [clang, '-target', 'arm64-apple-ios' + args.deployment, '-isysroot', str(args.sdk)]
    products = OUT / 'products'
    products.mkdir(parents=True, exist_ok=True)
    build_openssl(OUT, 'arm64', args.deployment, args.sdk, args.toolchain, os.cpu_count() or 4)
    build_tor(OUT, 'arm64', args.deployment, args.sdk, args.toolchain, os.cpu_count() or 4)
    pst = ROOT / 'thirdparty/PSTCollectionView'
    if "s.source_files = 'PSTCollectionView/'" not in (pst / 'PSTCollectionView.podspec').read_text():
        raise SystemExit('PSTCollectionView source specification changed')
    output = OUT / 'pst'
    build_pst(sorted((pst / 'PSTCollectionView').glob('*.m')),
              compiler + ['-fobjc-arc', '-std=gnu99', '-Os'], libtool, lipo, 'arm64',
              products / 'libPSTCollectionView.a', output,
              sorted((pst / 'PSTCollectionView').glob('*.h')) + [pst / 'PSTCollectionView.podspec'])
    build_opus(OUT, compiler, libtool, lipo, 'arm64')
    build_pocketsphinx(OUT, compiler, libtool, lipo, 'arm64')
    if plugins_enabled():
        build_webp_demux(OUT, compiler, libtool, lipo, 'arm64')


if __name__ == '__main__':
    main()
