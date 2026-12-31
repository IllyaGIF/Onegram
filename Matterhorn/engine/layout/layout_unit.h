#pragma once

#include "base/compiler.h"

namespace mh::layout {

class LayoutUnit {
public:
    static constexpr i32 kShift = 6;
    static constexpr i32 kScale = 1 << kShift;
    static constexpr i32 kMaxRaw = 0x7fffffff;
    static constexpr i32 kMinRaw = -0x7fffffff - 1;

    constexpr LayoutUnit() = default;
    constexpr explicit LayoutUnit(i32 pixels)
        : m_raw(clampRaw(static_cast<i64>(pixels) * kScale))
    {
    }

    static constexpr LayoutUnit fromRaw(i32 raw)
    {
        LayoutUnit unit;
        unit.m_raw = raw;
        return unit;
    }

    static constexpr LayoutUnit fromFloat(float value)
    {
        return fromRaw(truncateRaw(value * kScale + (value >= 0 ? 0.5f : -0.5f)));
    }

    static constexpr LayoutUnit fromFloatTruncated(float value)
    {
        const float scaled = value * kScale;
        const float relative = (scaled < 0 ? -scaled : scaled) * kSerializationError;
        const float lost = (relative < kLargestError ? relative : kLargestError) + kInterpolationError;
        return fromRaw(truncateRaw(scaled < 0 ? scaled - lost : scaled + lost));
    }

    static constexpr LayoutUnit fromFloatFloor(float value)
    {
        float scaled = value * kScale;
        i32 truncated = truncateRaw(scaled);
        if (truncated > kMinRaw && static_cast<float>(truncated) > scaled)
            --truncated;
        return fromRaw(truncated);
    }

    static constexpr LayoutUnit fromFloatCeil(float value)
    {
        float scaled = value * kScale;
        i32 truncated = truncateRaw(scaled);
        if (truncated < kMaxRaw && static_cast<float>(truncated) < scaled)
            ++truncated;
        return fromRaw(truncated);
    }

    static constexpr LayoutUnit max() { return fromRaw(kMaxRaw); }
    static constexpr LayoutUnit min() { return fromRaw(kMinRaw); }
    static constexpr LayoutUnit indefinite() { return fromRaw(-kScale); }

    constexpr i32 raw() const { return m_raw; }
    constexpr float toFloat() const { return static_cast<float>(m_raw) / kScale; }
    constexpr i32 floor() const { return m_raw >> kShift; }
    constexpr i32 round() const { return (m_raw + kScale / 2) >> kShift; }
    constexpr i32 ceil() const { return -((-m_raw) >> kShift); }
    constexpr bool isIndefinite() const { return m_raw == -kScale; }

    constexpr LayoutUnit operator+(LayoutUnit other) const
    {
        i32 sum = 0;
        return fromRaw(__builtin_add_overflow(m_raw, other.m_raw, &sum) ? (m_raw < 0 ? kMinRaw : kMaxRaw) : sum);
    }
    constexpr LayoutUnit operator-(LayoutUnit other) const
    {
        i32 difference = 0;
        return fromRaw(__builtin_sub_overflow(m_raw, other.m_raw, &difference) ? (m_raw < 0 ? kMinRaw : kMaxRaw) : difference);
    }
    constexpr LayoutUnit operator-() const { return fromRaw(m_raw == kMinRaw ? kMaxRaw : -m_raw); }
    constexpr LayoutUnit operator*(i32 factor) const { return fromRaw(clampRaw(static_cast<i64>(m_raw) * factor)); }
    constexpr LayoutUnit operator/(i32 divisor) const { return fromRaw(m_raw / divisor); }
    constexpr LayoutUnit mulFloat(float factor) const { return fromFloat(toFloat() * factor); }
    LayoutUnit& operator+=(LayoutUnit other) { return *this = *this + other; }
    LayoutUnit& operator-=(LayoutUnit other) { return *this = *this - other; }

    constexpr bool operator==(LayoutUnit other) const { return m_raw == other.m_raw; }
    constexpr bool operator!=(LayoutUnit other) const { return m_raw != other.m_raw; }
    constexpr bool operator<(LayoutUnit other) const { return m_raw < other.m_raw; }
    constexpr bool operator<=(LayoutUnit other) const { return m_raw <= other.m_raw; }
    constexpr bool operator>(LayoutUnit other) const { return m_raw > other.m_raw; }
    constexpr bool operator>=(LayoutUnit other) const { return m_raw >= other.m_raw; }

private:
    static constexpr float kRawLimit = 2147483648.0f;
    static constexpr float kSerializationError = 5e-6f;
    static constexpr float kInterpolationError = 1e-3f;
    static constexpr float kLargestError = 0.4f;

    static constexpr i32 truncateRaw(float value)
    {
        return value >= kRawLimit ? kMaxRaw : value < -kRawLimit ? kMinRaw : static_cast<i32>(value);
    }

    static constexpr i32 clampRaw(i64 value)
    {
        return value > kMaxRaw ? kMaxRaw : value < kMinRaw ? kMinRaw : static_cast<i32>(value);
    }

    i32 m_raw { 0 };
};

constexpr LayoutUnit maxUnit(LayoutUnit a, LayoutUnit b)
{
    return a > b ? a : b;
}

constexpr LayoutUnit minUnit(LayoutUnit a, LayoutUnit b)
{
    return a < b ? a : b;
}

constexpr LayoutUnit clampUnit(LayoutUnit value, LayoutUnit low, LayoutUnit high)
{
    return value < low ? low : value > high ? high : value;
}

struct BoxStrut {
    LayoutUnit top;
    LayoutUnit right;
    LayoutUnit bottom;
    LayoutUnit left;

    LayoutUnit horizontal() const { return left + right; }
    LayoutUnit vertical() const { return top + bottom; }
};

struct LayoutRect {
    LayoutUnit x;
    LayoutUnit y;
    LayoutUnit width;
    LayoutUnit height;

    LayoutUnit right() const { return x + width; }
    LayoutUnit bottom() const { return y + height; }
};

}
