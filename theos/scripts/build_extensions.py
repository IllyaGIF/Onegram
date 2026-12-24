#!/usr/bin/env python3
import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
from typing import NamedTuple

from artifact_cache import cache_matches, cache_record, fingerprint
from toolchain_flags import codegen_flags, current_target, sdk_metadata
from xcode_graph import ROOT, parse_text

APP_INFO = ROOT / 'Telegraph/Telegraph-Info.plist'
SHARED_DIRECTORIES = ('OnegramExtensions', 'OnegramRuntime', 'submodules/MtProtoKit/MTProtoKit')
SHARED_SOURCES = ('OnegramHelper/OGHelperSerialization.m',)
LIBRARIES = ('libOnegramPlatform.a', 'libOnegramRuntime.a', 'libssl.a', 'libcrypto.a')
FRAMEWORKS = ('Foundation', 'UIKit', 'CoreGraphics', 'QuartzCore', 'Security', 'CFNetwork', 'SystemConfiguration')


class Extension(NamedTuple):
    name: str
    deployment: str
    frameworks: tuple
    images: tuple = ()
    strings: tuple = ()


EXTENSIONS = (
    Extension('Share', '8.0', ('AVFoundation', 'CoreMedia', 'ImageIO', 'MobileCoreServices'),
              images=('SavedMessagesIcon', 'ShareSearchIcon'),
              strings=('Common.Cancel', 'Common.OK', 'Common.Search', 'DialogList.SavedMessages',
                       'EnterPasscode.EnterPasscode', 'OnegramDownloads.NoResults', 'ShareMenu.Comment',
                       'ShareMenu.Send', 'ShareMenu.ShareTo', 'StoryReply.Sending')),
    Extension('SiriIntents', '10.0', ('Contacts', 'Intents')),
)


def extension_entitlements(name):
    return ROOT / name / (name + '.entitlements')


def newest(*versions):
    return max(versions, key=lambda version: [int(part) for part in version.split('.')])


def read_strings(path):
    data = path.read_bytes()
    text = data.decode('utf-16' if data.startswith((b'\xff\xfe', b'\xfe\xff')) else 'utf-8-sig')
    return parse_text('{' + text + '}', allow_duplicates=True)


def image_files(extension):
    return [ROOT / 'Telegraph/Resources' / (name + scale + '.png') for name in extension.images for scale in ('@2x', '@3x')]


def string_tables(extension):
    return sorted((ROOT / 'Telegraph').glob('*.lproj/Localizable.strings')) if extension.strings else []


def write_strings(extension, bundle):
    fallback = {}
    for table in sorted(string_tables(extension), key=lambda path: path.parent.name != 'en.lproj'):
        language = table.parent.name
        localized = read_strings(table)
        own = ROOT / extension.name / language / 'Localizable.strings'
        strings = {**fallback, **{key: localized[key] for key in extension.strings if key in localized},
                   **(read_strings(own) if own.is_file() else {})}
        if not fallback:
            missing = set(extension.strings) - strings.keys()
            if missing:
                raise SystemExit(extension.name + ' strings are missing: ' + ', '.join(sorted(missing)))
            fallback = strings
        destination = bundle / language / 'Localizable.strings'
        destination.parent.mkdir()
        destination.write_bytes(plistlib.dumps(strings, fmt=plistlib.FMT_BINARY))


def write_info(extension, bundle, target, deployment):
    app = plistlib.loads(APP_INFO.read_bytes())
    info = plistlib.loads((ROOT / extension.name / 'Info.plist').read_bytes())
    for key in ('CFBundleShortVersionString', 'CFBundleVersion'):
        info[key] = app[key]
    info['MinimumOSVersion'] = deployment
    info['UIDeviceFamily'] = [1, 2]
    info.update(sdk_metadata(target.sdk))
    (bundle / 'Info.plist').write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY, sort_keys=False))


def build(extension, target, args):
    output = args.output.resolve()
    products = args.products.resolve()
    clang = args.toolchain / 'bin/clang'
    bundle = output / (extension.name + '.appex')
    sources = sorted((ROOT / extension.name).glob('*.m')) + sorted((ROOT / 'OnegramExtensions').glob('*.m'))
    sources += [ROOT / source for source in SHARED_SOURCES]
    protocol = products / 'libMtProtoKit.a'
    libraries = [products / library for library in LIBRARIES]
    inputs = [ROOT / directory for directory in (extension.name, *SHARED_DIRECTORIES)] + sources + [protocol, *libraries]
    inputs += [ROOT / 'OnegramHelper/OGHelperSerialization.h', ROOT / 'submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h',
               APP_INFO, clang, Path(__file__), ROOT / 'theos/scripts/toolchain_flags.py']
    inputs += image_files(extension) + string_tables(extension)
    signature = fingerprint(inputs, values=[target, extension, str(args.sdk)])
    stamp = output / (extension.name + '-state.json')
    if cache_matches(stamp, signature, [bundle]):
        return

    deployment = newest(target.deployment, extension.deployment)
    platform = ['-target', target.arch + '-apple-ios' + deployment, '-isysroot', str(args.sdk), '-fapplication-extension']
    flags = platform + codegen_flags(target.arch) + [
        '-fobjc-arc', '-std=gnu99', '-Os', '-fno-common', '-fvisibility=hidden', '-DNS_BLOCK_ASSERTIONS=1',
        '-I' + str(ROOT), '-I' + str(ROOT / 'submodules/MtProtoKit'),
        '-Wall', '-Wno-deprecated-declarations', '-include', str(ROOT / 'OnegramRuntime/OGDiagnosticsLogging.h')]
    objects = output / 'obj' / extension.name
    shutil.rmtree(objects, ignore_errors=True)
    shutil.rmtree(bundle, ignore_errors=True)
    objects.mkdir(parents=True)
    bundle.mkdir()

    def compile_source(source):
        result = objects / (source.stem + '.o')
        subprocess.run([str(clang), *flags, '-c', str(source), '-o', str(result)], check=True)
        return str(result)

    print('Extensions: building ' + extension.name + ' (' + target.arch + ', iOS ' + deployment + ')', flush=True)
    with ThreadPoolExecutor(os.cpu_count() or 4) as executor:
        compiled = list(executor.map(compile_source, sources))
    frameworks = [part for name in FRAMEWORKS + extension.frameworks for part in ('-framework', name)]
    subprocess.run([str(clang), *platform, *compiled, '-Wl,-force_load,' + str(protocol), *map(str, libraries), *frameworks,
                    '-lobjc', '-lz', '-lresolv', '-lsqlite3', '-Wl,-dead_strip', '-Wl,-sdk_version,' + target.sdk,
                    '-e', '_NSExtensionMain', '-o', str(bundle / extension.name)], check=True)
    for image in image_files(extension):
        shutil.copy2(image, bundle / image.name)
    write_strings(extension, bundle)
    write_info(extension, bundle, target, deployment)
    cache_record(stamp, signature, [bundle])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--toolchain', required=True, type=Path)
    parser.add_argument('--products', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    target = current_target()
    if not target.has_extensions:
        return
    args.output.mkdir(parents=True, exist_ok=True)
    for extension in EXTENSIONS:
        build(extension, target, args)


if __name__ == '__main__':
    main()
