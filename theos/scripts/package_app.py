#!/usr/bin/env python3
import argparse
import importlib.util
import json
import os
import plistlib
import shlex
import shutil
import struct
import subprocess
import uuid
from pathlib import Path
from toolchain_flags import current_target, sdk_metadata
from generate import OUT, expand, VARIABLE
from xcode_graph import ROOT, actual_path, parse_text
from build_identity import write_build_identity
from build_paths import remove_build_paths
from artifact_cache import cache_matches, cache_record, fingerprint
from build_extensions import EXTENSIONS, extension_entitlements
from app_signing import sign_app, sign_code_bundle, sign_extension, verify_app, verify_ipa
from ipa_archive import write_ipa
from launch_screen import LAUNCH_SCREEN_NAME, launch_screen_nib
from app_icons import APP_ICONS_SOURCE, stage_app_icons
from resource_pack import pack_resources

ARMV7_AND_ARM64_RESOURCES = {
    'Licenses/LICENSE.tor': 'products/LICENSE.tor',
    'Licenses/LICENSE.libevent': 'products/LICENSE.libevent',
    'Licenses/LICENSE.libsodium': 'products/LICENSE.libsodium',
    'Licenses/LICENSE.OpenH264': 'openh264/LICENSE',
    'Tor/geoip': 'products/tor-geoip',
}

EXTENSION_ENTITLEMENTS = ROOT/'theos/Extensions.entitlements'

def executable_uuid(path):
    data=Path(path).read_bytes()
    magic=struct.unpack_from('<I',data)[0]
    if magic not in (0xfeedface,0xfeedfacf):raise ValueError('Expected a thin Mach-O file: '+str(path))
    offset=32 if magic==0xfeedfacf else 28
    for _ in range(struct.unpack_from('<I',data,16)[0]):
        command,size=struct.unpack_from('<II',data,offset)
        if command==0x1b:return str(uuid.UUID(bytes=data[offset+8:offset+24]))
        offset+=size
    raise ValueError('Missing executable UUID: '+str(path))

def archive_symbols(source_app,arch):
    symbols=source_app.parent/arch/'Telegram.app/Telegram.dSYM'
    identifier=executable_uuid(source_app/'Telegram')
    archive=ROOT/'theos/build/symbols'/(identifier+'.dSYM.zip')
    if archive.is_file():return
    if executable_uuid(symbols/'Contents/Resources/DWARF/Telegram')!=identifier:
        raise SystemExit('Debug symbols do not match the linked executable: '+str(symbols))
    archive.parent.mkdir(parents=True,exist_ok=True)
    partial=archive.with_suffix('.partial')
    write_ipa(partial,symbols,symbols.parent)
    partial.replace(archive)
    print('Debug symbols archived: '+str(archive))

def localization_table(strings):
    entries=sorted((key.encode('utf-8'),value.encode('utf-8')) for key,value in strings.items())
    offset=8+16*len(entries)
    index=bytearray(b'OGLT'+struct.pack('<I',len(entries)))
    content=bytearray()
    for key,value in entries:
        index+=struct.pack('<IIII',offset+len(content),len(key),offset+len(content)+len(key),len(value))
        content+=key+value
    return bytes(index+content)

def main():
    p=argparse.ArgumentParser()
    p.add_argument('--app',required=True,type=Path)
    p.add_argument('--ldid',required=True)
    p.add_argument('--resources-only',action='store_true')
    p.add_argument('--stage-only',action='store_true')
    args=p.parse_args()
    target=next(t for t in json.loads((OUT/'manifest.json').read_text())['targets'] if t['instance']=='Telegram')
    settings=dict(target['settings'], EXECUTABLE_NAME='Telegram', PRODUCT_NAME='Telegram')
    source_app=args.app.resolve()
    if not args.resources_only and not (source_app/'Telegram').is_file():raise SystemExit('No linked Telegram executable; packaging refused')
    platform=current_target()
    arch=platform.arch
    extra_resources = ARMV7_AND_ARM64_RESOURCES if arch in ('armv7', 'arm64') and not args.resources_only else {}
    output=ROOT/'theos/build'/platform.directory
    app=source_app if args.resources_only else output/'Payload/Telegram.app'
    if args.resources_only and OUT not in app.parents:raise ValueError('Resource audit must be inside generated/')
    ipa=output/'Onegram.ipa'
    plugins=arch!='armv6' and os.environ.get('ONEGRAM_PLUGINS','1')=='1'
    python_runtime=OUT/'python-runtime' if plugins else None
    if python_runtime is not None and not (python_runtime/'python311.zip').is_file():raise SystemExit('Python runtime is missing: '+str(python_runtime))
    material_bundle=OUT/'material/OnegramMaterial.bundle' if arch!='armv6' and os.environ.get('ONEGRAM_MATERIAL')=='1' else None
    if material_bundle is not None and not (material_bundle/'OnegramMaterial').is_file():raise SystemExit('Material 3 bundle is missing: '+str(material_bundle))
    extensions=[(OUT/'extensions'/(extension.name+'.appex'),extension_entitlements(extension.name)) for extension in EXTENSIONS] if platform.has_extensions else []
    for bundle,_ in extensions:
        if not (bundle/bundle.stem).is_file():raise SystemExit('Extension is missing: '+str(bundle))
    state=OUT/'package-state.json'
    entitlement=settings.get('CODE_SIGN_ENTITLEMENTS','') or 'theos/Telegram.entitlements'
    package_outputs=[app] + ([OUT/'signing.entitlements'] if entitlement else [])
    def finish_package():
        archive_symbols(source_app,arch)
        verify_app(app, OUT/'signing.entitlements' if entitlement else None)
        if args.stage_only:
            print('Staged '+str(app))
            return
        zip_state=OUT/'ipa-state.json'
        zip_signature=fingerprint([app,Path(__file__),ROOT/'theos/scripts/ipa_archive.py'])
        needs_archive=not cache_matches(zip_state,zip_signature,[ipa])
        if needs_archive:
            write_ipa(ipa,app,output)
        verify_ipa(ipa, OUT/'signing.entitlements' if entitlement else None)
        if needs_archive:
            cache_record(zip_state,zip_signature,[ipa])
        print('IPA ready: '+str(ipa))
    if not args.resources_only:
        inputs=[source_app/'Telegram',ROOT/settings['INFOPLIST_FILE'],
                ROOT/'thirdparty/quirc/LICENSE',ROOT/'OnegramCore/LICENSE.Monocypher',
                Path(__file__),ROOT/'theos/scripts/generate.py',ROOT/'theos/scripts/xcode_graph.py',
                ROOT/'theos/scripts/build_identity.py',ROOT/'theos/scripts/build_paths.py',ROOT/'theos/scripts/artifact_cache.py',
                ROOT/'theos/scripts/app_signing.py',ROOT/'theos/scripts/launch_screen.py',
                ROOT/'theos/scripts/app_icons.py',APP_ICONS_SOURCE,ROOT/'theos/scripts/resource_pack.py',
                Path(shutil.which(shlex.split(args.ldid)[0]) or shlex.split(args.ldid)[0])]
        if platform.sdk=='6.1':inputs.append(ROOT/'tools/patch_ios7_sdk_version.py')
        inputs += [actual_path(ROOT/entry['path']) for entry in target['resources'] if entry['path'] is not None]
        inputs.extend(OUT/source for source in extra_resources.values())
        if python_runtime is not None:inputs.append(python_runtime)
        if material_bundle is not None:inputs.append(material_bundle)
        if entitlement:inputs.append(ROOT/entitlement)
        if extensions:inputs.append(EXTENSION_ENTITLEMENTS)
        for paths in extensions:inputs.extend(paths)
        signature=fingerprint(inputs,values=[settings,target['resources'],arch,platform.sdk,args.ldid,
                                            os.environ.get('ONEGRAM_DEPLOYMENT'),os.environ.get('ONEGRAM_DIAGNOSTICS')=='1',plugins,material_bundle is not None,
                                            os.environ.get('IBTOOL')])
        if cache_matches(state,signature,package_outputs):
            finish_package()
            return
    if app.exists():shutil.rmtree(app)
    app.mkdir(parents=True)
    if not args.resources_only:shutil.copy2(source_app/'Telegram',app/'Telegram')
    destinations={}
    partial={}
    for entry in target['resources']:
        if entry['path'] is None:continue
        source=actual_path(ROOT/entry['path'])
        if not source.exists():raise FileNotFoundError(source)
        localization=next((part for part in source.parts if part.endswith('.lproj')),None)
        relative=Path(localization)/source.name if localization else Path(source.name)
        if relative in destinations and destinations[relative]!=source:
            if source.is_dir() or destinations[relative].read_bytes()!=source.read_bytes():
                raise ValueError('Conflicting Xcode resources for '+str(relative))
        destinations[relative]=source
        dest=app/relative
        dest.parent.mkdir(parents=True,exist_ok=True)
        if source.suffix in ('.xib','.storyboard'):
            ibtool=os.environ.get('IBTOOL') or shutil.which('ibtool')
            if not ibtool:raise SystemExit('IBTOOL required for '+str(source))
            subprocess.run([ibtool,'--compile',str(dest.with_suffix('.nib' if source.suffix=='.xib' else '.storyboardc')),str(source)],check=True)
        elif source.suffix=='.strings':
            data=source.read_bytes()
            if data.startswith(b'bplist') or data.lstrip().startswith(b'<?xml'):
                strings=plistlib.loads(data)
            else:
                text=data.decode('utf-16' if data.startswith((b'\xff\xfe',b'\xfe\xff')) else 'utf-8-sig')
                strings=parse_text('{'+text+'}',allow_duplicates=True)
            dest.write_bytes(plistlib.dumps(strings,fmt=plistlib.FMT_BINARY,sort_keys=False))
        elif source.suffix=='.plist':
            dest.write_bytes(plistlib.dumps(plistlib.loads(source.read_bytes()),fmt=plistlib.FMT_BINARY,sort_keys=False))
        elif source.is_dir():
            shutil.copytree(source,dest,dirs_exist_ok=True,
                            ignore=shutil.ignore_patterns('.DS_Store','CVS','.svn','.git','.hg'))
        else:shutil.copy2(source,dest)
    if python_runtime is not None:shutil.copytree(python_runtime,app/'Python')
    if material_bundle is not None:shutil.copytree(material_bundle,app/'OnegramMaterial.bundle')
    for bundle,_ in extensions:shutil.copytree(bundle,app/'PlugIns'/bundle.name)
    licenses=app/'Licenses'
    licenses.mkdir(exist_ok=True)
    for destination,source in extra_resources.items():
        (app/destination).parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(OUT/source,app/destination)
    for source,name in ((ROOT/'thirdparty/quirc/LICENSE','LICENSE.quirc'),
                        (ROOT/'OnegramCore/LICENSE.Monocypher','LICENSE.Monocypher')):
        shutil.copy2(source,licenses/name)
    for lproj in app.glob('*.lproj'):
        source_strings=lproj/'Localizable.strings'
        if not source_strings.is_file():
            continue
        data=source_strings.read_bytes()
        if data.startswith(b'bplist') or data.lstrip().startswith(b'<?xml'):
            strings=plistlib.loads(data)
        else:
            text=data.decode('utf-16' if data.startswith((b'\xff\xfe',b'\xfe\xff')) else 'utf-8-sig')
            strings=parse_text('{'+text+'}',allow_duplicates=True)
        (lproj/'Localizable.table').write_bytes(localization_table(strings))
    plist=plistlib.loads((ROOT/settings['INFOPLIST_FILE']).read_bytes())
    def resolve(value):
        if isinstance(value,str):
            result=expand(value,settings)
            if VARIABLE.search(result):raise ValueError('Unresolved Info.plist variable: '+result)
            return result
        if isinstance(value,list):return [resolve(x) for x in value]
        if isinstance(value,dict):return {k:resolve(v) for k,v in value.items()}
        return value
    plist=resolve(plist)
    plist.update(partial)
    stage_app_icons(app,plist)
    pack_resources(app)
    (app/(LAUNCH_SCREEN_NAME+'.nib')).write_bytes(launch_screen_nib())
    plist['UILaunchStoryboardName']=LAUNCH_SCREEN_NAME
    plist['MinimumOSVersion']=platform.deployment
    if arch=='arm64':plist.update(sdk_metadata(platform.sdk))
    plist['UIDeviceFamily']=[int(x) for x in settings['TARGETED_DEVICE_FAMILY'].split(',')]
    if arch=='armv6':plist.pop('UIRequiredDeviceCapabilities',None)
    if plist['CFBundleIdentifier']!='dev.IllyaGIF.Onegram' or plist['CFBundleExecutable']!='Telegram':
        raise ValueError('Unexpected application identity')
    (app/'Info.plist').write_bytes(plistlib.dumps(plist,fmt=plistlib.FMT_BINARY,sort_keys=False))
    (app/'PkgInfo').write_bytes((plist['CFBundlePackageType']+plist['CFBundleSignature']).encode())
    if args.resources_only:
        print('Staged complete resource phase and expanded Info.plist: '+str(app))
        return
    if platform.sdk=='6.1':
        subprocess.run(['python3',str(ROOT/'tools/patch_ios7_sdk_version.py'),str(app/'Telegram')],check=True)
    remove_build_paths(app/'Telegram')
    build_identifier = write_build_identity(app, arch, os.environ.get('ONEGRAM_DIAGNOSTICS') == '1')
    signing_entitlements=None
    if entitlement:
        original=plistlib.loads((ROOT/entitlement).read_bytes())
        processed=resolve(original)
        if extensions:processed.update(plistlib.loads(EXTENSION_ENTITLEMENTS.read_bytes()))
        path=OUT/'signing.entitlements'
        path.write_bytes(plistlib.dumps(processed))
        signing_entitlements=path
    if material_bundle is not None:
        remove_build_paths(app/'OnegramMaterial.bundle/OnegramMaterial')
        sign_code_bundle(app/'OnegramMaterial.bundle',args.ldid)
    for bundle,bundle_entitlements in extensions:
        remove_build_paths(app/'PlugIns'/bundle.name/bundle.stem)
        sign_extension(app/'PlugIns'/bundle.name,args.ldid,bundle_entitlements)
    sign_app(app,args.ldid,signing_entitlements)
    cache_record(state,signature,package_outputs)
    finish_package()

if __name__=='__main__':main()
