#define PY_SSIZE_T_CLEAN
#include "OGImaging.h"

#include <limits.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

enum { OG_FILTER_NEAREST, OG_FILTER_LANCZOS, OG_FILTER_BILINEAR, OG_FILTER_BICUBIC, OG_FILTER_BOX, OG_FILTER_HAMMING };
enum { OG_CHOP_MULTIPLY, OG_CHOP_SCREEN, OG_CHOP_DIFFERENCE, OG_CHOP_LIGHTER, OG_CHOP_DARKER, OG_CHOP_ADD, OG_CHOP_SUBTRACT, OG_CHOP_ADD_MODULO, OG_CHOP_SUBTRACT_MODULO, OG_CHOP_OVERLAY, OG_CHOP_SOFT_LIGHT, OG_CHOP_HARD_LIGHT };
enum { OG_ELLIPSE_FULL, OG_ELLIPSE_ARC, OG_ELLIPSE_CHORD, OG_ELLIPSE_PIESLICE };

static const Py_ssize_t OG_IMAGING_MAX_SIDE = 16384;
static const Py_ssize_t OG_IMAGING_MAX_PIXELS = 64 * 1024 * 1024;

static inline uint8_t og_clip(int value)
{
    return value < 0 ? 0 : (value > 255 ? 255 : (uint8_t)value);
}

static inline int og_mul255(int a, int b)
{
    int product = a * b + 128;
    return (product + (product >> 8)) >> 8;
}

static inline uint8_t og_mix(int below, int above, int alpha)
{
    int value = below * (255 - alpha) + above * alpha + 128;
    return (uint8_t)((value + (value >> 8)) >> 8);
}

static int og_check_size(Py_ssize_t width, Py_ssize_t height, Py_ssize_t channels)
{
    if (width < 0 || height < 0 || width > OG_IMAGING_MAX_SIDE || height > OG_IMAGING_MAX_SIDE || channels < 1 || channels > 4 || (height != 0 && width > OG_IMAGING_MAX_PIXELS / height))
    {
        PyErr_SetString(PyExc_ValueError, "image dimensions are out of range");
        return 0;
    }
    return 1;
}

static int og_check_buffer(const Py_buffer *buffer, Py_ssize_t length)
{
    if (buffer->len < length)
    {
        PyErr_SetString(PyExc_ValueError, "pixel buffer is too small");
        return 0;
    }
    return 1;
}

static double og_kernel(int filter, double x)
{
    if (x < 0.0)
        x = -x;
    switch (filter)
    {
        case OG_FILTER_BOX:
            return x <= 0.5 ? 1.0 : 0.0;
        case OG_FILTER_BILINEAR:
            return x < 1.0 ? 1.0 - x : 0.0;
        case OG_FILTER_HAMMING:
            if (x == 0.0)
                return 1.0;
            if (x >= 1.0)
                return 0.0;
            x *= M_PI;
            return sin(x) / x * (0.54 + 0.46 * cos(x));
        case OG_FILTER_BICUBIC:
            if (x < 1.0)
                return (1.5 * x - 2.5) * x * x + 1.0;
            if (x < 2.0)
                return ((-0.5 * x + 2.5) * x - 4.0) * x + 2.0;
            return 0.0;
        case OG_FILTER_LANCZOS:
            if (x == 0.0)
                return 1.0;
            if (x >= 3.0)
                return 0.0;
            x *= M_PI;
            return 3.0 * sin(x) * sin(x / 3.0) / (x * x);
        default:
            return 0.0;
    }
}

static double og_kernel_support(int filter)
{
    switch (filter)
    {
        case OG_FILTER_BOX:
            return 0.5;
        case OG_FILTER_BILINEAR:
        case OG_FILTER_HAMMING:
            return 1.0;
        case OG_FILTER_BICUBIC:
            return 2.0;
        default:
            return 3.0;
    }
}

typedef struct {
    int size;
    int *bounds;
    int32_t *weights;
} OGResampleTable;

static const int OG_RESAMPLE_BITS = 22;

static void og_table_free(OGResampleTable *table)
{
    free(table->bounds);
    free(table->weights);
    table->bounds = NULL;
    table->weights = NULL;
}

static int og_table_build(OGResampleTable *table, int input, double start, double end, int output, int filter)
{
    double scale = (end - start) / output;
    double filter_scale = scale < 1.0 ? 1.0 : scale;
    double support = og_kernel_support(filter) * filter_scale;
    table->size = (int)ceil(support) * 2 + 1;
    table->bounds = malloc(sizeof(int) * 2 * (size_t)output);
    table->weights = calloc((size_t)output * (size_t)table->size, sizeof(int32_t));
    double *row = malloc(sizeof(double) * (size_t)table->size);
    if (table->bounds == NULL || table->weights == NULL || row == NULL)
    {
        free(row);
        og_table_free(table);
        return 0;
    }
    for (int position = 0; position < output; position++)
    {
        double center = start + (position + 0.5) * scale;
        int first = (int)(center - support + 0.5);
        int last = (int)(center + support + 0.5);
        if (first < 0)
            first = 0;
        if (last > input)
            last = input;
        int count = last - first;
        if (count > table->size)
            count = table->size;
        double total = 0.0;
        for (int index = 0; index < count; index++)
        {
            row[index] = og_kernel(filter, (first + index - center + 0.5) / filter_scale);
            total += row[index];
        }
        for (int index = 0; index < count; index++)
        {
            double weight = total != 0.0 ? row[index] / total : (index == 0 ? 1.0 : 0.0);
            table->weights[position * table->size + index] = (int32_t)(weight * (1 << OG_RESAMPLE_BITS) + (weight < 0.0 ? -0.5 : 0.5));
        }
        table->bounds[position * 2] = first;
        table->bounds[position * 2 + 1] = count;
    }
    free(row);
    return 1;
}

static int og_resample(const uint8_t *source, int channels, int width, int height, uint8_t *target, int target_width, int target_height, int filter, const double box[4])
{
    OGResampleTable horizontal = {0}, vertical = {0};
    if (!og_table_build(&horizontal, width, box[0], box[2], target_width, filter) || !og_table_build(&vertical, height, box[1], box[3], target_height, filter))
    {
        og_table_free(&horizontal);
        og_table_free(&vertical);
        return 0;
    }
    int first_row = vertical.bounds[0];
    int last_row = vertical.bounds[(target_height - 1) * 2] + vertical.bounds[(target_height - 1) * 2 + 1];
    for (int y = 0; y < target_height; y++)
    {
        if (vertical.bounds[y * 2] < first_row)
            first_row = vertical.bounds[y * 2];
        int end = vertical.bounds[y * 2] + vertical.bounds[y * 2 + 1];
        if (end > last_row)
            last_row = end;
    }
    size_t stride = (size_t)target_width * (size_t)channels;
    uint8_t *middle = malloc(stride * (size_t)(last_row - first_row > 0 ? last_row - first_row : 1));
    if (middle == NULL)
    {
        og_table_free(&horizontal);
        og_table_free(&vertical);
        return 0;
    }
    const int64_t rounding = (int64_t)1 << (OG_RESAMPLE_BITS - 1);
    for (int y = first_row; y < last_row; y++)
    {
        const uint8_t *line = source + (size_t)y * (size_t)width * (size_t)channels;
        uint8_t *output = middle + (size_t)(y - first_row) * stride;
        for (int x = 0; x < target_width; x++)
        {
            const int32_t *weights = horizontal.weights + x * horizontal.size;
            const uint8_t *pixels = line + horizontal.bounds[x * 2] * channels;
            int count = horizontal.bounds[x * 2 + 1];
            for (int channel = 0; channel < channels; channel++)
            {
                int64_t sum = rounding;
                for (int index = 0; index < count; index++)
                    sum += (int64_t)pixels[index * channels + channel] * weights[index];
                output[x * channels + channel] = og_clip((int)(sum >> OG_RESAMPLE_BITS));
            }
        }
    }
    for (int y = 0; y < target_height; y++)
    {
        const int32_t *weights = vertical.weights + y * vertical.size;
        const uint8_t *top = middle + (size_t)(vertical.bounds[y * 2] - first_row) * stride;
        int count = vertical.bounds[y * 2 + 1];
        uint8_t *output = target + (size_t)y * stride;
        for (size_t x = 0; x < stride; x++)
        {
            int64_t sum = rounding;
            for (int index = 0; index < count; index++)
                sum += (int64_t)top[(size_t)index * stride + x] * weights[index];
            output[x] = og_clip((int)(sum >> OG_RESAMPLE_BITS));
        }
    }
    free(middle);
    og_table_free(&horizontal);
    og_table_free(&vertical);
    return 1;
}

static PyObject *og_py_resample(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int channels, width, height, target_width, target_height, filter;
    double box[4];
    if (!PyArg_ParseTuple(arguments, "y*iiiiii(dddd)", &source, &channels, &width, &height, &target_width, &target_height, &filter, &box[0], &box[1], &box[2], &box[3]))
        return NULL;
    PyObject *result = NULL;
    if (!og_check_size(width, height, channels) || !og_check_size(target_width, target_height, channels) || !og_check_buffer(&source, (Py_ssize_t)width * height * channels))
        goto done;
    if (width < 1 || height < 1 || target_width < 1 || target_height < 1 || !(box[0] >= 0.0 && box[1] >= 0.0 && box[2] <= width && box[3] <= height && box[2] > box[0] && box[3] > box[1]))
    {
        PyErr_SetString(PyExc_ValueError, "resample box is out of range");
        goto done;
    }
    result = PyByteArray_FromStringAndSize(NULL, (Py_ssize_t)target_width * target_height * channels);
    if (result == NULL)
        goto done;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    int succeeded = 1;
    Py_BEGIN_ALLOW_THREADS
    if (filter == OG_FILTER_NEAREST)
    {
        const uint8_t *input = source.buf;
        double scale_x = (box[2] - box[0]) / target_width, scale_y = (box[3] - box[1]) / target_height;
        for (int y = 0; y < target_height; y++)
        {
            int row = (int)(box[1] + (y + 0.5) * scale_y);
            if (row >= height)
                row = height - 1;
            for (int x = 0; x < target_width; x++)
            {
                int column = (int)(box[0] + (x + 0.5) * scale_x);
                if (column >= width)
                    column = width - 1;
                memcpy(output + ((size_t)y * target_width + x) * channels, input + ((size_t)row * width + column) * channels, (size_t)channels);
            }
        }
    }
    else
        succeeded = og_resample(source.buf, channels, width, height, output, target_width, target_height, filter, box);
    Py_END_ALLOW_THREADS
    if (!succeeded)
    {
        Py_CLEAR(result);
        PyErr_NoMemory();
    }
done:
    PyBuffer_Release(&source);
    return result;
}

static void og_box_line(const uint8_t *input, uint8_t *output, int count, int stride, float radius)
{
    int whole = (int)radius;
    float fraction = radius - whole;
    uint32_t window = (uint32_t)((1 << 24) / (radius * 2.0f + 1.0f));
    uint32_t edge = (uint32_t)(fraction * window);
    uint32_t sum = 0;
    int last = count - 1;
#define OG_AT(position) input[(position) < 0 ? 0 : ((position) > last ? last * stride : (position) * stride)]
    for (int index = -whole; index <= whole; index++)
        sum += OG_AT(index);
    for (int index = 0; index < count; index++)
    {
        uint32_t borders = (uint32_t)OG_AT(index - whole - 1) + OG_AT(index + whole + 1);
        uint32_t value = (uint32_t)(((uint64_t)sum * window + (uint64_t)borders * edge + (1 << 23)) >> 24);
        output[index * stride] = value > 255 ? 255 : (uint8_t)value;
        sum += OG_AT(index + whole + 1);
        sum -= OG_AT(index - whole);
    }
#undef OG_AT
}

static PyObject *og_py_blur(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int channels, width, height, passes;
    float radius_x, radius_y;
    if (!PyArg_ParseTuple(arguments, "y*iiiffi", &source, &channels, &width, &height, &radius_x, &radius_y, &passes))
        return NULL;
    PyObject *result = NULL;
    uint8_t *scratch = NULL;
    if (!og_check_size(width, height, channels) || !og_check_buffer(&source, (Py_ssize_t)width * height * channels))
        goto done;
    if (!(radius_x >= 0.0f && radius_y >= 0.0f && radius_x <= 4096.0f && radius_y <= 4096.0f) || passes < 0 || passes > 16)
    {
        PyErr_SetString(PyExc_ValueError, "blur radius is out of range");
        goto done;
    }
    result = PyByteArray_FromStringAndSize(source.buf, (Py_ssize_t)width * height * channels);
    size_t longest = (size_t)(width > height ? width : height) * (size_t)channels;
    scratch = malloc(longest + 1);
    if (result == NULL || scratch == NULL)
    {
        Py_CLEAR(result);
        PyErr_NoMemory();
        goto done;
    }
    uint8_t *pixels = (uint8_t *)PyByteArray_AS_STRING(result);
    Py_BEGIN_ALLOW_THREADS
    if (radius_x > 0.0f && width > 0)
    {
        for (int y = 0; y < height; y++)
        {
            uint8_t *line = pixels + (size_t)y * width * channels;
            for (int pass = 0; pass < passes; pass++)
            {
                memcpy(scratch, line, (size_t)width * channels);
                for (int channel = 0; channel < channels; channel++)
                    og_box_line(scratch + channel, line + channel, width, channels, radius_x);
            }
        }
    }
    if (radius_y > 0.0f && height > 0)
    {
        size_t stride = (size_t)width * channels;
        uint8_t *lines = scratch + 0;
        uint8_t *column = malloc((size_t)height);
        if (column != NULL)
        {
            for (size_t x = 0; x < stride; x++)
            {
                for (int y = 0; y < height; y++)
                    column[y] = pixels[(size_t)y * stride + x];
                for (int pass = 0; pass < passes; pass++)
                {
                    memcpy(lines, column, (size_t)height);
                    og_box_line(lines, column, height, 1, radius_y);
                }
                for (int y = 0; y < height; y++)
                    pixels[(size_t)y * stride + x] = column[y];
            }
            free(column);
        }
        else
            passes = -1;
    }
    Py_END_ALLOW_THREADS
    if (passes < 0)
    {
        Py_CLEAR(result);
        PyErr_NoMemory();
    }
done:
    free(scratch);
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_convolve(PyObject *self, PyObject *arguments)
{
    Py_buffer source, kernel;
    int channels, width, height, size;
    float offset;
    if (!PyArg_ParseTuple(arguments, "y*iiiy*if", &source, &channels, &width, &height, &kernel, &size, &offset))
        return NULL;
    PyObject *result = NULL;
    if (!og_check_size(width, height, channels) || !og_check_buffer(&source, (Py_ssize_t)width * height * channels))
        goto done;
    if ((size != 3 && size != 5) || kernel.len != (Py_ssize_t)(size * size * (int)sizeof(float)))
    {
        PyErr_SetString(PyExc_ValueError, "bad kernel size");
        goto done;
    }
    float weights[25];
    memcpy(weights, kernel.buf, (size_t)kernel.len);
    result = PyByteArray_FromStringAndSize(source.buf, (Py_ssize_t)width * height * channels);
    if (result == NULL)
        goto done;
    const uint8_t *input = source.buf;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    Py_BEGIN_ALLOW_THREADS
    int half = size / 2;
    ptrdiff_t stride = (ptrdiff_t)width * channels;
    for (int y = half; y < height - half; y++)
    {
        for (int x = half; x < width - half; x++)
        {
            for (int channel = 0; channel < channels; channel++)
            {
                const uint8_t *center = input + y * stride + x * channels + channel;
                float sum = offset + 0.5f;
                for (int row = 0; row < size; row++)
                {
                    const uint8_t *line = center + (half - row) * stride - half * channels;
                    for (int column = 0; column < size; column++)
                        sum += weights[row * size + column] * line[column * channels];
                }
                output[y * stride + x * channels + channel] = sum <= 0.0f ? 0 : (sum >= 255.0f ? 255 : (uint8_t)sum);
            }
        }
    }
    Py_END_ALLOW_THREADS
done:
    PyBuffer_Release(&source);
    PyBuffer_Release(&kernel);
    return result;
}

static PyObject *og_py_rank(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int channels, width, height, size, rank;
    if (!PyArg_ParseTuple(arguments, "y*iiiii", &source, &channels, &width, &height, &size, &rank))
        return NULL;
    PyObject *result = NULL;
    if (!og_check_size(width, height, channels) || !og_check_buffer(&source, (Py_ssize_t)width * height * channels))
        goto done;
    if (size < 1 || size > 255 || !(size & 1) || rank < 0 || rank >= size * size)
    {
        PyErr_SetString(PyExc_ValueError, "bad filter size");
        goto done;
    }
    result = PyByteArray_FromStringAndSize(NULL, (Py_ssize_t)width * height * channels);
    if (result == NULL)
        goto done;
    const uint8_t *input = source.buf;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    Py_BEGIN_ALLOW_THREADS
    int half = size / 2;
    ptrdiff_t stride = (ptrdiff_t)width * channels;
#define OG_LIMIT(value, limit) ((value) < 0 ? 0 : ((value) >= (limit) ? (limit) - 1 : (value)))
    for (int channel = 0; width > 0 && channel < channels; channel++)
    {
        for (int y = 0; y < height; y++)
        {
            int histogram[256] = {0};
            for (int row = -half; row <= half; row++)
                for (int column = -half; column <= half; column++)
                    histogram[input[OG_LIMIT(y + row, height) * stride + OG_LIMIT(column, width) * channels + channel]]++;
            for (int x = 0; x < width; x++)
            {
                int remaining = rank, value = 0;
                while (value < 255 && remaining >= histogram[value])
                    remaining -= histogram[value++];
                output[y * stride + x * channels + channel] = (uint8_t)value;
                for (int row = -half; row <= half; row++)
                {
                    const uint8_t *line = input + OG_LIMIT(y + row, height) * stride + channel;
                    histogram[line[OG_LIMIT(x - half, width) * channels]]--;
                    histogram[line[OG_LIMIT(x + half + 1, width) * channels]]++;
                }
            }
        }
    }
#undef OG_LIMIT
    Py_END_ALLOW_THREADS
done:
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_paste(PyObject *self, PyObject *arguments)
{
    Py_buffer target, source, mask;
    int channels, width, height, x, y, source_width, source_height;
    if (!PyArg_ParseTuple(arguments, "w*iiiiiy*iiz*", &target, &channels, &width, &height, &x, &y, &source, &source_width, &source_height, &mask))
        return NULL;
    PyObject *result = NULL;
    int solid = source.len == channels && !(source_width == 1 && source_height == 1);
    if (!og_check_size(width, height, channels) || !og_check_size(source_width, source_height, channels) || !og_check_buffer(&target, (Py_ssize_t)width * height * channels) ||
        (!solid && !og_check_buffer(&source, (Py_ssize_t)source_width * source_height * channels)) || (mask.buf != NULL && !og_check_buffer(&mask, (Py_ssize_t)source_width * source_height)))
        goto done;
    Py_BEGIN_ALLOW_THREADS
    int64_t first_x = x < 0 ? -(int64_t)x : 0, first_y = y < 0 ? -(int64_t)y : 0;
    int64_t last_x = (int64_t)width - x < source_width ? (int64_t)width - x : source_width;
    int64_t last_y = (int64_t)height - y < source_height ? (int64_t)height - y : source_height;
    uint8_t *output = target.buf;
    const uint8_t *input = source.buf, *coverage = mask.buf;
    for (int64_t row = first_y; row < last_y; row++)
    {
        for (int64_t column = first_x; column < last_x; column++)
        {
            uint8_t *pixel = output + ((size_t)(row + y) * width + (column + x)) * channels;
            const uint8_t *ink = solid ? input : input + ((size_t)row * source_width + column) * channels;
            int alpha = coverage != NULL ? coverage[(size_t)row * source_width + column] : 255;
            if (alpha == 255)
                memcpy(pixel, ink, (size_t)channels);
            else if (alpha != 0)
                for (int channel = 0; channel < channels; channel++)
                    pixel[channel] = og_mix(pixel[channel], ink[channel], alpha);
        }
    }
    Py_END_ALLOW_THREADS
    result = Py_None;
    Py_INCREF(result);
done:
    PyBuffer_Release(&target);
    PyBuffer_Release(&source);
    if (mask.obj != NULL)
        PyBuffer_Release(&mask);
    return result;
}

static PyObject *og_py_alpha_composite(PyObject *self, PyObject *arguments)
{
    Py_buffer below, above;
    if (!PyArg_ParseTuple(arguments, "y*y*", &below, &above))
        return NULL;
    PyObject *result = NULL;
    if (below.len != above.len || (below.len & 3) != 0)
        PyErr_SetString(PyExc_ValueError, "images do not match");
    else
        result = PyByteArray_FromStringAndSize(NULL, below.len);
    if (result != NULL)
    {
        const uint8_t *base = below.buf, *top = above.buf;
        uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
        Py_ssize_t length = below.len;
        Py_BEGIN_ALLOW_THREADS
        for (Py_ssize_t index = 0; index < length; index += 4)
        {
            int top_alpha = top[index + 3], base_alpha = base[index + 3];
            if (top_alpha == 0)
                memcpy(output + index, base + index, 4);
            else if (top_alpha == 255)
                memcpy(output + index, top + index, 4);
            else
            {
                int visible = base_alpha * (255 - top_alpha);
                int total = top_alpha * 255 + visible;
                for (int channel = 0; channel < 3; channel++)
                    output[index + channel] = (uint8_t)((top[index + channel] * top_alpha * 255 + base[index + channel] * visible + total / 2) / total);
                output[index + 3] = (uint8_t)((total + 127) / 255);
            }
        }
        Py_END_ALLOW_THREADS
    }
    PyBuffer_Release(&below);
    PyBuffer_Release(&above);
    return result;
}

static PyObject *og_py_blend(PyObject *self, PyObject *arguments)
{
    Py_buffer first, second;
    double alpha;
    if (!PyArg_ParseTuple(arguments, "y*y*d", &first, &second, &alpha))
        return NULL;
    PyObject *result = NULL;
    if (first.len != second.len)
        PyErr_SetString(PyExc_ValueError, "images do not match");
    else
        result = PyByteArray_FromStringAndSize(NULL, first.len);
    if (result != NULL)
    {
        const uint8_t *a = first.buf, *b = second.buf;
        uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
        for (Py_ssize_t index = 0; index < first.len; index++)
        {
            double value = a[index] + alpha * ((int)b[index] - (int)a[index]);
            output[index] = value <= 0.0 ? 0 : (value >= 255.0 ? 255 : (uint8_t)value);
        }
    }
    PyBuffer_Release(&first);
    PyBuffer_Release(&second);
    return result;
}

static int og_chop(int operation, int a, int b, float scale, int offset)
{
    int multiplied = a * b / 255, screened = 255 - (255 - a) * (255 - b) / 255;
    switch (operation)
    {
        case OG_CHOP_MULTIPLY:
            return multiplied;
        case OG_CHOP_SCREEN:
            return screened;
        case OG_CHOP_DIFFERENCE:
            return a > b ? a - b : b - a;
        case OG_CHOP_LIGHTER:
            return a > b ? a : b;
        case OG_CHOP_DARKER:
            return a < b ? a : b;
        case OG_CHOP_ADD:
            return (int)((a + b) / scale + offset);
        case OG_CHOP_SUBTRACT:
            return (int)((a - b) / scale + offset);
        case OG_CHOP_ADD_MODULO:
            return (a + b) & 255;
        case OG_CHOP_SUBTRACT_MODULO:
            return (a - b) & 255;
        case OG_CHOP_OVERLAY:
            return a < 128 ? a * b / 127 : 255 - (255 - a) * (255 - b) / 127;
        case OG_CHOP_HARD_LIGHT:
            return b < 128 ? a * b / 127 : 255 - (255 - a) * (255 - b) / 127;
        case OG_CHOP_SOFT_LIGHT:
            return ((255 - a) * multiplied + a * screened) / 255;
        default:
            return a;
    }
}

static PyObject *og_py_chop(PyObject *self, PyObject *arguments)
{
    Py_buffer first, second;
    int operation, offset;
    float scale;
    if (!PyArg_ParseTuple(arguments, "iy*y*fi", &operation, &first, &second, &scale, &offset))
        return NULL;
    PyObject *result = NULL;
    if (first.len != second.len || scale == 0.0f)
        PyErr_SetString(PyExc_ValueError, "images do not match");
    else
        result = PyByteArray_FromStringAndSize(NULL, first.len);
    if (result != NULL)
    {
        const uint8_t *a = first.buf, *b = second.buf;
        uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
        for (Py_ssize_t index = 0; index < first.len; index++)
            output[index] = og_clip(og_chop(operation, a[index], b[index], scale, offset));
    }
    PyBuffer_Release(&first);
    PyBuffer_Release(&second);
    return result;
}

static PyObject *og_py_luma(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int channels;
    if (!PyArg_ParseTuple(arguments, "y*i", &source, &channels))
        return NULL;
    PyObject *result = NULL;
    if (channels < 3 || channels > 4)
        PyErr_SetString(PyExc_ValueError, "colour channels are required");
    else
        result = PyByteArray_FromStringAndSize(NULL, source.len / channels);
    if (result != NULL)
    {
        const uint8_t *input = source.buf;
        uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
        for (Py_ssize_t index = 0; index < source.len / channels; index++, input += channels)
            output[index] = (uint8_t)((input[0] * 19595 + input[1] * 38470 + input[2] * 7471 + 0x8000) >> 16);
    }
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_alpha_scale(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int restore;
    if (!PyArg_ParseTuple(arguments, "y*p", &source, &restore))
        return NULL;
    PyObject *result = PyByteArray_FromStringAndSize(source.buf, source.len & ~(Py_ssize_t)3);
    if (result != NULL)
    {
        uint8_t *pixel = (uint8_t *)PyByteArray_AS_STRING(result);
        for (Py_ssize_t index = 0; index + 3 < source.len; index += 4, pixel += 4)
        {
            int alpha = pixel[3];
            if (alpha == 255 || (restore && alpha == 0))
                continue;
            for (int channel = 0; channel < 3; channel++)
                pixel[channel] = restore ? og_clip((pixel[channel] * 255 + alpha / 2) / alpha) : (uint8_t)og_mul255(pixel[channel], alpha);
        }
    }
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_color_space(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    const char *conversion;
    if (!PyArg_ParseTuple(arguments, "y*s", &source, &conversion))
        return NULL;
    PyObject *result = PyByteArray_FromStringAndSize(NULL, source.len - source.len % 3);
    if (result == NULL)
        goto done;
    const uint8_t *input = source.buf;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    Py_ssize_t count = source.len / 3;
    int known = 1;
    if (strcmp(conversion, "RGB>YCbCr") == 0)
    {
        for (Py_ssize_t index = 0; index < count; index++, input += 3, output += 3)
        {
            float r = input[0], g = input[1], b = input[2];
            output[0] = og_clip((int)(0.299f * r + 0.587f * g + 0.114f * b + 0.5f));
            output[1] = og_clip((int)(-0.168736f * r - 0.331264f * g + 0.5f * b + 128.5f));
            output[2] = og_clip((int)(0.5f * r - 0.418688f * g - 0.081312f * b + 128.5f));
        }
    }
    else if (strcmp(conversion, "YCbCr>RGB") == 0)
    {
        for (Py_ssize_t index = 0; index < count; index++, input += 3, output += 3)
        {
            float y = input[0], cb = input[1] - 128.0f, cr = input[2] - 128.0f;
            output[0] = og_clip((int)floorf(y + 1.402f * cr + 0.5f));
            output[1] = og_clip((int)floorf(y - 0.344136f * cb - 0.714136f * cr + 0.5f));
            output[2] = og_clip((int)floorf(y + 1.772f * cb + 0.5f));
        }
    }
    else if (strcmp(conversion, "RGB>HSV") == 0)
    {
        for (Py_ssize_t index = 0; index < count; index++, input += 3, output += 3)
        {
            int r = input[0], g = input[1], b = input[2];
            int high = r > g ? (r > b ? r : b) : (g > b ? g : b), low = r < g ? (r < b ? r : b) : (g < b ? g : b);
            float hue = 0.0f, range = (float)(high - low);
            if (high != low)
            {
                float red = (high - r) / range, green = (high - g) / range, blue = (high - b) / range;
                hue = r == high ? blue - green : (g == high ? 2.0f + red - blue : 4.0f + green - red);
                hue = fmodf(hue / 6.0f + 1.0f, 1.0f);
            }
            output[0] = og_clip((int)(hue * 255.0f));
            output[1] = high == 0 ? 0 : og_clip((int)(range / high * 255.0f));
            output[2] = (uint8_t)high;
        }
    }
    else if (strcmp(conversion, "HSV>RGB") == 0)
    {
        for (Py_ssize_t index = 0; index < count; index++, input += 3, output += 3)
        {
            float hue = input[0] * 6.0f / 255.0f, saturation = input[1] / 255.0f;
            int sector = (int)floorf(hue), value = input[2];
            float fraction = hue - sector;
            uint8_t p = og_clip((int)(value * (1.0f - saturation) + 0.5f));
            uint8_t q = og_clip((int)(value * (1.0f - saturation * fraction) + 0.5f));
            uint8_t t = og_clip((int)(value * (1.0f - saturation * (1.0f - fraction)) + 0.5f));
            uint8_t v = (uint8_t)value;
            const uint8_t table[6][3] = {{v, t, p}, {q, v, p}, {p, v, t}, {p, q, v}, {t, p, v}, {v, p, q}};
            memcpy(output, table[sector % 6], 3);
        }
    }
    else
        known = 0;
    if (!known)
    {
        Py_CLEAR(result);
        PyErr_SetString(PyExc_ValueError, "unknown colour conversion");
    }
done:
    PyBuffer_Release(&source);
    return result;
}

static int og_sample(const uint8_t *source, int channels, int width, int height, double x, double y, int filter, uint8_t *output)
{
    if (!(x >= 0.0 && y >= 0.0 && x < width && y < height))
        return 0;
    if (filter == OG_FILTER_NEAREST)
    {
        memcpy(output, source + ((size_t)(int)y * width + (int)x) * channels, (size_t)channels);
        return 1;
    }
    x -= 0.5;
    y -= 0.5;
    int column = (int)floor(x), row = (int)floor(y);
    double dx = x - column, dy = y - row;
    int radius = filter == OG_FILTER_BICUBIC ? 2 : 1;
    double weights_x[4], weights_y[4];
    for (int index = 0; index < radius * 2; index++)
    {
        double position = index - (radius - 1);
        weights_x[index] = og_kernel(filter == OG_FILTER_BICUBIC ? OG_FILTER_BICUBIC : OG_FILTER_BILINEAR, position - dx);
        weights_y[index] = og_kernel(filter == OG_FILTER_BICUBIC ? OG_FILTER_BICUBIC : OG_FILTER_BILINEAR, position - dy);
    }
    for (int channel = 0; channel < channels; channel++)
    {
        double sum = 0.5;
        for (int j = 0; j < radius * 2; j++)
        {
            int line = row + j - (radius - 1);
            line = line < 0 ? 0 : (line >= height ? height - 1 : line);
            for (int i = 0; i < radius * 2; i++)
            {
                int position = column + i - (radius - 1);
                position = position < 0 ? 0 : (position >= width ? width - 1 : position);
                sum += source[((size_t)line * width + position) * channels + channel] * weights_x[i] * weights_y[j];
            }
        }
        output[channel] = sum <= 0.0 ? 0 : (sum >= 255.0 ? 255 : (uint8_t)sum);
    }
    return 1;
}

static PyObject *og_py_transform(PyObject *self, PyObject *arguments)
{
    Py_buffer source, fill;
    int channels, width, height, target_width, target_height, filter;
    double a[8];
    if (!PyArg_ParseTuple(arguments, "y*iiiiii(dddddddd)y*", &source, &channels, &width, &height, &target_width, &target_height, &filter,
                          &a[0], &a[1], &a[2], &a[3], &a[4], &a[5], &a[6], &a[7], &fill))
        return NULL;
    PyObject *result = NULL;
    if (!og_check_size(width, height, channels) || !og_check_size(target_width, target_height, channels) || !og_check_buffer(&source, (Py_ssize_t)width * height * channels) || !og_check_buffer(&fill, channels))
        goto done;
    result = PyByteArray_FromStringAndSize(NULL, (Py_ssize_t)target_width * target_height * channels);
    if (result == NULL)
        goto done;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    Py_BEGIN_ALLOW_THREADS
    for (int y = 0; y < target_height; y++)
    {
        for (int x = 0; x < target_width; x++, output += channels)
        {
            double px = x + 0.5, py = y + 0.5, depth = a[6] * px + a[7] * py + 1.0;
            double sx = (a[0] * px + a[1] * py + a[2]) / depth, sy = (a[3] * px + a[4] * py + a[5]) / depth;
            if (depth == 0.0 || !og_sample(source.buf, channels, width, height, sx, sy, filter, output))
                memcpy(output, fill.buf, (size_t)channels);
        }
    }
    Py_END_ALLOW_THREADS
done:
    PyBuffer_Release(&source);
    PyBuffer_Release(&fill);
    return result;
}

static PyObject *og_py_histogram(PyObject *self, PyObject *arguments)
{
    Py_buffer source, mask;
    int channels;
    if (!PyArg_ParseTuple(arguments, "y*iz*", &source, &channels, &mask))
        return NULL;
    PyObject *result = NULL;
    if (channels < 1 || channels > 4 || (mask.buf != NULL && mask.len < source.len / channels))
        PyErr_SetString(PyExc_ValueError, "bad histogram arguments");
    else
    {
        long counts[4][256] = {{0}};
        const uint8_t *input = source.buf, *coverage = mask.buf;
        for (Py_ssize_t index = 0; index < source.len / channels; index++, input += channels)
            if (coverage == NULL || coverage[index] != 0)
                for (int channel = 0; channel < channels; channel++)
                    counts[channel][input[channel]]++;
        result = PyList_New(channels * 256);
        for (int index = 0; result != NULL && index < channels * 256; index++)
        {
            PyObject *value = PyLong_FromLong(counts[index / 256][index % 256]);
            if (value == NULL)
                Py_CLEAR(result);
            else
                PyList_SET_ITEM(result, index, value);
        }
    }
    PyBuffer_Release(&source);
    if (mask.obj != NULL)
        PyBuffer_Release(&mask);
    return result;
}

typedef struct {
    uint32_t color;
    uint32_t count;
} OGColorCount;

typedef struct {
    int first;
    int last;
    uint64_t weight;
    int axis;
    int range;
} OGColorBox;

static int og_sort_axis_shift;

static int og_compare_axis(const void *left, const void *right)
{
    int a = (((const OGColorCount *)left)->color >> og_sort_axis_shift) & 255, b = (((const OGColorCount *)right)->color >> og_sort_axis_shift) & 255;
    return a - b;
}

static int og_compare_color(const void *left, const void *right)
{
    uint32_t a = *(const uint32_t *)left, b = *(const uint32_t *)right;
    return a < b ? -1 : a > b;
}

static void og_box_measure(OGColorBox *box, const OGColorCount *colors)
{
    int low[4] = {255, 255, 255, 255}, high[4] = {0, 0, 0, 0};
    box->weight = 0;
    for (int index = box->first; index < box->last; index++)
    {
        box->weight += colors[index].count;
        for (int axis = 0; axis < 4; axis++)
        {
            int value = (colors[index].color >> (axis * 8)) & 255;
            if (value < low[axis])
                low[axis] = value;
            if (value > high[axis])
                high[axis] = value;
        }
    }
    box->axis = 0;
    box->range = 0;
    for (int axis = 0; axis < 4; axis++)
        if (high[axis] - low[axis] > box->range)
        {
            box->range = high[axis] - low[axis];
            box->axis = axis;
        }
}

static PyObject *og_py_build_palette(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int channels, limit;
    if (!PyArg_ParseTuple(arguments, "y*ii", &source, &channels, &limit))
        return NULL;
    PyObject *result = NULL;
    uint32_t *samples = NULL;
    OGColorCount *colors = NULL;
    OGColorBox boxes[256];
    Py_ssize_t count = channels >= 3 && channels <= 4 ? source.len / channels : 0;
    if (count == 0 || limit < 1 || limit > 256)
    {
        PyErr_SetString(PyExc_ValueError, "bad palette arguments");
        goto done;
    }
    Py_ssize_t step = count > 262144 ? count / 262144 : 1, used = 0;
    samples = malloc(sizeof(uint32_t) * (size_t)(count / step + 1));
    if (samples == NULL)
    {
        PyErr_NoMemory();
        goto done;
    }
    const uint8_t *input = source.buf;
    for (Py_ssize_t index = 0; index < count; index += step)
    {
        const uint8_t *pixel = input + index * channels;
        uint32_t alpha = channels == 4 ? pixel[3] : 255;
        samples[used++] = alpha == 0 ? 0 : pixel[0] | (uint32_t)pixel[1] << 8 | (uint32_t)pixel[2] << 16 | alpha << 24;
    }
    qsort(samples, (size_t)used, sizeof(uint32_t), og_compare_color);
    colors = malloc(sizeof(OGColorCount) * (size_t)used);
    if (colors == NULL)
    {
        PyErr_NoMemory();
        goto done;
    }
    int distinct = 0;
    for (Py_ssize_t index = 0; index < used; index++)
    {
        if (distinct == 0 || colors[distinct - 1].color != samples[index])
            colors[distinct++] = (OGColorCount){samples[index], 0};
        colors[distinct - 1].count++;
    }
    int total = 1;
    boxes[0].first = 0;
    boxes[0].last = distinct;
    og_box_measure(&boxes[0], colors);
    while (total < limit)
    {
        int chosen = -1;
        double best = 0.0;
        for (int index = 0; index < total; index++)
        {
            double score = boxes[index].range * sqrt((double)boxes[index].weight);
            if (boxes[index].last - boxes[index].first > 1 && score > best)
            {
                best = score;
                chosen = index;
            }
        }
        if (chosen < 0)
            break;
        OGColorBox *box = &boxes[chosen];
        og_sort_axis_shift = box->axis * 8;
        qsort(colors + box->first, (size_t)(box->last - box->first), sizeof(OGColorCount), og_compare_axis);
        uint64_t half = box->weight / 2, passed = 0;
        int split = box->first;
        while (split < box->last - 1 && passed + colors[split].count <= half)
            passed += colors[split++].count;
        if (split == box->first)
            split++;
        boxes[total].first = split;
        boxes[total].last = box->last;
        box->last = split;
        og_box_measure(box, colors);
        og_box_measure(&boxes[total], colors);
        total++;
    }
    result = PyByteArray_FromStringAndSize(NULL, (Py_ssize_t)total * channels);
    if (result == NULL)
        goto done;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    for (int index = 0; index < total; index++)
    {
        uint64_t sums[4] = {0};
        for (int position = boxes[index].first; position < boxes[index].last; position++)
            for (int channel = 0; channel < channels; channel++)
                sums[channel] += (uint64_t)((colors[position].color >> (channel * 8)) & 255) * colors[position].count;
        for (int channel = 0; channel < channels; channel++)
            output[index * channels + channel] = (uint8_t)((sums[channel] + boxes[index].weight / 2) / boxes[index].weight);
    }
done:
    free(samples);
    free(colors);
    PyBuffer_Release(&source);
    return result;
}

typedef struct {
    uint32_t color;
    int index;
} OGColorMatch;

enum { OG_COLOR_MATCHES = 8192 };

static int og_nearest_color(const uint8_t *palette, int channels, int entries, const int *pixel, OGColorMatch *matches)
{
    uint32_t color = (uint32_t)pixel[0] | (uint32_t)pixel[1] << 8 | (uint32_t)pixel[2] << 16 | (channels == 4 ? (uint32_t)pixel[3] << 24 : 0);
    OGColorMatch *match = &matches[(color * 2654435761u) >> 19];
    if (match->index >= 0 && match->color == color)
        return match->index;
    int best = 0, distance = INT_MAX;
    for (int index = 0; index < entries && distance > 0; index++)
    {
        int sum = 0;
        for (int channel = 0; channel < channels; channel++)
        {
            int delta = pixel[channel] - palette[index * channels + channel];
            sum += delta * delta;
        }
        if (sum < distance)
        {
            distance = sum;
            best = index;
        }
    }
    match->color = color;
    match->index = best;
    return best;
}

static PyObject *og_py_map_palette(PyObject *self, PyObject *arguments)
{
    Py_buffer source, palette;
    int channels, width, height, dither;
    if (!PyArg_ParseTuple(arguments, "y*iiiy*p", &source, &channels, &width, &height, &palette, &dither))
        return NULL;
    PyObject *result = NULL;
    OGColorMatch *matches = NULL;
    int *errors = NULL;
    if (!og_check_size(width, height, channels) || !og_check_buffer(&source, (Py_ssize_t)width * height * channels))
        goto done;
    int entries = (int)(palette.len / channels);
    if (channels < 3 || entries < 1 || entries > 256)
    {
        PyErr_SetString(PyExc_ValueError, "bad palette");
        goto done;
    }
    matches = malloc(sizeof(OGColorMatch) * OG_COLOR_MATCHES);
    errors = calloc((size_t)(width + 2) * 2 * 4, sizeof(int));
    result = PyByteArray_FromStringAndSize(NULL, (Py_ssize_t)width * height);
    if (matches == NULL || errors == NULL || result == NULL)
    {
        Py_CLEAR(result);
        PyErr_NoMemory();
        goto done;
    }
    for (int index = 0; index < OG_COLOR_MATCHES; index++)
        matches[index].index = -1;
    const uint8_t *input = source.buf, *entries_data = palette.buf;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    Py_BEGIN_ALLOW_THREADS
    for (int y = 0; y < height; y++)
    {
        int *current = errors + (y & 1) * (width + 2) * 4, *next = errors + (1 - (y & 1)) * (width + 2) * 4;
        memset(next, 0, sizeof(int) * (size_t)(width + 2) * 4);
        for (int x = 0; x < width; x++, input += channels)
        {
            int pixel[4] = {0};
            for (int channel = 0; channel < channels; channel++)
                pixel[channel] = dither ? og_clip(input[channel] + current[(x + 1) * 4 + channel] / 16) : input[channel];
            int index = og_nearest_color(entries_data, channels, entries, pixel, matches);
            output[(size_t)y * width + x] = (uint8_t)index;
            if (!dither)
                continue;
            for (int channel = 0; channel < channels; channel++)
            {
                int error = pixel[channel] - entries_data[index * channels + channel];
                current[(x + 2) * 4 + channel] += error * 7;
                next[x * 4 + channel] += error * 3;
                next[(x + 1) * 4 + channel] += error * 5;
                next[(x + 2) * 4 + channel] += error;
            }
        }
    }
    Py_END_ALLOW_THREADS
done:
    free(matches);
    free(errors);
    PyBuffer_Release(&source);
    PyBuffer_Release(&palette);
    return result;
}

static PyObject *og_py_apply_palette(PyObject *self, PyObject *arguments)
{
    Py_buffer source, palette;
    int channels;
    if (!PyArg_ParseTuple(arguments, "y*y*i", &source, &palette, &channels))
        return NULL;
    PyObject *result = NULL;
    if (channels < 1 || channels > 4)
        PyErr_SetString(PyExc_ValueError, "bad palette");
    else
        result = PyByteArray_FromStringAndSize(NULL, source.len * channels);
    if (result != NULL)
    {
        const uint8_t *input = source.buf, *entries = palette.buf;
        uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
        for (Py_ssize_t index = 0; index < source.len; index++, output += channels)
        {
            Py_ssize_t position = (Py_ssize_t)input[index] * channels;
            if (position + channels <= palette.len)
                memcpy(output, entries + position, (size_t)channels);
            else
                memset(output, 0, (size_t)channels);
        }
    }
    PyBuffer_Release(&source);
    PyBuffer_Release(&palette);
    return result;
}

typedef struct {
    uint8_t *pixels;
    int channels;
    int width;
    int height;
    const uint8_t *ink;
    int alpha;
} OGSurface;

static void og_span(const OGSurface *surface, int y, int first, int last)
{
    if (y < 0 || y >= surface->height)
        return;
    if (first < 0)
        first = 0;
    if (last >= surface->width)
        last = surface->width - 1;
    uint8_t *pixel = surface->pixels + ((size_t)y * surface->width + first) * surface->channels;
    for (int x = first; x <= last; x++, pixel += surface->channels)
    {
        if (surface->alpha == 255)
            memcpy(pixel, surface->ink, (size_t)surface->channels);
        else
            for (int channel = 0; channel < surface->channels; channel++)
                pixel[channel] = og_mix(pixel[channel], surface->ink[channel], surface->alpha);
    }
}

static int og_surface_parse(OGSurface *surface, Py_buffer *target, Py_buffer *ink)
{
    if (!og_check_size(surface->width, surface->height, surface->channels) || !og_check_buffer(target, (Py_ssize_t)surface->width * surface->height * surface->channels) || !og_check_buffer(ink, surface->channels))
        return 0;
    if (surface->alpha < 0 || surface->alpha > 255)
    {
        PyErr_SetString(PyExc_ValueError, "bad alpha");
        return 0;
    }
    surface->pixels = target->buf;
    surface->ink = ink->buf;
    return 1;
}

static int og_compare_float(const void *left, const void *right)
{
    float a = *(const float *)left, b = *(const float *)right;
    return a < b ? -1 : a > b;
}

static PyObject *og_py_polygon(PyObject *self, PyObject *arguments)
{
    Py_buffer target, ink, points;
    OGSurface surface;
    if (!PyArg_ParseTuple(arguments, "w*iiiy*iy*", &target, &surface.channels, &surface.width, &surface.height, &ink, &surface.alpha, &points))
        return NULL;
    PyObject *result = NULL;
    float *crossings = NULL;
    if (!og_surface_parse(&surface, &target, &ink))
        goto done;
    int count = (int)(points.len / (Py_ssize_t)(2 * sizeof(float)));
    const float *vertices = points.buf;
    crossings = malloc(sizeof(float) * (size_t)(count * 2 + 2));
    if (crossings == NULL)
    {
        PyErr_NoMemory();
        goto done;
    }
    float top = INFINITY, bottom = -INFINITY;
    for (int index = 0; index < count; index++)
    {
        float y = vertices[index * 2 + 1];
        if (y < top)
            top = y;
        if (y > bottom)
            bottom = y;
    }
    int first = top > 0.0f ? (int)ceilf(top - 0.5f) : 0, last = bottom < surface.height - 1 ? (int)floorf(bottom + 0.5f) : surface.height - 1;
    for (int y = first; count > 1 && y <= last; y++)
    {
        int used = 0;
        float line = y < top ? top : (y > bottom ? bottom : (float)y);
        float flat_first = INFINITY, flat_last = -INFINITY;
        for (int index = 0; index < count; index++)
        {
            const float *start = vertices + index * 2, *end = vertices + ((index + 1) % count) * 2;
            float low = start[1] < end[1] ? start[1] : end[1], high = start[1] < end[1] ? end[1] : start[1];
            if (low == high)
            {
                if (fabsf(low - line) < 0.5f)
                {
                    flat_first = fminf(flat_first, fminf(start[0], end[0]));
                    flat_last = fmaxf(flat_last, fmaxf(start[0], end[0]));
                }
                continue;
            }
            if (line < low || line > high || (line == high && line != bottom))
                continue;
            crossings[used++] = start[0] + (line - start[1]) * (end[0] - start[0]) / (end[1] - start[1]);
        }
        qsort(crossings, (size_t)used, sizeof(float), og_compare_float);
        int previous = INT_MIN;
        for (int index = 0; index + 1 < used; index += 2)
        {
            int left = (int)ceilf(crossings[index] - 0.5f), right = (int)floorf(crossings[index + 1] + 0.5f);
            if (left <= previous)
                left = previous + 1;
            if (left <= right)
            {
                og_span(&surface, y, left, right);
                previous = right;
            }
        }
        if (used == 0 && flat_first <= flat_last)
            og_span(&surface, y, (int)ceilf(flat_first - 0.5f), (int)floorf(flat_last + 0.5f));
    }
    result = Py_None;
    Py_INCREF(result);
done:
    free(crossings);
    PyBuffer_Release(&target);
    PyBuffer_Release(&ink);
    PyBuffer_Release(&points);
    return result;
}

static PyObject *og_py_line(PyObject *self, PyObject *arguments)
{
    Py_buffer target, ink;
    OGSurface surface;
    int x0, y0, x1, y1;
    if (!PyArg_ParseTuple(arguments, "w*iiiy*iiiii", &target, &surface.channels, &surface.width, &surface.height, &ink, &surface.alpha, &x0, &y0, &x1, &y1))
        return NULL;
    PyObject *result = NULL;
    if (!og_surface_parse(&surface, &target, &ink))
        goto done;
    if (labs((long)x0) > 1000000 || labs((long)y0) > 1000000 || labs((long)x1) > 1000000 || labs((long)y1) > 1000000)
    {
        PyErr_SetString(PyExc_ValueError, "line coordinates are out of range");
        goto done;
    }
    int dx = abs(x1 - x0), dy = -abs(y1 - y0), step_x = x0 < x1 ? 1 : -1, step_y = y0 < y1 ? 1 : -1, error = dx + dy;
    for (;;)
    {
        if (x0 >= 0 && x0 < surface.width)
            og_span(&surface, y0, x0, x0);
        if (x0 == x1 && y0 == y1)
            break;
        int doubled = error * 2;
        if (doubled >= dy)
        {
            error += dy;
            x0 += step_x;
        }
        if (doubled <= dx)
        {
            error += dx;
            y0 += step_y;
        }
    }
    result = Py_None;
    Py_INCREF(result);
done:
    PyBuffer_Release(&target);
    PyBuffer_Release(&ink);
    return result;
}

static int og_in_sector(double x, double y, double start, double sweep)
{
    double angle = atan2(y, x) * 180.0 / M_PI - start;
    angle -= floor(angle / 360.0) * 360.0;
    return angle <= sweep;
}

static PyObject *og_py_ellipse(PyObject *self, PyObject *arguments)
{
    Py_buffer target, ink;
    OGSurface surface;
    double x0, y0, x1, y1, width, start, end;
    int kind;
    if (!PyArg_ParseTuple(arguments, "w*iiiy*i(dddd)dddi", &target, &surface.channels, &surface.width, &surface.height, &ink, &surface.alpha, &x0, &y0, &x1, &y1, &width, &start, &end, &kind))
        return NULL;
    PyObject *result = NULL;
    if (!og_surface_parse(&surface, &target, &ink))
        goto done;
    double center_x = (x0 + x1) / 2.0, center_y = (y0 + y1) / 2.0, radius_x = (x1 - x0 + 1.0) / 2.0, radius_y = (y1 - y0 + 1.0) / 2.0;
    double inner_x = width > 0.0 ? radius_x - width : 0.0, inner_y = width > 0.0 ? radius_y - width : 0.0;
    int hollow = width > 0.0 && inner_x > 0.0 && inner_y > 0.0;
    double sweep = end - start;
    if (kind != OG_ELLIPSE_FULL)
    {
        if (sweep >= 360.0)
            sweep = 360.0;
        else
            sweep -= floor(sweep / 360.0) * 360.0;
    }
    double radians_start = start * M_PI / 180.0, radians_end = (start + sweep) * M_PI / 180.0;
    double chord_x0 = cos(radians_start) * radius_x, chord_y0 = sin(radians_start) * radius_y;
    double chord_x1 = cos(radians_end) * radius_x, chord_y1 = sin(radians_end) * radius_y;
    Py_BEGIN_ALLOW_THREADS
    int first_row = y0 > 0.0 ? (int)floor(y0) : 0, last_row = y1 < surface.height - 1 ? (int)ceil(y1) : surface.height - 1;
    int first_column = x0 > 0.0 ? (int)floor(x0) : 0, last_column = x1 < surface.width - 1 ? (int)ceil(x1) : surface.width - 1;
    for (int row = first_row; row <= last_row && radius_x > 0.0 && radius_y > 0.0; row++)
    {
        int run = -1;
        for (int column = first_column; column <= last_column + 1; column++)
        {
            int inside = 0;
            if (column <= last_column)
            {
                double x = column - center_x, y = row - center_y;
                double nx = x / radius_x, ny = y / radius_y;
                inside = nx * nx + ny * ny <= 1.0;
                if (inside && hollow)
                {
                    double ix = x / inner_x, iy = y / inner_y;
                    inside = ix * ix + iy * iy > 1.0;
                }
                if (inside && kind == OG_ELLIPSE_CHORD)
                    inside = sweep >= 360.0 || (chord_x1 - chord_x0) * (y - chord_y0) - (chord_y1 - chord_y0) * (x - chord_x0) <= 0.0;
                else if (inside && kind != OG_ELLIPSE_FULL)
                    inside = sweep >= 360.0 || og_in_sector(nx, ny, start, sweep);
            }
            if (inside && run < 0)
                run = column;
            else if (!inside && run >= 0)
            {
                og_span(&surface, row, run, column - 1);
                run = -1;
            }
        }
    }
    Py_END_ALLOW_THREADS
    result = Py_None;
    Py_INCREF(result);
done:
    PyBuffer_Release(&target);
    PyBuffer_Release(&ink);
    return result;
}

static PyObject *og_py_flood_fill(PyObject *self, PyObject *arguments)
{
    Py_buffer target, ink, border;
    int channels, width, height, x, y, threshold;
    if (!PyArg_ParseTuple(arguments, "w*iiiiiy*z*i", &target, &channels, &width, &height, &x, &y, &ink, &border, &threshold))
        return NULL;
    PyObject *result = NULL;
    int *queue = NULL;
    uint8_t *visited = NULL;
    if (!og_check_size(width, height, channels) || !og_check_buffer(&target, (Py_ssize_t)width * height * channels) || !og_check_buffer(&ink, channels) || (border.buf != NULL && !og_check_buffer(&border, channels)))
        goto done;
    if (x >= 0 && y >= 0 && x < width && y < height)
    {
        size_t total = (size_t)width * height;
        queue = malloc(sizeof(int) * total);
        visited = calloc(total, 1);
        if (queue == NULL || visited == NULL)
        {
            PyErr_NoMemory();
            goto done;
        }
        uint8_t *pixels = target.buf, background[4];
        memcpy(background, pixels + ((size_t)y * width + x) * channels, (size_t)channels);
        size_t head = 0, tail = 0;
        queue[tail++] = y * width + x;
        visited[queue[0]] = 1;
        while (head < tail)
        {
            int position = queue[head++], column = position % width, row = position / width;
            memcpy(pixels + (size_t)position * channels, ink.buf, (size_t)channels);
            const int neighbours[4][2] = {{column + 1, row}, {column - 1, row}, {column, row + 1}, {column, row - 1}};
            for (int index = 0; index < 4; index++)
            {
                int nx = neighbours[index][0], ny = neighbours[index][1];
                if (nx < 0 || ny < 0 || nx >= width || ny >= height || visited[ny * width + nx])
                    continue;
                const uint8_t *pixel = pixels + ((size_t)ny * width + nx) * channels;
                int accepted;
                if (border.buf != NULL)
                    accepted = memcmp(pixel, border.buf, (size_t)channels) != 0 && memcmp(pixel, ink.buf, (size_t)channels) != 0;
                else
                {
                    int difference = 0;
                    for (int channel = 0; channel < channels; channel++)
                        difference += abs((int)pixel[channel] - (int)background[channel]);
                    accepted = difference <= threshold;
                }
                if (accepted)
                {
                    visited[ny * width + nx] = 1;
                    queue[tail++] = ny * width + nx;
                }
            }
        }
    }
    result = Py_None;
    Py_INCREF(result);
done:
    free(queue);
    free(visited);
    PyBuffer_Release(&target);
    PyBuffer_Release(&ink);
    if (border.obj != NULL)
        PyBuffer_Release(&border);
    return result;
}

static PyObject *og_py_png_filter(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int channels, width, height;
    if (!PyArg_ParseTuple(arguments, "y*iii", &source, &channels, &width, &height))
        return NULL;
    PyObject *result = NULL;
    uint8_t *candidates = NULL;
    if (!og_check_size(width, height, channels) || !og_check_buffer(&source, (Py_ssize_t)width * height * channels))
        goto done;
    size_t stride = (size_t)width * channels;
    result = PyByteArray_FromStringAndSize(NULL, (Py_ssize_t)(stride + 1) * height);
    candidates = malloc(stride * 5 + 1);
    if (result == NULL || candidates == NULL)
    {
        Py_CLEAR(result);
        PyErr_NoMemory();
        goto done;
    }
    const uint8_t *input = source.buf;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    Py_BEGIN_ALLOW_THREADS
    for (int y = 0; y < height; y++, output += stride + 1)
    {
        const uint8_t *line = input + (size_t)y * stride, *above = y > 0 ? line - stride : NULL;
        unsigned long best = ULONG_MAX;
        for (int filter = 0; filter < 5; filter++)
        {
            uint8_t *candidate = candidates + (size_t)filter * stride;
            unsigned long cost = 0;
            for (size_t x = 0; x < stride; x++)
            {
                int left = x >= (size_t)channels ? line[x - channels] : 0, up = above != NULL ? above[x] : 0;
                int corner = above != NULL && x >= (size_t)channels ? above[x - channels] : 0, predicted = 0;
                if (filter == 1)
                    predicted = left;
                else if (filter == 2)
                    predicted = up;
                else if (filter == 3)
                    predicted = (left + up) / 2;
                else if (filter == 4)
                {
                    int estimate = left + up - corner, a = abs(estimate - left), b = abs(estimate - up), c = abs(estimate - corner);
                    predicted = a <= b && a <= c ? left : (b <= c ? up : corner);
                }
                candidate[x] = (uint8_t)(line[x] - predicted);
                cost += (unsigned long)abs((int8_t)candidate[x]);
            }
            if (cost < best)
            {
                best = cost;
                output[0] = (uint8_t)filter;
            }
        }
        memcpy(output + 1, candidates + (size_t)output[0] * stride, stride);
    }
    Py_END_ALLOW_THREADS
done:
    free(candidates);
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_png_unfilter(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int step, height;
    Py_ssize_t stride;
    if (!PyArg_ParseTuple(arguments, "y*nii", &source, &stride, &height, &step))
        return NULL;
    PyObject *result = NULL;
    if (stride < 1 || height < 1 || step < 1 || step > 8 || stride > OG_IMAGING_MAX_PIXELS || (stride + 1) > PY_SSIZE_T_MAX / height || source.len < (stride + 1) * height)
    {
        PyErr_SetString(PyExc_ValueError, "bad PNG scanlines");
        goto done;
    }
    result = PyByteArray_FromStringAndSize(NULL, stride * height);
    if (result == NULL)
        goto done;
    const uint8_t *input = source.buf;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    int valid = 1;
    Py_BEGIN_ALLOW_THREADS
    for (int y = 0; y < height && valid; y++, input += stride + 1, output += stride)
    {
        int filter = input[0];
        const uint8_t *line = input + 1, *above = y > 0 ? output - stride : NULL;
        valid = filter <= 4;
        for (Py_ssize_t x = 0; x < stride && valid; x++)
        {
            int left = x >= step ? output[x - step] : 0, up = above != NULL ? above[x] : 0;
            int corner = above != NULL && x >= step ? above[x - step] : 0, predicted = 0;
            if (filter == 1)
                predicted = left;
            else if (filter == 2)
                predicted = up;
            else if (filter == 3)
                predicted = (left + up) / 2;
            else if (filter == 4)
            {
                int estimate = left + up - corner, a = abs(estimate - left), b = abs(estimate - up), c = abs(estimate - corner);
                predicted = a <= b && a <= c ? left : (b <= c ? up : corner);
            }
            output[x] = (uint8_t)(line[x] + predicted);
        }
    }
    Py_END_ALLOW_THREADS
    if (!valid)
    {
        Py_CLEAR(result);
        PyErr_SetString(PyExc_ValueError, "bad PNG filter");
    }
done:
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_unsharp(PyObject *self, PyObject *arguments)
{
    Py_buffer source, blurred;
    int percent, threshold;
    if (!PyArg_ParseTuple(arguments, "y*y*ii", &source, &blurred, &percent, &threshold))
        return NULL;
    PyObject *result = NULL;
    if (source.len != blurred.len)
        PyErr_SetString(PyExc_ValueError, "images do not match");
    else
        result = PyByteArray_FromStringAndSize(source.buf, source.len);
    if (result != NULL)
    {
        const uint8_t *input = source.buf, *soft = blurred.buf;
        uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
        for (Py_ssize_t index = 0; index < source.len; index++)
        {
            int difference = (int)input[index] - (int)soft[index];
            if (abs(difference) > threshold)
                output[index] = og_clip((int)(input[index] + (long long)difference * percent / 100));
        }
    }
    PyBuffer_Release(&source);
    PyBuffer_Release(&blurred);
    return result;
}

typedef struct {
    uint8_t *data;
    size_t used;
    uint32_t bits;
    int pending;
} OGBitWriter;

static void og_put_code(OGBitWriter *writer, uint32_t code, int size)
{
    writer->bits |= code << writer->pending;
    writer->pending += size;
    while (writer->pending >= 8)
    {
        writer->data[writer->used++] = (uint8_t)writer->bits;
        writer->bits >>= 8;
        writer->pending -= 8;
    }
}

static PyObject *og_py_lzw_encode(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int minimum;
    if (!PyArg_ParseTuple(arguments, "y*i", &source, &minimum))
        return NULL;
    PyObject *result = NULL;
    int16_t *children = NULL;
    OGBitWriter writer = {0};
    if (minimum < 2 || minimum > 8)
    {
        PyErr_SetString(PyExc_ValueError, "bad code size");
        goto done;
    }
    children = malloc(sizeof(int16_t) * 4096 * 256);
    writer.data = malloc((size_t)source.len * 2 + 64);
    if (children == NULL || writer.data == NULL)
    {
        PyErr_NoMemory();
        goto done;
    }
    const uint8_t *input = source.buf;
    int clear = 1 << minimum, next = clear + 2, size = minimum + 1, current = -1;
    memset(children, 0xff, sizeof(int16_t) * 4096 * 256);
    og_put_code(&writer, (uint32_t)clear, size);
    for (Py_ssize_t index = 0; index < source.len; index++)
    {
        int symbol = input[index] & (clear - 1);
        if (current < 0)
        {
            current = symbol;
            continue;
        }
        int16_t *child = &children[current * 256 + symbol];
        if (*child >= 0)
        {
            current = *child;
            continue;
        }
        og_put_code(&writer, (uint32_t)current, size);
        if (next < 4096)
        {
            if (next == 1 << size)
                size++;
            *child = (int16_t)next++;
        }
        else
        {
            og_put_code(&writer, (uint32_t)clear, size);
            memset(children, 0xff, sizeof(int16_t) * 4096 * 256);
            next = clear + 2;
            size = minimum + 1;
        }
        current = symbol;
    }
    if (current >= 0)
    {
        og_put_code(&writer, (uint32_t)current, size);
        if (next == 1 << size && size < 12)
            size++;
    }
    og_put_code(&writer, (uint32_t)clear + 1, size);
    if (writer.pending > 0)
        og_put_code(&writer, 0, 8 - writer.pending);
    result = PyBytes_FromStringAndSize((const char *)writer.data, (Py_ssize_t)writer.used);
done:
    free(children);
    free(writer.data);
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_lzw_decode(PyObject *self, PyObject *arguments)
{
    Py_buffer source;
    int minimum;
    Py_ssize_t length;
    if (!PyArg_ParseTuple(arguments, "y*in", &source, &minimum, &length))
        return NULL;
    PyObject *result = NULL;
    if (minimum < 1 || minimum > 8 || length < 0 || length > OG_IMAGING_MAX_PIXELS)
    {
        PyErr_SetString(PyExc_ValueError, "bad code size");
        goto done;
    }
    result = PyByteArray_FromStringAndSize(NULL, length);
    if (result == NULL)
        goto done;
    uint8_t *output = (uint8_t *)PyByteArray_AS_STRING(result);
    memset(output, 0, (size_t)length);
    const uint8_t *input = source.buf;
    static const int table_size = 4096;
    int16_t prefix[4096];
    uint8_t suffix[4096], stack[4097];
    int clear = 1 << minimum, end = clear + 1, next = clear + 2, size = minimum + 1, previous = -1, pending = 0;
    uint8_t first = 0;
    uint32_t bits = 0;
    Py_ssize_t position = 0, written = 0;
    for (int index = 0; index < clear; index++)
    {
        prefix[index] = -1;
        suffix[index] = (uint8_t)index;
    }
    while (written < length)
    {
        while (pending < size && position < source.len)
        {
            bits |= (uint32_t)input[position++] << pending;
            pending += 8;
        }
        if (pending < size)
            break;
        int code = (int)(bits & ((1u << size) - 1));
        bits >>= size;
        pending -= size;
        if (code == end)
            break;
        if (code == clear)
        {
            next = clear + 2;
            size = minimum + 1;
            previous = -1;
            continue;
        }
        if (code > next || (code == next && previous < 0) || (previous < 0 && code >= clear))
            break;
        int depth = 0, walk = code;
        if (code == next)
        {
            stack[depth++] = first;
            walk = previous;
        }
        while (walk >= clear && depth < table_size)
        {
            stack[depth++] = suffix[walk];
            walk = prefix[walk];
        }
        first = suffix[walk];
        stack[depth++] = first;
        if (previous >= 0 && next < table_size)
        {
            prefix[next] = (int16_t)previous;
            suffix[next++] = first;
            if (next == 1 << size && size < 12)
                size++;
        }
        while (depth > 0 && written < length)
            output[written++] = stack[--depth];
        previous = code;
    }
done:
    PyBuffer_Release(&source);
    return result;
}

static PyMethodDef og_methods[] = {
    {"resample", og_py_resample, METH_VARARGS, NULL},
    {"blur", og_py_blur, METH_VARARGS, NULL},
    {"convolve", og_py_convolve, METH_VARARGS, NULL},
    {"rank", og_py_rank, METH_VARARGS, NULL},
    {"paste", og_py_paste, METH_VARARGS, NULL},
    {"alpha_composite", og_py_alpha_composite, METH_VARARGS, NULL},
    {"blend", og_py_blend, METH_VARARGS, NULL},
    {"chop", og_py_chop, METH_VARARGS, NULL},
    {"luma", og_py_luma, METH_VARARGS, NULL},
    {"alpha_scale", og_py_alpha_scale, METH_VARARGS, NULL},
    {"color_space", og_py_color_space, METH_VARARGS, NULL},
    {"transform", og_py_transform, METH_VARARGS, NULL},
    {"histogram", og_py_histogram, METH_VARARGS, NULL},
    {"build_palette", og_py_build_palette, METH_VARARGS, NULL},
    {"map_palette", og_py_map_palette, METH_VARARGS, NULL},
    {"apply_palette", og_py_apply_palette, METH_VARARGS, NULL},
    {"polygon", og_py_polygon, METH_VARARGS, NULL},
    {"line", og_py_line, METH_VARARGS, NULL},
    {"ellipse", og_py_ellipse, METH_VARARGS, NULL},
    {"flood_fill", og_py_flood_fill, METH_VARARGS, NULL},
    {"png_filter", og_py_png_filter, METH_VARARGS, NULL},
    {"png_unfilter", og_py_png_unfilter, METH_VARARGS, NULL},
    {"unsharp", og_py_unsharp, METH_VARARGS, NULL},
    {"lzw_encode", og_py_lzw_encode, METH_VARARGS, NULL},
    {"lzw_decode", og_py_lzw_decode, METH_VARARGS, NULL},
    {NULL, NULL, 0, NULL},
};

static struct PyModuleDef og_module = {
    PyModuleDef_HEAD_INIT, "_onegram_imaging", NULL, -1, og_methods, NULL, NULL, NULL, NULL,
};

PyObject *OGImagingModuleInit(void)
{
    PyObject *module = PyModule_Create(&og_module);
    if (module == NULL)
        return NULL;
    static const struct {
        const char *name;
        int value;
    } constants[] = {
        {"NEAREST", OG_FILTER_NEAREST},
        {"LANCZOS", OG_FILTER_LANCZOS},
        {"BILINEAR", OG_FILTER_BILINEAR},
        {"BICUBIC", OG_FILTER_BICUBIC},
        {"BOX", OG_FILTER_BOX},
        {"HAMMING", OG_FILTER_HAMMING},
        {"MULTIPLY", OG_CHOP_MULTIPLY},
        {"SCREEN", OG_CHOP_SCREEN},
        {"DIFFERENCE", OG_CHOP_DIFFERENCE},
        {"LIGHTER", OG_CHOP_LIGHTER},
        {"DARKER", OG_CHOP_DARKER},
        {"ADD", OG_CHOP_ADD},
        {"SUBTRACT", OG_CHOP_SUBTRACT},
        {"ADD_MODULO", OG_CHOP_ADD_MODULO},
        {"SUBTRACT_MODULO", OG_CHOP_SUBTRACT_MODULO},
        {"OVERLAY", OG_CHOP_OVERLAY},
        {"SOFT_LIGHT", OG_CHOP_SOFT_LIGHT},
        {"HARD_LIGHT", OG_CHOP_HARD_LIGHT},
        {"ELLIPSE_FULL", OG_ELLIPSE_FULL},
        {"ELLIPSE_ARC", OG_ELLIPSE_ARC},
        {"ELLIPSE_CHORD", OG_ELLIPSE_CHORD},
        {"ELLIPSE_PIESLICE", OG_ELLIPSE_PIESLICE},
    };
    for (size_t index = 0; index < sizeof(constants) / sizeof(constants[0]); index++)
    {
        if (PyModule_AddIntConstant(module, constants[index].name, constants[index].value) != 0)
        {
            Py_DECREF(module);
            return NULL;
        }
    }
    return module;
}

#ifdef OG_IMAGING_HOST
PyMODINIT_FUNC PyInit__onegram_imaging(void)
{
    return OGImagingModuleInit();
}
#endif
