#pragma once

#include <math.h>

namespace mh {

struct PlanePoint {
    float x;
    float y;
};

struct PlaneRect {
    float x;
    float y;
    float width;
    float height;
};

struct PlaneTransform {
    float a { 1 }, b { 0 }, c { 0 }, d { 1 }, e { 0 }, f { 0 };
    float g { 0 }, h { 0 }, i { 1 };

    static PlaneTransform translation(float x, float y) { return { 1, 0, 0, 1, x, y }; }

    bool affine() const { return g == 0 && h == 0 && i == 1; }
    bool isIdentity() const { return affine() && a == 1 && b == 0 && c == 0 && d == 1 && e == 0 && f == 0; }
    bool operator==(const PlaneTransform&) const = default;
    bool uniformPositive() const { return affine() && a > 0 && a == d && b == 0 && c == 0; }
    PlaneTransform operator*(const PlaneTransform& other) const
    {
        return {
            a * other.a + c * other.b + e * other.g, b * other.a + d * other.b + f * other.g,
            a * other.c + c * other.d + e * other.h, b * other.c + d * other.d + f * other.h,
            a * other.e + c * other.f + e * other.i, b * other.e + d * other.f + f * other.i,
            g * other.a + h * other.b + i * other.g, g * other.c + h * other.d + i * other.h,
            g * other.e + h * other.f + i * other.i,
        };
    }
    float denominator(float x, float y) const { return g * x + h * y + i; }
    PlanePoint map(float x, float y) const
    {
        if (affine())
            return { a * x + c * y + e, b * x + d * y + f };
        const float w = denominator(x, y);
        return { (a * x + c * y + e) / w, (b * x + d * y + f) / w };
    }
    bool inverse(PlaneTransform& result) const
    {
        const double a0 = static_cast<double>(d) * i - static_cast<double>(f) * h;
        const double c0 = static_cast<double>(e) * h - static_cast<double>(c) * i;
        const double e0 = static_cast<double>(c) * f - static_cast<double>(e) * d;
        const double b0 = static_cast<double>(f) * g - static_cast<double>(b) * i;
        const double d0 = static_cast<double>(a) * i - static_cast<double>(e) * g;
        const double f0 = static_cast<double>(e) * b - static_cast<double>(a) * f;
        const double g0 = static_cast<double>(b) * h - static_cast<double>(d) * g;
        const double h0 = static_cast<double>(c) * g - static_cast<double>(a) * h;
        const double i0 = static_cast<double>(a) * d - static_cast<double>(c) * b;
        const double det = a * a0 + c * b0 + e * g0;
        if (det == 0 || !isfinite(det))
            return false;
        result = {
            static_cast<float>(a0 / det), static_cast<float>(b0 / det), static_cast<float>(c0 / det),
            static_cast<float>(d0 / det), static_cast<float>(e0 / det), static_cast<float>(f0 / det),
            static_cast<float>(g0 / det), static_cast<float>(h0 / det), static_cast<float>(i0 / det),
        };
        return isfinite(result.a) && isfinite(result.b) && isfinite(result.c) && isfinite(result.d)
            && isfinite(result.e) && isfinite(result.f) && isfinite(result.g) && isfinite(result.h) && isfinite(result.i);
    }
    PlaneRect bounds(float x, float y, float width, float height) const
    {
        if (uniformPositive())
            return { x * a + e, y * d + f, width * a, height * d };
        const PlanePoint corners[] { { x, y }, { x + width, y }, { x + width, y + height }, { x, y + height } };
        float left = INFINITY, top = INFINITY, right = -INFINITY, bottom = -INFINITY;
        auto include = [&](PlanePoint from) {
            const auto point = map(from.x, from.y);
            left = fminf(left, point.x);
            top = fminf(top, point.y);
            right = fmaxf(right, point.x);
            bottom = fmaxf(bottom, point.y);
        };
        for (unsigned index = 0; index < 4; ++index) {
            const auto from = corners[index], to = corners[(index + 1) % 4];
            const float w = denominator(from.x, from.y), next = denominator(to.x, to.y);
            constexpr float plane = 1e-5f;
            if (w >= plane)
                include(from);
            if ((w >= plane) != (next >= plane)) {
                const float t = (plane - w) / (next - w);
                include({ from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t });
            }
        }
        return isfinite(left) && isfinite(top) ? PlaneRect { left, top, right - left, bottom - top } : PlaneRect {};
    }
};

}
