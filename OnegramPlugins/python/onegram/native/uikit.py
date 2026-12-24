import ctypes
import math
import threading

from onegram import objc
from onegram.objc import CGRect, CGSize, ObjCClass

_lock = threading.Lock()
_state = {}


def _library(path):
    with _lock:
        library = _state.get(path)
        if library is None:
            library = ctypes.CDLL(path)
            _state[path] = library
        return library


def core_graphics():
    return _library('/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics')


def uikit_library():
    return _library('/System/Library/Frameworks/UIKit.framework/UIKit')


def quartz_core():
    return _library('/System/Library/Frameworks/QuartzCore.framework/QuartzCore')


def cls(name):
    return ObjCClass(name)


def has_class(name):
    try:
        ObjCClass(name)
        return True
    except objc.ObjCError:
        return False


def system_version():
    cached = _state.get('system_version')
    if cached is None:
        text = objc.to_python(cls('UIDevice').currentDevice().systemVersion)
        parts = []
        for part in (text or '0').split('.'):
            try:
                parts.append(int(part))
            except ValueError:
                parts.append(0)
        while len(parts) < 3:
            parts.append(0)
        cached = tuple(parts[:3])
        _state['system_version'] = cached
    return cached


def localized(key, default):
    if has_class('TGPluginHost'):
        host = cls('TGPluginHost')
        if host.responds('localizedStringForKey:'):
            value = objc.to_python(host.send('localizedStringForKey:', objc.ns_string(key)))
            if value and value != key:
                return str(value)
    return default


def at_least(major, minor=0):
    return system_version() >= (major, minor, 0)


HOST_SCALE = 2.0
HOST_SCREEN = (320.0, 480.0)


def screen_scale():
    cached = _state.get('scale')
    if cached is None:
        if not objc.available():
            return HOST_SCALE
        screen = cls('UIScreen').mainScreen()
        cached = float(screen.send('scale')) if screen.responds('scale') else 1.0
        _state['scale'] = cached
    return cached


def screen_size_points():
    if not objc.available():
        return HOST_SCREEN
    bounds = cls('UIScreen').mainScreen().send('bounds')
    return bounds.size.width, bounds.size.height


def px_to_pt(value):
    return float(value) / screen_scale()


def pt_to_px(value):
    return int(round(float(value) * screen_scale()))


def rect_px(left, top, right, bottom):
    scale = screen_scale()
    return CGRect.make(left / scale, top / scale, (right - left) / scale, (bottom - top) / scale)


def color(argb):
    value = int(argb) & 0xffffffff
    alpha = ((value >> 24) & 0xff) / 255.0
    red = ((value >> 16) & 0xff) / 255.0
    green = ((value >> 8) & 0xff) / 255.0
    blue = (value & 0xff) / 255.0
    return cls('UIColor').send('colorWithRed:green:blue:alpha:', red, green, blue, alpha)


def clear_color():
    return cls('UIColor').send('clearColor')


def color_to_argb(instance):
    if instance is None:
        return 0
    components = (ctypes.c_double * 4)() if objc.encoding.POINTER_SIZE == 8 else (ctypes.c_float * 4)()
    pointers = [ctypes.byref(components, index * ctypes.sizeof(components._type_)) for index in range(4)]
    if instance.responds('getRed:green:blue:alpha:') and instance.send('getRed:green:blue:alpha:', *pointers):
        red, green, blue, alpha = components
    else:
        cg = instance.send('CGColor')
        count = core_graphics().CGColorGetNumberOfComponents
        count.restype = ctypes.c_size_t
        count.argtypes = [ctypes.c_void_p]
        values = core_graphics().CGColorGetComponents
        values.restype = ctypes.c_void_p
        values.argtypes = [ctypes.c_void_p]
        pointer = values(cg.pointer if hasattr(cg, 'pointer') else cg)
        size = count(cg.pointer if hasattr(cg, 'pointer') else cg)
        array = ctypes.cast(pointer, ctypes.POINTER(components._type_))
        if size == 2:
            red = green = blue = array[0]
            alpha = array[1]
        else:
            red, green, blue, alpha = array[0], array[1], array[2], array[3]
    return ((int(round(alpha * 255)) & 0xff) << 24) | ((int(round(red * 255)) & 0xff) << 16) | ((int(round(green * 255)) & 0xff) << 8) | (int(round(blue * 255)) & 0xff)


def system_font(size_pt, bold=False, italic=False):
    font_class = cls('UIFont')
    if bold and italic:
        font = font_class.send('fontWithName:size:', 'Helvetica-BoldOblique' if not at_least(7) else '.SFUIText-BoldItalic', float(size_pt))
        if font is not None:
            return font
    if italic:
        return font_class.send('italicSystemFontOfSize:', float(size_pt))
    if bold:
        return font_class.send('boldSystemFontOfSize:', float(size_pt))
    return font_class.send('systemFontOfSize:', float(size_pt))


def monospace_font(size_pt):
    font = cls('UIFont').send('fontWithName:size:', 'Courier', float(size_pt))
    return font or system_font(size_pt)


def string(value):
    return objc.ns_string('' if value is None else str(value))


def text_size(text, font, max_width_pt, max_lines=0):
    if not text:
        return 0.0, float(font.send('lineHeight')) if font.responds('lineHeight') else 0.0
    nsstring = string(text)
    width = max_width_pt if max_width_pt and max_width_pt > 0 else 100000.0
    line_height = float(font.send('lineHeight')) if font.responds('lineHeight') else float(font.send('pointSize')) * 1.2
    height_limit = line_height * max_lines + 0.5 if max_lines and max_lines > 0 else 100000.0
    if nsstring.responds('boundingRectWithSize:options:attributes:context:'):
        attributes = foundation_dictionary({'NSFont': font})
        rect = nsstring.send('boundingRectWithSize:options:attributes:context:', CGSize(width, height_limit), 1 | 2, attributes, None)
        size = rect.size
        return math.ceil(size.width), math.ceil(min(size.height, height_limit))
    size = nsstring.send('sizeWithFont:constrainedToSize:lineBreakMode:', font, CGSize(width, height_limit), 0)
    return math.ceil(size.width), math.ceil(size.height)


def foundation_dictionary(values):
    dictionary = objc.foundation('NSMutableDictionary').send('dictionaryWithCapacity:', len(values))
    for key, value in values.items():
        dictionary.send('setObject:forKey:', objc.to_foundation(value), objc.ns_string(key))
    return dictionary


def image_from_file(path):
    if not path:
        return None
    return cls('UIImage').send('imageWithContentsOfFile:', path)


def image_from_data(data):
    if not data:
        return None
    return cls('UIImage').send('imageWithData:', objc.to_foundation(bytes(data)))


def image_named(name):
    if not name:
        return None
    return cls('UIImage').send('imageNamed:', name)


def image_size_px(image):
    if image is None:
        return 0, 0
    size = image.send('size')
    scale = float(image.send('scale')) if image.responds('scale') else 1.0
    return int(round(size.width * scale)), int(round(size.height * scale))


def key_window():
    application = cls('UIApplication').sharedApplication()
    window = application.send('keyWindow')
    if window is None:
        windows = application.send('windows')
        if windows is not None and windows.send('count') > 0:
            window = windows.send('objectAtIndex:', 0)
    return window


def application_delegate():
    return cls('UIApplication').sharedApplication().send('delegate')


def top_view_controller():
    window = key_window()
    if window is None:
        return None
    controller = window.send('rootViewController') if window.responds('rootViewController') else None
    while controller is not None:
        presented = controller.send('presentedViewController') if controller.responds('presentedViewController') else None
        if presented is not None:
            controller = presented
            continue
        if controller.is_kind_of('UINavigationController'):
            visible = controller.send('topViewController')
            if visible is None or visible.pointer == controller.pointer:
                break
            controller = visible
            continue
        if controller.is_kind_of('UITabBarController'):
            selected = controller.send('selectedViewController')
            if selected is None:
                break
            controller = selected
            continue
        break
    return controller


def open_url(url):
    nsurl = cls('NSURL').send('URLWithString:', str(url))
    if nsurl is None:
        return False
    application = cls('UIApplication').sharedApplication()
    return bool(application.send('openURL:', nsurl))


def general_pasteboard():
    return cls('UIPasteboard').send('generalPasteboard')


def set_clipboard_text(text):
    general_pasteboard().send('setString:', objc.ns_string(text or ''))


def clipboard_text():
    value = general_pasteboard().send('string')
    return objc.to_python(value) if value is not None else None


def current_context():
    function = uikit_library().UIGraphicsGetCurrentContext
    function.restype = ctypes.c_void_p
    function.argtypes = []
    return function()


_cg_declared = set()
_CGFLOAT = ctypes.c_double if objc.encoding.POINTER_SIZE == 8 else ctypes.c_float


def cg(name, restype, *argtypes):
    function = getattr(core_graphics(), name)
    if name not in _cg_declared:
        function.restype = restype
        function.argtypes = list(argtypes)
        _cg_declared.add(name)
    return function


CGFloat = _CGFLOAT
