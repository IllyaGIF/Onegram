import ctypes

from onegram import objc
from onegram.native import native_image
from onegram.native.native_frameworks import constant, function

CGFloat = objc.CGPoint._fields_[0][1]
_FILL_RULE_EVEN_ODD = 1


def _ca(name):
    return objc.ObjCClass(name)


def _new_layer(class_name='CALayer'):
    layer = _ca(class_name).send('layer')
    layer.send('setAnchorPoint:', objc.CGPoint(0.0, 0.0))
    layer.send('setPosition:', objc.CGPoint(0.0, 0.0))
    if layer.send('respondsToSelector:', objc.selector('setAllowsGroupOpacity:')):
        layer.send('setAllowsGroupOpacity:', True)
    return layer


def _black():
    space = function('CoreGraphics', 'CGColorSpaceCreateDeviceRGB', ctypes.c_void_p)()
    components = (CGFloat * 4)(0.0, 0.0, 0.0, 1.0)
    color = function('CoreGraphics', 'CGColorCreate', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)(space, components)
    function('CoreGraphics', 'CGColorSpaceRelease', None, ctypes.c_void_p)(space)
    return color


def cg_path(path):
    create = function('CoreGraphics', 'CGPathCreateMutable', ctypes.c_void_p)
    move = function('CoreGraphics', 'CGPathMoveToPoint', None, ctypes.c_void_p, ctypes.c_void_p, CGFloat, CGFloat)
    line = function('CoreGraphics', 'CGPathAddLineToPoint', None, ctypes.c_void_p, ctypes.c_void_p, CGFloat, CGFloat)
    quad = function('CoreGraphics', 'CGPathAddQuadCurveToPoint', None, ctypes.c_void_p, ctypes.c_void_p, CGFloat, CGFloat, CGFloat, CGFloat)
    cubic = function('CoreGraphics', 'CGPathAddCurveToPoint', None, ctypes.c_void_p, ctypes.c_void_p, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat,
                     CGFloat)
    close = function('CoreGraphics', 'CGPathCloseSubpath', None, ctypes.c_void_p)
    result = create()
    for segment in path.iter_segments():
        verb = segment[0]
        if verb == 'move':
            move(result, None, *segment[1:])
        elif verb == 'line':
            line(result, None, *segment[1:])
        elif verb == 'quad':
            quad(result, None, *segment[1:])
        elif verb == 'cubic':
            cubic(result, None, *segment[1:])
        elif verb == 'close':
            close(result)
    return result


def _release_path(path):
    function('CoreGraphics', 'CGPathRelease', None, ctypes.c_void_p)(path)


def _bounds_rect(left, top, width, height):
    return objc.CGRect.make(float(left), float(top), float(width), float(height))


class CoreAnimationLayer(object):
    __slots__ = ('layer', 'clip', 'body', 'sublayers', 'alpha', '__weakref__')

    def __init__(self, layer):
        self.layer = layer
        self.clip = None
        self.body = layer
        self.sublayers = []
        self.alpha = 1.0

    def top(self):
        return self.clip if self.clip is not None else self.layer


class CoreAnimationCompositor(object):
    def __init__(self, host_layer, scale):
        self.scale = float(scale)
        self.group_opacity = bool(_new_layer().send('respondsToSelector:', objc.selector('setAllowsGroupOpacity:')))
        self._color = _black()
        self._container = _new_layer()
        self.set_origin(0, 0)
        host_layer.send('addSublayer:', self._container)

    def set_origin(self, left, top):
        factor = 1.0 / self.scale
        self._container.send('setAffineTransform:', objc.CGAffineTransform(factor, 0.0, 0.0, factor, left * factor, top * factor))

    def close(self):
        self._container.send('removeFromSuperlayer')
        if self._color:
            function('CoreGraphics', 'CGColorRelease', None, ctypes.c_void_p)(self._color)
            self._color = None

    def begin(self):
        transaction = _ca('CATransaction')
        transaction.send('begin')
        transaction.send('setDisableActions:', True)

    def commit(self):
        _ca('CATransaction').send('commit')

    def set_root_size(self, width, height):
        pass

    def create(self):
        return CoreAnimationLayer(_new_layer())

    def create_content(self, bitmap):
        layer = _new_layer()
        pixels, stride, width, height, _format = bitmap.pipeline_source()
        image = native_image.cg_image(pixels, width, height, stride, False)
        if image:
            try:
                layer.send('setContents:', objc.ObjCInstance(image))
            finally:
                native_image.release_image(image)
        return CoreAnimationLayer(layer)

    def release(self, handle):
        handle.top().send('removeFromSuperlayer')

    def set_root(self, handle):
        self._container.send('setSublayers:', objc.to_foundation([handle.top()] if handle is not None else []))

    def set_properties(self, handle, properties, changed):
        layer = handle.layer
        if 'size' in changed or 'transform' in changed:
            width, height = properties['size']
            layer.send('setBounds:', _bounds_rect(0, 0, width, height))
            a, b, c, d, tx, ty = properties['transform']
            layer.send('setAffineTransform:', objc.CGAffineTransform(a, b, c, d, tx, ty))
        if 'alpha' in changed:
            handle.alpha = properties['alpha']
            layer.send('setOpacity:', float(handle.alpha))
            self._update_rasterization(handle)
        if 'clip_bounds' in changed:
            layer.send('setMasksToBounds:', bool(properties['clip_bounds']))
        if 'outline' in changed:
            self._set_outline(layer, properties['outline'])
        if 'clip_rect' in changed:
            self._set_clip_rect(handle, properties['clip_rect'])
        if 'parent_clip' in changed:
            self._set_parent_clip(handle, properties['parent_clip'])

    def set_sublayers(self, handle, sublayers):
        handle.sublayers = list(sublayers)
        handle.body.send('setSublayers:', objc.to_foundation([sublayer.top() for sublayer in sublayers]))
        self._update_rasterization(handle)

    def _update_rasterization(self, handle):
        if self.group_opacity:
            return
        rasterize = handle.alpha < 1.0 and len(handle.sublayers) > 1
        handle.layer.send('setShouldRasterize:', rasterize)
        if rasterize:
            handle.layer.send('setRasterizationScale:', 1.0)

    def _set_outline(self, layer, outline):
        if outline is None:
            layer.send('setMask:', None)
            return
        if outline[0] == 'round':
            mask = _new_layer()
            left, top, right, bottom, radius = outline[1:]
            mask.send('setBounds:', _bounds_rect(0, 0, right - left, bottom - top))
            mask.send('setPosition:', objc.CGPoint(left, top))
            mask.send('setCornerRadius:', radius)
            mask.send('setBackgroundColor:', self._color)
        else:
            mask = _new_layer('CAShapeLayer')
            path = cg_path(outline[1])
            try:
                mask.send('setPath:', path)
            finally:
                _release_path(path)
            mask.send('setFillColor:', self._color)
            if outline[1].getFillType().ordinal() & 1 == _FILL_RULE_EVEN_ODD:
                mask.send('setFillRule:', objc.ObjCInstance(constant('QuartzCore', 'kCAFillRuleEvenOdd')))
        layer.send('setMask:', mask)

    def _set_clip_rect(self, handle, rect):
        sublayers = objc.to_foundation([sublayer.top() for sublayer in handle.sublayers])
        if rect is None:
            if handle.body is not handle.layer:
                handle.body.send('removeFromSuperlayer')
                handle.body = handle.layer
                handle.layer.send('setSublayers:', sublayers)
            return
        if handle.body is handle.layer:
            handle.body = _new_layer()
            handle.body.send('setMasksToBounds:', True)
            handle.layer.send('setSublayers:', objc.to_foundation([handle.body]))
            handle.body.send('setSublayers:', sublayers)
        left, top, right, bottom = rect
        handle.body.send('setBounds:', _bounds_rect(left, top, max(0.0, right - left), max(0.0, bottom - top)))
        handle.body.send('setPosition:', objc.CGPoint(left, top))

    def _set_parent_clip(self, handle, clip):
        superlayer = handle.top().send('superlayer')
        if clip is None:
            if handle.clip is None:
                return
            if superlayer is not None:
                superlayer.send('replaceSublayer:with:', handle.clip, handle.layer)
            else:
                handle.layer.send('removeFromSuperlayer')
            handle.clip = None
            return
        created = handle.clip is None
        if created:
            handle.clip = _new_layer()
            handle.clip.send('setMasksToBounds:', True)
        left, top, right, bottom = clip
        handle.clip.send('setBounds:', _bounds_rect(left, top, max(0.0, right - left), max(0.0, bottom - top)))
        handle.clip.send('setPosition:', objc.CGPoint(left, top))
        if created:
            if superlayer is not None:
                superlayer.send('replaceSublayer:with:', handle.layer, handle.clip)
            handle.clip.send('setSublayers:', objc.to_foundation([handle.layer]))
