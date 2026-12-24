import os
import sys
from typing import NamedTuple


class Target(NamedTuple):
    arch: str
    sdk: str
    deployment: str
    directory: str

    @property
    def uses_libcxx(self):
        return self.sdk in ('10.3', '13.7')

    @property
    def has_extensions(self):
        return (self.arch, self.sdk) in (('armv7', '10.3'), ('arm64', '13.7'))


TARGETS = {
    'armv6': Target('armv6', '3.1.3', '2.0', 'armv6'),
    'armv7': Target('armv7', '6.1', '4.3', ''),
    'armv7:10.3': Target('armv7', '10.3', '7.0', '10.3/armv7'),
    'arm64': Target('arm64', '10.3', '7.0', 'arm64'),
    'arm64:13.7': Target('arm64', '13.7', '11.0', '13.7/arm64'),
}


EDITIONS = {
    'classic': {arch: TARGETS[arch] for arch in ('armv6', 'armv7', 'arm64')},
    'onegram': {target.arch: target for target in (TARGETS['armv7:10.3'], TARGETS['arm64:13.7'])},
}


def sdk_metadata(sdk):
    return {'CFBundleSupportedPlatforms': ['iPhoneOS'], 'DTPlatformName': 'iphoneos',
            'DTPlatformVersion': sdk, 'DTSDKName': 'iphoneos' + sdk}


def target_for(arch, sdk=''):
    if arch not in ('armv6', 'armv7', 'arm64'):
        raise ValueError('Unsupported architecture ' + arch)
    default = TARGETS[arch]
    if not sdk or sdk == default.sdk:
        return default
    target = TARGETS.get(arch + ':' + sdk)
    if target is None:
        raise ValueError('Unsupported SDK ' + sdk + ' for ' + arch)
    return target


def current_target():
    return target_for(os.environ.get('ONEGRAM_ARCH', 'armv7'), os.environ.get('ONEGRAM_SDK_VERSION', ''))


ARM32_ARCHS = ('armv6', 'armv7')
ARM32_CODEGEN_FLAGS = ['-mllvm', '-post-RA-scheduler=false']
ARMV6_RESERVED_REGISTER_FLAGS = ['-ffixed-r9']
CLANG32_RESERVED_REGISTER_FLAGS = ['-mllvm', '-arm-reserve-r9']


def codegen_flags(arch):
    flags = list(ARM32_CODEGEN_FLAGS) if arch in ARM32_ARCHS else []
    return flags + ARMV6_RESERVED_REGISTER_FLAGS if arch == 'armv6' else flags


def reserved_register_flags():
    return list(ARMV6_RESERVED_REGISTER_FLAGS if sys.platform == 'darwin' else CLANG32_RESERVED_REGISTER_FLAGS)


if __name__ == '__main__':
    try:
        if len(sys.argv) == 4 and sys.argv[3]:
            target = EDITIONS[sys.argv[3]][sys.argv[1]]
        else:
            target = target_for(*sys.argv[1:3])
    except ValueError as error:
        sys.exit(str(error))
    print(target.sdk, target.deployment, target.directory or '-', 'libc++' if target.uses_libcxx else 'libstdc++')
