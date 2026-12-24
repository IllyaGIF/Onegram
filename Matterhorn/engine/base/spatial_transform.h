#pragma once

#include "base/plane_transform.h"

namespace mh {

struct DepthPlane {
    float x { 0 }, y { 0 }, offset { 0 };
    float at(float px, float py) const { return x * px + y * py + offset; }
};

struct SpatialTransform {
    float values[16] { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 };

    static SpatialTransform translation(float x, float y, float z = 0)
    {
        SpatialTransform result;
        result.values[12] = x;
        result.values[13] = y;
        result.values[14] = z;
        return result;
    }

    static SpatialTransform scale(float x, float y, float z = 1)
    {
        SpatialTransform result;
        result.values[0] = x;
        result.values[5] = y;
        result.values[10] = z;
        return result;
    }

    static SpatialTransform rotation(float x, float y, float z, float angle)
    {
        SpatialTransform result;
        const float length = hypotf(hypotf(x, y), z);
        if (!length || !isfinite(length))
            return result;
        x /= length;
        y /= length;
        z /= length;
        float c = cosf(angle), s = sinf(angle);
        if (fabsf(c) < 1e-7f) c = 0;
        if (fabsf(s) < 1e-7f) s = 0;
        const float t = 1 - c;
        result.values[0] = c + x * x * t;
        result.values[1] = x * y * t + z * s;
        result.values[2] = x * z * t - y * s;
        result.values[4] = y * x * t - z * s;
        result.values[5] = c + y * y * t;
        result.values[6] = y * z * t + x * s;
        result.values[8] = z * x * t + y * s;
        result.values[9] = z * y * t - x * s;
        result.values[10] = c + z * z * t;
        return result;
    }

    SpatialTransform operator*(const SpatialTransform& other) const
    {
        SpatialTransform result {};
        for (unsigned column = 0; column < 4; ++column) {
            for (unsigned row = 0; row < 4; ++row) {
                float value = 0;
                for (unsigned component = 0; component < 4; ++component)
                    value += values[component * 4 + row] * other.values[column * 4 + component];
                result.values[column * 4 + row] = value;
            }
        }
        return result;
    }

    PlaneTransform project() const
    {
        return { values[0], values[1], values[4], values[5], values[12], values[13], values[3], values[7], values[15] };
    }

    SpatialTransform flattened() const
    {
        auto result = *this;
        result.values[2] = result.values[6] = result.values[8] = result.values[9] =
            result.values[11] = result.values[14] = 0;
        result.values[10] = 1;
        return result;
    }

    SpatialTransform translated(float x, float y) const
    {
        auto result = *this;
        for (unsigned row = 0; row < 4; ++row)
            result.values[12 + row] += values[row] * x + values[4 + row] * y;
        return result;
    }

    DepthPlane depthPlane() const
    {
        PlaneTransform inverse;
        if (!project().inverse(inverse))
            return {};
        return {
            values[2] * inverse.a + values[6] * inverse.b + values[14] * inverse.g,
            values[2] * inverse.c + values[6] * inverse.d + values[14] * inverse.h,
            values[2] * inverse.e + values[6] * inverse.f + values[14] * inverse.i,
        };
    }

    bool backFacing() const
    {
        const float* m = values;
        const double cofactor = static_cast<double>(m[0]) * (static_cast<double>(m[5]) * m[15] - static_cast<double>(m[7]) * m[13])
            - static_cast<double>(m[4]) * (static_cast<double>(m[1]) * m[15] - static_cast<double>(m[3]) * m[13])
            + static_cast<double>(m[12]) * (static_cast<double>(m[1]) * m[7] - static_cast<double>(m[3]) * m[5]);
        double determinant = 0;
        for (unsigned column = 0; column < 4; ++column) {
            const float* a = m + ((column + 1) % 4) * 4;
            const float* b = m + ((column + 2) % 4) * 4;
            const float* c = m + ((column + 3) % 4) * 4;
            const double minor = static_cast<double>(a[1]) * (static_cast<double>(b[2]) * c[3] - static_cast<double>(b[3]) * c[2])
                - static_cast<double>(b[1]) * (static_cast<double>(a[2]) * c[3] - static_cast<double>(a[3]) * c[2])
                + static_cast<double>(c[1]) * (static_cast<double>(a[2]) * b[3] - static_cast<double>(a[3]) * b[2]);
            determinant += m[column * 4] * minor;
        }
        return determinant && (cofactor < 0) != (determinant < 0) && cofactor;
    }
};

}
