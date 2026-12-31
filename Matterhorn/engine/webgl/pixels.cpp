#include "webgl/pixels.h"

#include "base/utility.h"

namespace mh::webgl {

namespace {

constexpr u32 kRowBatch = 256;

u32 channelsOf(GLenum format)
{
    switch (format) {
    case GL_ALPHA:
    case GL_LUMINANCE:
    case GL_DEPTH_COMPONENT:
        return 1;
    case GL_LUMINANCE_ALPHA:
        return 2;
    case GL_RGB:
    case kSrgb:
        return 3;
    default:
        return 4;
    }
}

bool hasAlpha(GLenum format)
{
    return format == GL_ALPHA || format == GL_LUMINANCE_ALPHA || format == GL_RGBA || format == kSrgbAlpha;
}

u16 halfFromFloat(float value)
{
    u32 bits;
    memcpy(&bits, &value, sizeof(bits));
    const u32 sign = bits >> 16 & 0x8000;
    const u32 magnitude = bits & 0x7fffffff;
    if (magnitude >= 0x7f800000)
        return static_cast<u16>(sign | 0x7c00 | (magnitude > 0x7f800000 ? 0x200 : 0));
    if (magnitude >= 0x47800000)
        return static_cast<u16>(sign | 0x7c00);
    if (magnitude < 0x38800000) {
        const u32 shift = 126 - (magnitude >> 23);
        if (shift > 24)
            return static_cast<u16>(sign);
        const u32 mantissa = (magnitude & 0x7fffff) | 0x800000;
        return static_cast<u16>(sign | (mantissa >> shift));
    }
    return static_cast<u16>(sign | ((magnitude - 0x38000000) >> 13));
}

float floatFromHalf(u16 half)
{
    const u32 sign = static_cast<u32>(half & 0x8000) << 16;
    u32 exponent = half >> 10 & 31, mantissa = half & 0x3ff;
    u32 bits = sign;
    if (exponent == 31) {
        bits |= 0x7f800000 | mantissa << 13;
    } else if (exponent) {
        bits |= (exponent + 112) << 23 | mantissa << 13;
    } else if (mantissa) {
        exponent = 113;
        while (!(mantissa & 0x400)) {
            mantissa <<= 1;
            --exponent;
        }
        bits |= exponent << 23 | (mantissa & 0x3ff) << 13;
    }
    float result;
    memcpy(&result, &bits, sizeof(result));
    return result;
}

u32 scaled(u32 value, u32 alpha) { return (value * alpha + 127) / 255; }

void premultiplyRow(u8* row, u32 width, GLenum format, GLenum type)
{
    const u32 channels = channelsOf(format);
    const u32 colors = channels - 1;
    if (type == GL_UNSIGNED_BYTE) {
        for (u32 x = 0; x < width; ++x, row += channels) {
            for (u32 channel = 0; channel < colors; ++channel)
                row[channel] = static_cast<u8>(scaled(row[channel], row[colors]));
        }
    } else if (type == GL_UNSIGNED_SHORT_4_4_4_4) {
        auto* pixels = reinterpret_cast<u16*>(row);
        for (u32 x = 0; x < width; ++x) {
            const u32 pixel = pixels[x], alpha = pixel & 15;
            const auto channel = [&](u32 shift) { return ((pixel >> shift & 15) * alpha + 7) / 15 << shift; };
            pixels[x] = static_cast<u16>(channel(12) | channel(8) | channel(4) | alpha);
        }
    } else if (type == GL_UNSIGNED_SHORT_5_5_5_1) {
        auto* pixels = reinterpret_cast<u16*>(row);
        for (u32 x = 0; x < width; ++x)
            pixels[x] = pixels[x] & 1 ? pixels[x] : 0;
    } else if (type == GL_FLOAT) {
        auto* values = reinterpret_cast<float*>(row);
        for (u32 x = 0; x < width; ++x, values += channels) {
            for (u32 channel = 0; channel < colors; ++channel)
                values[channel] *= values[colors];
        }
    } else if (type == kHalfFloat) {
        auto* values = reinterpret_cast<u16*>(row);
        for (u32 x = 0; x < width; ++x, values += channels) {
            const float alpha = floatFromHalf(values[colors]);
            for (u32 channel = 0; channel < colors; ++channel)
                values[channel] = halfFromFloat(floatFromHalf(values[channel]) * alpha);
        }
    }
}

void readRow(const PixelSource& source, const u8* row, u32 width, bool premultiply, u8* output)
{
    const u32 red = source.blueFirst ? 2 : 0;
    const u32 blue = 2 - red;
    if (source.alpha == SourceAlpha::Opaque || (premultiply && source.alpha == SourceAlpha::Premultiplied) || (!premultiply && source.alpha == SourceAlpha::Straight)) {
        for (u32 x = 0; x < width; ++x, row += 4, output += 4) {
            output[0] = row[red];
            output[1] = row[1];
            output[2] = row[blue];
            output[3] = source.alpha == SourceAlpha::Opaque ? 255 : row[3];
        }
        return;
    }
    for (u32 x = 0; x < width; ++x, row += 4, output += 4) {
        const u32 alpha = row[3];
        const auto convert = [&](u32 value) -> u8 {
            if (premultiply)
                return static_cast<u8>(scaled(value, alpha));
            return static_cast<u8>(alpha ? min((value * 255 + alpha / 2) / alpha, 255u) : 0);
        };
        output[0] = convert(row[red]);
        output[1] = convert(row[1]);
        output[2] = convert(row[blue]);
        output[3] = static_cast<u8>(alpha);
    }
}

template <typename Store> void writeChannels(const u8* rgba, u32 width, GLenum format, Store&& store)
{
    usize position = 0;
    for (u32 x = 0; x < width; ++x, rgba += 4) {
        if (format == GL_ALPHA) {
            store(position++, rgba[3]);
            continue;
        }
        store(position++, rgba[0]);
        if (format != GL_LUMINANCE && format != GL_LUMINANCE_ALPHA) {
            store(position++, rgba[1]);
            store(position++, rgba[2]);
        }
        if (hasAlpha(format))
            store(position++, rgba[3]);
    }
}

void writeRow(const u8* rgba, u32 width, GLenum format, GLenum type, u8* output)
{
    auto* const words = reinterpret_cast<u16*>(output);
    switch (type) {
    case GL_UNSIGNED_BYTE:
        if (format == GL_RGBA || format == kSrgbAlpha)
            memcpy(output, rgba, static_cast<usize>(width) * 4);
        else
            writeChannels(rgba, width, format, [&](usize index, u8 value) { output[index] = value; });
        break;
    case GL_FLOAT:
        writeChannels(rgba, width, format, [&](usize index, u8 value) { reinterpret_cast<float*>(output)[index] = static_cast<float>(value) / 255; });
        break;
    case kHalfFloat:
        writeChannels(rgba, width, format, [&](usize index, u8 value) { words[index] = halfFromFloat(static_cast<float>(value) / 255); });
        break;
    case GL_UNSIGNED_SHORT_5_6_5:
        for (u32 x = 0; x < width; ++x, rgba += 4)
            words[x] = static_cast<u16>((rgba[0] >> 3) << 11 | (rgba[1] >> 2) << 5 | rgba[2] >> 3);
        break;
    case GL_UNSIGNED_SHORT_4_4_4_4:
        for (u32 x = 0; x < width; ++x, rgba += 4)
            words[x] = static_cast<u16>((rgba[0] >> 4) << 12 | (rgba[1] >> 4) << 8 | (rgba[2] >> 4) << 4 | rgba[3] >> 4);
        break;
    case GL_UNSIGNED_SHORT_5_5_5_1:
        for (u32 x = 0; x < width; ++x, rgba += 4)
            words[x] = static_cast<u16>((rgba[0] >> 3) << 11 | (rgba[1] >> 3) << 6 | (rgba[2] >> 3) << 1 | rgba[3] >> 7);
        break;
    default:
        break;
    }
}

usize alignedStride(u32 width, GLenum format, GLenum type, u32 alignment)
{
    return (static_cast<usize>(width) * bytesPerPixel(format, type) + alignment - 1) & ~static_cast<usize>(alignment - 1);
}

}

u32 componentBytes(GLenum type)
{
    switch (type) {
    case GL_BYTE:
    case GL_UNSIGNED_BYTE:
        return 1;
    case GL_SHORT:
    case GL_UNSIGNED_SHORT:
    case GL_UNSIGNED_SHORT_5_6_5:
    case GL_UNSIGNED_SHORT_4_4_4_4:
    case GL_UNSIGNED_SHORT_5_5_5_1:
    case kHalfFloat:
        return 2;
    default:
        return 4;
    }
}

u32 bytesPerPixel(GLenum format, GLenum type)
{
    switch (type) {
    case GL_UNSIGNED_SHORT_5_6_5:
    case GL_UNSIGNED_SHORT_4_4_4_4:
    case GL_UNSIGNED_SHORT_5_5_5_1:
        return 2;
    case kUnsignedInt248:
        return 4;
    default:
        return channelsOf(format) * componentBytes(type);
    }
}

bool imageByteLength(u32 width, u32 height, GLenum format, GLenum type, u32 alignment, usize& stride, usize& length)
{
    const u32 pixel = bytesPerPixel(format, type);
    stride = alignedStride(width, format, type, alignment);
    if (!width || !height) {
        length = 0;
        return true;
    }
    const u64 total = static_cast<u64>(stride) * (height - 1) + static_cast<u64>(width) * pixel;
    if (total > 0x7fffffff)
        return false;
    length = static_cast<usize>(total);
    return true;
}

void adjustPixels(const u8* source, u32 width, u32 height, GLenum format, GLenum type, const PixelRules& rules, u8* output)
{
    const usize stride = alignedStride(width, format, type, rules.alignment);
    const usize used = static_cast<usize>(width) * bytesPerPixel(format, type);
    for (u32 y = 0; y < height; ++y) {
        u8* const row = output + stride * y;
        memcpy(row, source + stride * (rules.flipY ? height - 1 - y : y), used);
        if (rules.premultiplyAlpha && hasAlpha(format) && format != GL_ALPHA)
            premultiplyRow(row, width, format, type);
    }
}

void convertPixels(const PixelSource& source, GLenum format, GLenum type, const PixelRules& rules, u8* output)
{
    const usize stride = alignedStride(source.width, format, type, rules.alignment);
    const u32 pixel = bytesPerPixel(format, type);
    alignas(4) u8 rgba[kRowBatch * 4];
    for (u32 y = 0; y < source.height; ++y) {
        const u8* const row = source.bytes + static_cast<usize>(rules.flipY ? source.height - 1 - y : y) * source.width * 4;
        u8* const target = output + stride * y;
        for (u32 x = 0; x < source.width; x += kRowBatch) {
            const u32 count = min(kRowBatch, source.width - x);
            readRow(source, row + static_cast<usize>(x) * 4, count, rules.premultiplyAlpha, rgba);
            writeRow(rgba, count, format, type, target + static_cast<usize>(x) * pixel);
        }
    }
}

void premultiplyFrame(u8* pixels, usize count, bool opaque, bool premultiplied)
{
    for (usize index = 0; index < count; ++index, pixels += 4) {
        const u8 red = pixels[0];
        pixels[0] = pixels[2];
        pixels[2] = red;
        if (opaque) {
            pixels[3] = 255;
        } else if (!premultiplied) {
            for (u32 channel = 0; channel < 3; ++channel)
                pixels[channel] = static_cast<u8>(scaled(pixels[channel], pixels[3]));
        } else {
            for (u32 channel = 0; channel < 3; ++channel)
                pixels[channel] = min(pixels[channel], pixels[3]);
        }
    }
}

void straightenFrame(u8* pixels, usize count, bool opaque, bool premultiplied)
{
    for (usize index = 0; index < count; ++index, pixels += 4) {
        const u32 alpha = pixels[3];
        if (opaque) {
            pixels[3] = 255;
        } else if (premultiplied && alpha && alpha < 255) {
            for (u32 channel = 0; channel < 3; ++channel)
                pixels[channel] = static_cast<u8>(min<u32>((pixels[channel] * 255u + alpha / 2) / alpha, 255));
        }
    }
}

}
