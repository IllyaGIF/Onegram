import plistlib
import shutil

from xcode_graph import ROOT

APP_ICONS_SOURCE = ROOT / 'Telegraph/Resources/AppIcons'
APP_ICONS_DIRECTORY = 'AppIcons'
APP_ICONS_MANIFEST = 'AppIcons.plist'
LIVE_ICON_DIRECTORIES = ('LiveIcon', '../Library/LiveIcon')
ALTERNATE_ICON_FILES = (
    ('-60@2x.png', 'Icon-60@2x.png'),
    ('-60@3x.png', 'Icon-60@3x.png'),
    ('-76.png', 'Icon-76.png'),
    ('-76@2x.png', 'Icon-76@2x.png'),
    ('-83.5@2x.png', 'Icon-167.png'),
)


def load_app_icon_manifest():
    manifest = plistlib.loads((APP_ICONS_SOURCE / APP_ICONS_MANIFEST).read_bytes())
    identifiers = [icon['Id'] for icon in manifest['Icons']]
    if manifest['Default'] not in identifiers or len(set(identifiers)) != len(identifiers):
        raise ValueError('Invalid app icon manifest')
    return manifest


def prefer_live_icons(plist, manifest):
    names = sorted(path.name for path in (APP_ICONS_SOURCE / manifest['Default']).glob('*.png'))
    live = [directory + '/' + name for directory in LIVE_ICON_DIRECTORIES for name in names]
    for key in ('CFBundleIcons', 'CFBundleIcons~ipad'):
        primary = plist[key]['CFBundlePrimaryIcon']
        primary['CFBundleIconFiles'] = live + primary['CFBundleIconFiles']


def stage_app_icons(app, plist):
    manifest = load_app_icon_manifest()
    destination = app / APP_ICONS_DIRECTORY
    if destination.exists():
        shutil.rmtree(destination)
    shutil.copytree(APP_ICONS_SOURCE, destination, ignore=shutil.ignore_patterns('.DS_Store'))
    prefer_live_icons(plist, manifest)
    phone = {}
    pad = {}
    for icon in manifest['Icons']:
        identifier = icon['Id']
        if identifier == manifest['Default']:
            continue
        name = 'AppIcon' + identifier
        for suffix, source in ALTERNATE_ICON_FILES:
            shutil.copy2(APP_ICONS_SOURCE / identifier / source, app / (name + suffix))
        phone[name] = {'CFBundleIconFiles': [name + '-60'], 'UIPrerenderedIcon': False}
        pad[name] = {'CFBundleIconFiles': [name + '-60', name + '-76', name + '-83.5'], 'UIPrerenderedIcon': False}
    if phone:
        plist.setdefault('CFBundleIcons', {})['CFBundleAlternateIcons'] = phone
        plist.setdefault('CFBundleIcons~ipad', {})['CFBundleAlternateIcons'] = pad
