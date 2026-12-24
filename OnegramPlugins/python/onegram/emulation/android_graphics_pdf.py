import ctypes
import os

from onegram import host, jcollections, objc
from onegram.jvm import JavaObject, java_class
from onegram.native.native_frameworks import function as _function

_CGFLOAT = ctypes.c_double if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_float
_POINTER = ctypes.c_void_p
_CROP_BOX = 1
_PREMULTIPLIED_LAST = 1
_ORDER_32_BIG = 4 << 12


class _Rect(ctypes.Structure):
    _fields_ = [('x', _CGFLOAT), ('y', _CGFLOAT), ('width', _CGFLOAT), ('height', _CGFLOAT)]


class _Transform(ctypes.Structure):
    _fields_ = [(name, _CGFLOAT) for name in ('a', 'b', 'c', 'd', 'tx', 'ty')]


def _exc(name, message):
    return jcollections._exc(name, message)


def _cg(name, result, *arguments):
    return _function('CoreGraphics', name, result, *arguments)


def _read(descriptor):
    number = descriptor.getFd()
    size = os.fstat(number).st_size
    result = bytearray()
    while len(result) < size:
        chunk = os.pread(number, min(1 << 20, size - len(result)), len(result))
        if not chunk:
            break
        result.extend(chunk)
    return bytes(result)


@java_class('android.graphics.pdf.PdfRenderer$Page')
class Page(JavaObject):
    RENDER_MODE_FOR_DISPLAY = 1
    RENDER_MODE_FOR_PRINT = 2

    def __init__(self, renderer, index):
        self._renderer = renderer
        self._index = index
        self._page = _cg('CGPDFDocumentGetPage', _POINTER, _POINTER, ctypes.c_size_t)(renderer._document, index + 1)
        if not self._page:
            raise _exc('java.lang.IllegalStateException', 'cannot load page')
        self._box = _cg('CGPDFPageGetBoxRect', _Rect, _POINTER, ctypes.c_int)(self._page, _CROP_BOX)
        self._rotation = _cg('CGPDFPageGetRotationAngle', ctypes.c_int, _POINTER)(self._page) % 360

    def _check_open(self):
        if self._page is None:
            raise _exc('java.lang.IllegalStateException', 'Already closed')

    def getIndex(self):
        return self._index

    def getWidth(self):
        return int(self._box.height if self._rotation % 180 else self._box.width)

    def getHeight(self):
        return int(self._box.width if self._rotation % 180 else self._box.height)

    def _apply(self, context, bitmap, clip, transform):
        concat = _cg('CGContextConcatCTM', None, _POINTER, _Transform)
        concat(context, _Transform(1, 0, 0, -1, 0, bitmap.getHeight()))
        if clip is not None:
            _cg('CGContextClipToRect', None, _POINTER, _Rect)(context, _Rect(clip.left, clip.top, clip.width(), clip.height()))
        width, height = self.getWidth(), self.getHeight()
        if transform is not None:
            values = [0.0] * 9
            transform.getValues(values)
            concat(context, _Transform(values[0], values[3], values[1], values[4], values[2], values[5]))
        else:
            left, top = (clip.left, clip.top) if clip is not None else (0, 0)
            target_width, target_height = (clip.width(), clip.height()) if clip is not None else (bitmap.getWidth(), bitmap.getHeight())
            concat(context, _Transform(target_width / float(width), 0, 0, target_height / float(height), left, top))
        concat(context, _Transform(1, 0, 0, -1, 0, height))
        fit = _cg('CGPDFPageGetDrawingTransform', _Transform, _POINTER, ctypes.c_int, _Rect, ctypes.c_int, ctypes.c_bool)
        concat(context, fit(self._page, _CROP_BOX, _Rect(0, 0, width, height), 0, True))

    def render(self, bitmap, clip, transform, mode):
        from onegram.emulation.android_graphics_bitmap import Config
        self._check_open()
        if bitmap.getConfig() is not Config.ARGB_8888:
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported pixel format')
        if int(mode) not in (Page.RENDER_MODE_FOR_DISPLAY, Page.RENDER_MODE_FOR_PRINT):
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported render mode')
        pixels = bitmap.pixel_buffer()
        buffer = (ctypes.c_char * len(pixels)).from_buffer(pixels)
        space = _cg('CGColorSpaceCreateDeviceRGB', _POINTER)()
        context = _cg('CGBitmapContextCreate', _POINTER, _POINTER, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t, _POINTER, ctypes.c_uint32)(
            buffer, bitmap.getWidth(), bitmap.getHeight(), 8, bitmap.row_bytes(), space, _PREMULTIPLIED_LAST | _ORDER_32_BIG)
        _cg('CGColorSpaceRelease', None, _POINTER)(space)
        if not context:
            raise MemoryError('CGBitmapContextCreate failed')
        try:
            self._apply(context, bitmap, clip, transform)
            _cg('CGContextDrawPDFPage', None, _POINTER, _POINTER)(context, self._page)
        finally:
            _cg('CGContextRelease', None, _POINTER)(context)
        bitmap.mark_modified()

    def close(self):
        self._check_open()
        self._page = None
        self._renderer._current = None


@java_class('android.graphics.pdf.PdfRenderer')
class PdfRenderer(JavaObject):
    Page = Page

    def __init__(self, descriptor):
        if descriptor is None:
            raise _exc('java.lang.NullPointerException', 'input cannot be null')
        if not host.DARWIN:
            raise _exc('java.io.IOException', 'PDF rendering needs CoreGraphics')
        self._descriptor = descriptor
        self._current = None
        self._data = objc.to_foundation(_read(descriptor))
        provider = _cg('CGDataProviderCreateWithCFData', _POINTER, _POINTER)(self._data)
        self._document = _cg('CGPDFDocumentCreateWithProvider', _POINTER, _POINTER)(provider)
        _cg('CGDataProviderRelease', None, _POINTER)(provider)
        if not self._document:
            raise _exc('java.io.IOException', 'file not in PDF format or corrupted')
        if not _cg('CGPDFDocumentIsUnlocked', ctypes.c_bool, _POINTER)(self._document):
            self._release()
            raise _exc('java.lang.SecurityException', 'password required or incorrect password')

    def _check_open(self):
        if self._document is None:
            raise _exc('java.lang.IllegalStateException', 'Already closed')

    def _release(self):
        document, self._document = self._document, None
        _cg('CGPDFDocumentRelease', None, _POINTER)(document)

    def getPageCount(self):
        self._check_open()
        return int(_cg('CGPDFDocumentGetNumberOfPages', ctypes.c_size_t, _POINTER)(self._document))

    def shouldScaleForPrinting(self):
        return False

    def openPage(self, index):
        index = int(index)
        self._check_open()
        if self._current is not None:
            raise _exc('java.lang.IllegalStateException', 'Current page not closed')
        if not 0 <= index < self.getPageCount():
            raise _exc('java.lang.IllegalArgumentException', 'Invalid page index')
        self._current = Page(self, index)
        return self._current

    def close(self):
        self._check_open()
        if self._current is not None:
            raise _exc('java.lang.IllegalStateException', 'Current page not closed')
        self._release()
        self._descriptor.close()
