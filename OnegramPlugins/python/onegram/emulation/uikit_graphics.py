import ctypes

from onegram.emulation import render_cache
from onegram.native import native_image, uikit
from onegram.emulation.android_graphics_bitmap import Bitmap, Config
from onegram.emulation.android_graphics_canvas import Canvas
from onegram.emulation.android_graphics_drawable import ColorDrawable
from onegram.emulation.android_graphics_drawable_bitmap import BitmapDrawable
from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
from onegram.emulation.android_graphics_paint import Paint


def _argb(color):
    return int(color) & 0xffffffff


def _modulate(color, alpha):
    color = _argb(color)
    scaled = ((color >> 24) * (int(alpha) + (int(alpha) >> 7))) >> 8
    return (scaled << 24) | (color & 0xffffff)


def _plain_color(color_state_list):
    if color_state_list is None:
        return 0
    if color_state_list.isStateful():
        return None
    return color_state_list.getDefaultColor()


def background_description(drawable):
    if isinstance(drawable, ColorDrawable):
        if drawable.getColorFilter() is not None or drawable._color_state.mTint is not None:
            return None
        return {'color': _argb(drawable.getColor())}
    if isinstance(drawable, GradientDrawable):
        state = drawable._gradient_state
        if state.mGradientColors is not None or state.mRadiusArray is not None or state.mTint is not None:
            return None
        if drawable.getColorFilter() is not None or state.mStrokeDashWidth > 0:
            return None
        if state.mShape not in (GradientDrawable.RECTANGLE, GradientDrawable.OVAL):
            return None
        fill = _plain_color(state.mSolidColors)
        stroke = _plain_color(state.mStrokeColors) if state.mStrokeWidth > 0 else 0
        if fill is None or stroke is None:
            return None
        alpha = drawable.getAlpha()
        return {'color': _modulate(fill, alpha), 'radius': float(state.mRadius), 'oval': state.mShape == GradientDrawable.OVAL,
                'stroke_width': max(0, int(state.mStrokeWidth)), 'stroke_color': _modulate(stroke, alpha)}
    return None


def _rgba(bitmap):
    if bitmap.getConfig() is Config.ARGB_8888 and bitmap.isPremultiplied():
        return bitmap
    converted = Bitmap.createBitmap(bitmap.getWidth(), bitmap.getHeight(), Config.ARGB_8888)
    Canvas(converted).drawBitmap(bitmap, 0.0, 0.0, None)
    return converted


def bitmap_image(bitmap, color_filter=None, alpha=255):
    if bitmap is None or bitmap.isRecycled() or bitmap.getWidth() <= 0 or bitmap.getHeight() <= 0:
        return None
    if color_filter is not None or alpha != 255:
        filtered = Bitmap.createBitmap(bitmap.getWidth(), bitmap.getHeight(), Config.ARGB_8888)
        paint = Paint(Paint.FILTER_BITMAP_FLAG)
        paint.setColorFilter(color_filter)
        paint.setAlpha(alpha)
        Canvas(filtered).drawBitmap(bitmap, 0.0, 0.0, paint)
        source = filtered
    else:
        source = _rgba(bitmap)
    return native_image.ui_image(source.pixel_buffer(), source.getWidth(), source.getHeight(), source.row_bytes(), uikit.screen_scale())


def drawable_image(drawable, color_filter=None):
    if isinstance(drawable, BitmapDrawable):
        paint = drawable.getPaint()
        effective = color_filter if color_filter is not None else paint.getColorFilter()
        return bitmap_image(drawable.getBitmap(), effective, paint.getAlpha())
    return None


def render_drawable(drawable, width, height, color_filter=None):
    width, height = int(width), int(height)
    if drawable is None or width <= 0 or height <= 0:
        return None
    bitmap = Bitmap.createBitmap(width, height, Config.ARGB_8888)
    previous = drawable.copyBounds()
    drawable.setBounds(0, 0, width, height)
    drawable.draw(Canvas(bitmap))
    drawable.setBounds(previous)
    return bitmap_image(bitmap, color_filter)


def average_color(bitmap):
    if bitmap is None or bitmap.getWidth() == 0 or bitmap.getHeight() == 0:
        return 0
    return Bitmap.createScaledBitmap(bitmap, 1, 1, True).getPixel(0, 0)


def average_drawable_color(drawable):
    if drawable is None:
        return 0
    if isinstance(drawable, ColorDrawable):
        return drawable.getColor()
    if isinstance(drawable, BitmapDrawable):
        return average_color(drawable.getBitmap())
    width = max(1, drawable.getIntrinsicWidth())
    height = max(1, drawable.getIntrinsicHeight())
    bitmap = Bitmap.createBitmap(width, height, Config.ARGB_8888)
    previous = drawable.copyBounds()
    drawable.setBounds(0, 0, width, height)
    drawable.draw(Canvas(bitmap))
    drawable.setBounds(previous)
    return average_color(bitmap)


def typeface_font(typeface, size_px, fake_bold=False):
    from onegram.emulation.android_graphics_text_typeface import Typeface
    typeface = typeface or Typeface.DEFAULT
    size_pt = uikit.px_to_pt(size_px)
    bold = typeface.getWeight() >= 600 or fake_bold
    italic = typeface.isItalic()
    if typeface.getSystemFontFamilyName() == 'monospace':
        return uikit.monospace_font(size_pt)
    return uikit.system_font(size_pt, bold, italic)


_surface_pool = []
_surface_pool_bytes = 0
_SURFACE_POOL_LIMIT = 4 * 1024 * 1024


def trim_surface_pool():
    global _surface_pool_bytes
    _surface_pool.clear()
    _surface_pool_bytes = 0
    render_cache.surfaces.clear()


def _acquire_surface(width, height):
    global _surface_pool_bytes
    for index, (size, bitmap) in enumerate(_surface_pool):
        if not bitmap.isRecycled() and bitmap.getWidth() == width and bitmap.getHeight() == height:
            del _surface_pool[index]
            _surface_pool_bytes -= size
            bitmap.eraseColor(0)
            return bitmap
    return Bitmap.createBitmap(width, height, Config.ARGB_8888)


def _release_surface(bitmap):
    global _surface_pool_bytes
    if bitmap.isRecycled():
        return
    size = bitmap.getAllocationByteCount()
    if size > _SURFACE_POOL_LIMIT:
        return
    while _surface_pool and (_surface_pool_bytes + size > _SURFACE_POOL_LIMIT or len(_surface_pool) >= 2):
        previous, _ = _surface_pool.pop(0)
        _surface_pool_bytes -= previous
    _surface_pool.append((size, bitmap))
    _surface_pool_bytes += size


def draw_view(view, mode, context, factor):
    width, height = view.getWidth(), view.getHeight()
    if width <= 0 or height <= 0:
        return
    bitmap = render_cache.surfaces.get(view, mode, width, height)
    fresh = bitmap is None
    retained = False
    if fresh:
        epoch = view.__dict__.get('_onegram_render_epoch', 0)
        bitmap = _acquire_surface(width, height)
    try:
        if fresh:
            canvas = Canvas(bitmap)
            if mode == 'draw':
                view.draw(canvas)
            else:
                view.dispatchDraw(canvas)
        left, top = float(view.getScrollX()), float(view.getScrollY())
        uikit.cg('CGContextSaveGState', None, ctypes.c_void_p)(context)
        try:
            uikit.cg('CGContextScaleCTM', None, ctypes.c_void_p, uikit.CGFloat, uikit.CGFloat)(context, 1.0 / factor, 1.0 / factor)
            native_image.draw_into(context, bitmap.pixel_buffer(), width, height, bitmap.row_bytes(), left, top, left + width, top + height)
        finally:
            uikit.cg('CGContextRestoreGState', None, ctypes.c_void_p)(context)
        if fresh:
            retained = render_cache.surfaces.put(view, mode, bitmap, epoch)
    finally:
        if fresh and not retained:
            _release_surface(bitmap)
