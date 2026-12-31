#pragma once

#include "base/vector.h"

#include <math.h>

namespace mh::paint {

typedef u16 ColorSample __attribute__((vector_size(8)));
typedef u32 ColorSum __attribute__((vector_size(16)));

struct CoverageLane {
    using Sample = u16;
    using Sum = u32;

    static Sum widen(Sample sample) { return sample; }
    static Sample narrow(Sum sum) { return static_cast<Sample>(sum); }
};

struct ColorLane {
    using Sample = ColorSample;
    using Sum = ColorSum;

    static Sum widen(Sample sample) { return __builtin_convertvector(sample, Sum); }
    static Sample narrow(Sum sum) { return __builtin_convertvector(sum, Sample); }
};

constexpr u32 kBlurPasses = 3;
constexpr u32 kBlurSampleMaximum = 4095;

struct BlurWindow {
    u32 size;

    explicit BlurWindow(float sigma)
        : size(static_cast<u32>(sigma * 3 * sqrtf(2 * 3.14159265358979f) / 4 + 0.5f))
    {
    }

    bool isEmpty() const { return size < 2; }
    u32 before(u32 pass) const { return size / 2 - (!(size & 1) && pass == 1); }
    u32 after(u32 pass) const { return size / 2 - (!(size & 1) && pass == 0); }
    u32 reach() const { return isEmpty() ? 0 : before(0) + before(1) + before(2); }
};

template <class Lane>
void averageLine(typename Lane::Sample* values, typename Lane::Sample* source, u32 length, usize stride, u32 before, u32 after)
{
    using Sum = typename Lane::Sum;
    constexpr u32 shift = 19;
    for (u32 index = 0; index < length; ++index)
        source[index] = values[index * stride];
    const u32 window = before + after + 1;
    const u32 reciprocal = ((1u << shift) + window / 2) / window;
    Sum sum {};
    for (u32 index = 0; index < after && index < length; ++index)
        sum += Lane::widen(source[index]);
    for (u32 index = 0; index < length; ++index) {
        if (index + after < length)
            sum += Lane::widen(source[index + after]);
        if (index > before)
            sum -= Lane::widen(source[index - before - 1]);
        values[index * stride] = Lane::narrow((sum * reciprocal + (1u << (shift - 1))) >> shift);
    }
}

template <class Lane>
void blurLines(typename Lane::Sample* data, float sigma, u32 lines, u32 length, usize lineStride, usize stride)
{
    const BlurWindow window(sigma);
    if (window.isEmpty())
        return;
    Vector<typename Lane::Sample, Pool::Image> source;
    source.appendUninitialized(length);
    for (u32 line = 0; line < lines; ++line) {
        for (u32 pass = 0; pass < kBlurPasses; ++pass)
            averageLine<Lane>(data + line * lineStride, source.data(), length, stride, window.before(pass), window.after(pass));
    }
}

}
