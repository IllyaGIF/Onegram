#define PY_SSIZE_T_CLEAN
#include "OGGraphicsPipeline.h"

#include <float.h>
#include <limits.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#pragma STDC FP_CONTRACT OFF

enum {
    OG_FORMAT_RGBA8888 = 0,
    OG_FORMAT_A8 = 1,
    OG_FORMAT_RGB565 = 2,
    OG_FORMAT_ARGB4444 = 3,
    OG_FORMAT_RGBAF16 = 4,
    OG_FORMAT_RGBA1010102 = 5,
    OG_FORMAT_COUNT = 6
};

enum {
    OG_MODE_CLEAR,
    OG_MODE_SRC,
    OG_MODE_DST,
    OG_MODE_SRC_OVER,
    OG_MODE_DST_OVER,
    OG_MODE_SRC_IN,
    OG_MODE_DST_IN,
    OG_MODE_SRC_OUT,
    OG_MODE_DST_OUT,
    OG_MODE_SRC_ATOP,
    OG_MODE_DST_ATOP,
    OG_MODE_XOR,
    OG_MODE_PLUS,
    OG_MODE_MODULATE,
    OG_MODE_SCREEN,
    OG_MODE_OVERLAY,
    OG_MODE_DARKEN,
    OG_MODE_LIGHTEN,
    OG_MODE_COLOR_DODGE,
    OG_MODE_COLOR_BURN,
    OG_MODE_HARD_LIGHT,
    OG_MODE_SOFT_LIGHT,
    OG_MODE_DIFFERENCE,
    OG_MODE_EXCLUSION,
    OG_MODE_MULTIPLY,
    OG_MODE_HUE,
    OG_MODE_SATURATION,
    OG_MODE_COLOR,
    OG_MODE_LUMINOSITY,
    OG_MODE_COUNT
};

enum { OG_TILE_CLAMP, OG_TILE_REPEAT, OG_TILE_MIRROR, OG_TILE_DECAL, OG_TILE_COUNT };
enum { OG_FILL_WINDING, OG_FILL_EVEN_ODD, OG_FILL_INVERSE_WINDING, OG_FILL_INVERSE_EVEN_ODD, OG_FILL_COUNT };
enum {
    OG_MASK_DIFFERENCE,
    OG_MASK_INTERSECT,
    OG_MASK_UNION,
    OG_MASK_XOR,
    OG_MASK_REVERSE_DIFFERENCE,
    OG_MASK_REPLACE,
    OG_MASK_COUNT
};
enum { OG_BLUR_NORMAL, OG_BLUR_SOLID, OG_BLUR_OUTER, OG_BLUR_INNER, OG_BLUR_COUNT };

typedef struct {
    float r, g, b, a;
} OGColor;

static uint16_t og_recip_estimates[256];
static uint16_t og_rsqrt_estimates[384];

static inline float og_from_bits(uint32_t bits)
{
    float value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

static inline uint32_t og_to_bits(float value)
{
    uint32_t bits;
    memcpy(&bits, &value, sizeof bits);
    return bits;
}

static inline float og_min(float a, float b)
{
    if (a != a) {
        return a;
    }
    if (b != b) {
        return b;
    }
    return a < b ? a : b;
}

static inline float og_max(float a, float b)
{
    if (a != a) {
        return a;
    }
    if (b != b) {
        return b;
    }
    return a > b ? a : b;
}

static inline float og_tmin(float a, float b)
{
    return a < b ? a : b;
}

static inline float og_tmax(float a, float b)
{
    return b < a ? a : b;
}

static inline float og_pin(float value, float low, float high)
{
    return og_tmax(og_tmin(value, high), low);
}

static inline float og_abs(float value)
{
    return og_from_bits(og_to_bits(value) & 0x7fffffffu);
}

static inline float og_fract(float value)
{
    return value - floorf(value);
}

static inline float og_mad(float f, float m, float a)
{
#pragma STDC FP_CONTRACT ON
    return f * m + a;
}

static inline float og_inv(float value)
{
    return 1.0f - value;
}

static inline float og_two(float value)
{
    return value + value;
}

static inline float og_clamp01(float value)
{
    return og_min(og_max(0.0f, value), 1.0f);
}

static inline int og_nearly_zero(float value, float tolerance)
{
    return fabsf(value) <= tolerance;
}

static inline int og_nearly_equal(float a, float b, float tolerance)
{
    return fabsf(a - b) <= tolerance;
}

static inline int32_t og_trunc(float value)
{
    if (value != value) {
        return 0;
    }
    if (value >= 2147483648.0f) {
        return INT32_MAX;
    }
    if (value <= -2147483648.0f) {
        return INT32_MIN;
    }
    return (int32_t)value;
}

static inline uint32_t og_round(float value)
{
    if (!(value > 0.0f)) {
        return 0;
    }
    if (value >= 4294967296.0f) {
        return UINT32_MAX;
    }
    return (uint32_t)rintf(value);
}

static inline uint32_t og_to_unorm(float value, float scale, float bias)
{
    return og_round(og_min(og_max(0.0f, value), bias) * scale);
}

static inline float og_from_byte(uint32_t value)
{
    return (float)value * (1.0f / 255.0f);
}

static inline int og_mul_div_255_round(int a, int b)
{
    unsigned product = (unsigned)(a * b) + 128u;
    return (int)((product + (product >> 8)) >> 8);
}

static inline float og_point_length(float dx, float dy)
{
    float squared = dx * dx + dy * dy;
    if (isfinite(squared)) {
        return sqrtf(squared);
    }
    return (float)sqrt((double)dx * dx + (double)dy * dy);
}

static int32_t og_saturate_float_to_int(float value)
{
    value = og_tmin(value, 2147483520.0f);
    value = og_tmax(value, -2147483520.0f);
    return (int32_t)value;
}

static int32_t og_saturate_double_to_int(double value)
{
    value = value < (double)INT32_MAX ? value : (double)INT32_MAX;
    value = (double)INT32_MIN < value ? value : (double)INT32_MIN;
    return (int32_t)value;
}

static void og_init_estimates(void)
{
    for (int scaled = 256; scaled < 512; scaled++) {
        int doubled = scaled * 2 + 1;
        int quotient = (1 << 19) / doubled;
        og_recip_estimates[scaled - 256] = (uint16_t)((quotient + 1) / 2);
    }
    for (int scaled = 128; scaled < 512; scaled++) {
        int64_t operand;
        if (scaled < 256) {
            operand = scaled * 2 + 1;
        } else {
            operand = ((int64_t)(scaled >> 1) << 1);
            operand = (operand + 1) * 2;
        }
        int64_t estimate = 512;
        while (operand * (estimate + 1) * (estimate + 1) < ((int64_t)1 << 28)) {
            estimate += 1;
        }
        og_rsqrt_estimates[scaled - 128] = (uint16_t)((estimate + 1) / 2);
    }
}

static float og_recip_estimate(float value)
{
    const uint64_t fraction_mask = ((uint64_t)1 << 52) - 1;
    uint32_t bits = og_to_bits(value);
    uint32_t sign = bits & 0x80000000u;
    int exponent = (int)((bits >> 23) & 0xffu);
    uint64_t fraction = (uint64_t)(bits & 0x7fffffu) << 29;
    if (exponent == 0xff) {
        if (bits & 0x7fffffu) {
            return og_from_bits(bits | 0x00400000u);
        }
        return og_from_bits(sign);
    }
    if (exponent == 0 && fraction == 0) {
        return og_from_bits(sign | 0x7f800000u);
    }
    if ((bits & 0x7fffffffu) < 0x00200000u) {
        return og_from_bits(sign | 0x7f800000u);
    }
    if (exponent == 0) {
        if ((fraction & ((uint64_t)1 << 51)) == 0) {
            exponent = -1;
            fraction = (fraction << 2) & fraction_mask;
        } else {
            fraction = (fraction << 1) & fraction_mask;
        }
    }
    uint32_t scaled = 256u | (uint32_t)((fraction >> 44) & 0xffu);
    int result_exponent = 253 - exponent;
    uint64_t estimate = og_recip_estimates[scaled - 256];
    fraction = (estimate & 0xffu) << 44;
    if (result_exponent == 0) {
        fraction = ((uint64_t)1 << 51) | (fraction >> 1);
    } else if (result_exponent == -1) {
        fraction = ((uint64_t)1 << 50) | (fraction >> 2);
        result_exponent = 0;
    }
    return og_from_bits(sign | ((uint32_t)result_exponent << 23) | (uint32_t)(fraction >> 29));
}

static float og_rsqrt_estimate(float value)
{
    const uint64_t fraction_mask = ((uint64_t)1 << 52) - 1;
    uint32_t bits = og_to_bits(value);
    int exponent = (int)((bits >> 23) & 0xffu);
    uint64_t fraction = (uint64_t)(bits & 0x7fffffu) << 29;
    if (exponent == 0xff && (bits & 0x7fffffu)) {
        return og_from_bits(bits | 0x00400000u);
    }
    if ((bits & 0x7fffffffu) == 0) {
        return og_from_bits((bits & 0x80000000u) | 0x7f800000u);
    }
    if (bits & 0x80000000u) {
        return og_from_bits(0x7fc00000u);
    }
    if (exponent == 0xff) {
        return 0.0f;
    }
    if (exponent == 0) {
        while ((fraction & ((uint64_t)1 << 51)) == 0) {
            fraction = (fraction << 1) & fraction_mask;
            exponent -= 1;
        }
        fraction = (fraction << 1) & fraction_mask;
    }
    uint32_t scaled;
    if ((exponent & 1) == 0) {
        scaled = 256u | (uint32_t)((fraction >> 44) & 0xffu);
    } else {
        scaled = 128u | (uint32_t)((fraction >> 45) & 0x7fu);
    }
    int result_exponent = (380 - exponent) / 2;
    uint32_t estimate = og_rsqrt_estimates[scaled - 128];
    return og_from_bits(((uint32_t)result_exponent << 23) | ((estimate & 0xffu) << 15));
}

static inline float og_recip_step(float a, float b)
{
    if ((isinf(a) && b == 0.0f) || (a == 0.0f && isinf(b))) {
        return 2.0f;
    }
    {
#pragma STDC FP_CONTRACT ON
        return 2.0f - a * b;
    }
}

static inline float og_rsqrt_step(float a, float b)
{
    if ((isinf(a) && b == 0.0f) || (a == 0.0f && isinf(b))) {
        return 1.5f;
    }
    {
#pragma STDC FP_CONTRACT ON
        return (3.0f - a * b) * 0.5f;
    }
}

static inline float og_rcp(float value)
{
    float estimate = og_recip_estimate(value);
    return og_recip_step(value, estimate) * estimate;
}

static inline float og_rsqrt(float value)
{
    float estimate = og_rsqrt_estimate(value);
    return og_rsqrt_step(value, estimate * estimate) * estimate;
}

static float og_half_to_float(uint16_t half)
{
    uint32_t sign = (uint32_t)(half & 0x8000u) << 16;
    uint32_t exponent = (half >> 10) & 0x1fu;
    uint32_t mantissa = half & 0x3ffu;
    if (exponent == 0) {
        float magnitude = (float)mantissa * (1.0f / 16777216.0f);
        return sign ? -magnitude : magnitude;
    }
    if (exponent == 31) {
        return og_from_bits(sign | 0x7f800000u | (mantissa << 13));
    }
    return og_from_bits(sign | ((exponent + 112u) << 23) | (mantissa << 13));
}

static uint16_t og_float_to_half(float value)
{
    uint32_t bits = og_to_bits(value);
    uint32_t sign = (bits >> 16) & 0x8000u;
    uint32_t magnitude = bits & 0x7fffffffu;
    if (magnitude > 0x7f800000u) {
        return (uint16_t)(sign | 0x7e00u | ((magnitude >> 13) & 0x3ffu));
    }
    if (magnitude >= 0x477ff000u) {
        return (uint16_t)(sign | 0x7c00u);
    }
    if (magnitude < 0x38800000u) {
        uint32_t scaled = (uint32_t)rintf(og_from_bits(magnitude) * 16777216.0f);
        return (uint16_t)(sign | scaled);
    }
    uint32_t mantissa = magnitude & 0x7fffffu;
    uint32_t result = (((magnitude >> 23) - 112u) << 10) | (mantissa >> 13);
    uint32_t remainder = mantissa & 0x1fffu;
    if (remainder > 0x1000u || (remainder == 0x1000u && (result & 1u))) {
        result += 1;
    }
    return (uint16_t)(sign | result);
}

typedef struct {
    float m[9];
} OGMatrix;

enum { OG_MX_SX, OG_MX_KX, OG_MX_TX, OG_MX_KY, OG_MX_SY, OG_MX_TY, OG_MX_P0, OG_MX_P1, OG_MX_P2 };
enum { OG_MATRIX_TRANSLATE = 1, OG_MATRIX_SCALE = 2, OG_MATRIX_AFFINE = 4, OG_MATRIX_PERSPECTIVE = 8 };

static void og_matrix_set(OGMatrix *matrix, float sx, float kx, float tx, float ky, float sy, float ty, float p0, float p1, float p2)
{
    matrix->m[OG_MX_SX] = sx;
    matrix->m[OG_MX_KX] = kx;
    matrix->m[OG_MX_TX] = tx;
    matrix->m[OG_MX_KY] = ky;
    matrix->m[OG_MX_SY] = sy;
    matrix->m[OG_MX_TY] = ty;
    matrix->m[OG_MX_P0] = p0;
    matrix->m[OG_MX_P1] = p1;
    matrix->m[OG_MX_P2] = p2;
}

static void og_matrix_identity(OGMatrix *matrix)
{
    og_matrix_set(matrix, 1, 0, 0, 0, 1, 0, 0, 0, 1);
}

static unsigned og_matrix_type(const OGMatrix *matrix)
{
    const float *m = matrix->m;
    if (m[OG_MX_P0] != 0 || m[OG_MX_P1] != 0 || m[OG_MX_P2] != 1) {
        return OG_MATRIX_TRANSLATE | OG_MATRIX_SCALE | OG_MATRIX_AFFINE | OG_MATRIX_PERSPECTIVE;
    }
    unsigned mask = 0;
    if (m[OG_MX_TX] != 0 || m[OG_MX_TY] != 0) {
        mask |= OG_MATRIX_TRANSLATE;
    }
    if (m[OG_MX_KX] != 0 || m[OG_MX_KY] != 0) {
        mask |= OG_MATRIX_AFFINE | OG_MATRIX_SCALE;
    } else if (m[OG_MX_SX] != 1 || m[OG_MX_SY] != 1) {
        mask |= OG_MATRIX_SCALE;
    }
    return mask;
}

static inline float og_muladdmul(float a, float b, float c, float d)
{
    return (float)((double)a * b + (double)c * d);
}

static inline float og_rowcol3(const float *row, const float *column)
{
    return row[0] * column[0] + row[1] * column[3] + row[2] * column[6];
}

static void og_matrix_concat(OGMatrix *result, const OGMatrix *a, const OGMatrix *b)
{
    unsigned a_type = og_matrix_type(a);
    unsigned b_type = og_matrix_type(b);
    OGMatrix product;
    if (a_type == 0) {
        product = *b;
    } else if (b_type == 0) {
        product = *a;
    } else if ((a_type | b_type) & OG_MATRIX_PERSPECTIVE) {
        const float *am = a->m;
        const float *bm = b->m;
        product.m[OG_MX_SX] = og_rowcol3(&am[0], &bm[0]);
        product.m[OG_MX_KX] = og_rowcol3(&am[0], &bm[1]);
        product.m[OG_MX_TX] = og_rowcol3(&am[0], &bm[2]);
        product.m[OG_MX_KY] = og_rowcol3(&am[3], &bm[0]);
        product.m[OG_MX_SY] = og_rowcol3(&am[3], &bm[1]);
        product.m[OG_MX_TY] = og_rowcol3(&am[3], &bm[2]);
        product.m[OG_MX_P0] = og_rowcol3(&am[6], &bm[0]);
        product.m[OG_MX_P1] = og_rowcol3(&am[6], &bm[1]);
        product.m[OG_MX_P2] = og_rowcol3(&am[6], &bm[2]);
    } else {
        const float *am = a->m;
        const float *bm = b->m;
        product.m[OG_MX_SX] = og_muladdmul(am[OG_MX_SX], bm[OG_MX_SX], am[OG_MX_KX], bm[OG_MX_KY]);
        product.m[OG_MX_KX] = og_muladdmul(am[OG_MX_SX], bm[OG_MX_KX], am[OG_MX_KX], bm[OG_MX_SY]);
        product.m[OG_MX_TX] = og_muladdmul(am[OG_MX_SX], bm[OG_MX_TX], am[OG_MX_KX], bm[OG_MX_TY]) + am[OG_MX_TX];
        product.m[OG_MX_KY] = og_muladdmul(am[OG_MX_KY], bm[OG_MX_SX], am[OG_MX_SY], bm[OG_MX_KY]);
        product.m[OG_MX_SY] = og_muladdmul(am[OG_MX_KY], bm[OG_MX_KX], am[OG_MX_SY], bm[OG_MX_SY]);
        product.m[OG_MX_TY] = og_muladdmul(am[OG_MX_KY], bm[OG_MX_TX], am[OG_MX_SY], bm[OG_MX_TY]) + am[OG_MX_TY];
        product.m[OG_MX_P0] = 0;
        product.m[OG_MX_P1] = 0;
        product.m[OG_MX_P2] = 1;
    }
    *result = product;
}

static void og_matrix_post_concat(OGMatrix *matrix, const OGMatrix *other)
{
    if (og_matrix_type(other) != 0) {
        og_matrix_concat(matrix, other, matrix);
    }
}

static void og_matrix_set_translate(OGMatrix *matrix, float dx, float dy)
{
    og_matrix_set(matrix, 1, 0, dx, 0, 1, dy, 0, 0, 1);
}

static void og_matrix_set_scale(OGMatrix *matrix, float sx, float sy)
{
    og_matrix_set(matrix, sx, 0, 0, 0, sy, 0, 0, 0, 1);
}

static void og_matrix_post_translate(OGMatrix *matrix, float dx, float dy)
{
    if (og_matrix_type(matrix) & OG_MATRIX_PERSPECTIVE) {
        OGMatrix translate;
        og_matrix_set_translate(&translate, dx, dy);
        og_matrix_post_concat(matrix, &translate);
    } else {
        matrix->m[OG_MX_TX] += dx;
        matrix->m[OG_MX_TY] += dy;
    }
}

static void og_matrix_post_scale(OGMatrix *matrix, float sx, float sy)
{
    if (sx == 1 && sy == 1) {
        return;
    }
    OGMatrix scale;
    og_matrix_set_scale(&scale, sx, sy);
    og_matrix_post_concat(matrix, &scale);
}

static void og_matrix_set_sin_cos(OGMatrix *matrix, float sine, float cosine, float px, float py)
{
    float one_minus_cosine = 1 - cosine;
    og_matrix_set(matrix, cosine, -sine, sine * py + one_minus_cosine * px, sine, cosine, -sine * px + one_minus_cosine * py, 0, 0, 1);
}

static double og_matrix_inverse_determinant(const float *m, int perspective)
{
    double determinant;
    if (perspective) {
        determinant = m[OG_MX_SX] * ((double)m[OG_MX_SY] * m[OG_MX_P2] - (double)m[OG_MX_TY] * m[OG_MX_P1])
                    + m[OG_MX_KX] * ((double)m[OG_MX_TY] * m[OG_MX_P0] - (double)m[OG_MX_KY] * m[OG_MX_P2])
                    + m[OG_MX_TX] * ((double)m[OG_MX_KY] * m[OG_MX_P1] - (double)m[OG_MX_SY] * m[OG_MX_P0]);
    } else {
        determinant = (double)m[OG_MX_SX] * m[OG_MX_SY] - (double)m[OG_MX_KX] * m[OG_MX_KY];
    }
    const float tolerance = (1.0f / 4096.0f) * (1.0f / 4096.0f) * (1.0f / 4096.0f);
    if (og_nearly_zero((float)determinant, tolerance)) {
        return 0;
    }
    return 1.0 / determinant;
}

static inline float og_scross_scale(float a, float b, float c, float d, double scale)
{
    return (float)((a * b - c * d) * scale);
}

static inline float og_dcross_scale(double a, double b, double c, double d, double scale)
{
    return (float)((a * b - c * d) * scale);
}

static int og_matrix_invert(const OGMatrix *source, OGMatrix *inverse)
{
    unsigned mask = og_matrix_type(source);
    const float *s = source->m;
    if (mask == 0) {
        og_matrix_identity(inverse);
        return 1;
    }
    if ((mask & ~(unsigned)(OG_MATRIX_SCALE | OG_MATRIX_TRANSLATE)) == 0) {
        if (mask & OG_MATRIX_SCALE) {
            float inverse_x = s[OG_MX_SX];
            float inverse_y = s[OG_MX_SY];
            if (inverse_x == 0 || inverse_y == 0) {
                return 0;
            }
            inverse_x = 1.0f / inverse_x;
            inverse_y = 1.0f / inverse_y;
            og_matrix_set(inverse, inverse_x, 0, -s[OG_MX_TX] * inverse_x, 0, inverse_y, -s[OG_MX_TY] * inverse_y, 0, 0, 1);
        } else {
            og_matrix_set_translate(inverse, -s[OG_MX_TX], -s[OG_MX_TY]);
        }
        return 1;
    }
    int perspective = (mask & OG_MATRIX_PERSPECTIVE) != 0;
    double scale = og_matrix_inverse_determinant(s, perspective);
    if (scale == 0) {
        return 0;
    }
    OGMatrix result;
    float *d = result.m;
    if (perspective) {
        d[OG_MX_SX] = og_scross_scale(s[OG_MX_SY], s[OG_MX_P2], s[OG_MX_TY], s[OG_MX_P1], scale);
        d[OG_MX_KX] = og_scross_scale(s[OG_MX_TX], s[OG_MX_P1], s[OG_MX_KX], s[OG_MX_P2], scale);
        d[OG_MX_TX] = og_scross_scale(s[OG_MX_KX], s[OG_MX_TY], s[OG_MX_TX], s[OG_MX_SY], scale);
        d[OG_MX_KY] = og_scross_scale(s[OG_MX_TY], s[OG_MX_P0], s[OG_MX_KY], s[OG_MX_P2], scale);
        d[OG_MX_SY] = og_scross_scale(s[OG_MX_SX], s[OG_MX_P2], s[OG_MX_TX], s[OG_MX_P0], scale);
        d[OG_MX_TY] = og_scross_scale(s[OG_MX_TX], s[OG_MX_KY], s[OG_MX_SX], s[OG_MX_TY], scale);
        d[OG_MX_P0] = og_scross_scale(s[OG_MX_KY], s[OG_MX_P1], s[OG_MX_SY], s[OG_MX_P0], scale);
        d[OG_MX_P1] = og_scross_scale(s[OG_MX_KX], s[OG_MX_P0], s[OG_MX_SX], s[OG_MX_P1], scale);
        d[OG_MX_P2] = og_scross_scale(s[OG_MX_SX], s[OG_MX_SY], s[OG_MX_KX], s[OG_MX_KY], scale);
    } else {
        d[OG_MX_SX] = (float)(s[OG_MX_SY] * scale);
        d[OG_MX_KX] = (float)(-s[OG_MX_KX] * scale);
        d[OG_MX_TX] = og_dcross_scale(s[OG_MX_KX], s[OG_MX_TY], s[OG_MX_SY], s[OG_MX_TX], scale);
        d[OG_MX_KY] = (float)(-s[OG_MX_KY] * scale);
        d[OG_MX_SY] = (float)(s[OG_MX_SX] * scale);
        d[OG_MX_TY] = og_dcross_scale(s[OG_MX_KY], s[OG_MX_TX], s[OG_MX_SX], s[OG_MX_TY], scale);
        d[OG_MX_P0] = 0;
        d[OG_MX_P1] = 0;
        d[OG_MX_P2] = 1;
    }
    for (int index = 0; index < 9; index++) {
        if (!isfinite(d[index])) {
            return 0;
        }
    }
    *inverse = result;
    return 1;
}

static void og_matrix_persp_xy(const OGMatrix *matrix, float source_x, float source_y, float *x, float *y)
{
    const float *m = matrix->m;
    float mapped_x = source_x * m[OG_MX_SX] + source_y * m[OG_MX_KX] + m[OG_MX_TX];
    float mapped_y = source_x * m[OG_MX_KY] + source_y * m[OG_MX_SY] + m[OG_MX_TY];
    float z = source_x * m[OG_MX_P0] + source_y * m[OG_MX_P1] + m[OG_MX_P2];
    if (z != 0) {
        z = 1 / z;
    }
    *x = mapped_x * z;
    *y = mapped_y * z;
}

static void og_matrix_map_vector(const OGMatrix *matrix, float *x, float *y)
{
    const float *m = matrix->m;
    unsigned type = og_matrix_type(matrix);
    if (type & OG_MATRIX_PERSPECTIVE) {
        float origin_x, origin_y, mapped_x, mapped_y;
        og_matrix_persp_xy(matrix, 0, 0, &origin_x, &origin_y);
        og_matrix_persp_xy(matrix, *x, *y, &mapped_x, &mapped_y);
        *x = mapped_x - origin_x;
        *y = mapped_y - origin_y;
        return;
    }
    float source_x = *x, source_y = *y;
    if (type & OG_MATRIX_AFFINE) {
        *x = source_x * m[OG_MX_SX] + source_y * m[OG_MX_KX];
        *y = source_x * m[OG_MX_KY] + source_y * m[OG_MX_SY];
    } else if (type & OG_MATRIX_SCALE) {
        *x = source_x * m[OG_MX_SX];
        *y = source_y * m[OG_MX_SY];
    }
}

static void og_matrix_poly2_proc(const float points[4], OGMatrix *matrix)
{
    og_matrix_set(matrix, points[3] - points[1], points[2] - points[0], points[0],
                  points[0] - points[2], points[3] - points[1], points[1], 0, 0, 1);
}

static int og_matrix_set_poly2(OGMatrix *matrix, const float source[4], const float destination[4])
{
    OGMatrix temporary;
    OGMatrix inverse;
    og_matrix_poly2_proc(source, &temporary);
    if (!og_matrix_invert(&temporary, &inverse)) {
        return 0;
    }
    og_matrix_poly2_proc(destination, &temporary);
    og_matrix_concat(matrix, &temporary, &inverse);
    return 1;
}

enum { OG_STAGE_MATRIX_NONE, OG_STAGE_MATRIX_TRANSLATE, OG_STAGE_MATRIX_SCALE_TRANSLATE, OG_STAGE_MATRIX_AFFINE, OG_STAGE_MATRIX_PERSPECTIVE };

typedef struct {
    int kind;
    float m[9];
} OGStageMatrix;

static void og_stage_matrix_init(OGStageMatrix *stage, const OGMatrix *matrix)
{
    unsigned type = og_matrix_type(matrix);
    memcpy(stage->m, matrix->m, sizeof stage->m);
    if (type == 0) {
        stage->kind = OG_STAGE_MATRIX_NONE;
    } else if (type == OG_MATRIX_TRANSLATE) {
        stage->kind = OG_STAGE_MATRIX_TRANSLATE;
    } else if ((type | (OG_MATRIX_SCALE | OG_MATRIX_TRANSLATE)) == (OG_MATRIX_SCALE | OG_MATRIX_TRANSLATE)) {
        stage->kind = OG_STAGE_MATRIX_SCALE_TRANSLATE;
    } else if (!(type & OG_MATRIX_PERSPECTIVE)) {
        stage->kind = OG_STAGE_MATRIX_AFFINE;
    } else {
        stage->kind = OG_STAGE_MATRIX_PERSPECTIVE;
    }
}

static inline int og_stage_matrix_apply(const OGStageMatrix *stage, float *x, float *y)
{
    const float *m = stage->m;
    float r = *x;
    float g = *y;
    switch (stage->kind) {
    case OG_STAGE_MATRIX_NONE:
        return 1;
    case OG_STAGE_MATRIX_TRANSLATE:
        *x = r + m[OG_MX_TX];
        *y = g + m[OG_MX_TY];
        return 1;
    case OG_STAGE_MATRIX_SCALE_TRANSLATE:
        *x = og_mad(r, m[OG_MX_SX], m[OG_MX_TX]);
        *y = og_mad(g, m[OG_MX_SY], m[OG_MX_TY]);
        return 1;
    case OG_STAGE_MATRIX_AFFINE:
        *x = og_mad(r, m[OG_MX_SX], og_mad(g, m[OG_MX_KX], m[OG_MX_TX]));
        *y = og_mad(r, m[OG_MX_KY], og_mad(g, m[OG_MX_SY], m[OG_MX_TY]));
        return 1;
    default: {
        float mapped_x = og_mad(r, m[OG_MX_SX], og_mad(g, m[OG_MX_KX], m[OG_MX_TX]));
        float mapped_y = og_mad(r, m[OG_MX_KY], og_mad(g, m[OG_MX_SY], m[OG_MX_TY]));
        float w = og_mad(r, m[OG_MX_P0], og_mad(g, m[OG_MX_P1], m[OG_MX_P2]));
        if (!(w > 0.0f)) {
            return 0;
        }
        *x = mapped_x * og_rcp(w);
        *y = mapped_y * og_rcp(w);
        return 1;
    }
    }
}

static const int og_format_bytes[OG_FORMAT_COUNT] = {4, 1, 2, 2, 8, 4};

enum { OG_ALPHA_OPAQUE, OG_ALPHA_PREMUL, OG_ALPHA_UNPREMUL };

static inline uint16_t og_read16(const uint8_t *pointer)
{
    return (uint16_t)(pointer[0] | (pointer[1] << 8));
}

static inline uint32_t og_read32(const uint8_t *pointer)
{
    return (uint32_t)pointer[0] | ((uint32_t)pointer[1] << 8) | ((uint32_t)pointer[2] << 16) | ((uint32_t)pointer[3] << 24);
}

static inline void og_write16(uint8_t *pointer, uint32_t value)
{
    pointer[0] = (uint8_t)value;
    pointer[1] = (uint8_t)(value >> 8);
}

static inline void og_write32(uint8_t *pointer, uint32_t value)
{
    pointer[0] = (uint8_t)value;
    pointer[1] = (uint8_t)(value >> 8);
    pointer[2] = (uint8_t)(value >> 16);
    pointer[3] = (uint8_t)(value >> 24);
}

static inline void og_load_pixel(int format, const uint8_t *pointer, OGColor *color)
{
    switch (format) {
    case OG_FORMAT_RGBA8888:
        color->r = (float)pointer[0] * (1.0f / 255.0f);
        color->g = (float)pointer[1] * (1.0f / 255.0f);
        color->b = (float)pointer[2] * (1.0f / 255.0f);
        color->a = (float)pointer[3] * (1.0f / 255.0f);
        break;
    case OG_FORMAT_A8:
        color->r = color->g = color->b = 0.0f;
        color->a = og_from_byte(pointer[0]);
        break;
    case OG_FORMAT_RGB565: {
        uint32_t wide = og_read16(pointer);
        color->r = (float)(wide & (31u << 11)) * (1.0f / (31 << 11));
        color->g = (float)(wide & (63u << 5)) * (1.0f / (63 << 5));
        color->b = (float)(wide & 31u) * (1.0f / 31);
        color->a = 1.0f;
        break;
    }
    case OG_FORMAT_ARGB4444: {
        uint32_t wide = og_read16(pointer);
        color->r = (float)(wide & (15u << 12)) * (1.0f / (15 << 12));
        color->g = (float)(wide & (15u << 8)) * (1.0f / (15 << 8));
        color->b = (float)(wide & (15u << 4)) * (1.0f / (15 << 4));
        color->a = (float)(wide & 15u) * (1.0f / 15);
        break;
    }
    case OG_FORMAT_RGBAF16:
        color->r = og_half_to_float(og_read16(pointer));
        color->g = og_half_to_float(og_read16(pointer + 2));
        color->b = og_half_to_float(og_read16(pointer + 4));
        color->a = og_half_to_float(og_read16(pointer + 6));
        break;
    default: {
        uint32_t wide = og_read32(pointer);
        color->r = (float)(wide & 0x3ffu) * (1.0f / 1023.0f);
        color->g = (float)((wide >> 10) & 0x3ffu) * (1.0f / 1023.0f);
        color->b = (float)((wide >> 20) & 0x3ffu) * (1.0f / 1023.0f);
        color->a = (float)(wide >> 30) * (1.0f / 3.0f);
        break;
    }
    }
}

static inline void og_store_pixel(int format, uint8_t *pointer, const OGColor *color)
{
    switch (format) {
    case OG_FORMAT_RGBA8888:
        pointer[0] = (uint8_t)og_to_unorm(color->r, 255.0f, 1.0f);
        pointer[1] = (uint8_t)og_to_unorm(color->g, 255.0f, 1.0f);
        pointer[2] = (uint8_t)og_to_unorm(color->b, 255.0f, 1.0f);
        pointer[3] = (uint8_t)og_to_unorm(color->a, 255.0f, 1.0f);
        break;
    case OG_FORMAT_A8:
        pointer[0] = (uint8_t)og_to_unorm(color->a, 255.0f, 1.0f);
        break;
    case OG_FORMAT_RGB565:
        og_write16(pointer, (og_to_unorm(color->r, 31.0f, 1.0f) << 11) | (og_to_unorm(color->g, 63.0f, 1.0f) << 5)
                                | og_to_unorm(color->b, 31.0f, 1.0f));
        break;
    case OG_FORMAT_ARGB4444:
        og_write16(pointer, (og_to_unorm(color->r, 15.0f, 1.0f) << 12) | (og_to_unorm(color->g, 15.0f, 1.0f) << 8)
                                | (og_to_unorm(color->b, 15.0f, 1.0f) << 4) | og_to_unorm(color->a, 15.0f, 1.0f));
        break;
    case OG_FORMAT_RGBAF16:
        og_write16(pointer, og_float_to_half(color->r));
        og_write16(pointer + 2, og_float_to_half(color->g));
        og_write16(pointer + 4, og_float_to_half(color->b));
        og_write16(pointer + 6, og_float_to_half(color->a));
        break;
    default:
        og_write32(pointer, og_to_unorm(color->r, 1023.0f, 1.0f) | (og_to_unorm(color->g, 1023.0f, 1.0f) << 10)
                                | (og_to_unorm(color->b, 1023.0f, 1.0f) << 20) | (og_to_unorm(color->a, 3.0f, 1.0f) << 30));
        break;
    }
}

static inline int og_format_alpha(int format)
{
    return format == OG_FORMAT_RGB565 ? OG_ALPHA_OPAQUE : OG_ALPHA_PREMUL;
}

static inline int og_format_linear(int format)
{
    return format == OG_FORMAT_RGBAF16;
}

typedef struct {
    float g, a, b, c, d, e, f;
} OGTransferFn;

static OGTransferFn og_srgb_transfer;
static OGTransferFn og_srgb_inverse_transfer;

static float og_skcms_floor(float value)
{
    float roundtrip = (float)og_trunc(value);
    return roundtrip > value ? roundtrip - 1 : roundtrip;
}

static float og_skcms_log2(float value)
{
    int32_t bits;
    memcpy(&bits, &value, sizeof bits);
    float exponent = (float)bits * (1.0f / (1 << 23));
    int32_t mantissa_bits = (bits & 0x007fffff) | 0x3f000000;
    float mantissa;
    memcpy(&mantissa, &mantissa_bits, sizeof mantissa);
    return exponent - 124.225514990f - 1.498030302f * mantissa - 1.725879990f / (0.3520887068f + mantissa);
}

static float og_skcms_exp2(float value)
{
    float fraction = value - og_skcms_floor(value);
    float float_bits = (1.0f * (1 << 23)) * (value + 121.274057500f - 1.490129070f * fraction + 27.728023300f / (4.84252568f - fraction));
    if (float_bits > (float)INT_MAX) {
        return INFINITY;
    }
    if (float_bits < (float)INT_MIN) {
        return -INFINITY;
    }
    int32_t bits = og_trunc(float_bits);
    float result;
    memcpy(&result, &bits, sizeof result);
    return result;
}

static float og_skcms_pow(float x, float y)
{
    return (x == 0 || x == 1) ? x : og_skcms_exp2(og_skcms_log2(x) * y);
}

static float og_skcms_eval(const OGTransferFn *transfer, float x)
{
    float sign = x < 0 ? -1.0f : 1.0f;
    x *= sign;
    return sign * (x < transfer->d ? transfer->c * x + transfer->f : og_skcms_pow(transfer->a * x + transfer->b, transfer->g) + transfer->e);
}

static int og_transfer_valid(const OGTransferFn *transfer)
{
    float sum = transfer->a + transfer->b + transfer->c + transfer->d + transfer->e + transfer->f + transfer->g;
    if (!(sum * 0 == 0)) {
        return 0;
    }
    return !(transfer->a < 0 || transfer->c < 0 || transfer->d < 0 || transfer->g < 0);
}

static int og_transfer_invert(const OGTransferFn *source, OGTransferFn *destination)
{
    if (!og_transfer_valid(source)) {
        return 0;
    }
    OGTransferFn inverse = {0, 0, 0, 0, 0, 0, 0};
    float d_left = source->c * source->d + source->f;
    float d_right = og_skcms_pow(source->a * source->d + source->b, source->g) + source->e;
    float difference = d_left - d_right;
    if ((difference < 0 ? -difference : difference) > 1 / 512.0f) {
        return 0;
    }
    inverse.d = d_left;
    if (inverse.d > 0) {
        inverse.c = 1.0f / source->c;
        inverse.f = -source->f / source->c;
    }
    float k = og_skcms_pow(source->a, -source->g);
    inverse.g = 1.0f / source->g;
    inverse.a = k;
    inverse.b = -k * source->e;
    inverse.e = -source->b / source->a;
    float s = og_skcms_pow(source->a + source->b, source->g) + source->e;
    inverse.e = 1.0f - og_skcms_pow(inverse.a * s + inverse.b, inverse.g);
    *destination = inverse;
    return og_transfer_valid(destination);
}

static void og_init_transfer(void)
{
    OGTransferFn srgb = {2.4f, (float)(1 / 1.055), (float)(0.055 / 1.055), (float)(1 / 12.92), 0.04045f, 0.0f, 0.0f};
    og_srgb_transfer = srgb;
    if (!og_transfer_invert(&og_srgb_transfer, &og_srgb_inverse_transfer)) {
        OGTransferFn fallback = {0.416666657f, 1.137283325f, -0.0f, 12.920000076f, 0.003130805f, -0.054969788f, -0.0f};
        og_srgb_inverse_transfer = fallback;
    }
}

static inline float og_strip_sign(float value, uint32_t *sign)
{
    uint32_t bits = og_to_bits(value);
    *sign = bits & 0x80000000u;
    return og_from_bits(bits ^ *sign);
}

static inline float og_apply_sign(float value, uint32_t sign)
{
    return og_from_bits(sign | og_to_bits(value));
}

static float og_approx_log2(float value)
{
    uint32_t bits = og_to_bits(value);
    float exponent = (float)bits * (1.0f / (1 << 23));
    float mantissa = og_from_bits((bits & 0x007fffffu) | 0x3f000000u);
    return exponent - 124.225514990f - 1.498030302f * mantissa - 1.725879990f / (0.3520887068f + mantissa);
}

static float og_approx_pow2(float value)
{
    float fraction = og_fract(value);
    return og_from_bits(og_round((1.0f * (1 << 23)) * (value + 121.274057500f - 1.490129070f * fraction + 27.728023300f / (4.84252568f - fraction))));
}

static float og_approx_pow(float x, float y)
{
    return (x == 0 || x == 1) ? x : og_approx_pow2(og_approx_log2(x) * y);
}

static float og_parametric_channel(const OGTransferFn *transfer, float value)
{
    uint32_t sign;
    value = og_strip_sign(value, &sign);
    float result = value <= transfer->d ? og_mad(transfer->c, value, transfer->f)
                                        : og_approx_pow(og_mad(transfer->a, value, transfer->b), transfer->g) + transfer->e;
    return og_apply_sign(result, sign);
}

static float og_from_srgb_channel(float value)
{
    uint32_t sign;
    value = og_strip_sign(value, &sign);
    float low = value * (1 / 12.92f);
    float high = og_mad(value * value, og_mad(value, 0.3000f, 0.6975f), 0.0025f);
    return og_apply_sign(value < 0.055f ? low : high, sign);
}

static inline void og_stage_premul(OGColor *color)
{
    color->r = color->r * color->a;
    color->g = color->g * color->a;
    color->b = color->b * color->a;
}

static inline void og_stage_unpremul(OGColor *color)
{
    float reciprocal = 1.0f / color->a;
    float scale = reciprocal < INFINITY ? reciprocal : 0.0f;
    color->r *= scale;
    color->g *= scale;
    color->b *= scale;
}

static inline void og_stage_clamp_gamut(OGColor *color)
{
    color->r = og_min(og_max(color->r, 0.0f), color->a);
    color->g = og_min(og_max(color->g, 0.0f), color->a);
    color->b = og_min(og_max(color->b, 0.0f), color->a);
}

typedef struct {
    int unpremul, linearize, encode, premul;
} OGSteps;

static OGSteps og_make_steps(int source_linear, int source_alpha, int destination_linear, int destination_alpha)
{
    OGSteps steps = {0, 0, 0, 0};
    if (destination_alpha == OG_ALPHA_OPAQUE) {
        destination_alpha = source_alpha;
    }
    if (source_linear == destination_linear && source_alpha == destination_alpha) {
        return steps;
    }
    steps.unpremul = source_alpha == OG_ALPHA_PREMUL;
    steps.linearize = !source_linear;
    steps.encode = !destination_linear;
    steps.premul = source_alpha != OG_ALPHA_OPAQUE && destination_alpha == OG_ALPHA_PREMUL;
    if (steps.linearize && steps.encode) {
        steps.linearize = 0;
        steps.encode = 0;
    }
    if (steps.unpremul && !steps.linearize && !steps.encode && steps.premul) {
        steps.unpremul = 0;
        steps.premul = 0;
    }
    return steps;
}

static inline void og_apply_steps(const OGSteps *steps, OGColor *color)
{
    if (steps->unpremul) {
        og_stage_unpremul(color);
    }
    if (steps->linearize) {
        color->r = og_from_srgb_channel(color->r);
        color->g = og_from_srgb_channel(color->g);
        color->b = og_from_srgb_channel(color->b);
    }
    if (steps->encode) {
        color->r = og_parametric_channel(&og_srgb_inverse_transfer, color->r);
        color->g = og_parametric_channel(&og_srgb_inverse_transfer, color->g);
        color->b = og_parametric_channel(&og_srgb_inverse_transfer, color->b);
    }
    if (steps->premul) {
        og_stage_premul(color);
    }
}

static void og_convert_pixels(const uint8_t *source, Py_ssize_t source_stride, int source_format, uint8_t *destination,
                              Py_ssize_t destination_stride, int destination_format, int width, int height)
{
    if (source_format == destination_format) {
        size_t row = (size_t)width * (size_t)og_format_bytes[source_format];
        for (int y = 0; y < height; y++) {
            memmove(destination + (Py_ssize_t)y * destination_stride, source + (Py_ssize_t)y * source_stride, row);
        }
        return;
    }
    if (destination_format == OG_FORMAT_A8) {
        int bytes = og_format_bytes[source_format];
        for (int y = 0; y < height; y++) {
            const uint8_t *in = source + (Py_ssize_t)y * source_stride;
            uint8_t *out = destination + (Py_ssize_t)y * destination_stride;
            for (int x = 0; x < width; x++, in += bytes) {
                switch (source_format) {
                case OG_FORMAT_RGB565:
                    out[x] = 0xff;
                    break;
                case OG_FORMAT_ARGB4444: {
                    uint32_t alpha = og_read16(in) & 15u;
                    out[x] = (uint8_t)((alpha << 4) | alpha);
                    break;
                }
                case OG_FORMAT_RGBA8888:
                    out[x] = in[3];
                    break;
                case OG_FORMAT_RGBA1010102:
                    out[x] = (uint8_t)((og_read32(in) >> 30) * 0x55u);
                    break;
                default:
                    out[x] = (uint8_t)(og_trunc(255.0f * og_half_to_float(og_read16(in + 6))) & 0xff);
                    break;
                }
            }
        }
        return;
    }
    OGSteps steps = og_make_steps(og_format_linear(source_format), og_format_alpha(source_format), og_format_linear(destination_format),
                                  og_format_alpha(destination_format));
    int clamp = og_format_alpha(destination_format) == OG_ALPHA_PREMUL && destination_format != OG_FORMAT_RGBAF16;
    int source_bytes = og_format_bytes[source_format];
    int destination_bytes = og_format_bytes[destination_format];
    for (int y = 0; y < height; y++) {
        const uint8_t *in = source + (Py_ssize_t)y * source_stride;
        uint8_t *out = destination + (Py_ssize_t)y * destination_stride;
        for (int x = 0; x < width; x++, in += source_bytes, out += destination_bytes) {
            OGColor color;
            og_load_pixel(source_format, in, &color);
            og_apply_steps(&steps, &color);
            if (clamp) {
                og_stage_clamp_gamut(&color);
            }
            og_store_pixel(destination_format, out, &color);
        }
    }
}

static void og_read_argb(const uint8_t *source, Py_ssize_t stride, int format, int x0, int y0, int width, int height, uint8_t *out,
                         Py_ssize_t offset, Py_ssize_t out_stride)
{
    OGSteps steps = og_make_steps(og_format_linear(format), og_format_alpha(format), 0, OG_ALPHA_UNPREMUL);
    int bytes = og_format_bytes[format];
    for (int y = 0; y < height; y++) {
        const uint8_t *in = source + (Py_ssize_t)(y0 + y) * stride + (Py_ssize_t)x0 * bytes;
        Py_ssize_t base = offset + (Py_ssize_t)y * out_stride;
        for (int x = 0; x < width; x++, in += bytes) {
            OGColor color;
            og_load_pixel(format, in, &color);
            og_apply_steps(&steps, &color);
            uint32_t argb = (og_to_unorm(color.a, 255.0f, 1.0f) << 24) | (og_to_unorm(color.r, 255.0f, 1.0f) << 16)
                          | (og_to_unorm(color.g, 255.0f, 1.0f) << 8) | og_to_unorm(color.b, 255.0f, 1.0f);
            int32_t value = (int32_t)argb;
            memcpy(out + (base + x) * 4, &value, sizeof value);
        }
    }
}

static void og_write_argb(uint8_t *destination, Py_ssize_t stride, int format, int x0, int y0, int width, int height, const uint8_t *in,
                          Py_ssize_t offset, Py_ssize_t in_stride)
{
    OGSteps steps = og_make_steps(0, OG_ALPHA_UNPREMUL, og_format_linear(format), og_format_alpha(format));
    int clamp = og_format_alpha(format) == OG_ALPHA_PREMUL && format != OG_FORMAT_RGBAF16;
    int bytes = og_format_bytes[format];
    for (int y = 0; y < height; y++) {
        uint8_t *out = destination + (Py_ssize_t)(y0 + y) * stride + (Py_ssize_t)x0 * bytes;
        Py_ssize_t base = offset + (Py_ssize_t)y * in_stride;
        for (int x = 0; x < width; x++, out += bytes) {
            int32_t value;
            memcpy(&value, in + (base + x) * 4, sizeof value);
            uint32_t argb = (uint32_t)value;
            uint32_t a = argb >> 24, r = (argb >> 16) & 0xffu, g = (argb >> 8) & 0xffu, b = argb & 0xffu;
            if (format == OG_FORMAT_RGBA8888) {
                out[0] = (uint8_t)og_mul_div_255_round((int)r, (int)a);
                out[1] = (uint8_t)og_mul_div_255_round((int)g, (int)a);
                out[2] = (uint8_t)og_mul_div_255_round((int)b, (int)a);
                out[3] = (uint8_t)a;
            } else if (format == OG_FORMAT_A8) {
                out[0] = (uint8_t)a;
            } else {
                OGColor color = {(float)r * (1.0f / 255.0f), (float)g * (1.0f / 255.0f), (float)b * (1.0f / 255.0f), (float)a * (1.0f / 255.0f)};
                og_apply_steps(&steps, &color);
                if (clamp) {
                    og_stage_clamp_gamut(&color);
                }
                og_store_pixel(format, out, &color);
            }
        }
    }
}

static inline OGColor og_color_from_argb(uint32_t argb)
{
    OGColor color = {(float)((argb >> 16) & 0xffu) * (1.0f / 255.0f), (float)((argb >> 8) & 0xffu) * (1.0f / 255.0f),
                     (float)(argb & 0xffu) * (1.0f / 255.0f), (float)(argb >> 24) * (1.0f / 255.0f)};
    return color;
}

static void og_erase(uint8_t *destination, Py_ssize_t stride, int format, int x0, int y0, int width, int height, uint32_t argb)
{
    OGColor color = og_color_from_argb(argb);
    if (og_format_linear(format)) {
        color.r = og_skcms_eval(&og_srgb_transfer, color.r);
        color.g = og_skcms_eval(&og_srgb_transfer, color.g);
        color.b = og_skcms_eval(&og_srgb_transfer, color.b);
    }
    og_stage_premul(&color);
    if (og_format_alpha(format) == OG_ALPHA_PREMUL && format != OG_FORMAT_RGBAF16) {
        og_stage_clamp_gamut(&color);
    }
    uint8_t packed[8];
    int bytes = og_format_bytes[format];
    og_store_pixel(format, packed, &color);
    for (int y = 0; y < height; y++) {
        uint8_t *out = destination + (Py_ssize_t)(y0 + y) * stride + (Py_ssize_t)x0 * bytes;
        for (int x = 0; x < width; x++, out += bytes) {
            memcpy(out, packed, (size_t)bytes);
        }
    }
}

static inline uint32_t og_color_to_argb(const OGColor *color)
{
    float channels[4] = {color->a, color->r, color->g, color->b};
    uint32_t result = 0;
    for (int index = 0; index < 4; index++) {
        int32_t value = og_trunc(channels[index] * 255.0f + 0.5f);
        value = value < 0 ? 0 : (value > 255 ? 255 : value);
        result = (result << 8) | (uint32_t)value;
    }
    return result;
}

static inline OGColor og_unpremul_color(const OGColor *color)
{
    OGColor result = {0, 0, 0, 0};
    if (color->a != 0.0f) {
        float inverse = 1 / color->a;
        result.r = color->r * inverse;
        result.g = color->g * inverse;
        result.b = color->b * inverse;
        result.a = color->a;
    }
    return result;
}

static inline float og_lum(float r, float g, float b)
{
    return r * 0.30f + g * 0.59f + b * 0.11f;
}

static inline float og_min3(float r, float g, float b)
{
    return og_min(r, og_min(g, b));
}

static inline float og_max3(float r, float g, float b)
{
    return og_max(r, og_max(g, b));
}

static inline float og_sat(float r, float g, float b)
{
    return og_max3(r, g, b) - og_min3(r, g, b);
}

static void og_set_sat(float *r, float *g, float *b, float s)
{
    float minimum = og_min3(*r, *g, *b);
    float maximum = og_max3(*r, *g, *b);
    float saturation = maximum - minimum;
    *r = saturation == 0 ? 0 : (*r - minimum) * s / saturation;
    *g = saturation == 0 ? 0 : (*g - minimum) * s / saturation;
    *b = saturation == 0 ? 0 : (*b - minimum) * s / saturation;
}

static void og_set_lum(float *r, float *g, float *b, float l)
{
    float difference = l - og_lum(*r, *g, *b);
    *r += difference;
    *g += difference;
    *b += difference;
}

static inline float og_clip_channel(float c, float minimum, float maximum, float l, float a)
{
    c = minimum >= 0 ? c : l + (c - l) * l / (l - minimum);
    c = maximum > a ? l + (c - l) * (a - l) / (maximum - l) : c;
    return og_max(c, 0);
}

static void og_clip_color(float *r, float *g, float *b, float a)
{
    float minimum = og_min3(*r, *g, *b);
    float maximum = og_max3(*r, *g, *b);
    float l = og_lum(*r, *g, *b);
    *r = og_clip_channel(*r, minimum, maximum, l, a);
    *g = og_clip_channel(*g, minimum, maximum, l, a);
    *b = og_clip_channel(*b, minimum, maximum, l, a);
}

static inline float og_blend_full_channel(int mode, float s, float d, float sa, float da)
{
    switch (mode) {
    case OG_MODE_SRC_ATOP:
        return s * da + d * og_inv(sa);
    case OG_MODE_DST_ATOP:
        return d * sa + s * og_inv(da);
    case OG_MODE_SRC_IN:
        return s * da;
    case OG_MODE_DST_IN:
        return d * sa;
    case OG_MODE_SRC_OUT:
        return s * og_inv(da);
    case OG_MODE_DST_OUT:
        return d * og_inv(sa);
    case OG_MODE_SRC_OVER:
        return og_mad(d, og_inv(sa), s);
    case OG_MODE_DST_OVER:
        return og_mad(s, og_inv(da), d);
    case OG_MODE_MODULATE:
        return s * d;
    case OG_MODE_MULTIPLY:
        return s * og_inv(da) + d * og_inv(sa) + s * d;
    case OG_MODE_PLUS:
        return og_min(s + d, 1.0f);
    case OG_MODE_SCREEN:
        return s + d - s * d;
    default:
        return s * og_inv(da) + d * og_inv(sa);
    }
}

static inline float og_blend_color_channel(int mode, float s, float d, float sa, float da)
{
    switch (mode) {
    case OG_MODE_DARKEN:
        return s + d - og_max(s * da, d * sa);
    case OG_MODE_LIGHTEN:
        return s + d - og_min(s * da, d * sa);
    case OG_MODE_DIFFERENCE:
        return s + d - og_two(og_min(s * da, d * sa));
    case OG_MODE_EXCLUSION:
        return s + d - og_two(s * d);
    case OG_MODE_COLOR_BURN:
        if (d == da) {
            return d + s * og_inv(da);
        }
        if (s == 0) {
            return d * og_inv(sa);
        }
        return sa * (da - og_min(da, (da - d) * sa * og_rcp(s))) + s * og_inv(da) + d * og_inv(sa);
    case OG_MODE_COLOR_DODGE:
        if (d == 0) {
            return s * og_inv(da);
        }
        if (s == sa) {
            return s + d * og_inv(sa);
        }
        return sa * og_min(da, (d * sa) * og_rcp(sa - s)) + s * og_inv(da) + d * og_inv(sa);
    case OG_MODE_HARD_LIGHT:
        return s * og_inv(da) + d * og_inv(sa) + (og_two(s) <= sa ? og_two(s * d) : sa * da - og_two((da - d) * (sa - s)));
    case OG_MODE_OVERLAY:
        return s * og_inv(da) + d * og_inv(sa) + (og_two(d) <= da ? og_two(s * d) : sa * da - og_two((da - d) * (sa - s)));
    default: {
        float m = da > 0 ? d / da : 0;
        float s2 = og_two(s);
        float m4 = og_two(og_two(m));
        float result;
        if (s2 <= sa) {
            result = d * (sa + (s2 - sa) * (1.0f - m));
        } else {
            float shaped = og_two(og_two(d)) <= da ? (m4 * m4 + m4) * (m - 1.0f) + 7.0f * m : og_rcp(og_rsqrt(m)) - m;
            result = d * sa + da * (s2 - sa) * shaped;
        }
        return s * og_inv(da) + d * og_inv(sa) + result;
    }
    }
}

static void og_blend(int mode, OGColor *s, const OGColor *d)
{
    float sa = s->a;
    float da = d->a;
    switch (mode) {
    case OG_MODE_CLEAR:
        s->r = s->g = s->b = s->a = 0;
        return;
    case OG_MODE_SRC:
        return;
    case OG_MODE_DST:
        *s = *d;
        return;
    case OG_MODE_SRC_OVER:
    case OG_MODE_DST_OVER:
    case OG_MODE_SRC_IN:
    case OG_MODE_DST_IN:
    case OG_MODE_SRC_OUT:
    case OG_MODE_DST_OUT:
    case OG_MODE_SRC_ATOP:
    case OG_MODE_DST_ATOP:
    case OG_MODE_XOR:
    case OG_MODE_PLUS:
    case OG_MODE_MODULATE:
    case OG_MODE_SCREEN:
    case OG_MODE_MULTIPLY:
        s->r = og_blend_full_channel(mode, s->r, d->r, sa, da);
        s->g = og_blend_full_channel(mode, s->g, d->g, sa, da);
        s->b = og_blend_full_channel(mode, s->b, d->b, sa, da);
        s->a = og_blend_full_channel(mode, sa, da, sa, da);
        return;
    case OG_MODE_HUE:
    case OG_MODE_SATURATION:
    case OG_MODE_COLOR:
    case OG_MODE_LUMINOSITY: {
        float r, g, b;
        if (mode == OG_MODE_HUE) {
            r = s->r * sa;
            g = s->g * sa;
            b = s->b * sa;
            og_set_sat(&r, &g, &b, og_sat(d->r, d->g, d->b) * sa);
            og_set_lum(&r, &g, &b, og_lum(d->r, d->g, d->b) * sa);
        } else if (mode == OG_MODE_SATURATION) {
            r = d->r * sa;
            g = d->g * sa;
            b = d->b * sa;
            og_set_sat(&r, &g, &b, og_sat(s->r, s->g, s->b) * da);
            og_set_lum(&r, &g, &b, og_lum(d->r, d->g, d->b) * sa);
        } else if (mode == OG_MODE_COLOR) {
            r = s->r * da;
            g = s->g * da;
            b = s->b * da;
            og_set_lum(&r, &g, &b, og_lum(d->r, d->g, d->b) * sa);
        } else {
            r = d->r * sa;
            g = d->g * sa;
            b = d->b * sa;
            og_set_lum(&r, &g, &b, og_lum(s->r, s->g, s->b) * da);
        }
        og_clip_color(&r, &g, &b, sa * da);
        s->r = s->r * og_inv(da) + d->r * og_inv(sa) + r;
        s->g = s->g * og_inv(da) + d->g * og_inv(sa) + g;
        s->b = s->b * og_inv(da) + d->b * og_inv(sa) + b;
        s->a = sa + da - sa * da;
        return;
    }
    default:
        s->r = og_blend_color_channel(mode, s->r, d->r, sa, da);
        s->g = og_blend_color_channel(mode, s->g, d->g, sa, da);
        s->b = og_blend_color_channel(mode, s->b, d->b, sa, da);
        s->a = og_mad(da, og_inv(sa), sa);
        return;
    }
}

static int og_mode_prescales_coverage(int mode)
{
    switch (mode) {
    case OG_MODE_DST:
    case OG_MODE_DST_OVER:
    case OG_MODE_PLUS:
    case OG_MODE_DST_OUT:
    case OG_MODE_SRC_ATOP:
    case OG_MODE_SRC_OVER:
    case OG_MODE_XOR:
        return 1;
    default:
        return 0;
    }
}

enum { OG_FILTER_MATRIX, OG_FILTER_MODE };

typedef struct {
    int kind;
    float matrix[20];
    OGColor color;
    int mode;
    int alpha_unchanged;
} OGFilter;

static void og_filter_init_matrix(OGFilter *filter, const float values[20])
{
    filter->kind = OG_FILTER_MATRIX;
    memcpy(filter->matrix, values, sizeof filter->matrix);
    filter->matrix[4] *= (1.0f / 255);
    filter->matrix[9] *= (1.0f / 255);
    filter->matrix[14] *= (1.0f / 255);
    filter->matrix[19] *= (1.0f / 255);
    const float *alpha_row = filter->matrix + 15;
    filter->alpha_unchanged = alpha_row[0] == 0 && alpha_row[1] == 0 && alpha_row[2] == 0 && alpha_row[3] == 1 && alpha_row[4] == 0;
}

static int og_filter_init_mode(OGFilter *filter, uint32_t argb, int mode)
{
    uint32_t alpha = argb >> 24;
    if (mode == OG_MODE_CLEAR) {
        argb = 0;
        alpha = 0;
        mode = OG_MODE_SRC;
    } else if (mode == OG_MODE_SRC_OVER) {
        if (alpha == 0) {
            mode = OG_MODE_DST;
        } else if (alpha == 255) {
            mode = OG_MODE_SRC;
        }
    }
    if (mode == OG_MODE_DST
        || (alpha == 0 && (mode == OG_MODE_SRC_OVER || mode == OG_MODE_DST_OVER || mode == OG_MODE_DST_OUT || mode == OG_MODE_SRC_ATOP
                           || mode == OG_MODE_XOR || mode == OG_MODE_DARKEN))
        || (alpha == 255 && mode == OG_MODE_DST_IN)) {
        return 0;
    }
    filter->kind = OG_FILTER_MODE;
    filter->color = og_color_from_argb(argb);
    og_stage_premul(&filter->color);
    filter->mode = mode;
    filter->alpha_unchanged = mode == OG_MODE_SRC_ATOP;
    return 1;
}

static void og_filter_apply(const OGFilter *filter, OGColor *color, int shader_opaque)
{
    if (filter->kind == OG_FILTER_MODE) {
        OGColor destination = *color;
        *color = filter->color;
        og_blend(filter->mode, color, &destination);
        return;
    }
    if (!shader_opaque) {
        og_stage_unpremul(color);
    }
    const float *m = filter->matrix;
    float r = color->r, g = color->g, b = color->b, a = color->a;
    float red = og_mad(r, m[0], og_mad(g, m[1], og_mad(b, m[2], og_mad(a, m[3], m[4]))));
    float green = og_mad(r, m[5], og_mad(g, m[6], og_mad(b, m[7], og_mad(a, m[8], m[9]))));
    float blue = og_mad(r, m[10], og_mad(g, m[11], og_mad(b, m[12], og_mad(a, m[13], m[14]))));
    float alpha = og_mad(r, m[15], og_mad(g, m[16], og_mad(b, m[17], og_mad(a, m[18], m[19]))));
    color->r = og_min(og_max(red, 0.0f), 1.0f);
    color->g = og_min(og_max(green, 0.0f), 1.0f);
    color->b = og_min(og_max(blue, 0.0f), 1.0f);
    color->a = og_min(og_max(alpha, 0.0f), 1.0f);
    if (!(shader_opaque && filter->alpha_unchanged)) {
        og_stage_premul(color);
    }
}

static void og_filters_apply(const OGFilter *filters, int count, OGColor *color, int opaque)
{
    for (int index = 0; index < count; index++) {
        og_filter_apply(&filters[index], color, opaque);
        opaque = opaque && filters[index].alpha_unchanged;
    }
}

enum { OG_SHADER_EMPTY, OG_SHADER_COLOR, OG_SHADER_GRADIENT, OG_SHADER_BITMAP, OG_SHADER_TRIANGLE, OG_SHADER_BLEND };

enum {
    OG_GEOMETRY_LINEAR,
    OG_GEOMETRY_RADIAL,
    OG_GEOMETRY_SWEEP,
    OG_GEOMETRY_CONICAL_RADIAL,
    OG_GEOMETRY_STRIP,
    OG_GEOMETRY_FOCAL_ON_CIRCLE,
    OG_GEOMETRY_WELL_BEHAVED,
    OG_GEOMETRY_GREATER,
    OG_GEOMETRY_SMALLER
};

enum { OG_LOOKUP_TWO_STOP, OG_LOOKUP_EVENLY, OG_LOOKUP_GENERAL };

typedef struct {
    OGStageMatrix matrix;
    OGStageMatrix post;
    int geometry;
    float p0, p1;
    int mask_nan, mask_degenerates, negate, compensate, unswap;
    int tile;
    int clamp_t;
    int lookup;
    int stop_count;
    float two_factor[4];
    float two_bias[4];
    float *ts;
    float *factors[4];
    float *biases[4];
    int premul;
} OGGradient;

typedef struct {
    OGStageMatrix matrix;
    const uint8_t *pixels;
    Py_ssize_t stride;
    int width, height, format, bytes;
    int tile_x, tile_y;
    int bilinear, fast;
    float scale_x, inverse_x, scale_y, inverse_y;
    float paint_r, paint_g, paint_b;
    int encode;
} OGBitmap;

typedef struct OGShader OGShader;

struct OGShader {
    int kind;
    int opaque;
    int constant;
    OGColor color;
    OGGradient *gradient;
    OGBitmap *bitmap;
    float triangle[12];
    const OGShader *destination;
    const OGShader *source;
    int mode;
};

typedef struct {
    void **blocks;
    size_t block_count, block_capacity;
    Py_buffer **views;
    size_t view_count, view_capacity;
} OGArena;

static void *og_arena_alloc(OGArena *arena, size_t size)
{
    if (arena->block_count == arena->block_capacity) {
        size_t capacity = arena->block_capacity ? arena->block_capacity * 2 : 16;
        void **blocks = realloc(arena->blocks, capacity * sizeof *blocks);
        if (!blocks) {
            PyErr_NoMemory();
            return NULL;
        }
        arena->blocks = blocks;
        arena->block_capacity = capacity;
    }
    void *block = calloc(1, size ? size : 1);
    if (!block) {
        PyErr_NoMemory();
        return NULL;
    }
    arena->blocks[arena->block_count++] = block;
    return block;
}

static Py_buffer *og_arena_view(OGArena *arena, PyObject *object, int writable)
{
    if (arena->view_count == arena->view_capacity) {
        size_t capacity = arena->view_capacity ? arena->view_capacity * 2 : 8;
        Py_buffer **views = realloc(arena->views, capacity * sizeof *views);
        if (!views) {
            PyErr_NoMemory();
            return NULL;
        }
        arena->views = views;
        arena->view_capacity = capacity;
    }
    Py_buffer *view = og_arena_alloc(arena, sizeof *view);
    if (!view) {
        return NULL;
    }
    if (PyObject_GetBuffer(object, view, writable ? PyBUF_WRITABLE : PyBUF_SIMPLE) < 0) {
        return NULL;
    }
    arena->views[arena->view_count++] = view;
    return view;
}

static void og_arena_release(OGArena *arena)
{
    for (size_t index = 0; index < arena->view_count; index++) {
        PyBuffer_Release(arena->views[index]);
    }
    for (size_t index = 0; index < arena->block_count; index++) {
        free(arena->blocks[index]);
    }
    free(arena->views);
    free(arena->blocks);
    memset(arena, 0, sizeof *arena);
}

static void og_shader_set_color(OGShader *shader, OGColor color)
{
    shader->kind = OG_SHADER_COLOR;
    shader->opaque = color.a == 1.0f;
    shader->constant = 1;
    og_stage_premul(&color);
    shader->color = color;
}

typedef struct {
    int count;
    const OGColor *colors;
    const float *positions;
    int tile;
    int premul;
} OGGradientInput;

static const float og_degenerate_threshold = 1.0f / (1 << 15);
static const float og_nearly_zero_default = 1.0f / (1 << 12);

static OGColor og_average_gradient_color(const OGGradientInput *input)
{
    OGColor blend = {0, 0, 0, 0};
    const OGColor *colors = input->colors;
    const float *positions = input->positions;
    int count = input->count;
    float weight_scale = positions ? 0.5f : (float)(0.5 / (count - 1));
    for (int index = 0; index < count - 1; index++) {
        float width = positions ? (positions[index + 1] - positions[index]) : 1.0f;
        float factor = weight_scale * width;
        blend.r += factor * (colors[index + 1].r + colors[index].r);
        blend.g += factor * (colors[index + 1].g + colors[index].g);
        blend.b += factor * (colors[index + 1].b + colors[index].b);
        blend.a += factor * (colors[index + 1].a + colors[index].a);
    }
    if (positions) {
        if (positions[0] > 0.0) {
            blend.r += positions[0] * colors[0].r;
            blend.g += positions[0] * colors[0].g;
            blend.b += positions[0] * colors[0].b;
            blend.a += positions[0] * colors[0].a;
        }
        if (positions[count - 1] < 1.0f) {
            float remainder = 1 - positions[count - 1];
            blend.r += remainder * colors[count - 1].r;
            blend.g += remainder * colors[count - 1].g;
            blend.b += remainder * colors[count - 1].b;
            blend.a += remainder * colors[count - 1].a;
        }
    }
    return blend;
}

static void og_make_degenerate_gradient(OGShader *shader, const OGGradientInput *input)
{
    switch (input->tile) {
    case OG_TILE_DECAL:
        shader->kind = OG_SHADER_EMPTY;
        break;
    case OG_TILE_REPEAT:
    case OG_TILE_MIRROR:
        og_shader_set_color(shader, og_average_gradient_color(input));
        break;
    default:
        og_shader_set_color(shader, input->colors[input->count - 1]);
        break;
    }
}

static inline int og_colors_equal(const OGColor *a, const OGColor *b)
{
    return a->a == b->a && a->r == b->r && a->g == b->g && a->b == b->b;
}

static void og_optimize_stops(OGGradientInput *input)
{
    const float *p = input->positions;
    if (!p || input->count != 3) {
        return;
    }
    int tiles = input->tile == OG_TILE_REPEAT || input->tile == OG_TILE_MIRROR;
    if (og_nearly_equal(p[0], 0.0f, og_nearly_zero_default) && og_nearly_equal(p[1], 0.0f, og_nearly_zero_default)
        && og_nearly_equal(p[2], 1.0f, og_nearly_zero_default)) {
        if (tiles || og_colors_equal(&input->colors[0], &input->colors[1])) {
            input->colors += 1;
            input->positions += 1;
            input->count = 2;
        }
    } else if (og_nearly_equal(p[0], 0.0f, og_nearly_zero_default) && og_nearly_equal(p[1], 1.0f, og_nearly_zero_default)
               && og_nearly_equal(p[2], 1.0f, og_nearly_zero_default)) {
        if (tiles || og_colors_equal(&input->colors[1], &input->colors[2])) {
            input->count = 2;
        }
    }
}

static inline void og_gradient_store_stop(OGGradient *gradient, int stop, const float factor[4], const float bias[4])
{
    for (int channel = 0; channel < 4; channel++) {
        gradient->factors[channel][stop] = factor[channel];
        gradient->biases[channel][stop] = bias[channel];
    }
}

static inline void og_color_to_array(const OGColor *color, float values[4])
{
    values[0] = color->r;
    values[1] = color->g;
    values[2] = color->b;
    values[3] = color->a;
}

static int og_gradient_finish(OGArena *arena, OGShader *shader, OGGradient *gradient, const OGGradientInput *input,
                              const OGMatrix *points_to_unit, const OGMatrix *device, int conical)
{
    int count = input->count;
    int dummy_first = 0, dummy_last = 0;
    if (input->positions) {
        dummy_first = input->positions[0] != 0;
        dummy_last = input->positions[count - 1] != 1.0f;
    }
    int color_count = count + dummy_first + dummy_last;
    OGColor *colors = og_arena_alloc(arena, sizeof(OGColor) * (size_t)color_count);
    float *positions = input->positions ? og_arena_alloc(arena, sizeof(float) * (size_t)color_count) : NULL;
    if (!colors || (input->positions && !positions)) {
        return -1;
    }
    int opaque = 1;
    int cursor = 0;
    if (dummy_first) {
        colors[cursor++] = input->colors[0];
    }
    for (int index = 0; index < count; index++) {
        colors[cursor + index] = input->colors[index];
        opaque = opaque && input->colors[index].a == 1;
    }
    if (dummy_last) {
        colors[cursor + count] = input->colors[count - 1];
    }
    if (positions) {
        float previous = 0;
        int write = 0;
        positions[write++] = previous;
        int start = dummy_first ? 0 : 1;
        int end = count + dummy_last;
        int uniform = 1;
        float step = input->positions[start] - previous;
        for (int index = start; index < end; index++) {
            float current = (index == count) ? 1 : og_pin(input->positions[index], previous, 1);
            uniform &= og_nearly_equal(step, current - previous, og_nearly_zero_default);
            positions[write++] = previous = current;
        }
        if (uniform) {
            positions = NULL;
        }
    }
    OGMatrix total;
    og_matrix_concat(&total, points_to_unit, device);
    og_stage_matrix_init(&gradient->matrix, &total);
    gradient->tile = input->tile;
    gradient->clamp_t = positions == NULL;
    int premul_interpolation = input->premul;
    float stops = (float)(color_count - 1);
    if (color_count == 2 && positions == NULL) {
        OGColor left = colors[0], right = colors[1];
        if (premul_interpolation) {
            og_stage_premul(&left);
            og_stage_premul(&right);
        }
        gradient->lookup = OG_LOOKUP_TWO_STOP;
        gradient->two_factor[0] = right.r - left.r;
        gradient->two_factor[1] = right.g - left.g;
        gradient->two_factor[2] = right.b - left.b;
        gradient->two_factor[3] = right.a - left.a;
        og_color_to_array(&left, gradient->two_bias);
    } else {
        int capacity = color_count + 1 > 8 ? color_count + 1 : 8;
        float *storage = og_arena_alloc(arena, sizeof(float) * (size_t)capacity * 9);
        if (!storage) {
            return -1;
        }
        for (int channel = 0; channel < 4; channel++) {
            gradient->factors[channel] = storage + capacity * channel;
            gradient->biases[channel] = storage + capacity * (4 + channel);
        }
        gradient->ts = storage + capacity * 8;
        const float zero[4] = {0, 0, 0, 0};
        if (positions == NULL) {
            OGColor left = colors[0];
            if (premul_interpolation) {
                og_stage_premul(&left);
            }
            for (int index = 0; index < color_count - 1; index++) {
                OGColor right = colors[index + 1];
                if (premul_interpolation) {
                    og_stage_premul(&right);
                }
                float factor[4] = {(right.r - left.r) * stops, (right.g - left.g) * stops, (right.b - left.b) * stops, (right.a - left.a) * stops};
                float fraction = (float)index / stops;
                float bias[4] = {left.r - factor[0] * fraction, left.g - factor[1] * fraction, left.b - factor[2] * fraction,
                                 left.a - factor[3] * fraction};
                og_gradient_store_stop(gradient, index, factor, bias);
                left = right;
            }
            float last[4];
            og_color_to_array(&left, last);
            og_gradient_store_stop(gradient, color_count - 1, zero, last);
            gradient->stop_count = color_count;
            gradient->lookup = OG_LOOKUP_EVENLY;
        } else {
            int first_stop, last_stop;
            if (color_count > 2) {
                first_stop = !og_colors_equal(&colors[0], &colors[1]) ? 0 : 1;
                last_stop = !og_colors_equal(&colors[color_count - 2], &colors[color_count - 1]) ? color_count - 1 : color_count - 2;
            } else {
                first_stop = 0;
                last_stop = 1;
            }
            int stop_count = 0;
            float t_left = positions[first_stop];
            OGColor left = colors[first_stop];
            if (premul_interpolation) {
                og_stage_premul(&left);
            }
            float values[4];
            og_color_to_array(&left, values);
            og_gradient_store_stop(gradient, stop_count++, zero, values);
            for (int index = first_stop; index < last_stop; index++) {
                float t_right = positions[index + 1];
                OGColor right = colors[index + 1];
                if (premul_interpolation) {
                    og_stage_premul(&right);
                }
                if (t_left < t_right) {
                    float span = t_right - t_left;
                    float factor[4] = {(right.r - left.r) / span, (right.g - left.g) / span, (right.b - left.b) / span, (right.a - left.a) / span};
                    float bias[4] = {left.r - factor[0] * t_left, left.g - factor[1] * t_left, left.b - factor[2] * t_left,
                                     left.a - factor[3] * t_left};
                    gradient->ts[stop_count] = t_left;
                    og_gradient_store_stop(gradient, stop_count, factor, bias);
                    stop_count += 1;
                }
                t_left = t_right;
                left = right;
            }
            gradient->ts[stop_count] = t_left;
            og_color_to_array(&left, values);
            og_gradient_store_stop(gradient, stop_count++, zero, values);
            gradient->stop_count = stop_count;
            gradient->lookup = OG_LOOKUP_GENERAL;
        }
    }
    gradient->premul = !premul_interpolation && !opaque;
    shader->kind = OG_SHADER_GRADIENT;
    shader->gradient = gradient;
    shader->opaque = !conical && opaque && input->tile != OG_TILE_DECAL;
    shader->constant = 0;
    return 0;
}

static OGGradient *og_new_gradient(OGArena *arena, int geometry)
{
    OGGradient *gradient = og_arena_alloc(arena, sizeof *gradient);
    if (gradient) {
        gradient->geometry = geometry;
        gradient->post.kind = OG_STAGE_MATRIX_NONE;
    }
    return gradient;
}

static int og_make_linear(OGArena *arena, OGShader *shader, const OGMatrix *device, float x0, float y0, float x1, float y1, OGGradientInput input)
{
    float dx = x1 - x0, dy = y1 - y0;
    float length = og_point_length(dx, dy);
    if (!isfinite(length)) {
        PyErr_SetString(PyExc_ValueError, "linear gradient end points must be finite");
        return -1;
    }
    if (input.count == 1) {
        og_shader_set_color(shader, input.colors[0]);
        return 0;
    }
    if (og_nearly_zero(length, og_degenerate_threshold)) {
        og_make_degenerate_gradient(shader, &input);
        return 0;
    }
    og_optimize_stops(&input);
    float inverse = length ? 1.0f / length : 0;
    float vx = dx * inverse, vy = dy * inverse;
    OGMatrix points_to_unit;
    og_matrix_set_sin_cos(&points_to_unit, -vy, vx, x0, y0);
    og_matrix_post_translate(&points_to_unit, -x0, -y0);
    og_matrix_post_scale(&points_to_unit, inverse, inverse);
    OGGradient *gradient = og_new_gradient(arena, OG_GEOMETRY_LINEAR);
    if (!gradient) {
        return -1;
    }
    return og_gradient_finish(arena, shader, gradient, &input, &points_to_unit, device, 0);
}

static int og_make_radial(OGArena *arena, OGShader *shader, const OGMatrix *device, float cx, float cy, float radius, OGGradientInput input)
{
    if (radius < 0) {
        PyErr_SetString(PyExc_ValueError, "radial gradient radius must be >= 0");
        return -1;
    }
    if (input.count == 1) {
        og_shader_set_color(shader, input.colors[0]);
        return 0;
    }
    if (og_nearly_zero(radius, og_degenerate_threshold)) {
        og_make_degenerate_gradient(shader, &input);
        return 0;
    }
    og_optimize_stops(&input);
    float inverse = 1.0f / radius;
    OGMatrix points_to_unit;
    og_matrix_set_translate(&points_to_unit, -cx, -cy);
    og_matrix_post_scale(&points_to_unit, inverse, inverse);
    OGGradient *gradient = og_new_gradient(arena, OG_GEOMETRY_RADIAL);
    if (!gradient) {
        return -1;
    }
    return og_gradient_finish(arena, shader, gradient, &input, &points_to_unit, device, 0);
}

static int og_make_sweep(OGArena *arena, OGShader *shader, const OGMatrix *device, float cx, float cy, OGGradientInput input)
{
    if (input.count == 1) {
        og_shader_set_color(shader, input.colors[0]);
        return 0;
    }
    input.tile = OG_TILE_CLAMP;
    og_optimize_stops(&input);
    float t0 = 0.0f / 360, t1 = 360.0f / 360;
    OGMatrix points_to_unit, scale, translate, post;
    og_matrix_set_translate(&points_to_unit, -cx, -cy);
    og_matrix_set_scale(&scale, 1 / (t1 - t0), 1);
    og_matrix_set_translate(&translate, -t0, 0);
    og_matrix_concat(&post, &scale, &translate);
    OGGradient *gradient = og_new_gradient(arena, OG_GEOMETRY_SWEEP);
    if (!gradient) {
        return -1;
    }
    og_stage_matrix_init(&gradient->post, &post);
    return og_gradient_finish(arena, shader, gradient, &input, &points_to_unit, device, 0);
}

static int og_make_conical(OGArena *arena, OGShader *shader, const OGMatrix *device, float x0, float y0, float r0, float x1, float y1, float r1,
                           OGGradientInput input)
{
    if (r0 < 0 || r1 < 0) {
        PyErr_SetString(PyExc_ValueError, "two point conical gradient radii must be >= 0");
        return -1;
    }
    float center_distance = og_point_length(x0 - x1, y0 - y1);
    if (og_nearly_zero(center_distance, og_degenerate_threshold)) {
        if (og_nearly_equal(r0, r1, og_degenerate_threshold)) {
            if (input.tile == OG_TILE_CLAMP && r1 > og_degenerate_threshold) {
                static const float circle_positions[3] = {0, 1, 1};
                OGColor *colors = og_arena_alloc(arena, sizeof(OGColor) * 3);
                if (!colors) {
                    return -1;
                }
                colors[0] = input.colors[0];
                colors[1] = input.colors[0];
                colors[2] = input.colors[input.count - 1];
                OGGradientInput circle = {3, colors, circle_positions, input.tile, input.premul};
                return og_make_radial(arena, shader, device, x0, y0, r1, circle);
            }
            og_make_degenerate_gradient(shader, &input);
            return 0;
        }
        if (og_nearly_zero(r0, og_degenerate_threshold)) {
            return og_make_radial(arena, shader, device, x0, y0, r1, input);
        }
    }
    if (input.count == 1) {
        OGColor *colors = og_arena_alloc(arena, sizeof(OGColor) * 2);
        if (!colors) {
            return -1;
        }
        colors[0] = colors[1] = input.colors[0];
        input.colors = colors;
        input.positions = NULL;
        input.count = 2;
    }
    og_optimize_stops(&input);
    OGMatrix matrix;
    int geometry;
    OGGradient *gradient;
    if (og_nearly_zero(center_distance, og_nearly_zero_default)) {
        float maximum = og_tmax(r0, r1);
        if (og_nearly_zero(maximum, og_nearly_zero_default) || og_nearly_equal(r0, r1, og_nearly_zero_default)) {
            PyErr_SetString(PyExc_ValueError, "degenerate two point conical gradient");
            return -1;
        }
        float scale = 1 / maximum;
        og_matrix_set_translate(&matrix, -x1, -y1);
        og_matrix_post_scale(&matrix, scale, scale);
        gradient = og_new_gradient(arena, OG_GEOMETRY_CONICAL_RADIAL);
        if (!gradient) {
            return -1;
        }
        float radius_delta = r1 - r0;
        OGMatrix bias_matrix, scale_matrix, post;
        og_matrix_set_translate(&bias_matrix, -r0 / radius_delta, 0);
        og_matrix_set_scale(&scale_matrix, maximum / radius_delta, 1);
        og_matrix_concat(&post, &bias_matrix, &scale_matrix);
        og_stage_matrix_init(&gradient->post, &post);
        return og_gradient_finish(arena, shader, gradient, &input, &matrix, device, 1);
    }
    const float centers[4] = {x0, y0, x1, y1};
    const float unit[4] = {0, 0, 1, 0};
    if (!og_matrix_set_poly2(&matrix, centers, unit)) {
        PyErr_SetString(PyExc_ValueError, "degenerate two point conical gradient");
        return -1;
    }
    if (og_nearly_zero(r1 - r0, og_nearly_zero_default)) {
        gradient = og_new_gradient(arena, OG_GEOMETRY_STRIP);
        if (!gradient) {
            return -1;
        }
        float scaled = r0 / center_distance;
        gradient->p0 = scaled * scaled;
        gradient->mask_nan = 1;
        return og_gradient_finish(arena, shader, gradient, &input, &matrix, device, 1);
    }
    float focal_r0 = r0 / center_distance, focal_r1 = r1 / center_distance;
    int swapped = 0;
    float focal_x = focal_r0 / (focal_r0 - focal_r1);
    if (og_nearly_zero(focal_x - 1, og_nearly_zero_default)) {
        og_matrix_post_translate(&matrix, -1, 0);
        og_matrix_post_scale(&matrix, -1, 1);
        float exchange = focal_r0;
        focal_r0 = focal_r1;
        focal_r1 = exchange;
        focal_x = 0;
        swapped = 1;
    }
    const float from[4] = {focal_x, 0, 1, 0};
    const float to[4] = {0, 0, 1, 0};
    OGMatrix focal_matrix;
    if (!og_matrix_set_poly2(&focal_matrix, from, to)) {
        PyErr_SetString(PyExc_ValueError, "degenerate two point conical gradient");
        return -1;
    }
    og_matrix_post_concat(&matrix, &focal_matrix);
    float radius = focal_r1 / fabsf(1 - focal_x);
    int focal_on_circle = og_nearly_zero(1 - radius, og_nearly_zero_default);
    if (focal_on_circle) {
        og_matrix_post_scale(&matrix, 0.5f, 0.5f);
    } else {
        og_matrix_post_scale(&matrix, radius / (radius * radius - 1), 1 / sqrtf(fabsf(radius * radius - 1)));
    }
    og_matrix_post_scale(&matrix, fabsf(1 - focal_x), fabsf(1 - focal_x));
    int well_behaved = !focal_on_circle && radius > 1;
    if (focal_on_circle) {
        geometry = OG_GEOMETRY_FOCAL_ON_CIRCLE;
    } else if (well_behaved) {
        geometry = OG_GEOMETRY_WELL_BEHAVED;
    } else if (swapped || 1 - focal_x < 0) {
        geometry = OG_GEOMETRY_SMALLER;
    } else {
        geometry = OG_GEOMETRY_GREATER;
    }
    gradient = og_new_gradient(arena, geometry);
    if (!gradient) {
        return -1;
    }
    gradient->p0 = 1 / radius;
    gradient->p1 = focal_x;
    gradient->mask_degenerates = !well_behaved;
    gradient->negate = 1 - focal_x < 0;
    gradient->compensate = !og_nearly_zero(focal_x, og_nearly_zero_default);
    gradient->unswap = swapped;
    return og_gradient_finish(arena, shader, gradient, &input, &matrix, device, 1);
}

static float og_unit_angle(float x, float y)
{
    float x_abs = og_abs(x), y_abs = og_abs(y);
    float slope = og_min(x_abs, y_abs) / og_max(x_abs, y_abs);
    float s = slope * slope;
    float phi = slope * (0.15912117063999176025390625f
                         + s * (-5.185396969318389892578125e-2f + s * (2.476101927459239959716796875e-2f + s * (-7.0547382347285747528076171875e-3f))));
    phi = x_abs < y_abs ? 1.0f / 4.0f - phi : phi;
    phi = x < 0.0f ? 1.0f / 2.0f - phi : phi;
    phi = y < 0.0f ? 1.0f - phi : phi;
    phi = phi != phi ? 0 : phi;
    return phi;
}

static void og_gradient_eval(const OGGradient *gradient, float x, float y, OGColor *out)
{
    static const OGColor transparent = {0, 0, 0, 0};
    if (!og_stage_matrix_apply(&gradient->matrix, &x, &y)) {
        *out = transparent;
        return;
    }
    float t;
    int keep = 1;
    switch (gradient->geometry) {
    case OG_GEOMETRY_LINEAR:
        t = x;
        break;
    case OG_GEOMETRY_RADIAL:
        t = sqrtf(x * x + y * y);
        break;
    case OG_GEOMETRY_SWEEP:
        t = og_unit_angle(x, y);
        og_stage_matrix_apply(&gradient->post, &t, &y);
        break;
    case OG_GEOMETRY_CONICAL_RADIAL:
        t = sqrtf(x * x + y * y);
        og_stage_matrix_apply(&gradient->post, &t, &y);
        break;
    case OG_GEOMETRY_STRIP:
        t = x + sqrtf(gradient->p0 - y * y);
        break;
    case OG_GEOMETRY_FOCAL_ON_CIRCLE:
        t = x + y * y / x;
        break;
    case OG_GEOMETRY_WELL_BEHAVED:
        t = sqrtf(x * x + y * y) - x * gradient->p0;
        break;
    case OG_GEOMETRY_GREATER:
        t = sqrtf(x * x - y * y) - x * gradient->p0;
        break;
    default:
        t = -sqrtf(x * x - y * y) - x * gradient->p0;
        break;
    }
    if (gradient->mask_nan && t != t) {
        t = 0;
        keep = 0;
    }
    if (gradient->mask_degenerates && (t <= 0 || t != t)) {
        t = 0;
        keep = 0;
    }
    if (gradient->negate) {
        t = -t;
    }
    if (gradient->compensate) {
        t = t + gradient->p1;
    }
    if (gradient->unswap) {
        t = 1 - t;
    }
    int inside = 1;
    switch (gradient->tile) {
    case OG_TILE_MIRROR:
        t = og_clamp01(og_abs((t - 1.0f) - og_two(floorf((t - 1.0f) * 0.5f)) - 1.0f));
        break;
    case OG_TILE_REPEAT:
        t = og_clamp01(t - floorf(t));
        break;
    case OG_TILE_DECAL:
        inside = (0 <= t) && (t < og_from_bits(og_to_bits(1.0f) + 1));
        if (gradient->clamp_t) {
            t = og_clamp01(t);
        }
        break;
    default:
        if (gradient->clamp_t) {
            t = og_clamp01(t);
        }
        break;
    }
    OGColor color;
    if (gradient->lookup == OG_LOOKUP_TWO_STOP) {
        color.r = og_mad(t, gradient->two_factor[0], gradient->two_bias[0]);
        color.g = og_mad(t, gradient->two_factor[1], gradient->two_bias[1]);
        color.b = og_mad(t, gradient->two_factor[2], gradient->two_bias[2]);
        color.a = og_mad(t, gradient->two_factor[3], gradient->two_bias[3]);
    } else {
        int index = 0;
        if (gradient->lookup == OG_LOOKUP_EVENLY) {
            index = og_trunc(t * (float)(gradient->stop_count - 1));
            if (index < 0) {
                index = 0;
            } else if (index > gradient->stop_count - 1) {
                index = gradient->stop_count - 1;
            }
        } else {
            for (int stop = 1; stop < gradient->stop_count; stop++) {
                index += t >= gradient->ts[stop];
            }
        }
        color.r = og_mad(t, gradient->factors[0][index], gradient->biases[0][index]);
        color.g = og_mad(t, gradient->factors[1][index], gradient->biases[1][index]);
        color.b = og_mad(t, gradient->factors[2][index], gradient->biases[2][index]);
        color.a = og_mad(t, gradient->factors[3][index], gradient->biases[3][index]);
    }
    if (!inside) {
        color = transparent;
    }
    if (gradient->premul) {
        og_stage_premul(&color);
    }
    if (!keep) {
        color = transparent;
    }
    *out = color;
}

static inline void og_bitmap_gather(const OGBitmap *bitmap, float x, float y, OGColor *color)
{
    x = og_min(og_max(0.0f, x), og_from_bits(og_to_bits(bitmap->scale_x) - 1));
    y = og_min(og_max(0.0f, y), og_from_bits(og_to_bits(bitmap->scale_y) - 1));
    int column = og_trunc(x);
    int row = og_trunc(y);
    og_load_pixel(bitmap->format, bitmap->pixels + (Py_ssize_t)row * bitmap->stride + (Py_ssize_t)column * bitmap->bytes, color);
}

static inline float og_tile_repeat(float value, float scale, float inverse)
{
    return value - floorf(value * inverse) * scale;
}

static inline float og_tile_mirror(float value, float limit, float inverse)
{
    return og_abs((value - limit) - (limit + limit) * floorf((value - limit) * (inverse * 0.5f)) - limit);
}

static inline void og_bitmap_sample(const OGBitmap *bitmap, float x, float y, OGColor *color)
{
    int inside = 1;
    if (bitmap->tile_x == OG_TILE_DECAL && bitmap->tile_y == OG_TILE_DECAL) {
        inside = (0 <= x) & (x < bitmap->scale_x) & (0 <= y) & (y < bitmap->scale_y);
    } else {
        switch (bitmap->tile_x) {
        case OG_TILE_REPEAT:
            x = og_tile_repeat(x, bitmap->scale_x, bitmap->inverse_x);
            break;
        case OG_TILE_MIRROR:
            x = og_tile_mirror(x, bitmap->scale_x, bitmap->inverse_x);
            break;
        case OG_TILE_DECAL:
            inside = (0 <= x) & (x < bitmap->scale_x);
            break;
        default:
            break;
        }
        switch (bitmap->tile_y) {
        case OG_TILE_REPEAT:
            y = og_tile_repeat(y, bitmap->scale_y, bitmap->inverse_y);
            break;
        case OG_TILE_MIRROR:
            y = og_tile_mirror(y, bitmap->scale_y, bitmap->inverse_y);
            break;
        case OG_TILE_DECAL:
            inside = (0 <= y) & (y < bitmap->scale_y);
            break;
        default:
            break;
        }
    }
    og_bitmap_gather(bitmap, x, y, color);
    if (!inside) {
        color->r = color->g = color->b = color->a = 0;
    }
}

static void og_bitmap_eval(const OGBitmap *bitmap, float x, float y, OGColor *out)
{
    if (!og_stage_matrix_apply(&bitmap->matrix, &x, &y)) {
        out->r = out->g = out->b = out->a = 0;
        return;
    }
    OGColor color;
    if (!bitmap->bilinear) {
        og_bitmap_sample(bitmap, x, y, &color);
    } else if (bitmap->fast) {
        float fx = og_fract(x + 0.5f), fy = og_fract(y + 0.5f);
        color.r = color.g = color.b = color.a = 0;
        for (float dy = -0.5f; dy <= +0.5f; dy += 1.0f) {
            for (float dx = -0.5f; dx <= +0.5f; dx += 1.0f) {
                OGColor sample;
                og_bitmap_gather(bitmap, x + dx, y + dy, &sample);
                float sx = (dx > 0) ? fx : 1.0f - fx;
                float sy = (dy > 0) ? fy : 1.0f - fy;
                float area = sx * sy;
                color.r += sample.r * area;
                color.g += sample.g * area;
                color.b += sample.b * area;
                color.a += sample.a * area;
            }
        }
    } else {
        float fx = og_fract(x + 0.5f), fy = og_fract(y + 0.5f);
        color.r = color.g = color.b = color.a = 0;
        for (int step_y = -1; step_y <= 1; step_y += 2) {
            for (int step_x = -1; step_x <= 1; step_x += 2) {
                OGColor sample;
                og_bitmap_sample(bitmap, x + (step_x * 0.5f), y + (step_y * 0.5f), &sample);
                float scale_x = step_x < 0 ? 1.0f - fx : fx;
                float scale_y = step_y < 0 ? 1.0f - fy : fy;
                float scale = scale_x * scale_y;
                color.r = og_mad(scale, sample.r, color.r);
                color.g = og_mad(scale, sample.g, color.g);
                color.b = og_mad(scale, sample.b, color.b);
                color.a = og_mad(scale, sample.a, color.a);
            }
        }
    }
    if (bitmap->format == OG_FORMAT_A8) {
        color.r = bitmap->paint_r;
        color.g = bitmap->paint_g;
        color.b = bitmap->paint_b;
        og_stage_premul(&color);
    }
    if (bitmap->encode) {
        og_stage_unpremul(&color);
        color.r = og_parametric_channel(&og_srgb_inverse_transfer, color.r);
        color.g = og_parametric_channel(&og_srgb_inverse_transfer, color.g);
        color.b = og_parametric_channel(&og_srgb_inverse_transfer, color.b);
        og_stage_premul(&color);
    }
    *out = color;
}

static void og_bitmap_init(OGBitmap *bitmap, const OGMatrix *device, int filter)
{
    OGMatrix matrix = *device;
    unsigned type = og_matrix_type(&matrix);
    int bilinear = filter;
    if (bilinear && type <= OG_MATRIX_TRANSLATE && matrix.m[OG_MX_TX] == (float)og_trunc(matrix.m[OG_MX_TX])
        && matrix.m[OG_MX_TY] == (float)og_trunc(matrix.m[OG_MX_TY])) {
        bilinear = 0;
    }
    if (!bilinear) {
        if (matrix.m[OG_MX_SX] >= 0) {
            matrix.m[OG_MX_TX] = nextafterf(matrix.m[OG_MX_TX], floorf(matrix.m[OG_MX_TX]));
        }
        if (matrix.m[OG_MX_SY] >= 0) {
            matrix.m[OG_MX_TY] = nextafterf(matrix.m[OG_MX_TY], floorf(matrix.m[OG_MX_TY]));
        }
    }
    og_stage_matrix_init(&bitmap->matrix, &matrix);
    bitmap->bilinear = bilinear;
    bitmap->fast = bilinear && bitmap->format == OG_FORMAT_RGBA8888 && bitmap->tile_x == OG_TILE_CLAMP && bitmap->tile_y == OG_TILE_CLAMP;
    bitmap->bytes = og_format_bytes[bitmap->format];
    bitmap->scale_x = (float)bitmap->width;
    bitmap->inverse_x = 1.0f / (float)bitmap->width;
    bitmap->scale_y = (float)bitmap->height;
    bitmap->inverse_y = 1.0f / (float)bitmap->height;
}

static void og_triangle_init(OGShader *shader, const OGMatrix *device, const float points[6], const uint32_t argb[3])
{
    OGColor colors[3];
    int opaque = 1;
    for (int index = 0; index < 3; index++) {
        colors[index] = og_color_from_argb(argb[index]);
        og_stage_premul(&colors[index]);
        opaque = opaque && (argb[index] >> 24) == 255;
    }
    OGMatrix unit, inverse, device_to_unit;
    og_matrix_set(&unit, points[2] - points[0], points[4] - points[0], points[0], points[3] - points[1], points[5] - points[1], points[1], 0, 0, 1);
    if (!og_matrix_invert(&unit, &inverse)) {
        shader->kind = OG_SHADER_EMPTY;
        return;
    }
    og_matrix_concat(&device_to_unit, &inverse, device);
    float color_matrix[12];
    float c0[4], c1[4], c2[4];
    og_color_to_array(&colors[0], c0);
    og_color_to_array(&colors[1], c1);
    og_color_to_array(&colors[2], c2);
    for (int channel = 0; channel < 4; channel++) {
        color_matrix[channel] = c1[channel] - c0[channel];
        color_matrix[4 + channel] = c2[channel] - c0[channel];
        color_matrix[8 + channel] = c0[channel];
    }
    const float *b = device_to_unit.m;
    for (int channel = 0; channel < 4; channel++) {
        shader->triangle[channel] = color_matrix[channel] * b[OG_MX_SX] + color_matrix[channel + 4] * b[OG_MX_KY];
        shader->triangle[4 + channel] = color_matrix[channel] * b[OG_MX_KX] + color_matrix[channel + 4] * b[OG_MX_SY];
        shader->triangle[8 + channel] = color_matrix[channel] * b[OG_MX_TX] + color_matrix[channel + 4] * b[OG_MX_TY] + color_matrix[8 + channel];
    }
    shader->kind = OG_SHADER_TRIANGLE;
    shader->opaque = opaque;
    shader->constant = 0;
}

static void og_shader_eval(const OGShader *shader, float x, float y, OGColor *out)
{
    switch (shader->kind) {
    case OG_SHADER_COLOR:
        *out = shader->color;
        return;
    case OG_SHADER_GRADIENT:
        og_gradient_eval(shader->gradient, x, y, out);
        return;
    case OG_SHADER_BITMAP:
        og_bitmap_eval(shader->bitmap, x, y, out);
        return;
    case OG_SHADER_TRIANGLE: {
        const float *m = shader->triangle;
        out->r = og_mad(x, m[0], og_mad(y, m[4], m[8]));
        out->g = og_mad(x, m[1], og_mad(y, m[5], m[9]));
        out->b = og_mad(x, m[2], og_mad(y, m[6], m[10]));
        out->a = og_mad(x, m[3], og_mad(y, m[7], m[11]));
        return;
    }
    case OG_SHADER_BLEND: {
        OGColor destination;
        og_shader_eval(shader->destination, x, y, &destination);
        og_shader_eval(shader->source, x, y, out);
        og_blend(shader->mode, out, &destination);
        return;
    }
    default:
        out->r = out->g = out->b = out->a = 0;
        return;
    }
}

typedef struct {
    uint8_t *target;
    Py_ssize_t stride;
    int format;
    int x, y, width, height;
    const OGShader *shader;
    int paint_alpha;
    const OGFilter *filters;
    int filter_count;
    int mode;
    const uint8_t *coverage;
    Py_ssize_t coverage_stride;
    const uint8_t *clip;
    Py_ssize_t clip_stride;
    int dither;
    int mask_coverage;
    const uint8_t *emboss_multiply;
    const uint8_t *emboss_add;
    Py_ssize_t emboss_stride;
} OGDraw;

static void og_draw_run(const OGDraw *job)
{
    const OGShader *shader = job->shader;
    int shader_opaque = shader->opaque && job->paint_alpha == 255;
    int opaque = shader_opaque;
    for (int index = 0; index < job->filter_count; index++) {
        opaque = opaque && job->filters[index].alpha_unchanged;
    }
    float paint_alpha = og_from_byte((uint32_t)job->paint_alpha);
    float dither_rate = (job->dither && job->format == OG_FORMAT_RGBA8888) ? 1 / 255.0f : 0.0f;
    int constant = shader->constant && dither_rate == 0.0f;
    OGColor constant_color = {0, 0, 0, 0};
    if (constant) {
        og_shader_eval(shader, 0.5f, 0.5f, &constant_color);
        if (paint_alpha != 1.0f) {
            constant_color.r = constant_color.r * paint_alpha;
            constant_color.g = constant_color.g * paint_alpha;
            constant_color.b = constant_color.b * paint_alpha;
            constant_color.a = constant_color.a * paint_alpha;
        }
        og_filters_apply(job->filters, job->filter_count, &constant_color, shader_opaque);
        og_stage_clamp_gamut(&constant_color);
        opaque = constant_color.a == 1.0f;
    }
    int mode = job->mode;
    if (opaque && mode == OG_MODE_SRC_OVER) {
        mode = OG_MODE_SRC;
    }
    int prescale = og_mode_prescales_coverage(mode);
    int bytes = og_format_bytes[job->format];
    for (int row = 0; row < job->height; row++) {
        int device_y = job->y + row;
        uint8_t *pixel = job->target + (Py_ssize_t)device_y * job->stride + (Py_ssize_t)job->x * bytes;
        const uint8_t *coverage_row = job->coverage ? job->coverage + (Py_ssize_t)row * job->coverage_stride : NULL;
        const uint8_t *clip_row = job->clip ? job->clip + (Py_ssize_t)row * job->clip_stride : NULL;
        const uint8_t *multiply_row = job->emboss_multiply ? job->emboss_multiply + (Py_ssize_t)row * job->emboss_stride : NULL;
        const uint8_t *add_row = job->emboss_add ? job->emboss_add + (Py_ssize_t)row * job->emboss_stride : NULL;
        for (int column = 0; column < job->width; column++, pixel += bytes) {
            int device_x = job->x + column;
            int coverage = coverage_row ? coverage_row[column] : 255;
            if (clip_row) {
                coverage = og_mul_div_255_round(coverage, clip_row[column]);
            }
            if (coverage == 0) {
                continue;
            }
            int full = !job->mask_coverage && coverage == 255;
            float coverage_value = og_from_byte((uint32_t)coverage);
            OGColor source;
            if (constant) {
                source = constant_color;
            } else {
                og_shader_eval(shader, (float)device_x + 0.5f, (float)device_y + 0.5f, &source);
                if (paint_alpha != 1.0f) {
                    source.r = source.r * paint_alpha;
                    source.g = source.g * paint_alpha;
                    source.b = source.b * paint_alpha;
                    source.a = source.a * paint_alpha;
                }
                og_filters_apply(job->filters, job->filter_count, &source, shader_opaque);
            }
            if (multiply_row) {
                float multiply = og_from_byte(multiply_row[column]);
                float add = og_from_byte(add_row[column]);
                source.r = og_mad(source.r, multiply, add);
                source.g = og_mad(source.g, multiply, add);
                source.b = og_mad(source.b, multiply, add);
            }
            og_stage_clamp_gamut(&source);
            OGColor destination;
            if (full && mode == OG_MODE_SRC) {
                destination = source;
            } else {
                og_load_pixel(job->format, pixel, &destination);
                if (full) {
                    og_blend(mode, &source, &destination);
                } else if (prescale) {
                    source.r = source.r * coverage_value;
                    source.g = source.g * coverage_value;
                    source.b = source.b * coverage_value;
                    source.a = source.a * coverage_value;
                    og_blend(mode, &source, &destination);
                } else {
                    og_blend(mode, &source, &destination);
                    source.r = og_mad(source.r - destination.r, coverage_value, destination.r);
                    source.g = og_mad(source.g - destination.g, coverage_value, destination.g);
                    source.b = og_mad(source.b - destination.b, coverage_value, destination.b);
                    source.a = og_mad(source.a - destination.a, coverage_value, destination.a);
                }
            }
            if (dither_rate > 0.0f) {
                uint32_t dither_x = (uint32_t)device_x;
                uint32_t dither_y = (uint32_t)device_y ^ dither_x;
                uint32_t matrix = (dither_y & 1) << 5 | (dither_x & 1) << 4 | (dither_y & 2) << 2 | (dither_x & 2) << 1
                                | (dither_y & 4) >> 1 | (dither_x & 4) >> 2;
                float dither = (float)matrix * (2 / 128.0f) - (63 / 128.0f);
                source.r += dither_rate * dither;
                source.g += dither_rate * dither;
                source.b += dither_rate * dither;
                source.r = og_max(0.0f, og_min(source.r, source.a));
                source.g = og_max(0.0f, og_min(source.g, source.a));
                source.b = og_max(0.0f, og_min(source.b, source.a));
            }
            og_store_pixel(job->format, pixel, &source);
        }
    }
}

typedef struct OGEdge {
    struct OGEdge *next;
    struct OGEdge *prev;
    int32_t x;
    int32_t dx;
    int32_t first_y;
    int32_t last_y;
    int winding;
} OGEdge;

static inline int32_t og_fixed_mul(int32_t a, int32_t b)
{
    return (int32_t)(((int64_t)a * b) >> 16);
}

static inline int32_t og_fdot6_div(int32_t a, int32_t b)
{
    if (a == (int16_t)a) {
        return (int32_t)((uint32_t)a << 16) / b;
    }
    int64_t quotient = ((int64_t)a * 65536) / b;
    if (quotient > INT32_MAX) {
        return INT32_MAX;
    }
    if (quotient < INT32_MIN) {
        return INT32_MIN;
    }
    return (int32_t)quotient;
}

static int og_edge_set_line(OGEdge *edge, float x0f, float y0f, float x1f, float y1f, int shift)
{
    float scale = (float)(1 << (shift + 6));
    int32_t x0 = og_trunc(x0f * scale);
    int32_t y0 = og_trunc(y0f * scale);
    int32_t x1 = og_trunc(x1f * scale);
    int32_t y1 = og_trunc(y1f * scale);
    int winding = 1;
    if (y0 > y1) {
        int32_t exchange = x0;
        x0 = x1;
        x1 = exchange;
        exchange = y0;
        y0 = y1;
        y1 = exchange;
        winding = -1;
    }
    int32_t top = (y0 + 32) >> 6;
    int32_t bottom = (y1 + 32) >> 6;
    if (top == bottom) {
        return 0;
    }
    int32_t slope = og_fdot6_div(x1 - x0, y1 - y0);
    int32_t dy = (int32_t)((uint32_t)top << 6) + 32 - y0;
    edge->x = (int32_t)((uint32_t)(x0 + og_fixed_mul(slope, dy)) << 10);
    edge->dx = slope;
    edge->first_y = top;
    edge->last_y = bottom - 1;
    edge->winding = winding;
    return 1;
}

static float og_pin_unsorted_float(float value, float limit0, float limit1)
{
    if (limit1 < limit0) {
        float exchange = limit0;
        limit0 = limit1;
        limit1 = exchange;
    }
    if (value < limit0) {
        value = limit0;
    } else if (value > limit1) {
        value = limit1;
    }
    return value;
}

static double og_pin_unsorted_double(double value, double limit0, double limit1)
{
    if (limit1 < limit0) {
        double exchange = limit0;
        limit0 = limit1;
        limit1 = exchange;
    }
    if (value < limit0) {
        value = limit0;
    } else if (value > limit1) {
        value = limit1;
    }
    return value;
}

static float og_sect_with_horizontal(const float source[4], float y)
{
    float dy = source[3] - source[1];
    if (og_nearly_zero(dy, og_nearly_zero_default)) {
        return (source[0] + source[2]) * 0.5f;
    }
    double x0 = source[0], y0 = source[1], x1 = source[2], y1 = source[3];
    double result = x0 + ((double)y - y0) * (x1 - x0) / (y1 - y0);
    return (float)og_pin_unsorted_double(result, x0, x1);
}

static float og_sect_clamp_with_vertical(const float source[4], float x)
{
    float dx = source[2] - source[0];
    float y;
    if (og_nearly_zero(dx, og_nearly_zero_default)) {
        y = (source[1] + source[3]) * 0.5f;
    } else {
        double x0 = source[0], y0 = source[1], x1 = source[2], y1 = source[3];
        y = (float)(y0 + ((double)x - x0) * (y1 - y0) / (x1 - x0));
    }
    return og_pin_unsorted_float(y, source[1], source[3]);
}

static int og_clip_line(const float points[4], float left, float top, float right, float bottom, float lines[8])
{
    int index0, index1;
    if (points[1] < points[3]) {
        index0 = 0;
        index1 = 1;
    } else {
        index0 = 1;
        index1 = 0;
    }
    if (points[index1 * 2 + 1] <= top) {
        return 0;
    }
    if (points[index0 * 2 + 1] >= bottom) {
        return 0;
    }
    float chopped[4];
    memcpy(chopped, points, sizeof chopped);
    if (points[index0 * 2 + 1] < top) {
        chopped[index0 * 2] = og_sect_with_horizontal(points, top);
        chopped[index0 * 2 + 1] = top;
    }
    if (chopped[index1 * 2 + 1] > bottom) {
        chopped[index1 * 2] = og_sect_with_horizontal(points, bottom);
        chopped[index1 * 2 + 1] = bottom;
    }
    float storage[8];
    const float *result;
    int line_count = 1;
    int reverse;
    if (points[0] < points[2]) {
        index0 = 0;
        index1 = 1;
        reverse = 0;
    } else {
        index0 = 1;
        index1 = 0;
        reverse = 1;
    }
    if (chopped[index1 * 2] <= left) {
        chopped[0] = chopped[2] = left;
        result = chopped;
        reverse = 0;
    } else if (chopped[index0 * 2] >= right) {
        return 0;
    } else {
        float *cursor = storage;
        if (chopped[index0 * 2] < left) {
            cursor[0] = left;
            cursor[1] = chopped[index0 * 2 + 1];
            cursor += 2;
            cursor[0] = left;
            cursor[1] = og_sect_clamp_with_vertical(chopped, left);
        } else {
            cursor[0] = chopped[index0 * 2];
            cursor[1] = chopped[index0 * 2 + 1];
        }
        cursor += 2;
        if (chopped[index1 * 2] > right) {
            cursor[0] = right;
            cursor[1] = og_sect_clamp_with_vertical(chopped, right);
            cursor += 2;
            cursor[0] = right;
            cursor[1] = chopped[index1 * 2 + 1];
        } else {
            cursor[0] = chopped[index1 * 2];
            cursor[1] = chopped[index1 * 2 + 1];
        }
        line_count = (int)((cursor - storage) / 2);
        result = storage;
    }
    if (reverse) {
        for (int index = 0; index <= line_count; index++) {
            lines[(line_count - index) * 2] = result[index * 2];
            lines[(line_count - index) * 2 + 1] = result[index * 2 + 1];
        }
    } else {
        memcpy(lines, result, sizeof(float) * 2 * (size_t)(line_count + 1));
    }
    return line_count;
}

typedef struct {
    uint8_t *mask;
    Py_ssize_t stride;
    int width, height;
    int shift;
    int inverse;
    int previous_x;
    int first_x;
    int last_x;
} OGScan;

static void og_scan_emit(OGScan *scan, int x, int y, int width)
{
    if (scan->shift == 0) {
        if (y < 0 || y >= scan->height) {
            return;
        }
        int start = x < 0 ? 0 : x;
        int stop = x + width > scan->width ? scan->width : x + width;
        if (stop > start) {
            memset(scan->mask + (Py_ssize_t)y * scan->stride + start, 0xff, (size_t)(stop - start));
        }
        return;
    }
    int pixel_y = y >> 2;
    if (y < 0 || pixel_y >= scan->height) {
        return;
    }
    if (x < 0) {
        width += x;
        x = 0;
    }
    int limit = scan->width << 2;
    int stop = x + width;
    if (stop > limit) {
        stop = limit;
    }
    if (stop <= x) {
        return;
    }
    int start = x;
    int fb = start & 3;
    int fe = stop & 3;
    int n = (stop >> 2) - (start >> 2) - 1;
    if (n < 0) {
        fb = fe - fb;
        n = 0;
        fe = 0;
    } else {
        if (fb == 0) {
            n += 1;
        } else {
            fb = 4 - fb;
        }
    }
    int max_value = 64 - (((y & 3) + 1) >> 2);
    uint8_t *row = scan->mask + (Py_ssize_t)pixel_y * scan->stride;
    int pixel = start >> 2;
    if (fb) {
        unsigned sum = row[pixel] + ((unsigned)fb << 4);
        row[pixel] = (uint8_t)(sum - (sum >> 8));
        pixel += 1;
    }
    while (n-- > 0) {
        unsigned sum = row[pixel] + (unsigned)max_value;
        row[pixel] = (uint8_t)(sum - (sum >> 8));
        pixel += 1;
    }
    if (fe) {
        row[pixel] = (uint8_t)(row[pixel] + ((unsigned)fe << 4));
    }
}

static void og_scan_blit(OGScan *scan, int x, int y, int width)
{
    if (scan->inverse) {
        int inverse_width = x - scan->previous_x;
        if (inverse_width > 0) {
            og_scan_emit(scan, scan->previous_x, y, inverse_width);
        }
        scan->previous_x = x + width;
        return;
    }
    og_scan_emit(scan, x, y, width);
}

static void og_scan_prepost(OGScan *scan, int y, int start)
{
    if (start) {
        scan->previous_x = scan->first_x;
    } else {
        int inverse_width = scan->last_x - scan->previous_x;
        if (inverse_width > 0) {
            og_scan_emit(scan, scan->previous_x, y, inverse_width);
        }
    }
}

static inline void og_edge_remove(OGEdge *edge)
{
    edge->prev->next = edge->next;
    edge->next->prev = edge->prev;
}

static inline void og_edge_insert_after(OGEdge *edge, OGEdge *after)
{
    edge->prev = after;
    edge->next = after->next;
    after->next->prev = edge;
    after->next = edge;
}

static void og_edge_backward_insert(OGEdge *edge)
{
    int32_t x = edge->x;
    OGEdge *prev = edge->prev;
    while (prev->prev && prev->x > x) {
        prev = prev->prev;
    }
    if (prev->next != edge) {
        og_edge_remove(edge);
        og_edge_insert_after(edge, prev);
    }
}

static void og_edge_insert_new(OGEdge *new_edge, int32_t current_y)
{
    if (new_edge->first_y != current_y) {
        return;
    }
    OGEdge *prev = new_edge->prev;
    if (prev->x <= new_edge->x) {
        return;
    }
    OGEdge *start = prev;
    while (start->prev && start->x > new_edge->x) {
        start = start->prev;
    }
    do {
        OGEdge *next = new_edge->next;
        int placed = 0;
        for (;;) {
            if (start->next == new_edge) {
                placed = 1;
                break;
            }
            OGEdge *after = start->next;
            if (after->x >= new_edge->x) {
                break;
            }
            start = after;
        }
        if (!placed) {
            og_edge_remove(new_edge);
            og_edge_insert_after(new_edge, start);
        }
        start = new_edge;
        new_edge = next;
    } while (new_edge->first_y == current_y);
}

static void og_walk_edges(OGEdge *head, int fill_type, OGScan *scan, int start_y, int stop_y, int right_clip)
{
    int current_y = start_y;
    int winding_mask = (fill_type & 1) ? 1 : -1;
    for (;;) {
        int winding = 0;
        int left = 0;
        OGEdge *current = head->next;
        int32_t previous_x = head->x;
        if (scan->inverse) {
            og_scan_prepost(scan, current_y, 1);
        }
        while (current->first_y <= current_y) {
            int x = (int)(((int64_t)current->x + 0x8000) >> 16);
            if ((winding & winding_mask) == 0) {
                left = x;
            }
            winding += current->winding;
            if ((winding & winding_mask) == 0) {
                int width = x - left;
                if (width > 0) {
                    og_scan_blit(scan, left, current_y, width);
                }
            }
            OGEdge *next = current->next;
            if (current->last_y == current_y) {
                og_edge_remove(current);
            } else {
                int32_t new_x = (int32_t)((uint32_t)current->x + (uint32_t)current->dx);
                current->x = new_x;
                if (new_x < previous_x) {
                    og_edge_backward_insert(current);
                } else {
                    previous_x = new_x;
                }
            }
            current = next;
        }
        if ((winding & winding_mask) != 0) {
            int width = right_clip - left;
            if (width > 0) {
                og_scan_blit(scan, left, current_y, width);
            }
        }
        if (scan->inverse) {
            og_scan_prepost(scan, current_y, 0);
        }
        current_y += 1;
        if (current_y >= stop_y) {
            break;
        }
        og_edge_insert_new(current, current_y);
    }
}

static int og_compare_edges(const void *first, const void *second)
{
    const OGEdge *a = *(const OGEdge *const *)first;
    const OGEdge *b = *(const OGEdge *const *)second;
    if (a->first_y != b->first_y) {
        return a->first_y < b->first_y ? -1 : 1;
    }
    if (a->x != b->x) {
        return a->x < b->x ? -1 : 1;
    }
    return 0;
}

typedef struct {
    const float *segments;
    Py_ssize_t count;
    OGEdge *edges;
    OGEdge **list;
    Py_ssize_t capacity;
} OGEdgeStore;

static void og_fill_rows(OGScan *scan, int top, int bottom, int left, int right)
{
    if (top < 0) {
        top = 0;
    }
    if (bottom > scan->height) {
        bottom = scan->height;
    }
    if (left < 0) {
        left = 0;
    }
    if (right > scan->width) {
        right = scan->width;
    }
    for (int y = top; y < bottom; y++) {
        if (right > left) {
            memset(scan->mask + (Py_ssize_t)y * scan->stride + left, 0xff, (size_t)(right - left));
        }
    }
}

static void og_fill_path_edges(OGEdgeStore *store, OGScan *scan, int fill_type, int clip_left, int clip_top, int clip_right, int clip_bottom,
                               int start_y, int stop_y, int shift, int contained)
{
    Py_ssize_t count = 0;
    for (Py_ssize_t index = 0; index < store->count; index++) {
        const float *segment = store->segments + index * 4;
        if (contained) {
            if (og_edge_set_line(&store->edges[count], segment[0], segment[1], segment[2], segment[3], shift)) {
                store->list[count] = &store->edges[count];
                count += 1;
            }
            continue;
        }
        float lines[8];
        int line_count = og_clip_line(segment, (float)clip_left, (float)clip_top, (float)clip_right, (float)clip_bottom, lines);
        for (int line = 0; line < line_count; line++) {
            if (og_edge_set_line(&store->edges[count], lines[line * 2], lines[line * 2 + 1], lines[line * 2 + 2], lines[line * 2 + 3], shift)) {
                store->list[count] = &store->edges[count];
                count += 1;
            }
        }
    }
    int inverse = fill_type >= OG_FILL_INVERSE_WINDING;
    if (count == 0) {
        if (inverse) {
            int top = clip_top > start_y ? clip_top : start_y;
            int bottom = clip_bottom < stop_y ? clip_bottom : stop_y;
            og_fill_rows(scan, top, bottom, clip_left, clip_right);
        }
        return;
    }
    qsort(store->list, (size_t)count, sizeof(OGEdge *), og_compare_edges);
    for (Py_ssize_t index = 1; index < count; index++) {
        store->list[index - 1]->next = store->list[index];
        store->list[index]->prev = store->list[index - 1];
    }
    OGEdge head, tail;
    head.prev = NULL;
    head.next = store->list[0];
    head.first_y = INT32_MIN;
    head.x = INT32_MIN;
    store->list[0]->prev = &head;
    tail.prev = store->list[count - 1];
    tail.next = NULL;
    tail.first_y = INT32_MAX;
    store->list[count - 1]->next = &tail;
    start_y = (int)((uint32_t)start_y << shift);
    stop_y = (int)((uint32_t)stop_y << shift);
    int shifted_top = (int)((uint32_t)clip_top << shift);
    int shifted_bottom = (int)((uint32_t)clip_bottom << shift);
    if (!contained && start_y < shifted_top) {
        start_y = shifted_top;
    }
    if (!contained && stop_y > shifted_bottom) {
        stop_y = shifted_bottom;
    }
    scan->inverse = inverse;
    scan->first_x = (int)((uint32_t)clip_left << shift);
    scan->last_x = (int)((uint32_t)clip_right << shift);
    if (start_y >= stop_y) {
        return;
    }
    og_walk_edges(&head, fill_type, scan, start_y, stop_y, (int)((uint32_t)clip_right << shift));
}

static int og_overflows_short_shift(int value, int shift)
{
    int s = 16 + shift;
    return (int)((int32_t)((uint32_t)value << s) >> s) - value;
}

static void og_fill_edges(uint8_t *mask, Py_ssize_t stride, int width, int height, const float *segments, Py_ssize_t segment_count,
                          int fill_type, int antialias, OGEdge *edges, OGEdge **list)
{
    for (int y = 0; y < height; y++) {
        memset(mask + (Py_ssize_t)y * stride, 0, (size_t)width);
    }
    OGScan scan = {mask, stride, width, height, 0, 0, 0, 0, 0};
    int inverse = fill_type >= OG_FILL_INVERSE_WINDING;
    float left = INFINITY, top = INFINITY, right = -INFINITY, bottom = -INFINITY;
    for (Py_ssize_t index = 0; index < segment_count; index++) {
        const float *segment = segments + index * 4;
        for (int point = 0; point < 2; point++) {
            float x = segment[point * 2], y = segment[point * 2 + 1];
            left = x < left ? x : left;
            right = x > right ? x : right;
            top = y < top ? y : top;
            bottom = y > bottom ? y : bottom;
        }
    }
    OGEdgeStore store = {segments, segment_count, edges, list, segment_count * 3};
    if (segment_count == 0) {
        if (inverse) {
            og_fill_rows(&scan, 0, height, 0, width);
        }
        return;
    }
    if (antialias) {
        const int32_t limit = INT32_MAX >> 2;
        int ir_left = og_saturate_float_to_int(floorf(left));
        int ir_top = og_saturate_float_to_int(floorf(top));
        int ir_right = og_saturate_float_to_int(ceilf(right));
        int ir_bottom = og_saturate_float_to_int(ceilf(bottom));
        int limited_left = ir_left > -limit ? ir_left : -limit;
        int limited_top = ir_top > -limit ? ir_top : -limit;
        int limited_right = ir_right < limit ? ir_right : limit;
        int limited_bottom = ir_bottom < limit ? ir_bottom : limit;
        if (limited_left < limited_right && limited_top < limited_bottom) {
            ir_left = limited_left;
            ir_top = limited_top;
            ir_right = limited_right;
            ir_bottom = limited_bottom;
        }
        int64_t ir_width = (int64_t)ir_right - ir_left;
        int64_t ir_height = (int64_t)ir_bottom - ir_top;
        if (ir_width <= 0 || ir_height <= 0 || ir_width > INT32_MAX || ir_height > INT32_MAX) {
            if (inverse) {
                og_fill_rows(&scan, 0, height, 0, width);
            }
            return;
        }
        int clipped_left = inverse ? 0 : (ir_left > 0 ? ir_left : 0);
        int clipped_top = inverse ? 0 : (ir_top > 0 ? ir_top : 0);
        int clipped_right = inverse ? width : (ir_right < width ? ir_right : width);
        int clipped_bottom = inverse ? height : (ir_bottom < height ? ir_bottom : height);
        if (!inverse && !(clipped_left < clipped_right && clipped_top < clipped_bottom)) {
            return;
        }
        if (!(og_overflows_short_shift(clipped_left, 2) | og_overflows_short_shift(clipped_right, 2) | og_overflows_short_shift(clipped_top, 2)
              | og_overflows_short_shift(clipped_bottom, 2))) {
            if (!(ir_left < width && 0 < ir_right && ir_top < height && 0 < ir_bottom)) {
                if (inverse) {
                    og_fill_rows(&scan, 0, height, 0, width);
                }
                return;
            }
            if (inverse) {
                og_fill_rows(&scan, 0, ir_top, 0, width);
            }
            int contained = ir_left >= 0 && ir_top >= 0 && ir_right <= width && ir_bottom <= height;
            scan.shift = 2;
            og_fill_path_edges(&store, &scan, fill_type, 0, 0, width, height, ir_top, ir_bottom, 2, contained);
            if (inverse) {
                og_fill_rows(&scan, ir_bottom, height, 0, width);
            }
            return;
        }
    }
    int clip_right = width < 16383 ? width : 16383;
    int clip_bottom = height < 16383 ? height : 16383;
    const float large = 536870912.0f;
    if (left < large && -large < right && top < large && -large < bottom) {
        left = og_tmax(left, -large);
        top = og_tmax(top, -large);
        right = og_tmin(right, 536870911.0f);
        bottom = og_tmin(bottom, 536870911.0f);
    }
    int ir_left = og_saturate_double_to_int(ceil((double)left - (0.5 + 1.5 / 64)));
    int ir_top = og_saturate_double_to_int(ceil((double)top - (0.5 + 1.5 / 64)));
    int ir_right = og_saturate_double_to_int(floor((double)right + (0.5 + 1.5 / 64)));
    int ir_bottom = og_saturate_double_to_int(floor((double)bottom + (0.5 + 1.5 / 64)));
    if (!(ir_left < ir_right && ir_top < ir_bottom)) {
        if (inverse) {
            og_fill_rows(&scan, 0, clip_bottom, 0, clip_right);
        }
        return;
    }
    int intersects = ir_left < clip_right && 0 < ir_right && ir_top < clip_bottom && 0 < ir_bottom;
    if (!inverse && !intersects) {
        return;
    }
    int contained = ir_left >= 0 && ir_top >= 0 && ir_right <= clip_right && ir_bottom <= clip_bottom;
    if (inverse) {
        og_fill_rows(&scan, 0, ir_top, 0, clip_right);
    }
    scan.shift = 0;
    og_fill_path_edges(&store, &scan, fill_type, 0, 0, clip_right, clip_bottom, ir_top, ir_bottom, 0, contained);
    if (inverse) {
        og_fill_rows(&scan, ir_bottom, clip_bottom, 0, clip_right);
    }
}

static inline int og_mask_combine(int op, int a, int b)
{
    switch (op) {
    case OG_MASK_DIFFERENCE:
        return og_mul_div_255_round(a, 0xff - b);
    case OG_MASK_INTERSECT:
        return og_mul_div_255_round(a, b);
    case OG_MASK_UNION:
        return a + b - og_mul_div_255_round(a, b);
    case OG_MASK_XOR:
        return a + b - 2 * og_mul_div_255_round(a, b);
    case OG_MASK_REVERSE_DIFFERENCE:
        return og_mul_div_255_round(b, 0xff - a);
    default:
        return b;
    }
}

static void og_mask_op(uint8_t *destination, Py_ssize_t destination_stride, const uint8_t *source, Py_ssize_t source_stride, int width, int height,
                       int op)
{
    for (int y = 0; y < height; y++) {
        uint8_t *out = destination + (Py_ssize_t)y * destination_stride;
        const uint8_t *in = source + (Py_ssize_t)y * source_stride;
        for (int x = 0; x < width; x++) {
            out[x] = (uint8_t)og_mask_combine(op, out[x], in[x]);
        }
    }
}

typedef struct {
    int count;
    double basis[6];
} OGGaussFilter;

static double og_bessel_i0(double t)
{
    double quarter = t * t / 4.0;
    double sum = 1.0;
    double factor = 1.0;
    int k = 1;
    while (factor > 1.0 / 1000000.0) {
        factor *= quarter / (k * k);
        sum += factor;
        k += 1;
    }
    return sum;
}

static double og_bessel_i1(double t)
{
    double quarter = t * t / 4.0;
    double sum = t / 2.0;
    double factor = sum;
    int k = 1;
    while (factor > 1.0 / 1000000.0) {
        factor *= quarter / (k * (k + 1));
        sum += factor;
        k += 1;
    }
    return sum;
}

static void og_gauss_filter_init(OGGaussFilter *filter, double sigma)
{
    double variance = sigma * sigma;
    double d = exp(variance);
    double bessel[7] = {og_bessel_i0(variance), og_bessel_i1(variance), 0, 0, 0, 0, 0};
    double *gauss = filter->basis;
    gauss[0] = bessel[0] / d;
    gauss[1] = bessel[1] / d;
    int n = 1;
    while (n < 5 && gauss[n] > 1.0 / 100.0) {
        bessel[n + 1] = -(2 * n / variance) * bessel[n] + bessel[n - 1];
        gauss[n + 1] = bessel[n + 1] / d;
        n += 1;
    }
    double sum = 0;
    for (int index = n - 1; index >= 1; index--) {
        sum += 2 * gauss[index];
    }
    sum += gauss[0];
    for (int index = 0; index < n; index++) {
        gauss[index] /= sum;
    }
    sum = 0;
    for (int index = n - 1; index >= 1; index--) {
        sum += 2 * gauss[index];
    }
    gauss[0] = 1 - sum;
    filter->count = n;
}

static inline uint16_t og_mul_hi16(uint16_t a, uint16_t b)
{
    return (uint16_t)(((uint32_t)a * b) >> 16);
}

typedef struct {
    uint64_t weight;
    int border;
    int sliding_window;
    int pass0, pass1, pass2;
} OGPlanGauss;

static void og_plan_gauss_init(OGPlanGauss *plan, double sigma)
{
    const double pi = 3.14159265358979323846264338327950288;
    int possible = (int)floor(sigma * 3 * sqrt(2 * pi) / 4 + 0.5);
    int window = possible > 1 ? possible : 1;
    plan->pass0 = window - 1;
    plan->pass1 = window - 1;
    plan->pass2 = (window & 1) == 1 ? window - 1 : window;
    plan->border = (window & 1) == 1 ? 3 * ((window - 1) / 2) : 3 * (window / 2) - 1;
    plan->sliding_window = 2 * plan->border + 1;
    int64_t window2 = (int64_t)window * window;
    int64_t window3 = window2 * window;
    int64_t divisor = (window & 1) == 1 ? window3 : window3 + window2;
    plan->weight = (uint64_t)round(1.0 / (double)divisor * (double)(1ull << 32));
}

static inline uint8_t og_plan_scale(const OGPlanGauss *plan, uint32_t sum)
{
    return (uint8_t)((plan->weight * sum + ((uint64_t)1 << 31)) >> 32);
}

static void og_plan_blur(const OGPlanGauss *plan, uint32_t *buffer, const uint8_t *source, int width, uint8_t *destination,
                         Py_ssize_t destination_stride, int destination_count)
{
    uint32_t *buffer0 = buffer;
    uint32_t *buffer0_end = buffer0 + plan->pass0;
    uint32_t *buffer1 = buffer0_end;
    uint32_t *buffer1_end = buffer1 + plan->pass1;
    uint32_t *buffer2 = buffer1_end;
    uint32_t *buffer2_end = buffer2 + plan->pass2;
    size_t total = (size_t)(buffer2_end - buffer0);
    int no_change = plan->sliding_window > width ? plan->sliding_window - width : 0;
    uint32_t *cursor0 = buffer0, *cursor1 = buffer1, *cursor2 = buffer2;
    memset(buffer0, 0, total * sizeof *buffer0);
    uint32_t sum0 = 0, sum1 = 0, sum2 = 0;
    uint8_t *out = destination;
    for (int index = 0; index < width + no_change; index++) {
        uint32_t leading = index < width ? source[index] : 0;
        sum0 += leading;
        sum1 += sum0;
        sum2 += sum1;
        *out = og_plan_scale(plan, sum2);
        sum2 -= *cursor2;
        *cursor2 = sum1;
        cursor2 = (cursor2 + 1) < buffer2_end ? cursor2 + 1 : buffer2;
        sum1 -= *cursor1;
        *cursor1 = sum0;
        cursor1 = (cursor1 + 1) < buffer1_end ? cursor1 + 1 : buffer1;
        sum0 -= *cursor0;
        *cursor0 = leading;
        cursor0 = (cursor0 + 1) < buffer0_end ? cursor0 + 1 : buffer0;
        out += destination_stride;
    }
    memset(buffer0, 0, total * sizeof *buffer0);
    sum0 = sum1 = sum2 = 0;
    uint8_t *back = destination + (Py_ssize_t)destination_count * destination_stride;
    int source_index = width;
    while (back > out) {
        back -= destination_stride;
        uint32_t leading = source[--source_index];
        sum0 += leading;
        sum1 += sum0;
        sum2 += sum1;
        *back = og_plan_scale(plan, sum2);
        sum2 -= *cursor2;
        *cursor2 = sum1;
        cursor2 = (cursor2 + 1) < buffer2_end ? cursor2 + 1 : buffer2;
        sum1 -= *cursor1;
        *cursor1 = sum0;
        cursor1 = (cursor1 + 1) < buffer1_end ? cursor1 + 1 : buffer1;
        sum0 -= *cursor0;
        *cursor0 = leading;
        cursor0 = (cursor0 + 1) < buffer0_end ? cursor0 + 1 : buffer0;
    }
}

typedef struct {
    uint8_t *image;
    int width, height;
    int border;
} OGBlurResult;

static int og_mask_blur(const uint8_t *source, Py_ssize_t source_stride, int width, int height, double sigma, OGBlurResult *result)
{
    sigma = sigma < 0.0 ? 0.0 : (sigma > 136.0 ? 136.0 : sigma);
    if (sigma < 2.0) {
        OGGaussFilter filter;
        og_gauss_filter_init(&filter, sigma);
        int radius = filter.count - 1;
        uint16_t factors[6] = {0, 0, 0, 0, 0, 0};
        for (int index = 0; index < filter.count; index++) {
            factors[index] = (uint16_t)round(filter.basis[index] * (1 << 16));
        }
        int destination_width = width + 2 * radius;
        int destination_height = height + 2 * radius;
        uint8_t *vertical = malloc((size_t)destination_height * (size_t)width + 1);
        uint8_t *image = malloc((size_t)destination_height * (size_t)destination_width + 1);
        if (!vertical || !image) {
            free(vertical);
            free(image);
            return -1;
        }
        for (int x = 0; x < width; x++) {
            for (int y = 0; y < destination_height; y++) {
                uint16_t accumulator = 0x80;
                for (int tap = 0; tap <= 2 * radius; tap++) {
                    int source_y = y - 2 * radius + tap;
                    if (source_y >= 0 && source_y < height) {
                        int distance = tap > radius ? tap - radius : radius - tap;
                        accumulator = (uint16_t)(accumulator + og_mul_hi16((uint16_t)(source[(Py_ssize_t)source_y * source_stride + x] << 8), factors[distance]));
                    }
                }
                vertical[(size_t)y * (size_t)width + (size_t)x] = (uint8_t)(accumulator >> 8);
            }
        }
        for (int y = 0; y < destination_height; y++) {
            const uint8_t *row = vertical + (size_t)y * (size_t)width;
            uint8_t *out = image + (size_t)y * (size_t)destination_width;
            for (int x = 0; x < destination_width; x++) {
                uint16_t accumulator = 0x80;
                for (int tap = 0; tap <= 2 * radius; tap++) {
                    int source_x = x - 2 * radius + tap;
                    if (source_x >= 0 && source_x < width) {
                        int distance = tap > radius ? tap - radius : radius - tap;
                        accumulator = (uint16_t)(accumulator + og_mul_hi16((uint16_t)(row[source_x] << 8), factors[distance]));
                    }
                }
                out[x] = (uint8_t)(accumulator >> 8);
            }
        }
        free(vertical);
        result->image = image;
        result->width = destination_width;
        result->height = destination_height;
        result->border = radius;
        return 0;
    }
    OGPlanGauss plan;
    og_plan_gauss_init(&plan, sigma);
    int border = plan.border;
    int destination_width = width + 2 * border;
    int destination_height = height + 2 * border;
    size_t buffer_size = (size_t)(plan.pass0 + plan.pass1 + plan.pass2);
    uint32_t *buffer = malloc((buffer_size + 1) * sizeof *buffer);
    uint8_t *transposed = malloc((size_t)height * (size_t)destination_width + 1);
    uint8_t *image = malloc((size_t)destination_width * (size_t)destination_height + 1);
    uint8_t *row = malloc((size_t)width + 1);
    if (!buffer || !transposed || !image || !row) {
        free(buffer);
        free(transposed);
        free(image);
        free(row);
        return -1;
    }
    for (int y = 0; y < height; y++) {
        memcpy(row, source + (Py_ssize_t)y * source_stride, (size_t)width);
        og_plan_blur(&plan, buffer, row, width, transposed + y, height, destination_width);
    }
    for (int y = 0; y < destination_width; y++) {
        og_plan_blur(&plan, buffer, transposed + (size_t)y * (size_t)height, height, image + y, destination_width, destination_height);
    }
    free(buffer);
    free(transposed);
    free(row);
    result->image = image;
    result->width = destination_width;
    result->height = destination_height;
    result->border = border;
    return 0;
}

static inline int og_mask_has_no_blur(double sigma)
{
    sigma = sigma < 0.0 ? 0.0 : (sigma > 136.0 ? 136.0 : sigma);
    return 3 * sigma <= 1;
}

static int og_box_blur_style(const uint8_t *source, Py_ssize_t source_stride, int width, int height, double sigma, int style, OGBlurResult *result)
{
    OGBlurResult blur;
    if (og_mask_blur(source, source_stride, width, height, sigma, &blur) < 0) {
        return -1;
    }
    int border = blur.border;
    if (style == OG_BLUR_SOLID) {
        for (int y = 0; y < height; y++) {
            const uint8_t *in = source + (Py_ssize_t)y * source_stride;
            uint8_t *out = blur.image + (size_t)(y + border) * (size_t)blur.width + (size_t)border;
            for (int x = 0; x < width; x++) {
                int s = in[x], d = out[x];
                out[x] = (uint8_t)(s + d - og_mul_div_255_round(s, d));
            }
        }
    } else if (style == OG_BLUR_OUTER) {
        for (int y = 0; y < height; y++) {
            const uint8_t *in = source + (Py_ssize_t)y * source_stride;
            uint8_t *out = blur.image + (size_t)(y + border) * (size_t)blur.width + (size_t)border;
            for (int x = 0; x < width; x++) {
                if (in[x]) {
                    out[x] = (uint8_t)((out[x] * (256 - in[x])) >> 8);
                }
            }
        }
    } else if (style == OG_BLUR_INNER) {
        uint8_t *image = malloc((size_t)width * (size_t)height + 1);
        if (!image) {
            free(blur.image);
            return -1;
        }
        for (int y = 0; y < height; y++) {
            const uint8_t *in = source + (Py_ssize_t)y * source_stride;
            const uint8_t *blurred = blur.image + (size_t)(y + border) * (size_t)blur.width + (size_t)border;
            uint8_t *out = image + (size_t)y * (size_t)width;
            for (int x = 0; x < width; x++) {
                out[x] = (uint8_t)((blurred[x] * (in[x] + 1)) >> 8);
            }
        }
        free(blur.image);
        result->image = image;
        result->width = width;
        result->height = height;
        result->border = 0;
        return 0;
    }
    *result = blur;
    return 0;
}

static inline int og_nonzero_to_one(int x)
{
    return (int)(((unsigned)(x | -x)) >> 31);
}

static inline int og_neq_to_one(int x, int max)
{
    return (int)(((unsigned)(x - max)) >> 31);
}

static inline int og_neq_to_mask(int x, int max)
{
    return (x - max) >> 31;
}

static inline unsigned og_div255(unsigned x)
{
    return x * ((1 << 24) / 255) >> 24;
}

static int32_t og_sqrt_bits(int32_t x, int count)
{
    uint32_t root = 0;
    uint32_t remainder_high = 0;
    uint32_t remainder_low = (uint32_t)x;
    do {
        root <<= 1;
        remainder_high = (remainder_high << 2) | (remainder_low >> 30);
        remainder_low <<= 2;
        uint32_t test = (root << 1) + 1;
        if (remainder_high >= test) {
            remainder_high -= test;
            root++;
        }
    } while (--count >= 0);
    return (int32_t)root;
}

static void og_emboss(const uint8_t *alpha_plane, uint8_t *multiply, uint8_t *additive, int width, int height, const float direction[3], int ambient,
                      int specular)
{
    const int delta = 32;
    int32_t lx = og_saturate_float_to_int(direction[0] * 65536.0f);
    int32_t ly = og_saturate_float_to_int(direction[1] * 65536.0f);
    int32_t lz = og_saturate_float_to_int(direction[2] * 65536.0f);
    int32_t lz_dot_nz = lz * delta;
    int lz_dot8 = lz >> 8;
    int row_bytes = width;
    int max_y = height - 1;
    int max_x = width - 1;
    int previous_row = 0;
    const uint8_t *alpha = alpha_plane;
    for (int y = 0; y <= max_y; y++) {
        int next_row = og_neq_to_mask(y, max_y) & row_bytes;
        for (int x = 0; x <= max_x; x++) {
            int nx = alpha[x + og_neq_to_one(x, max_x)] - alpha[x - og_nonzero_to_one(x)];
            int ny = alpha[x + next_row] - alpha[x - previous_row];
            int32_t numerator = lx * nx + ly * ny + lz_dot_nz;
            int mul = ambient;
            int add = 0;
            if (numerator > 0) {
                int denominator = og_sqrt_bits(nx * nx + ny * ny + delta * delta, 15);
                int32_t dot = numerator / denominator;
                dot >>= 8;
                mul = mul + dot < 255 ? mul + dot : 255;
                int hilite = (2 * dot - lz_dot8) * lz_dot8 >> 8;
                if (hilite > 0) {
                    hilite = hilite > 255 ? 255 : hilite;
                    add = hilite;
                    for (int index = specular >> 4; index > 0; --index) {
                        add = (int)og_div255((unsigned)(add * hilite));
                    }
                }
            }
            multiply[x] = (uint8_t)mul;
            additive[x] = (uint8_t)add;
        }
        alpha += row_bytes;
        multiply += row_bytes;
        additive += row_bytes;
        previous_row = row_bytes;
    }
}

static int og_calculate_window(double sigma)
{
    const double pi = 3.14159265358979323846264338327950288;
    sigma = sigma < 0.0 ? 0.0 : (sigma > 136.0 ? 136.0 : sigma);
    int possible = (int)floor(sigma * 3 * sqrt(2 * pi) / 4 + 0.5);
    return possible > 1 ? possible : 1;
}

static int og_calculate_border(int window)
{
    return (window & 1) == 1 ? 3 * ((window - 1) / 2) : 3 * (window / 2) - 1;
}

typedef struct {
    uint32_t *buffer01_start, *buffer01_end, *buffer2_start, *buffer2_end;
    uint32_t *buffer01_cursor, *buffer2_cursor;
    uint32_t sum0[4], sum1[4], sum2[4];
    uint32_t weight;
} OGBoxPass;

static inline void og_box_pass_process(OGBoxPass *pass, const uint32_t leading[4], uint32_t value[4])
{
    for (int channel = 0; channel < 4; channel++) {
        pass->sum0[channel] += leading[channel];
        pass->sum1[channel] += pass->sum0[channel];
        pass->sum2[channel] += pass->sum1[channel];
        value[channel] = (uint32_t)(((uint64_t)pass->sum2[channel] * pass->weight) >> 32);
        pass->sum2[channel] -= pass->buffer2_cursor[channel];
        pass->buffer2_cursor[channel] = pass->sum1[channel];
    }
    pass->buffer2_cursor = (pass->buffer2_cursor + 4) < pass->buffer2_end ? pass->buffer2_cursor + 4 : pass->buffer2_start;
    for (int channel = 0; channel < 4; channel++) {
        pass->sum1[channel] -= pass->buffer01_cursor[4 + channel];
        pass->buffer01_cursor[4 + channel] = pass->sum0[channel];
        pass->sum0[channel] -= pass->buffer01_cursor[channel];
        pass->buffer01_cursor[channel] = leading[channel];
    }
    pass->buffer01_cursor = (pass->buffer01_cursor + 8) < pass->buffer01_end ? pass->buffer01_cursor + 8 : pass->buffer01_start;
}

static inline void og_box_pass_load(const uint8_t *pointer, uint32_t leading[4])
{
    for (int channel = 0; channel < 4; channel++) {
        leading[channel] = pointer[channel];
    }
}

static inline void og_box_pass_store(uint8_t *pointer, const uint32_t value[4])
{
    for (int channel = 0; channel < 4; channel++) {
        pointer[channel] = (uint8_t)value[channel];
    }
}

static void og_blur_one_direction(uint32_t *buffer, int window, int source_left, int source_right, int destination_right, const uint8_t *source,
                                  Py_ssize_t source_x_stride, Py_ssize_t source_y_stride, int source_lines, uint8_t *destination,
                                  Py_ssize_t destination_x_stride, Py_ssize_t destination_y_stride)
{
    int pass0_count = window - 1;
    int pass1_count = window - 1;
    int pass2_count = (window & 1) == 1 ? window - 1 : window;
    OGBoxPass pass;
    pass.buffer01_start = buffer;
    pass.buffer2_start = buffer + (size_t)(pass0_count + pass1_count) * 4;
    pass.buffer01_end = pass.buffer2_start;
    pass.buffer2_end = pass.buffer2_start + (size_t)pass2_count * 4;
    int64_t window2 = (int64_t)window * window;
    int64_t window3 = window2 * window;
    int64_t divisor = (window & 1) == 1 ? window3 : window3 + window2;
    pass.weight = (uint32_t)round(1.0 / (double)divisor * (double)(1ull << 32));
    uint32_t half = (uint32_t)((divisor + 1) / 2);
    int border = og_calculate_border(window);
    int source_start = source_left - border;
    int source_end = source_right - border;
    int destination_end = destination_right;
    static const uint32_t zero[4] = {0, 0, 0, 0};
    for (int line = 0; line < source_lines; line++) {
        pass.buffer01_cursor = pass.buffer01_start;
        pass.buffer2_cursor = pass.buffer2_start;
        for (int channel = 0; channel < 4; channel++) {
            pass.sum0[channel] = 0;
            pass.sum1[channel] = 0;
            pass.sum2[channel] = half;
        }
        memset(pass.buffer01_start, 0, (size_t)(pass.buffer2_end - pass.buffer01_start) * sizeof *buffer);
        int source_index = source_start;
        int destination_index = 0;
        const uint8_t *source_cursor = source;
        uint8_t *destination_cursor = destination;
        uint32_t leading[4], value[4];
        while (destination_index < source_index) {
            memset(destination_cursor, 0, 4);
            destination_cursor += destination_x_stride;
            destination_index++;
        }
        while (destination_index > source_index) {
            if (source_index < source_end) {
                og_box_pass_load(source_cursor, leading);
            } else {
                memcpy(leading, zero, sizeof leading);
            }
            og_box_pass_process(&pass, leading, value);
            source_cursor += source_x_stride;
            source_index++;
        }
        int loop_end = destination_end < source_end ? destination_end : source_end;
        while (destination_index < loop_end) {
            og_box_pass_load(source_cursor, leading);
            og_box_pass_process(&pass, leading, value);
            og_box_pass_store(destination_cursor, value);
            source_cursor += source_x_stride;
            destination_cursor += destination_x_stride;
            destination_index++;
        }
        while (destination_index < destination_end) {
            og_box_pass_process(&pass, zero, value);
            og_box_pass_store(destination_cursor, value);
            destination_cursor += destination_x_stride;
            destination_index++;
        }
        source += source_y_stride;
        destination += destination_y_stride;
    }
}

static void og_cpu_blur(const uint8_t *source, Py_ssize_t source_stride, int source_width, int source_height, int source_left, int source_top,
                        uint8_t *destination, int destination_width, int destination_height, int window_x, int window_y, uint32_t *buffer)
{
    Py_ssize_t destination_stride = (Py_ssize_t)destination_width * 4;
    memset(destination, 0, (size_t)destination_stride * (size_t)destination_height);
    if (window_x <= 1 && window_y <= 1) {
        for (int y = 0; y < source_height; y++) {
            memcpy(destination + (Py_ssize_t)(source_top + y) * destination_stride + (Py_ssize_t)source_left * 4,
                   source + (Py_ssize_t)y * source_stride, (size_t)source_width * 4);
        }
        return;
    }
    const uint8_t *intermediate_source = source;
    Py_ssize_t intermediate_row = source_stride;
    int intermediate_width = source_width;
    uint8_t *intermediate_destination = destination + (Py_ssize_t)source_left * 4;
    if (window_x > 1) {
        uint8_t *rows = destination + (source_top > 0 ? (Py_ssize_t)source_top * destination_stride : 0);
        og_blur_one_direction(buffer, window_x, source_left, source_left + source_width, destination_width, source, 4, source_stride, source_height,
                              rows, 4, destination_stride);
        intermediate_source = rows;
        intermediate_row = destination_stride;
        intermediate_width = destination_width;
        intermediate_destination = destination;
    }
    if (window_y > 1) {
        og_blur_one_direction(buffer, window_y, source_top, source_top + source_height, destination_height, intermediate_source, intermediate_row, 4,
                              intermediate_width, intermediate_destination, destination_stride, 4);
    }
}

static int og_tile_index(int index, int size, int tile)
{
    if (tile == OG_TILE_REPEAT) {
        int value = index % size;
        return value < 0 ? value + size : value;
    }
    if (tile == OG_TILE_MIRROR) {
        int period = size * 2;
        int value = index % period;
        value = value < 0 ? value + period : value;
        return value < size ? value : period - 1 - value;
    }
    return index < 0 ? 0 : (index >= size ? size - 1 : index);
}

static inline uint64_t og_telegram_colors(const uint8_t *pointer)
{
    return pointer[0] + (pointer[1] << 16) + ((uint64_t)pointer[2] << 32) + ((uint64_t)pointer[3] << 48);
}

static inline uint64_t og_telegram_colors565(const uint8_t *pointer)
{
    unsigned value = og_read16(pointer);
    return ((((value & 0xF800u) >> 11) * 255) / 31) + (((((value & 0x07E0u) >> 5) * 255) / 63) << 16) + ((uint64_t)(((value & 0x001Fu) * 255) / 31) << 32);
}

static int og_telegram_fast_blur(int32_t w, int32_t h, Py_ssize_t stride, uint8_t *pix, int32_t radius, int shift, int rgb565)
{
    const int32_t r1 = radius + 1;
    const int32_t bytes = rgb565 ? 2 : 4;
    uint64_t *rgb = malloc(sizeof(uint64_t) * (size_t)w * (size_t)h);
    if (rgb == NULL) {
        return -1;
    }
    int32_t x, y, i;
    Py_ssize_t yw = 0;
    const int32_t we = w - r1;
    for (y = 0; y < h; y++) {
        uint64_t cur = rgb565 ? og_telegram_colors565(&pix[yw]) : og_telegram_colors(&pix[yw]);
        uint64_t rgballsum = (uint64_t)(-radius) * cur;
        uint64_t rgbsum = cur * (uint64_t)((r1 * (r1 + 1)) >> 1);
        for (i = 1; i <= radius; i++) {
            const uint8_t *pointer = &pix[yw + i * bytes];
            cur = rgb565 ? og_telegram_colors565(pointer) : og_telegram_colors(pointer);
            rgbsum += cur * (uint64_t)(r1 - i);
            rgballsum += cur;
        }
        x = 0;
        while (x < w) {
            int32_t start = x < r1 ? 0 : x - r1;
            int32_t end = x < we ? x + r1 : w - 1;
            rgb[y * w + x] = (rgbsum >> shift) & 0x00FF00FF00FF00FFull;
            if (rgb565) {
                rgballsum += og_telegram_colors565(&pix[yw + start * bytes]) - 2 * og_telegram_colors565(&pix[yw + x * bytes])
                           + og_telegram_colors565(&pix[yw + end * bytes]);
            } else {
                rgballsum += og_telegram_colors(&pix[yw + start * bytes]) - 2 * og_telegram_colors(&pix[yw + x * bytes])
                           + og_telegram_colors(&pix[yw + end * bytes]);
            }
            rgbsum += rgballsum;
            x++;
        }
        yw += stride;
    }
    const int32_t he = h - r1;
    for (x = 0; x < w; x++) {
        uint64_t rgballsum = (uint64_t)(-radius) * rgb[x];
        uint64_t rgbsum = rgb[x] * (uint64_t)((r1 * (r1 + 1)) >> 1);
        for (i = 1; i <= radius; i++) {
            rgbsum += rgb[i * w + x] * (uint64_t)(r1 - i);
            rgballsum += rgb[i * w + x];
        }
        y = 0;
        Py_ssize_t yi = (Py_ssize_t)x * bytes;
        while (y < h) {
            int32_t start = y < r1 ? 0 : y - r1;
            int32_t end = y < he ? y + r1 : h - 1;
            uint64_t res = rgbsum >> shift;
            if (rgb565) {
                pix[yi] = (uint8_t)(((res >> 13) & 0xe0) | ((res >> 35) & 0x1f));
                pix[yi + 1] = (uint8_t)((res & 0xf8) | ((res >> 21) & 0x7));
            } else {
                pix[yi] = (uint8_t)res;
                pix[yi + 1] = (uint8_t)(res >> 16);
                pix[yi + 2] = (uint8_t)(res >> 32);
                pix[yi + 3] = (uint8_t)(res >> 48);
            }
            rgballsum += rgb[x + start * w] - 2 * rgb[x + y * w] + rgb[x + end * w];
            rgbsum += rgballsum;
            y++;
            yi += stride;
        }
    }
    free(rgb);
    return 0;
}

static int og_telegram_blur_plan(Py_ssize_t stride, int32_t width, int32_t height, int32_t radius, int *shift, int *rgb565)
{
    if (!width || !height || !stride) {
        return 0;
    }
    *rgb565 = stride == (Py_ssize_t)width * 2;
    *shift = 6;
    if (radius <= 3) {
        if (radius == 1) {
            *shift = 2;
        } else if (radius == 3) {
            *shift = 4;
        } else {
            return 0;
        }
    }
    const int32_t div = radius * 2 + 1;
    if (radius > 15 || div >= width || div >= height || (int64_t)width * height > 150 * 150 || stride > (Py_ssize_t)width * (*rgb565 ? 2 : 4)) {
        return 0;
    }
    return 1;
}

static int og_telegram_stack_blur(uint8_t *pixels, int w, int h, Py_ssize_t stride, int radius)
{
    if (radius < 1) {
        return 0;
    }
    const int wm = w - 1;
    const int hm = h - 1;
    const int64_t wh = (int64_t)w * h;
    const int div = radius + radius + 1;
    const int r1 = radius + 1;
    const int64_t divsum = (int64_t)((div + 1) >> 1) * ((div + 1) >> 1);
    int *stack = calloc((size_t)div * 4, sizeof(int));
    int64_t *vmin = calloc((size_t)(w > h ? w : h) + 1, sizeof(int64_t));
    int *r = calloc((size_t)wh + 1, sizeof(int));
    int *g = calloc((size_t)wh + 1, sizeof(int));
    int *b = calloc((size_t)wh + 1, sizeof(int));
    int *a = calloc((size_t)wh + 1, sizeof(int));
    if (!stack || !vmin || !r || !g || !b || !a) {
        free(stack);
        free(vmin);
        free(r);
        free(g);
        free(b);
        free(a);
        return -1;
    }
    int x, y, i;
    int *sir;
    int64_t routsum, goutsum, boutsum, aoutsum;
    int64_t rinsum, ginsum, binsum, ainsum;
    int64_t rsum, gsum, bsum, asum, p, yp;
    int stackpointer;
    int stackstart;
    int64_t rbs;
    int64_t yi = 0;
    for (y = 0; y < h; y++) {
        ainsum = aoutsum = asum = rinsum = ginsum = binsum = routsum = goutsum = boutsum = rsum = gsum = bsum = 0;
        for (i = -radius; i <= radius; i++) {
            sir = &stack[(i + radius) * 4];
            int clamped = i > 0 ? i : 0;
            clamped = wm < clamped ? wm : clamped;
            Py_ssize_t offset = (Py_ssize_t)y * stride + (Py_ssize_t)clamped * 4;
            sir[0] = pixels[offset];
            sir[1] = pixels[offset + 1];
            sir[2] = pixels[offset + 2];
            sir[3] = pixels[offset + 3];
            rbs = r1 - abs(i);
            rsum += sir[0] * rbs;
            gsum += sir[1] * rbs;
            bsum += sir[2] * rbs;
            asum += sir[3] * rbs;
            if (i > 0) {
                rinsum += sir[0];
                ginsum += sir[1];
                binsum += sir[2];
                ainsum += sir[3];
            } else {
                routsum += sir[0];
                goutsum += sir[1];
                boutsum += sir[2];
                aoutsum += sir[3];
            }
        }
        stackpointer = radius;
        for (x = 0; x < w; x++) {
            r[yi] = (int)(rsum / divsum);
            g[yi] = (int)(gsum / divsum);
            b[yi] = (int)(bsum / divsum);
            a[yi] = (int)(asum / divsum);
            rsum -= routsum;
            gsum -= goutsum;
            bsum -= boutsum;
            asum -= aoutsum;
            stackstart = stackpointer - radius + div;
            sir = &stack[(stackstart % div) * 4];
            routsum -= sir[0];
            goutsum -= sir[1];
            boutsum -= sir[2];
            aoutsum -= sir[3];
            if (y == 0) {
                vmin[x] = x + radius + 1 < wm ? x + radius + 1 : wm;
            }
            Py_ssize_t offset = (Py_ssize_t)y * stride + (Py_ssize_t)vmin[x] * 4;
            sir[0] = pixels[offset];
            sir[1] = pixels[offset + 1];
            sir[2] = pixels[offset + 2];
            sir[3] = pixels[offset + 3];
            rinsum += sir[0];
            ginsum += sir[1];
            binsum += sir[2];
            ainsum += sir[3];
            rsum += rinsum;
            gsum += ginsum;
            bsum += binsum;
            asum += ainsum;
            stackpointer = (stackpointer + 1) % div;
            sir = &stack[(stackpointer % div) * 4];
            routsum += sir[0];
            goutsum += sir[1];
            boutsum += sir[2];
            aoutsum += sir[3];
            rinsum -= sir[0];
            ginsum -= sir[1];
            binsum -= sir[2];
            ainsum -= sir[3];
            yi++;
        }
    }
    for (x = 0; x < w; x++) {
        ainsum = aoutsum = asum = rinsum = ginsum = binsum = routsum = goutsum = boutsum = rsum = gsum = bsum = 0;
        yp = -(int64_t)radius * w;
        for (i = -radius; i <= radius; i++) {
            yi = (yp > 0 ? yp : 0) + x;
            sir = &stack[(i + radius) * 4];
            sir[0] = r[yi];
            sir[1] = g[yi];
            sir[2] = b[yi];
            sir[3] = a[yi];
            rbs = r1 - abs(i);
            rsum += r[yi] * rbs;
            gsum += g[yi] * rbs;
            bsum += b[yi] * rbs;
            asum += a[yi] * rbs;
            if (i > 0) {
                rinsum += sir[0];
                ginsum += sir[1];
                binsum += sir[2];
                ainsum += sir[3];
            } else {
                routsum += sir[0];
                goutsum += sir[1];
                boutsum += sir[2];
                aoutsum += sir[3];
            }
            if (i < hm) {
                yp += w;
            }
        }
        stackpointer = radius;
        for (y = 0; y < h; y++) {
            Py_ssize_t offset = stride * y + (Py_ssize_t)x * 4;
            pixels[offset] = (uint8_t)(rsum / divsum);
            pixels[offset + 1] = (uint8_t)(gsum / divsum);
            pixels[offset + 2] = (uint8_t)(bsum / divsum);
            pixels[offset + 3] = (uint8_t)(asum / divsum);
            rsum -= routsum;
            gsum -= goutsum;
            bsum -= boutsum;
            asum -= aoutsum;
            stackstart = stackpointer - radius + div;
            sir = &stack[(stackstart % div) * 4];
            routsum -= sir[0];
            goutsum -= sir[1];
            boutsum -= sir[2];
            aoutsum -= sir[3];
            if (x == 0) {
                vmin[y] = (int64_t)(y + r1 < hm ? y + r1 : hm) * w;
            }
            p = x + vmin[y];
            sir[0] = r[p];
            sir[1] = g[p];
            sir[2] = b[p];
            sir[3] = a[p];
            rinsum += sir[0];
            ginsum += sir[1];
            binsum += sir[2];
            ainsum += sir[3];
            rsum += rinsum;
            gsum += ginsum;
            bsum += binsum;
            asum += ainsum;
            stackpointer = (stackpointer + 1) % div;
            sir = &stack[stackpointer * 4];
            routsum += sir[0];
            goutsum += sir[1];
            boutsum += sir[2];
            aoutsum += sir[3];
            rinsum -= sir[0];
            ginsum -= sir[1];
            binsum -= sir[2];
            ainsum -= sir[3];
            yi += w;
        }
    }
    free(stack);
    free(vmin);
    free(r);
    free(g);
    free(b);
    free(a);
    return 0;
}

static int og_parse_double(PyObject *object, double *value, const char *name)
{
    double result = PyFloat_AsDouble(object);
    if (result == -1.0 && PyErr_Occurred()) {
        PyErr_Format(PyExc_TypeError, "%s must be a number", name);
        return -1;
    }
    *value = result;
    return 0;
}

static int og_parse_float(PyObject *object, float *value, const char *name)
{
    double result;
    if (og_parse_double(object, &result, name) < 0) {
        return -1;
    }
    *value = (float)result;
    return 0;
}

static int og_parse_argb(PyObject *object, uint32_t *value, const char *name)
{
    PyObject *index = PyNumber_Index(object);
    if (!index) {
        PyErr_Format(PyExc_TypeError, "%s must be an int color", name);
        return -1;
    }
    int overflow = 0;
    long long result = PyLong_AsLongLongAndOverflow(index, &overflow);
    Py_DECREF(index);
    if (result == -1 && PyErr_Occurred()) {
        return -1;
    }
    if (overflow || result < -2147483648LL || result > 4294967295LL) {
        PyErr_Format(PyExc_ValueError, "%s must fit in 32 bits", name);
        return -1;
    }
    *value = (uint32_t)((unsigned long long)result & 0xffffffffull);
    return 0;
}

static int og_parse_int(PyObject *object, int low, int high, int *value, const char *name)
{
    PyObject *index = PyNumber_Index(object);
    if (!index) {
        PyErr_Format(PyExc_TypeError, "%s must be an int", name);
        return -1;
    }
    int overflow = 0;
    long result = PyLong_AsLongAndOverflow(index, &overflow);
    Py_DECREF(index);
    if (result == -1 && PyErr_Occurred()) {
        return -1;
    }
    if (overflow || result < low || result > high) {
        PyErr_Format(PyExc_ValueError, "%s must be in range %d..%d", name, low, high);
        return -1;
    }
    *value = (int)result;
    return 0;
}

static int og_check_range(int value, int low, int high, const char *name)
{
    if (value < low || value > high) {
        PyErr_Format(PyExc_ValueError, "%s must be in range %d..%d, got %d", name, low, high, value);
        return -1;
    }
    return 0;
}

static int og_check_buffer(Py_ssize_t length, Py_ssize_t stride, int x, int y, int width, int height, int bytes, const char *name)
{
    if (x < 0 || y < 0) {
        PyErr_Format(PyExc_ValueError, "%s origin must be non-negative", name);
        return -1;
    }
    if (width < 0 || height < 0) {
        PyErr_Format(PyExc_ValueError, "%s width and height must be non-negative", name);
        return -1;
    }
    if (width == 0 || height == 0) {
        return 0;
    }
    if (stride <= 0) {
        PyErr_Format(PyExc_ValueError, "%s stride must be positive", name);
        return -1;
    }
    int64_t row_end = ((int64_t)x + width) * bytes;
    if ((int64_t)stride < row_end) {
        PyErr_Format(PyExc_ValueError, "%s stride %zd is smaller than the row extent %lld", name, stride, (long long)row_end);
        return -1;
    }
    int64_t rows = (int64_t)y + height - 1;
    if (rows > 0 && (int64_t)stride > (INT64_MAX - row_end) / rows) {
        PyErr_Format(PyExc_ValueError, "%s buffer is too small", name);
        return -1;
    }
    int64_t required = rows * (int64_t)stride + row_end;
    if (required > (int64_t)length) {
        PyErr_Format(PyExc_ValueError, "%s buffer is too small: needs %lld bytes, has %zd", name, (long long)required, length);
        return -1;
    }
    return 0;
}

static int og_parse_format(int format, const char *name)
{
    return og_check_range(format, 0, OG_FORMAT_COUNT - 1, name);
}

static int og_parse_matrix(PyObject *object, OGMatrix *matrix)
{
    PyObject *sequence = PySequence_Fast(object, "shader matrix must be a sequence of 9 numbers");
    if (!sequence) {
        return -1;
    }
    if (PySequence_Fast_GET_SIZE(sequence) != 9) {
        Py_DECREF(sequence);
        PyErr_SetString(PyExc_ValueError, "shader matrix must have 9 elements");
        return -1;
    }
    for (int index = 0; index < 9; index++) {
        if (og_parse_float(PySequence_Fast_GET_ITEM(sequence, index), &matrix->m[index], "shader matrix element") < 0) {
            Py_DECREF(sequence);
            return -1;
        }
    }
    Py_DECREF(sequence);
    return 0;
}

static int og_parse_gradient_input(OGArena *arena, PyObject *colors_object, PyObject *positions_object, int tile, PyObject *premul_object,
                                   OGGradientInput *input)
{
    PyObject *colors = PySequence_Fast(colors_object, "gradient colors must be a sequence of ints");
    if (!colors) {
        return -1;
    }
    Py_ssize_t count = PySequence_Fast_GET_SIZE(colors);
    if (count < 1 || count > INT_MAX / 4) {
        Py_DECREF(colors);
        PyErr_SetString(PyExc_ValueError, "gradient needs at least one color");
        return -1;
    }
    OGColor *values = og_arena_alloc(arena, sizeof(OGColor) * (size_t)count);
    if (!values) {
        Py_DECREF(colors);
        return -1;
    }
    for (Py_ssize_t index = 0; index < count; index++) {
        uint32_t argb;
        if (og_parse_argb(PySequence_Fast_GET_ITEM(colors, index), &argb, "gradient color") < 0) {
            Py_DECREF(colors);
            return -1;
        }
        values[index] = og_color_from_argb(argb);
    }
    Py_DECREF(colors);
    float *positions = NULL;
    if (positions_object != Py_None) {
        PyObject *sequence = PySequence_Fast(positions_object, "gradient positions must be None or a sequence of numbers");
        if (!sequence) {
            return -1;
        }
        if (PySequence_Fast_GET_SIZE(sequence) != count) {
            Py_DECREF(sequence);
            PyErr_SetString(PyExc_ValueError, "color and position arrays must be of equal length");
            return -1;
        }
        positions = og_arena_alloc(arena, sizeof(float) * (size_t)count);
        if (!positions) {
            Py_DECREF(sequence);
            return -1;
        }
        for (Py_ssize_t index = 0; index < count; index++) {
            if (og_parse_float(PySequence_Fast_GET_ITEM(sequence, index), &positions[index], "gradient position") < 0) {
                Py_DECREF(sequence);
                return -1;
            }
        }
        Py_DECREF(sequence);
    }
    int premul = PyObject_IsTrue(premul_object);
    if (premul < 0) {
        return -1;
    }
    if (og_check_range(tile, 0, OG_TILE_COUNT - 1, "gradient tile mode") < 0) {
        return -1;
    }
    input->count = (int)count;
    input->colors = values;
    input->positions = positions;
    input->tile = tile;
    input->premul = premul;
    return 0;
}

static int og_tuple_size(PyObject *tuple, Py_ssize_t expected, const char *kind)
{
    if (PyTuple_GET_SIZE(tuple) != expected) {
        PyErr_Format(PyExc_ValueError, "'%s' shader expects %zd elements, got %zd", kind, expected, PyTuple_GET_SIZE(tuple));
        return -1;
    }
    return 0;
}

static int og_parse_floats(PyObject *tuple, Py_ssize_t start, Py_ssize_t count, float *values, const char *name)
{
    for (Py_ssize_t index = 0; index < count; index++) {
        if (og_parse_float(PyTuple_GET_ITEM(tuple, start + index), &values[index], name) < 0) {
            return -1;
        }
    }
    return 0;
}

static OGShader *og_parse_shader(OGArena *arena, PyObject *object, int target_format, int depth)
{
    if (depth > 64) {
        PyErr_SetString(PyExc_ValueError, "shader nesting is too deep");
        return NULL;
    }
    if (!PyTuple_Check(object) || PyTuple_GET_SIZE(object) < 1 || !PyUnicode_Check(PyTuple_GET_ITEM(object, 0))) {
        PyErr_SetString(PyExc_TypeError, "shader must be a tuple starting with its kind name");
        return NULL;
    }
    PyObject *kind = PyTuple_GET_ITEM(object, 0);
    OGShader *shader = og_arena_alloc(arena, sizeof *shader);
    if (!shader) {
        return NULL;
    }
    if (PyUnicode_CompareWithASCIIString(kind, "color") == 0) {
        uint32_t argb;
        if (og_tuple_size(object, 2, "color") < 0 || og_parse_argb(PyTuple_GET_ITEM(object, 1), &argb, "shader color") < 0) {
            return NULL;
        }
        og_shader_set_color(shader, og_color_from_argb(argb));
        return shader;
    }
    if (PyUnicode_CompareWithASCIIString(kind, "compose") == 0) {
        int mode;
        if (og_tuple_size(object, 4, "compose") < 0 || og_parse_int(PyTuple_GET_ITEM(object, 3), 0, OG_MODE_COUNT - 1, &mode, "compose mode") < 0) {
            return NULL;
        }
        OGShader *destination = og_parse_shader(arena, PyTuple_GET_ITEM(object, 1), target_format, depth + 1);
        if (!destination) {
            return NULL;
        }
        OGShader *source = og_parse_shader(arena, PyTuple_GET_ITEM(object, 2), target_format, depth + 1);
        if (!source) {
            return NULL;
        }
        if (mode == OG_MODE_CLEAR) {
            OGColor transparent = {0, 0, 0, 0};
            og_shader_set_color(shader, transparent);
            return shader;
        }
        if (mode == OG_MODE_DST) {
            return destination;
        }
        if (mode == OG_MODE_SRC) {
            return source;
        }
        if (destination->kind == OG_SHADER_EMPTY || source->kind == OG_SHADER_EMPTY) {
            shader->kind = OG_SHADER_EMPTY;
            return shader;
        }
        shader->kind = OG_SHADER_BLEND;
        shader->destination = destination;
        shader->source = source;
        shader->mode = mode;
        return shader;
    }
    OGMatrix device;
    if (PyTuple_GET_SIZE(object) < 2 || og_parse_matrix(PyTuple_GET_ITEM(object, 1), &device) < 0) {
        if (!PyErr_Occurred()) {
            PyErr_SetString(PyExc_ValueError, "shader is missing its matrix");
        }
        return NULL;
    }
    if (PyUnicode_CompareWithASCIIString(kind, "linear") == 0) {
        float points[4];
        int tile;
        OGGradientInput input;
        if (og_tuple_size(object, 10, "linear") < 0 || og_parse_floats(object, 2, 4, points, "linear gradient point") < 0
            || og_parse_int(PyTuple_GET_ITEM(object, 8), 0, OG_TILE_COUNT - 1, &tile, "gradient tile mode") < 0
            || og_parse_gradient_input(arena, PyTuple_GET_ITEM(object, 6), PyTuple_GET_ITEM(object, 7), tile, PyTuple_GET_ITEM(object, 9), &input) < 0
            || og_make_linear(arena, shader, &device, points[0], points[1], points[2], points[3], input) < 0) {
            return NULL;
        }
        return shader;
    }
    if (PyUnicode_CompareWithASCIIString(kind, "radial") == 0) {
        float values[3];
        int tile;
        OGGradientInput input;
        if (og_tuple_size(object, 9, "radial") < 0 || og_parse_floats(object, 2, 3, values, "radial gradient geometry") < 0
            || og_parse_int(PyTuple_GET_ITEM(object, 7), 0, OG_TILE_COUNT - 1, &tile, "gradient tile mode") < 0
            || og_parse_gradient_input(arena, PyTuple_GET_ITEM(object, 5), PyTuple_GET_ITEM(object, 6), tile, PyTuple_GET_ITEM(object, 8), &input) < 0
            || og_make_radial(arena, shader, &device, values[0], values[1], values[2], input) < 0) {
            return NULL;
        }
        return shader;
    }
    if (PyUnicode_CompareWithASCIIString(kind, "sweep") == 0) {
        float values[2];
        OGGradientInput input;
        if (og_tuple_size(object, 7, "sweep") < 0 || og_parse_floats(object, 2, 2, values, "sweep gradient center") < 0
            || og_parse_gradient_input(arena, PyTuple_GET_ITEM(object, 4), PyTuple_GET_ITEM(object, 5), OG_TILE_CLAMP, PyTuple_GET_ITEM(object, 6),
                                       &input) < 0
            || og_make_sweep(arena, shader, &device, values[0], values[1], input) < 0) {
            return NULL;
        }
        return shader;
    }
    if (PyUnicode_CompareWithASCIIString(kind, "conical") == 0) {
        float values[6];
        int tile;
        OGGradientInput input;
        if (og_tuple_size(object, 12, "conical") < 0 || og_parse_floats(object, 2, 6, values, "conical gradient geometry") < 0
            || og_parse_int(PyTuple_GET_ITEM(object, 10), 0, OG_TILE_COUNT - 1, &tile, "gradient tile mode") < 0
            || og_parse_gradient_input(arena, PyTuple_GET_ITEM(object, 8), PyTuple_GET_ITEM(object, 9), tile, PyTuple_GET_ITEM(object, 11), &input) < 0
            || og_make_conical(arena, shader, &device, values[0], values[1], values[2], values[3], values[4], values[5], input) < 0) {
            return NULL;
        }
        return shader;
    }
    if (PyUnicode_CompareWithASCIIString(kind, "bitmap") == 0) {
        if (og_tuple_size(object, 11, "bitmap") < 0) {
            return NULL;
        }
        OGBitmap *bitmap = og_arena_alloc(arena, sizeof *bitmap);
        if (!bitmap) {
            return NULL;
        }
        Py_buffer *view = og_arena_view(arena, PyTuple_GET_ITEM(object, 2), 0);
        if (!view) {
            return NULL;
        }
        Py_ssize_t stride = PyNumber_AsSsize_t(PyTuple_GET_ITEM(object, 3), PyExc_OverflowError);
        if (stride == -1 && PyErr_Occurred()) {
            return NULL;
        }
        int filter;
        uint32_t paint_color;
        if (og_parse_int(PyTuple_GET_ITEM(object, 4), 1, INT_MAX, &bitmap->width, "bitmap width") < 0
            || og_parse_int(PyTuple_GET_ITEM(object, 5), 1, INT_MAX, &bitmap->height, "bitmap height") < 0
            || og_parse_int(PyTuple_GET_ITEM(object, 6), 0, OG_FORMAT_COUNT - 1, &bitmap->format, "bitmap format") < 0
            || og_parse_int(PyTuple_GET_ITEM(object, 7), 0, OG_TILE_COUNT - 1, &bitmap->tile_x, "bitmap tile x") < 0
            || og_parse_int(PyTuple_GET_ITEM(object, 8), 0, OG_TILE_COUNT - 1, &bitmap->tile_y, "bitmap tile y") < 0
            || og_parse_int(PyTuple_GET_ITEM(object, 9), 0, 1, &filter, "bitmap filter") < 0
            || og_parse_argb(PyTuple_GET_ITEM(object, 10), &paint_color, "bitmap paint color") < 0
            || og_check_buffer(view->len, stride, 0, 0, bitmap->width, bitmap->height, og_format_bytes[bitmap->format], "bitmap") < 0) {
            return NULL;
        }
        bitmap->pixels = view->buf;
        bitmap->stride = stride;
        OGColor paint = og_color_from_argb(paint_color);
        bitmap->paint_r = paint.r;
        bitmap->paint_g = paint.g;
        bitmap->paint_b = paint.b;
        bitmap->encode = bitmap->format == OG_FORMAT_RGBAF16 && target_format == OG_FORMAT_RGBA8888;
        og_bitmap_init(bitmap, &device, filter);
        shader->kind = OG_SHADER_BITMAP;
        shader->bitmap = bitmap;
        shader->opaque = bitmap->format == OG_FORMAT_RGB565 && bitmap->tile_x != OG_TILE_DECAL && bitmap->tile_y != OG_TILE_DECAL;
        shader->constant = 0;
        return shader;
    }
    if (PyUnicode_CompareWithASCIIString(kind, "triangle") == 0) {
        if (og_tuple_size(object, 4, "triangle") < 0) {
            return NULL;
        }
        float points[6];
        uint32_t colors[3];
        PyObject *vertices = PySequence_Fast(PyTuple_GET_ITEM(object, 2), "triangle vertices must be three (x, y) pairs");
        if (!vertices) {
            return NULL;
        }
        if (PySequence_Fast_GET_SIZE(vertices) != 3) {
            Py_DECREF(vertices);
            PyErr_SetString(PyExc_ValueError, "triangle needs exactly three vertices");
            return NULL;
        }
        for (int index = 0; index < 3; index++) {
            PyObject *pair = PySequence_Fast(PySequence_Fast_GET_ITEM(vertices, index), "triangle vertex must be an (x, y) pair");
            if (!pair) {
                Py_DECREF(vertices);
                return NULL;
            }
            if (PySequence_Fast_GET_SIZE(pair) != 2 || og_parse_float(PySequence_Fast_GET_ITEM(pair, 0), &points[index * 2], "triangle vertex") < 0
                || og_parse_float(PySequence_Fast_GET_ITEM(pair, 1), &points[index * 2 + 1], "triangle vertex") < 0) {
                if (!PyErr_Occurred()) {
                    PyErr_SetString(PyExc_ValueError, "triangle vertex must be an (x, y) pair");
                }
                Py_DECREF(pair);
                Py_DECREF(vertices);
                return NULL;
            }
            Py_DECREF(pair);
        }
        Py_DECREF(vertices);
        PyObject *color_sequence = PySequence_Fast(PyTuple_GET_ITEM(object, 3), "triangle colors must be three ints");
        if (!color_sequence) {
            return NULL;
        }
        if (PySequence_Fast_GET_SIZE(color_sequence) != 3) {
            Py_DECREF(color_sequence);
            PyErr_SetString(PyExc_ValueError, "triangle needs exactly three colors");
            return NULL;
        }
        for (int index = 0; index < 3; index++) {
            if (og_parse_argb(PySequence_Fast_GET_ITEM(color_sequence, index), &colors[index], "triangle color") < 0) {
                Py_DECREF(color_sequence);
                return NULL;
            }
        }
        Py_DECREF(color_sequence);
        og_triangle_init(shader, &device, points, colors);
        return shader;
    }
    PyErr_Format(PyExc_ValueError, "unknown shader kind %R", kind);
    return NULL;
}

static int og_parse_filters(OGArena *arena, PyObject *object, OGFilter **filters, int *count)
{
    PyObject *sequence = PySequence_Fast(object, "filters must be a sequence of filter tuples");
    if (!sequence) {
        return -1;
    }
    Py_ssize_t size = PySequence_Fast_GET_SIZE(sequence);
    OGFilter *result = og_arena_alloc(arena, sizeof(OGFilter) * (size_t)(size ? size : 1));
    if (!result) {
        Py_DECREF(sequence);
        return -1;
    }
    int used = 0;
    for (Py_ssize_t index = 0; index < size; index++) {
        PyObject *item = PySequence_Fast_GET_ITEM(sequence, index);
        if (!PyTuple_Check(item) || PyTuple_GET_SIZE(item) < 1 || !PyUnicode_Check(PyTuple_GET_ITEM(item, 0))) {
            Py_DECREF(sequence);
            PyErr_SetString(PyExc_TypeError, "filter must be a tuple starting with its kind name");
            return -1;
        }
        PyObject *kind = PyTuple_GET_ITEM(item, 0);
        if (PyUnicode_CompareWithASCIIString(kind, "matrix") == 0 && PyTuple_GET_SIZE(item) == 2) {
            PyObject *values = PySequence_Fast(PyTuple_GET_ITEM(item, 1), "color matrix must be a sequence of 20 numbers");
            if (!values) {
                Py_DECREF(sequence);
                return -1;
            }
            if (PySequence_Fast_GET_SIZE(values) != 20) {
                Py_DECREF(values);
                Py_DECREF(sequence);
                PyErr_SetString(PyExc_ValueError, "color matrix must have 20 elements");
                return -1;
            }
            float matrix[20];
            for (int element = 0; element < 20; element++) {
                if (og_parse_float(PySequence_Fast_GET_ITEM(values, element), &matrix[element], "color matrix element") < 0) {
                    Py_DECREF(values);
                    Py_DECREF(sequence);
                    return -1;
                }
            }
            Py_DECREF(values);
            og_filter_init_matrix(&result[used++], matrix);
        } else if (PyUnicode_CompareWithASCIIString(kind, "mode") == 0 && PyTuple_GET_SIZE(item) == 3) {
            uint32_t argb;
            int mode;
            if (og_parse_argb(PyTuple_GET_ITEM(item, 1), &argb, "filter color") < 0
                || og_parse_int(PyTuple_GET_ITEM(item, 2), 0, OG_MODE_COUNT - 1, &mode, "filter mode") < 0) {
                Py_DECREF(sequence);
                return -1;
            }
            if (og_filter_init_mode(&result[used], argb, mode)) {
                used += 1;
            }
        } else {
            Py_DECREF(sequence);
            PyErr_Format(PyExc_ValueError, "unknown color filter %R", item);
            return -1;
        }
    }
    Py_DECREF(sequence);
    *filters = result;
    *count = used;
    return 0;
}

static int og_mask_view(OGArena *arena, PyObject *object, Py_ssize_t stride, int width, int height, const char *name, const uint8_t **pointer)
{
    *pointer = NULL;
    if (object == Py_None) {
        return 0;
    }
    Py_buffer *view = og_arena_view(arena, object, 0);
    if (!view) {
        return -1;
    }
    if (og_check_buffer(view->len, stride, 0, 0, width, height, 1, name) < 0) {
        return -1;
    }
    *pointer = view->buf;
    return 0;
}

static PyObject *og_py_draw(PyObject *Py_UNUSED(module), PyObject *args)
{
    PyObject *target_object, *shader_object, *filters_object, *coverage_object, *clip_object, *emboss_object = Py_None;
    Py_ssize_t target_stride, coverage_stride, clip_stride;
    int format, x, y, width, height, paint_alpha, mode, dither;
    if (!PyArg_ParseTuple(args, "OniiiiiOiOiOnOnp|O", &target_object, &target_stride, &format, &x, &y, &width, &height, &shader_object, &paint_alpha,
                          &filters_object, &mode, &coverage_object, &coverage_stride, &clip_object, &clip_stride, &dither, &emboss_object)) {
        return NULL;
    }
    if (format != OG_FORMAT_RGBA8888 && format != OG_FORMAT_A8) {
        PyErr_Format(PyExc_ValueError, "draw target format must be FORMAT_RGBA8888 or FORMAT_A8, got %d", format);
        return NULL;
    }
    if (og_check_range(paint_alpha, 0, 255, "paint alpha") < 0 || og_check_range(mode, 0, OG_MODE_COUNT - 1, "blend mode") < 0) {
        return NULL;
    }
    OGArena arena = {0};
    OGDraw job;
    memset(&job, 0, sizeof job);
    Py_buffer *target = og_arena_view(&arena, target_object, 1);
    if (!target || og_check_buffer(target->len, target_stride, x, y, width, height, og_format_bytes[format], "target") < 0) {
        og_arena_release(&arena);
        return NULL;
    }
    OGShader *shader = og_parse_shader(&arena, shader_object, format, 0);
    OGFilter *filters = NULL;
    int filter_count = 0;
    if (!shader || og_parse_filters(&arena, filters_object, &filters, &filter_count) < 0
        || og_mask_view(&arena, coverage_object, coverage_stride, width, height, "coverage", &job.coverage) < 0
        || og_mask_view(&arena, clip_object, clip_stride, width, height, "clip", &job.clip) < 0) {
        og_arena_release(&arena);
        return NULL;
    }
    if (emboss_object != Py_None) {
        Py_ssize_t emboss_stride;
        PyObject *multiply_object, *add_object;
        if (!PyTuple_Check(emboss_object) || !PyArg_ParseTuple(emboss_object, "OOn", &multiply_object, &add_object, &emboss_stride)) {
            if (!PyErr_Occurred()) {
                PyErr_SetString(PyExc_TypeError, "emboss must be None or a (multiply, add, stride) tuple");
            }
            og_arena_release(&arena);
            return NULL;
        }
        if (og_mask_view(&arena, multiply_object, emboss_stride, width, height, "emboss multiply plane", &job.emboss_multiply) < 0
            || og_mask_view(&arena, add_object, emboss_stride, width, height, "emboss add plane", &job.emboss_add) < 0) {
            og_arena_release(&arena);
            return NULL;
        }
        job.emboss_stride = emboss_stride;
        job.mask_coverage = 1;
        if (job.clip) {
            int clip_full = 1;
            for (int row = 0; row < height && clip_full; row++) {
                const uint8_t *line = job.clip + (Py_ssize_t)row * clip_stride;
                for (int column = 0; column < width; column++) {
                    if (line[column] != 0xff) {
                        clip_full = 0;
                        break;
                    }
                }
            }
            if (clip_full) {
                job.clip = NULL;
            } else {
                job.emboss_multiply = NULL;
                job.emboss_add = NULL;
            }
        }
    }
    if (shader->kind == OG_SHADER_EMPTY || width == 0 || height == 0) {
        og_arena_release(&arena);
        Py_RETURN_NONE;
    }
    job.target = target->buf;
    job.stride = target_stride;
    job.format = format;
    job.x = x;
    job.y = y;
    job.width = width;
    job.height = height;
    job.shader = shader;
    job.paint_alpha = paint_alpha;
    job.filters = filters;
    job.filter_count = filter_count;
    job.mode = mode;
    job.coverage_stride = coverage_stride;
    job.clip_stride = clip_stride;
    job.dither = dither;
    Py_BEGIN_ALLOW_THREADS
    og_draw_run(&job);
    Py_END_ALLOW_THREADS
    og_arena_release(&arena);
    Py_RETURN_NONE;
}

static PyObject *og_py_fill_edges(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer mask, edges;
    Py_ssize_t stride;
    int width, height, fill_type, antialias;
    if (!PyArg_ParseTuple(args, "w*niiy*ip", &mask, &stride, &width, &height, &edges, &fill_type, &antialias)) {
        return NULL;
    }
    PyObject *result = NULL;
    float *segments = NULL;
    OGEdge *edge_storage = NULL;
    OGEdge **list = NULL;
    if (og_check_range(fill_type, 0, OG_FILL_COUNT - 1, "fill type") < 0 || og_check_buffer(mask.len, stride, 0, 0, width, height, 1, "mask") < 0) {
        goto done;
    }
    if (width > 32767 || height > 32767) {
        PyErr_SetString(PyExc_ValueError, "mask dimensions must not exceed 32767");
        goto done;
    }
    if (edges.len % (Py_ssize_t)(4 * sizeof(float)) != 0) {
        PyErr_SetString(PyExc_ValueError, "edges buffer must hold float32 (x0, y0, x1, y1) quadruples");
        goto done;
    }
    Py_ssize_t total = edges.len / (Py_ssize_t)(4 * sizeof(float));
    segments = malloc(sizeof(float) * 4 * (size_t)(total ? total : 1));
    edge_storage = malloc(sizeof(OGEdge) * 3 * (size_t)(total ? total : 1));
    list = malloc(sizeof(OGEdge *) * 3 * (size_t)(total ? total : 1));
    if (!segments || !edge_storage || !list) {
        PyErr_NoMemory();
        goto done;
    }
    Py_ssize_t count = 0;
    const uint8_t *raw = edges.buf;
    for (Py_ssize_t index = 0; index < total; index++) {
        float quad[4];
        memcpy(quad, raw + index * (Py_ssize_t)sizeof quad, sizeof quad);
        if (isfinite(quad[0]) && isfinite(quad[1]) && isfinite(quad[2]) && isfinite(quad[3])) {
            memcpy(segments + count * 4, quad, sizeof quad);
            count += 1;
        }
    }
    if (width > 0 && height > 0) {
        Py_BEGIN_ALLOW_THREADS
        og_fill_edges(mask.buf, stride, width, height, segments, count, fill_type, antialias, edge_storage, list);
        Py_END_ALLOW_THREADS
    }
    result = Py_None;
    Py_INCREF(result);
done:
    free(segments);
    free(edge_storage);
    free(list);
    PyBuffer_Release(&mask);
    PyBuffer_Release(&edges);
    return result;
}

static PyObject *og_py_mask_op(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer destination, source;
    Py_ssize_t destination_stride, source_stride;
    int width, height, op;
    if (!PyArg_ParseTuple(args, "w*ny*niii", &destination, &destination_stride, &source, &source_stride, &width, &height, &op)) {
        return NULL;
    }
    PyObject *result = NULL;
    if (og_check_range(op, 0, OG_MASK_COUNT - 1, "mask op") == 0
        && og_check_buffer(destination.len, destination_stride, 0, 0, width, height, 1, "destination mask") == 0
        && og_check_buffer(source.len, source_stride, 0, 0, width, height, 1, "source mask") == 0) {
        Py_BEGIN_ALLOW_THREADS
        og_mask_op(destination.buf, destination_stride, source.buf, source_stride, width, height, op);
        Py_END_ALLOW_THREADS
        result = Py_None;
        Py_INCREF(result);
    }
    PyBuffer_Release(&destination);
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_bytes_take(uint8_t *data, size_t size)
{
    PyObject *bytes = PyBytes_FromStringAndSize((const char *)data, (Py_ssize_t)size);
    free(data);
    return bytes;
}

static PyObject *og_py_blur_mask(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer source;
    Py_ssize_t stride;
    int width, height, style;
    double sigma;
    if (!PyArg_ParseTuple(args, "y*niidi", &source, &stride, &width, &height, &sigma, &style)) {
        return NULL;
    }
    PyObject *result = NULL;
    if (og_check_range(style, 0, OG_BLUR_COUNT - 1, "blur style") < 0 || og_check_buffer(source.len, stride, 0, 0, width, height, 1, "mask") < 0) {
        goto done;
    }
    if (width <= 0 || height <= 0) {
        PyErr_SetString(PyExc_ValueError, "blur mask width and height must be positive");
        goto done;
    }
    float sigma_value = (float)sigma;
    if (!isfinite(sigma_value) || sigma_value < 0) {
        PyErr_SetString(PyExc_ValueError, "blur sigma must be finite and >= 0");
        goto done;
    }
    sigma_value = sigma_value < 532.0f ? sigma_value : 532.0f;
    if (og_mask_has_no_blur(sigma_value)) {
        if (style == OG_BLUR_OUTER) {
            result = Py_BuildValue("(y#iii)", "", (Py_ssize_t)0, 0, 0, 0);
            goto done;
        }
        PyObject *copy = PyBytes_FromStringAndSize(NULL, (Py_ssize_t)width * height);
        if (!copy) {
            goto done;
        }
        char *out = PyBytes_AS_STRING(copy);
        for (int y = 0; y < height; y++) {
            memcpy(out + (size_t)y * (size_t)width, (const uint8_t *)source.buf + (Py_ssize_t)y * stride, (size_t)width);
        }
        result = Py_BuildValue("(Niii)", copy, width, height, 0);
        goto done;
    }
    OGBlurResult blurred;
    int status;
    Py_BEGIN_ALLOW_THREADS
    status = og_box_blur_style(source.buf, stride, width, height, sigma_value, style, &blurred);
    Py_END_ALLOW_THREADS
    if (status < 0) {
        PyErr_NoMemory();
        goto done;
    }
    PyObject *bytes = og_bytes_take(blurred.image, (size_t)blurred.width * (size_t)blurred.height);
    if (bytes) {
        result = Py_BuildValue("(Niii)", bytes, blurred.width, blurred.height, blurred.border);
    }
done:
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_emboss_mask(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer source;
    Py_ssize_t stride;
    int width, height;
    double sigma, ambient, specular;
    PyObject *direction_object, *matrix_object = Py_None;
    if (!PyArg_ParseTuple(args, "y*niidOdd|O", &source, &stride, &width, &height, &sigma, &direction_object, &ambient, &specular, &matrix_object)) {
        return NULL;
    }
    PyObject *result = NULL;
    float direction[3];
    PyObject *sequence = NULL;
    if (og_check_buffer(source.len, stride, 0, 0, width, height, 1, "mask") < 0) {
        goto done;
    }
    if (width <= 0 || height <= 0) {
        PyErr_SetString(PyExc_ValueError, "emboss mask width and height must be positive");
        goto done;
    }
    sequence = PySequence_Fast(direction_object, "emboss direction must be a sequence of 3 numbers");
    if (!sequence) {
        goto done;
    }
    if (PySequence_Fast_GET_SIZE(sequence) != 3) {
        PyErr_SetString(PyExc_ValueError, "emboss direction must have 3 elements");
        goto done;
    }
    for (int index = 0; index < 3; index++) {
        if (og_parse_float(PySequence_Fast_GET_ITEM(sequence, index), &direction[index], "emboss direction") < 0) {
            goto done;
        }
    }
    OGMatrix device;
    og_matrix_identity(&device);
    if (matrix_object != Py_None && og_parse_matrix(matrix_object, &device) < 0) {
        goto done;
    }
    float sigma_value = (float)sigma;
    if (!isfinite(sigma_value) || sigma_value <= 0) {
        PyErr_SetString(PyExc_ValueError, "emboss blur sigma must be finite and > 0");
        goto done;
    }
    float magnitude = direction[0] * direction[0] + direction[1] * direction[1] + direction[2] * direction[2];
    float scale = 1.0f / sqrtf(magnitude);
    for (int index = 0; index < 3; index++) {
        direction[index] = direction[index] * scale;
        if (!isfinite(direction[index])) {
            PyErr_SetString(PyExc_ValueError, "emboss direction must be a finite non-zero vector");
            goto done;
        }
    }
    if (og_mask_has_no_blur(sigma_value)) {
        PyErr_SetString(PyExc_ValueError, "emboss blur sigma is too small for SkMaskBlurFilter (3 * sigma <= 1)");
        goto done;
    }
    int ambient_byte = (int)(uint8_t)(unsigned)(og_pin((float)ambient, 0, 1) * 255 + 0.5);
    int specular_byte = (int)(uint8_t)(unsigned)(og_pin((float)specular, 0, 16) * (255.0f / 16) + 0.5);
    float original_length = og_point_length(direction[0], direction[1]);
    float mapped_x = direction[0], mapped_y = direction[1];
    og_matrix_map_vector(&device, &mapped_x, &mapped_y);
    double magnitude_xy = sqrt((double)mapped_x * mapped_x + (double)mapped_y * mapped_y);
    double length_scale = original_length / magnitude_xy;
    mapped_x = (float)(mapped_x * length_scale);
    mapped_y = (float)(mapped_y * length_scale);
    if (!isfinite(mapped_x) || !isfinite(mapped_y) || (mapped_x == 0 && mapped_y == 0)) {
        mapped_x = 0;
        mapped_y = 0;
    }
    float light[3] = {mapped_x, mapped_y, direction[2]};
    size_t plane = (size_t)width * (size_t)height;
    uint8_t *planes = malloc(plane * 3);
    if (!planes) {
        PyErr_NoMemory();
        goto done;
    }
    OGBlurResult inner;
    int status;
    Py_BEGIN_ALLOW_THREADS
    status = og_box_blur_style(source.buf, stride, width, height, sigma_value, OG_BLUR_INNER, &inner);
    if (status == 0) {
        og_emboss(inner.image, planes + plane, planes + plane * 2, width, height, light, ambient_byte, specular_byte);
        free(inner.image);
        for (int y = 0; y < height; y++) {
            memcpy(planes + (size_t)y * (size_t)width, (const uint8_t *)source.buf + (Py_ssize_t)y * stride, (size_t)width);
        }
    }
    Py_END_ALLOW_THREADS
    if (status < 0) {
        free(planes);
        PyErr_NoMemory();
        goto done;
    }
    result = Py_BuildValue("(y#y#y#iii)", (const char *)planes, (Py_ssize_t)plane, (const char *)(planes + plane), (Py_ssize_t)plane,
                           (const char *)(planes + plane * 2), (Py_ssize_t)plane, width, height, 0);
    free(planes);
done:
    Py_XDECREF(sequence);
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_blur_rgba(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer source;
    Py_ssize_t stride;
    int width, height, tile;
    double sigma_x_input, sigma_y_input;
    if (!PyArg_ParseTuple(args, "y*niiddi", &source, &stride, &width, &height, &sigma_x_input, &sigma_y_input, &tile)) {
        return NULL;
    }
    PyObject *result = NULL;
    uint8_t *padded = NULL;
    uint8_t *output = NULL;
    uint32_t *buffer = NULL;
    if (og_check_range(tile, 0, OG_TILE_COUNT - 1, "tile mode") < 0 || og_check_buffer(source.len, stride, 0, 0, width, height, 4, "image") < 0) {
        goto done;
    }
    if (width <= 0 || height <= 0) {
        PyErr_SetString(PyExc_ValueError, "blur image width and height must be positive");
        goto done;
    }
    float sigma_x = (float)sigma_x_input, sigma_y = (float)sigma_y_input;
    if (!isfinite(sigma_x) || !isfinite(sigma_y)) {
        PyErr_SetString(PyExc_ValueError, "blur sigmas must be finite");
        goto done;
    }
    sigma_x = og_tmin(fabsf(sigma_x), 532.0f);
    sigma_y = og_tmin(fabsf(sigma_y), 532.0f);
    int window_x = og_calculate_window(sigma_x);
    int window_y = og_calculate_window(sigma_y);
    int buffer_x = (window_x & 1) == 1 ? 3 * (window_x - 1) : 3 * (window_x - 1) + 1;
    int buffer_y = (window_y & 1) == 1 ? 3 * (window_y - 1) : 3 * (window_y - 1) + 1;
    int buffer_cells = (buffer_x > buffer_y ? buffer_x : buffer_y) + 1;
    int output_width, output_height, offset_x, offset_y;
    int64_t output_pixels;
    if (tile == OG_TILE_DECAL) {
        int grow_x = (int)ceilf(sigma_x * 3);
        int grow_y = (int)ceilf(sigma_y * 3);
        output_width = width + 2 * grow_x;
        output_height = height + 2 * grow_y;
        offset_x = -grow_x;
        offset_y = -grow_y;
        output_pixels = (int64_t)output_width * output_height;
        buffer = malloc(sizeof(uint32_t) * 4 * (size_t)buffer_cells);
        output = malloc((size_t)output_pixels * 4 + 1);
        if (!buffer || !output) {
            PyErr_NoMemory();
            goto done;
        }
        Py_BEGIN_ALLOW_THREADS
        og_cpu_blur(source.buf, stride, width, height, grow_x, grow_y, output, output_width, output_height, window_x, window_y, buffer);
        Py_END_ALLOW_THREADS
        result = Py_BuildValue("(y#iiii)", (const char *)output, (Py_ssize_t)(output_pixels * 4), output_width, output_height, offset_x, offset_y);
        goto done;
    }
    int border_x = window_x > 1 ? og_calculate_border(window_x) : 0;
    int border_y = window_y > 1 ? og_calculate_border(window_y) : 0;
    int padded_width = width + 2 * border_x;
    int padded_height = height + 2 * border_y;
    padded = malloc((size_t)padded_width * (size_t)padded_height * 4 + 1);
    output = malloc((size_t)padded_width * (size_t)padded_height * 4 + 1);
    buffer = malloc(sizeof(uint32_t) * 4 * (size_t)buffer_cells);
    if (!padded || !output || !buffer) {
        PyErr_NoMemory();
        goto done;
    }
    PyObject *bytes = PyBytes_FromStringAndSize(NULL, (Py_ssize_t)width * height * 4);
    if (!bytes) {
        goto done;
    }
    uint8_t *final = (uint8_t *)PyBytes_AS_STRING(bytes);
    Py_BEGIN_ALLOW_THREADS
    for (int y = 0; y < padded_height; y++) {
        int source_y = og_tile_index(y - border_y, height, tile);
        const uint8_t *row = (const uint8_t *)source.buf + (Py_ssize_t)source_y * stride;
        for (int x = 0; x < padded_width; x++) {
            int source_x = og_tile_index(x - border_x, width, tile);
            memcpy(padded + ((size_t)y * (size_t)padded_width + (size_t)x) * 4, row + (Py_ssize_t)source_x * 4, 4);
        }
    }
    og_cpu_blur(padded, (Py_ssize_t)padded_width * 4, padded_width, padded_height, 0, 0, output, padded_width, padded_height, window_x, window_y,
                buffer);
    for (int y = 0; y < height; y++) {
        memcpy(final + (size_t)y * (size_t)width * 4, output + ((size_t)(y + border_y) * (size_t)padded_width + (size_t)border_x) * 4,
               (size_t)width * 4);
    }
    Py_END_ALLOW_THREADS
    result = Py_BuildValue("(Niiii)", bytes, width, height, 0, 0);
done:
    free(padded);
    free(output);
    free(buffer);
    PyBuffer_Release(&source);
    return result;
}

static PyObject *og_py_convert(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer source, destination;
    Py_ssize_t source_stride, destination_stride;
    int source_format, destination_format, width, height;
    if (!PyArg_ParseTuple(args, "y*niw*niii", &source, &source_stride, &source_format, &destination, &destination_stride, &destination_format, &width,
                          &height)) {
        return NULL;
    }
    PyObject *result = NULL;
    if (og_parse_format(source_format, "source format") == 0 && og_parse_format(destination_format, "destination format") == 0
        && og_check_buffer(source.len, source_stride, 0, 0, width, height, og_format_bytes[source_format], "source") == 0
        && og_check_buffer(destination.len, destination_stride, 0, 0, width, height, og_format_bytes[destination_format], "destination") == 0) {
        Py_BEGIN_ALLOW_THREADS
        og_convert_pixels(source.buf, source_stride, source_format, destination.buf, destination_stride, destination_format, width, height);
        Py_END_ALLOW_THREADS
        result = Py_None;
        Py_INCREF(result);
    }
    PyBuffer_Release(&source);
    PyBuffer_Release(&destination);
    return result;
}

static int og_check_int_array(Py_ssize_t length, Py_ssize_t offset, Py_ssize_t stride, int width, int height, const char *name)
{
    if (width == 0 || height == 0) {
        return 0;
    }
    Py_ssize_t count = length / 4;
    int64_t first = (int64_t)offset;
    int64_t last = (int64_t)offset + (int64_t)(height - 1) * stride;
    int64_t low = first < last ? first : last;
    int64_t high = first < last ? last : first;
    if (low < 0 || high + width > (int64_t)count) {
        PyErr_Format(PyExc_IndexError, "%s array is too small for offset %zd, stride %zd and %dx%d pixels", name, offset, stride, width, height);
        return -1;
    }
    if (stride > -(Py_ssize_t)width && stride < (Py_ssize_t)width && height > 1) {
        PyErr_Format(PyExc_ValueError, "abs(%s stride) must be >= width", name);
        return -1;
    }
    return 0;
}

static PyObject *og_py_read_argb(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer source, out;
    Py_ssize_t stride, offset, out_stride;
    int format, x, y, width, height;
    if (!PyArg_ParseTuple(args, "y*niiiiiw*nn", &source, &stride, &format, &x, &y, &width, &height, &out, &offset, &out_stride)) {
        return NULL;
    }
    PyObject *result = NULL;
    if (og_parse_format(format, "format") == 0 && og_check_buffer(source.len, stride, x, y, width, height, og_format_bytes[format], "bitmap") == 0
        && og_check_int_array(out.len, offset, out_stride, width, height, "pixel") == 0) {
        Py_BEGIN_ALLOW_THREADS
        og_read_argb(source.buf, stride, format, x, y, width, height, out.buf, offset, out_stride);
        Py_END_ALLOW_THREADS
        result = Py_None;
        Py_INCREF(result);
    }
    PyBuffer_Release(&source);
    PyBuffer_Release(&out);
    return result;
}

static PyObject *og_py_write_argb(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer destination, in;
    Py_ssize_t stride, offset, in_stride;
    int format, x, y, width, height;
    if (!PyArg_ParseTuple(args, "w*niiiiiy*nn", &destination, &stride, &format, &x, &y, &width, &height, &in, &offset, &in_stride)) {
        return NULL;
    }
    PyObject *result = NULL;
    if (og_parse_format(format, "format") == 0 && og_check_buffer(destination.len, stride, x, y, width, height, og_format_bytes[format], "bitmap") == 0
        && og_check_int_array(in.len, offset, in_stride, width, height, "pixel") == 0) {
        Py_BEGIN_ALLOW_THREADS
        og_write_argb(destination.buf, stride, format, x, y, width, height, in.buf, offset, in_stride);
        Py_END_ALLOW_THREADS
        result = Py_None;
        Py_INCREF(result);
    }
    PyBuffer_Release(&destination);
    PyBuffer_Release(&in);
    return result;
}

static PyObject *og_py_erase(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer destination;
    Py_ssize_t stride;
    int format, x, y, width, height;
    PyObject *color_object;
    if (!PyArg_ParseTuple(args, "w*niiiiiO", &destination, &stride, &format, &x, &y, &width, &height, &color_object)) {
        return NULL;
    }
    PyObject *result = NULL;
    uint32_t argb;
    if (og_parse_format(format, "format") == 0 && og_parse_argb(color_object, &argb, "erase color") == 0
        && og_check_buffer(destination.len, stride, x, y, width, height, og_format_bytes[format], "bitmap") == 0) {
        Py_BEGIN_ALLOW_THREADS
        og_erase(destination.buf, stride, format, x, y, width, height, argb);
        Py_END_ALLOW_THREADS
        result = Py_None;
        Py_INCREF(result);
    }
    PyBuffer_Release(&destination);
    return result;
}

static PyObject *og_signed_color(uint32_t value)
{
    return PyLong_FromLongLong(value >= 0x80000000u ? (long long)value - 0x100000000LL : (long long)value);
}

static PyObject *og_py_filter_color(PyObject *Py_UNUSED(module), PyObject *args)
{
    PyObject *color_object, *filters_object;
    if (!PyArg_ParseTuple(args, "OO", &color_object, &filters_object)) {
        return NULL;
    }
    uint32_t argb;
    if (og_parse_argb(color_object, &argb, "color") < 0) {
        return NULL;
    }
    OGArena arena = {0};
    OGFilter *filters;
    int count;
    if (og_parse_filters(&arena, filters_object, &filters, &count) < 0) {
        og_arena_release(&arena);
        return NULL;
    }
    OGColor color = og_color_from_argb(argb);
    og_stage_premul(&color);
    og_filters_apply(filters, count, &color, color.a == 1.0f);
    og_arena_release(&arena);
    OGColor plain = og_unpremul_color(&color);
    return og_signed_color(og_color_to_argb(&plain));
}

static PyObject *og_py_blend_color(PyObject *Py_UNUSED(module), PyObject *args)
{
    PyObject *source_object, *destination_object;
    int mode;
    if (!PyArg_ParseTuple(args, "OOi", &source_object, &destination_object, &mode)) {
        return NULL;
    }
    uint32_t source_argb, destination_argb;
    if (og_parse_argb(source_object, &source_argb, "source color") < 0 || og_parse_argb(destination_object, &destination_argb, "destination color") < 0
        || og_check_range(mode, 0, OG_MODE_COUNT - 1, "blend mode") < 0) {
        return NULL;
    }
    OGColor source = og_color_from_argb(source_argb);
    OGColor destination = og_color_from_argb(destination_argb);
    og_stage_premul(&source);
    og_stage_premul(&destination);
    if (mode == OG_MODE_SRC_OVER) {
        float inverse = 1 - source.a;
        source.r = source.r + destination.r * inverse;
        source.g = source.g + destination.g * inverse;
        source.b = source.b + destination.b * inverse;
        source.a = source.a + destination.a * inverse;
    } else {
        og_blend(mode, &source, &destination);
    }
    OGColor plain = og_unpremul_color(&source);
    return og_signed_color(og_color_to_argb(&plain));
}

static PyObject *og_py_stack_blur(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer pixels;
    Py_ssize_t stride;
    int width, height, radius;
    if (!PyArg_ParseTuple(args, "w*niii", &pixels, &stride, &width, &height, &radius)) {
        return NULL;
    }
    PyObject *result = NULL;
    if (og_check_buffer(pixels.len, stride, 0, 0, width, height, 4, "bitmap") == 0) {
        int status = 0;
        if (radius >= 1 && width > 0 && height > 0) {
            Py_BEGIN_ALLOW_THREADS
            status = og_telegram_stack_blur(pixels.buf, width, height, stride, radius);
            Py_END_ALLOW_THREADS
        }
        if (status < 0) {
            PyErr_NoMemory();
        } else {
            result = Py_None;
            Py_INCREF(result);
        }
    }
    PyBuffer_Release(&pixels);
    return result;
}

static PyObject *og_py_fast_blur(PyObject *Py_UNUSED(module), PyObject *args)
{
    Py_buffer pixels;
    Py_ssize_t stride;
    int width, height, radius, unpin;
    if (!PyArg_ParseTuple(args, "w*niiii", &pixels, &stride, &width, &height, &radius, &unpin)) {
        return NULL;
    }
    PyObject *result = NULL;
    int shift, rgb565;
    if (og_telegram_blur_plan(stride, width, height, radius, &shift, &rgb565)) {
        if (stride <= 0) {
            PyErr_SetString(PyExc_ValueError, "bitmap stride must be positive");
            goto done;
        }
        int64_t required = (int64_t)(height - 1) * stride + (int64_t)width * (rgb565 ? 2 : 4);
        if (required > (int64_t)pixels.len) {
            PyErr_Format(PyExc_ValueError, "bitmap buffer is too small: needs %lld bytes, has %zd", (long long)required, pixels.len);
            goto done;
        }
        int status;
        Py_BEGIN_ALLOW_THREADS
        status = og_telegram_fast_blur(width, height, stride, pixels.buf, radius, shift, rgb565);
        Py_END_ALLOW_THREADS
        if (status < 0) {
            PyErr_NoMemory();
            goto done;
        }
    }
    result = Py_None;
    Py_INCREF(result);
done:
    PyBuffer_Release(&pixels);
    return result;
}

static PyMethodDef og_methods[] = {
    {"fill_edges", og_py_fill_edges, METH_VARARGS, NULL},
    {"mask_op", og_py_mask_op, METH_VARARGS, NULL},
    {"blur_mask", og_py_blur_mask, METH_VARARGS, NULL},
    {"emboss_mask", og_py_emboss_mask, METH_VARARGS, NULL},
    {"draw", og_py_draw, METH_VARARGS, NULL},
    {"convert", og_py_convert, METH_VARARGS, NULL},
    {"read_argb", og_py_read_argb, METH_VARARGS, NULL},
    {"write_argb", og_py_write_argb, METH_VARARGS, NULL},
    {"erase", og_py_erase, METH_VARARGS, NULL},
    {"filter_color", og_py_filter_color, METH_VARARGS, NULL},
    {"blend_color", og_py_blend_color, METH_VARARGS, NULL},
    {"blur_rgba", og_py_blur_rgba, METH_VARARGS, NULL},
    {"stack_blur", og_py_stack_blur, METH_VARARGS, NULL},
    {"fast_blur", og_py_fast_blur, METH_VARARGS, NULL},
    {NULL, NULL, 0, NULL},
};

static struct PyModuleDef og_module = {
    PyModuleDef_HEAD_INIT, "_onegram_graphics", NULL, -1, og_methods, NULL, NULL, NULL, NULL,
};

PyObject *OGGraphicsModuleInit(void)
{
    static const struct {
        const char *name;
        int value;
    } constants[] = {
        {"FORMAT_RGBA8888", OG_FORMAT_RGBA8888},
        {"FORMAT_A8", OG_FORMAT_A8},
        {"FORMAT_RGB565", OG_FORMAT_RGB565},
        {"FORMAT_ARGB4444", OG_FORMAT_ARGB4444},
        {"FORMAT_RGBAF16", OG_FORMAT_RGBAF16},
        {"FORMAT_RGBA1010102", OG_FORMAT_RGBA1010102},
        {"MODE_CLEAR", OG_MODE_CLEAR},
        {"MODE_SRC", OG_MODE_SRC},
        {"MODE_DST", OG_MODE_DST},
        {"MODE_SRC_OVER", OG_MODE_SRC_OVER},
        {"MODE_DST_OVER", OG_MODE_DST_OVER},
        {"MODE_SRC_IN", OG_MODE_SRC_IN},
        {"MODE_DST_IN", OG_MODE_DST_IN},
        {"MODE_SRC_OUT", OG_MODE_SRC_OUT},
        {"MODE_DST_OUT", OG_MODE_DST_OUT},
        {"MODE_SRC_ATOP", OG_MODE_SRC_ATOP},
        {"MODE_DST_ATOP", OG_MODE_DST_ATOP},
        {"MODE_XOR", OG_MODE_XOR},
        {"MODE_PLUS", OG_MODE_PLUS},
        {"MODE_MODULATE", OG_MODE_MODULATE},
        {"MODE_SCREEN", OG_MODE_SCREEN},
        {"MODE_OVERLAY", OG_MODE_OVERLAY},
        {"MODE_DARKEN", OG_MODE_DARKEN},
        {"MODE_LIGHTEN", OG_MODE_LIGHTEN},
        {"MODE_COLOR_DODGE", OG_MODE_COLOR_DODGE},
        {"MODE_COLOR_BURN", OG_MODE_COLOR_BURN},
        {"MODE_HARD_LIGHT", OG_MODE_HARD_LIGHT},
        {"MODE_SOFT_LIGHT", OG_MODE_SOFT_LIGHT},
        {"MODE_DIFFERENCE", OG_MODE_DIFFERENCE},
        {"MODE_EXCLUSION", OG_MODE_EXCLUSION},
        {"MODE_MULTIPLY", OG_MODE_MULTIPLY},
        {"MODE_HUE", OG_MODE_HUE},
        {"MODE_SATURATION", OG_MODE_SATURATION},
        {"MODE_COLOR", OG_MODE_COLOR},
        {"MODE_LUMINOSITY", OG_MODE_LUMINOSITY},
        {"TILE_CLAMP", OG_TILE_CLAMP},
        {"TILE_REPEAT", OG_TILE_REPEAT},
        {"TILE_MIRROR", OG_TILE_MIRROR},
        {"TILE_DECAL", OG_TILE_DECAL},
        {"FILL_WINDING", OG_FILL_WINDING},
        {"FILL_EVEN_ODD", OG_FILL_EVEN_ODD},
        {"FILL_INVERSE_WINDING", OG_FILL_INVERSE_WINDING},
        {"FILL_INVERSE_EVEN_ODD", OG_FILL_INVERSE_EVEN_ODD},
        {"MASK_DIFFERENCE", OG_MASK_DIFFERENCE},
        {"MASK_INTERSECT", OG_MASK_INTERSECT},
        {"MASK_UNION", OG_MASK_UNION},
        {"MASK_XOR", OG_MASK_XOR},
        {"MASK_REVERSE_DIFFERENCE", OG_MASK_REVERSE_DIFFERENCE},
        {"MASK_REPLACE", OG_MASK_REPLACE},
        {"BLUR_NORMAL", OG_BLUR_NORMAL},
        {"BLUR_SOLID", OG_BLUR_SOLID},
        {"BLUR_OUTER", OG_BLUR_OUTER},
        {"BLUR_INNER", OG_BLUR_INNER},
    };
    og_init_estimates();
    og_init_transfer();
    PyObject *module = PyModule_Create(&og_module);
    if (!module) {
        return NULL;
    }
    for (size_t index = 0; index < sizeof constants / sizeof constants[0]; index++) {
        if (PyModule_AddIntConstant(module, constants[index].name, constants[index].value) < 0) {
            Py_DECREF(module);
            return NULL;
        }
    }
    return module;
}

#ifdef OG_GRAPHICS_HOST
PyMODINIT_FUNC PyInit__onegram_graphics(void)
{
    return OGGraphicsModuleInit();
}
#endif
