PLATFORM_ONEGRAM = 'onegram'
PLATFORM_EXTERAGRAM = 'exteragram'

_ANDROID_ROOTS = ('java', 'android', 'androidx', 'org.telegram', 'com.exteragram',
                  'de.robv', 'dalvik', 'base_plugin', 'android_utils', 'client_utils',
                  'hook_utils', 'onegram.jvm', 'onegram.xposed', 'onegram.emulation',
                  'onegram.ui_bridge',
                  'extera_utils')


def platform_for_metadata(metadata):
    declared = metadata.get('min_sdk_declared')
    if declared is None:
        declared = bool(metadata.get('min_sdk'))
    return PLATFORM_ONEGRAM if declared else PLATFORM_EXTERAGRAM


def _matches(name, roots):
    return any(name == root or name.startswith(root + '.') for root in roots)


def check_report(report):
    platform = platform_for_metadata(report.metadata)
    imports = tuple(report.imports) + tuple(report.java_classes)
    if platform == PLATFORM_ONEGRAM:
        forbidden = sorted(set(name for name in imports if _matches(name, _ANDROID_ROOTS)))
        if forbidden:
            return ['Onegram plugins cannot import Android/exteraGram modules: ' + ', '.join(forbidden)]
    else:
        forbidden = sorted(set(name for name in imports if _matches(name, ('onegram_sdk',))))
        if forbidden:
            return ['exteraGram plugins cannot import Onegram SDK modules: ' + ', '.join(forbidden)]
    return []
