#!/usr/bin/env python3
import argparse
import json
import os
import plistlib
import subprocess
import sys
from toolchain_flags import target_for
from pathlib import Path

def main():
    p=argparse.ArgumentParser()
    p.add_argument('--toolchain',required=True,type=Path)
    p.add_argument('--sdk',required=True,type=Path)
    p.add_argument('--sdk-version',required=True)
    p.add_argument('--arclite',type=Path)
    p.add_argument('--compiler-rt',required=True,type=Path)
    args=p.parse_args()
    arch=os.environ.get('ONEGRAM_ARCH','armv7')
    target=target_for(arch,args.sdk_version)
    if target.uses_libcxx:
        metadata=args.sdk/'SDKSettings.json'
        if metadata.is_file():
            data=json.loads(metadata.read_text())
        else:
            data=plistlib.loads((args.sdk/'SDKSettings.plist').read_bytes())
        if data.get('Version') != target.sdk:
            raise SystemExit('SDK metadata does not match iOS '+target.sdk)
        for relative in ['usr/lib/libc++.tbd','System/Library/Frameworks/UIKit.framework/UIKit.tbd']:
            if not (args.sdk/relative).is_file():
                raise SystemExit('Missing '+arch+' SDK input: '+relative)
        compiler=args.toolchain/'bin/clang++'
        subprocess.run([compiler,'-target',arch+'-apple-ios'+target.deployment,'-isysroot',args.sdk,
                        '-stdlib=libc++','-std=gnu++14','-fsyntax-only','-x','c++','-'],
                       input='#include <memory>\n#include <unordered_map>\n',text=True,check=True)
        print(arch+' SDK '+target.sdk+' and libc++ inputs: OK')
        return 0
    missing=[]
    arclite=args.arclite or args.toolchain/'usr/lib/arc/libarclite_iphoneos.a'
    stdlib_candidates=[args.sdk/'usr/lib/libstdc++.dylib',args.sdk/'usr/lib/libstdc++.6.dylib',args.sdk/'usr/lib/libstdc++.6.0.9.dylib']
    stdlib=next((path for path in stdlib_candidates if path.is_file()),stdlib_candidates[0])
    runtime_paths=[stdlib,arclite,args.compiler_rt]
    if arch=='armv6':
        runtime_paths += [Path(__file__).resolve().parents[1]/'generated/armv6/products/libdispatch.a',
                          Path(__file__).resolve().parents[1]/'generated/armv6/products/libopus.a',
                          Path(__file__).resolve().parents[1]/'generated/armv6/products/libWebP.a',
                          Path(__file__).resolve().parents[1]/'generated/armv6/products/libssl.a',
                          Path(__file__).resolve().parents[1]/'generated/armv6/products/libcrypto.a',
                          Path(__file__).resolve().parents[1]/'generated/armv6/products/libPSTCollectionView.a']
    elif arch=='armv7':
        runtime_paths += [Path(__file__).resolve().parents[1]/'generated/products/libssl.a',
                          Path(__file__).resolve().parents[1]/'generated/products/libcrypto.a']
    for path in runtime_paths:
        if not path.is_file():missing.append(str(path))
    for value in missing:print('Unavailable: '+value)
    if missing:return 1
    lipo=str(args.toolchain/'bin/lipo')
    nm=str(args.toolchain/'bin/nm')
    for archive in runtime_paths:
        subprocess.run([lipo,str(archive),'-verify_arch',arch],check=True)
        print('Runtime '+arch+': '+str(archive))
    symbols=subprocess.run([nm,'-arch',arch,'-g',str(args.compiler_rt)],check=True,capture_output=True,text=True).stdout
    defined={line.split()[-1] for line in symbols.splitlines() if len(line.split())>=3 and line.split()[-2]!='U'}
    for symbol in ('___divmodsi4','___udivmodsi4'):
        if symbol not in defined:raise SystemExit('Compiler runtime lacks '+symbol)
    if arch=='armv6':
        metadata=args.sdk/'SDKSettings.plist'
        if metadata.is_file():
            data=plistlib.loads(metadata.read_bytes())
            version=str(data.get('Version',''))
            if version and version!=args.sdk_version:raise SystemExit('armv6 SDK version is '+version+', expected '+args.sdk_version)
        system=args.sdk/'usr/lib/libSystem.dylib'
        if not system.is_file():raise SystemExit('Missing iOS 3.1.3 libSystem.dylib')
        subprocess.run([lipo,str(system),'-verify_arch','armv6'],check=True)
    print('Legacy SDK and runtime inputs: OK')
    return 0

if __name__=='__main__':sys.exit(main())
