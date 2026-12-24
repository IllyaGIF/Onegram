#!/usr/bin/env python3
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
from pathlib import Path
from toolchain_flags import EDITIONS, sdk_metadata
from build_extensions import EXTENSIONS, extension_entitlements
from package_app import ARMV7_AND_ARM64_RESOURCES
import plistlib
import shlex
import shutil
import subprocess
import sys
from build_identity import write_build_identity
from artifact_cache import cache_matches, cache_store, fingerprint
from app_signing import sign_app, sign_code_bundle, sign_extension, verify_app, verify_ipa
from ipa_archive import write_ipa

def write_checksum(ipa):
    digest = hashlib.sha256()
    with open(ipa, 'rb') as source:
        for block in iter(lambda: source.read(1024 * 1024), b''):
            digest.update(block)
    checksum = ipa.with_name(ipa.name + '.sha256')
    checksum.write_text(digest.hexdigest() + '  ' + ipa.name + '\n')
    return checksum


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--ldid', required=True)
    parser.add_argument('--toolchain', required=True, type=Path)
    parser.add_argument('--architectures', nargs='+', choices=('armv6', 'armv7', 'arm64'), default=['armv7', 'arm64'])
    args = parser.parse_args()
    architectures = args.architectures
    if architectures not in (['armv7', 'arm64'], ['armv6', 'armv7', 'arm64']):
        parser.error('Expected armv7 arm64 or armv6 armv7 arm64')
    root = Path(__file__).resolve().parents[1]
    triple = 'armv6' in architectures
    targets = EDITIONS['classic' if triple else 'onegram']
    apps = {arch: root / 'build' / target.directory / 'Payload/Telegram.app' for arch, target in targets.items()}
    def verify_binary(arch):
        target = targets[arch]
        env = dict(os.environ, ONEGRAM_ARCH=arch, ONEGRAM_SDK_VERSION=target.sdk, ONEGRAM_DEPLOYMENT=target.deployment,
                   ONEGRAM_GENERATED_DIR=str(Path('generated') / target.directory))
        return subprocess.run(['python3', str(root / 'scripts/verify_binary.py'), str(apps[arch] / 'Telegram'), '--tools', str(args.toolchain / 'bin')],
                              env=env, capture_output=True, text=True)
    if os.environ.get('ONEGRAM_CHECKS') == '1':
        with ThreadPoolExecutor(len(apps)) as executor:
            for verification in executor.map(verify_binary, apps):
                sys.stdout.write(verification.stdout)
                sys.stderr.write(verification.stderr)
                verification.check_returncode()
    output = root / ('build/universal3' if triple else 'build/universal')
    app = output / 'Payload/Telegram.app'
    releases = root / 'build/releases'
    releases.mkdir(parents=True, exist_ok=True)
    ipa = releases / ('Onegram Classic.ipa' if triple else 'Onegram.ipa')
    entitlements = root / 'generated' / targets['armv7'].directory / 'signing.entitlements'
    for target in targets.values():
        source = root / 'generated' / target.directory / 'signing.entitlements'
        if plistlib.loads(source.read_bytes()) != plistlib.loads(entitlements.read_bytes()):
            raise SystemExit('Signing entitlements differ for ' + target.arch)
    lipo = str(args.toolchain / 'bin/lipo')
    sdk_patcher = root.parent / 'tools/patch_ios7_sdk_version.py'
    inputs = list(apps.values()) + [entitlements, Path(lipo), sdk_patcher,
             Path(shutil.which(shlex.split(args.ldid)[0]) or shlex.split(args.ldid)[0]),
             Path(__file__), root / 'scripts/build_identity.py', root / 'scripts/artifact_cache.py',
             root / 'scripts/verify_binary.py', root / 'scripts/package_app.py', root / 'scripts/app_signing.py', root / 'scripts/ipa_archive.py']
    extensions = [] if triple else [(extension.name, extension_entitlements(extension.name)) for extension in EXTENSIONS]
    inputs += [path for _, path in extensions] + [root / 'scripts/build_extensions.py']
    signature = fingerprint(inputs, values=[list(targets.values()), args.ldid])
    stamp = output / 'package-state.json'
    if cache_matches(stamp, signature, [app, ipa]):
        verify_app(app, entitlements)
        verify_ipa(ipa, entitlements)
        write_checksum(ipa)
        print('IPA up to date: ' + str(ipa))
        return
    legacy = apps['armv7']
    def resources(app):
        return {str(p.relative_to(app)): hashlib.sha256(p.read_bytes()).hexdigest()
                for p in app.rglob('*') if p.is_file() and p.name not in ('Telegram', 'Info.plist') and '_CodeSignature' not in p.parts}
    def metadata(source):
        info = plistlib.loads((source / 'Info.plist').read_bytes())
        info['MinimumOSVersion'] = targets[architectures[0]].deployment
        info.update(sdk_metadata(targets['arm64'].sdk))
        for key in ('OGOnegramBuildIdentifier', 'OGOnegramBuildArchitecture'):
            info.pop(key, None)
        if triple:
            info.pop('UIRequiredDeviceCapabilities', None)
        return info
    with ThreadPoolExecutor(len(apps)) as executor:
        sealed = dict(zip(apps, executor.map(resources, apps.values())))
    def shared_resources(entries):
        return {name: digest for name, digest in entries.items() if Path(name).parts[0] not in ('OnegramMaterial.bundle', 'PlugIns')}
    expected_resources = shared_resources(sealed['armv7'])
    missing = ARMV7_AND_ARM64_RESOURCES.keys() - expected_resources.keys()
    if missing:
        raise SystemExit('Missing shared resources: ' + ', '.join(sorted(missing)))
    portable_resources = {name: digest for name, digest in expected_resources.items()
                          if Path(name).parts[0] != 'Python' and name not in ARMV7_AND_ARM64_RESOURCES}
    expected_info = metadata(legacy)
    for arch, source in apps.items():
        if arch == 'armv6':
            if (source / 'Python').exists() or portable_resources != shared_resources(sealed[arch]):
                raise SystemExit('Architecture resource sets differ')
        elif arch != 'armv7' and expected_resources != shared_resources(sealed[arch]):
            raise SystemExit('Architecture resource sets differ')
        if expected_info != metadata(source):
            raise SystemExit('Architecture application metadata differs')
    if app.exists():
        shutil.rmtree(app)
    shutil.copytree(legacy, app)
    (app / 'Info.plist').write_bytes(plistlib.dumps(expected_info, fmt=plistlib.FMT_BINARY, sort_keys=False))
    subprocess.run([lipo, '-create'] + [str(source / 'Telegram') for source in apps.values()] + ['-output', str(app / 'Telegram')], check=True)
    if not triple:
        subprocess.run([sys.executable, str(sdk_patcher), str(app / 'Telegram'), targets['arm64'].sdk], check=True)
    bundles = [source / 'OnegramMaterial.bundle' for source in apps.values() if (source / 'OnegramMaterial.bundle').is_dir()]
    if bundles:
        bundle = app / 'OnegramMaterial.bundle'
        if not bundle.is_dir():
            shutil.copytree(bundles[0], bundle)
        shutil.rmtree(bundle / '_CodeSignature', ignore_errors=True)
        subprocess.run([lipo, '-create'] + [str(source / 'OnegramMaterial') for source in bundles] +
                       ['-output', str(bundle / 'OnegramMaterial')], check=True)
        sign_code_bundle(bundle, args.ldid)
    for name, extension_signing in extensions:
        relative = Path('PlugIns') / (name + '.appex')
        bundle = app / relative
        shutil.rmtree(bundle / '_CodeSignature', ignore_errors=True)
        info = plistlib.loads((bundle / 'Info.plist').read_bytes())
        info.update(sdk_metadata(targets['arm64'].sdk))
        (bundle / 'Info.plist').write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY, sort_keys=False))
        subprocess.run([lipo, '-create'] + [str(source / relative / name) for source in apps.values()] +
                       ['-output', str(bundle / name)], check=True)
        sign_extension(bundle, args.ldid, extension_signing)
    write_build_identity(app, '+'.join(architectures))
    shutil.rmtree(app / '_CodeSignature', ignore_errors=True)
    (app / 'CodeResources').unlink(missing_ok=True)
    sign_app(app, args.ldid, entitlements)
    subprocess.run([lipo, str(app / 'Telegram'), '-verify_arch'] + architectures, check=True)
    subprocess.run([lipo, '-info', str(app / 'Telegram')], check=True)
    write_ipa(ipa, app, output)
    with ThreadPoolExecutor(2) as executor:
        verification = executor.submit(verify_ipa, ipa, entitlements)
        outputs = executor.submit(fingerprint, [app, ipa])
        verification.result()
        cache_store(stamp, signature, outputs.result())
    print(ipa)
    print(write_checksum(ipa))


if __name__ == '__main__':
    main()
