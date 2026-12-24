#import "OGGraphicsPresentation.h"

#if OG_PLUGINS_AVAILABLE

#import <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static void OGGraphicsReleasePixels(void *info, const void *data, size_t size)
{
    (void)info;
    (void)size;
    free((void *)data);
}

PyObject *OGGraphicsDrawPixels(PyObject *module, PyObject *arguments)
{
    (void)module;
    unsigned long long address = 0;
    PyObject *pixels = NULL;
    Py_ssize_t width = 0, height = 0, stride = 0;
    double left = 0, top = 0, right = 0, bottom = 0;
    if (!PyArg_ParseTuple(arguments, "KOnnndddd", &address, &pixels, &width, &height, &stride, &left, &top, &right, &bottom))
        return NULL;
    if (address == 0 || address > UINTPTR_MAX || width <= 0 || height <= 0 || width > PY_SSIZE_T_MAX / 4 || stride < width * 4 || height > PY_SSIZE_T_MAX / stride || !isfinite(left) || !isfinite(top) || !isfinite(right) || !isfinite(bottom))
    {
        PyErr_SetString(PyExc_ValueError, "Invalid pixel presentation geometry");
        return NULL;
    }
    Py_buffer buffer;
    if (PyObject_GetBuffer(pixels, &buffer, PyBUF_CONTIG_RO) < 0)
        return NULL;
    size_t size = (size_t)stride * (size_t)height;
    if ((size_t)buffer.len < size)
    {
        PyBuffer_Release(&buffer);
        PyErr_SetString(PyExc_ValueError, "Pixel buffer is smaller than its geometry");
        return NULL;
    }
    void *copy = malloc(size);
    if (copy == NULL)
    {
        PyBuffer_Release(&buffer);
        return PyErr_NoMemory();
    }
    memcpy(copy, buffer.buf, size);
    PyBuffer_Release(&buffer);
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, copy, size, OGGraphicsReleasePixels);
    if (provider == NULL)
    {
        free(copy);
        return PyErr_NoMemory();
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    if (space == NULL)
    {
        CGDataProviderRelease(provider);
        return PyErr_NoMemory();
    }
    CGImageRef image = CGImageCreate((size_t)width, (size_t)height, 8, 32, (size_t)stride, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big, provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(provider);
    if (image == NULL)
        return PyErr_NoMemory();
    CGContextRef context = (CGContextRef)(uintptr_t)address;
    Py_BEGIN_ALLOW_THREADS
    CGContextSaveGState(context);
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextTranslateCTM(context, (CGFloat)left, (CGFloat)bottom);
    CGContextScaleCTM(context, 1, -1);
    CGContextDrawImage(context, CGRectMake(0, 0, (CGFloat)(right - left), (CGFloat)(bottom - top)), image);
    CGContextRestoreGState(context);
    CGImageRelease(image);
    Py_END_ALLOW_THREADS
    Py_RETURN_NONE;
}

#endif
