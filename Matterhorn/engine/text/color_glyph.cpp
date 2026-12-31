#include "text/color_glyph.h"

#include "base/memory.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

namespace mh::text {

namespace {

constexpr u32 kMaximumGlyphSide = 1024;
constexpr u32 kMaximumStrikes = 32;
constexpr u32 kGlyphHeader = 8;

struct Picture {
    Vector<u32, Pool::Font> pixels;
    u32 width { 0 };
    u32 height { 0 };
};

voidpf zlibAllocate(voidpf, uInt items, uInt size)
{
    if (size && items > ~static_cast<usize>(0) / size)
        return nullptr;
    return memory::tryAllocateSized(Pool::Font, static_cast<usize>(items) * size);
}

void zlibFree(voidpf, voidpf pointer)
{
    memory::deallocateSized(Pool::Font, pointer);
}

bool acceptableSize(u32 width, u32 height)
{
    return width && height && width <= kMaximumGlyphSide && height <= kMaximumGlyphSide;
}

bool readRawPixels(const u8* data, usize size, Picture& picture)
{
    if (size < 4)
        return false;
    picture.width = data[0] | data[1] << 8;
    picture.height = data[2] | data[3] << 8;
    const usize count = static_cast<usize>(picture.width) * picture.height;
    if (!acceptableSize(picture.width, picture.height) || size - 4 < count * sizeof(u32))
        return false;
    picture.pixels.resize(count);
    memcpy(picture.pixels.data(), data + 4, count * sizeof(u32));
    return true;
}

u8 predict(u8 left, u8 above, u8 corner)
{
    const int estimate = left + above - corner;
    const int distanceLeft = abs(estimate - left), distanceAbove = abs(estimate - above), distanceCorner = abs(estimate - corner);
    if (distanceLeft <= distanceAbove && distanceLeft <= distanceCorner)
        return left;
    return distanceAbove <= distanceCorner ? above : corner;
}

bool undoFilters(Vector<u8, Pool::Font>& rows, u32 stride, u32 height)
{
    constexpr u32 kPixelBytes = 4;
    for (u32 y = 0; y < height; ++y) {
        u8* row = rows.data() + static_cast<usize>(y) * (stride + 1);
        const u8* previous = y ? row - stride : nullptr;
        const u8 filter = *row++;
        if (filter > 4)
            return false;
        for (u32 x = 0; filter && x < stride; ++x) {
            const u8 left = x >= kPixelBytes ? row[x - kPixelBytes] : 0;
            const u8 above = previous ? previous[x] : 0;
            const u8 corner = previous && x >= kPixelBytes ? previous[x - kPixelBytes] : 0;
            const u8 estimate = filter == 1 ? left : filter == 2 ? above : filter == 3 ? static_cast<u8>((left + above) / 2) : predict(left, above, corner);
            row[x] = static_cast<u8>(row[x] + estimate);
        }
    }
    return true;
}

bool readPng(const u8* data, usize size, Picture& picture)
{
    constexpr u32 kSignature = 8;
    constexpr u32 kChunkFrame = 12;
    if (size < kSignature)
        return false;
    bool applePixels = false, inflating = false, complete = false;
    z_stream stream;
    memset(&stream, 0, sizeof(stream));
    stream.zalloc = &zlibAllocate;
    stream.zfree = &zlibFree;
    Vector<u8, Pool::Font> rows;
    for (usize offset = kSignature; size - offset >= kChunkFrame;) {
        const u32 length = readU32(data + offset);
        const u32 type = readU32(data + offset + 4);
        const u8* body = data + offset + 8;
        if (length > size - offset - kChunkFrame)
            break;
        offset += length + kChunkFrame;
        if (type == makeTag('C', 'g', 'B', 'I')) {
            applePixels = true;
        } else if (type == makeTag('I', 'H', 'D', 'R')) {
            constexpr u8 kTrueColorWithAlpha[] = { 8, 6, 0, 0, 0 };
            if (inflating || length != 13 || memcmp(body + 8, kTrueColorWithAlpha, sizeof(kTrueColorWithAlpha)))
                break;
            picture.width = readU32(body);
            picture.height = readU32(body + 4);
            if (!acceptableSize(picture.width, picture.height)
                || inflateInit2(&stream, applePixels ? -MAX_WBITS : MAX_WBITS) != Z_OK)
                break;
            inflating = true;
            rows.resize(static_cast<usize>(picture.width * 4 + 1) * picture.height);
            stream.next_out = rows.data();
            stream.avail_out = static_cast<uInt>(rows.size());
        } else if (type == makeTag('I', 'D', 'A', 'T')) {
            if (!inflating)
                break;
            stream.next_in = const_cast<Bytef*>(body);
            stream.avail_in = length;
            const int status = inflate(&stream, Z_NO_FLUSH);
            complete = !stream.avail_out;
            if (complete || (status != Z_OK && status != Z_BUF_ERROR))
                break;
        }
    }
    if (inflating)
        inflateEnd(&stream);
    if (!complete || !undoFilters(rows, picture.width * 4, picture.height))
        return false;
    picture.pixels.resize(static_cast<usize>(picture.width) * picture.height);
    for (u32 y = 0; y < picture.height; ++y) {
        const u8* row = rows.data() + static_cast<usize>(y) * (picture.width * 4 + 1) + 1;
        u32* output = picture.pixels.data() + static_cast<usize>(y) * picture.width;
        for (u32 x = 0; x < picture.width; ++x, row += 4) {
            const u32 alpha = row[3];
            if (applePixels) {
                output[x] = alpha << 24 | row[2] << 16 | row[1] << 8 | row[0];
            } else {
                const auto scaled = [&](u32 channel) { return (channel * alpha + 127) / 255; };
                output[x] = alpha << 24 | scaled(row[0]) << 16 | scaled(row[1]) << 8 | scaled(row[2]);
            }
        }
    }
    return true;
}

struct Axis {
    u32 first;
    u32 last;
    float start;
    float end;

    Axis(u32 index, u32 target, u32 source)
    {
        const float ratio = static_cast<float>(source) / target;
        const float reach = fmaxf(ratio, 1) / 2, center = (index + 0.5f) * ratio;
        start = fmaxf(0, center - reach);
        end = fminf(static_cast<float>(source), center + reach);
        first = static_cast<u32>(start);
        last = static_cast<u32>(fminf(static_cast<float>(source), ceilf(end)));
    }

    float weight(u32 position) const { return fminf(end, position + 1.0f) - fmaxf(start, static_cast<float>(position)); }
};

void resample(const Picture& picture, u32 width, u32 height, Vector<u32, Pool::Font>& output)
{
    output.resize(static_cast<usize>(width) * height);
    for (u32 y = 0; y < height; ++y) {
        const Axis vertical(y, height, picture.height);
        for (u32 x = 0; x < width; ++x) {
            const Axis horizontal(x, width, picture.width);
            float channels[4] = { 0, 0, 0, 0 }, total = 0;
            for (u32 row = vertical.first; row < vertical.last; ++row) {
                const u32* source = picture.pixels.data() + static_cast<usize>(row) * picture.width;
                for (u32 column = horizontal.first; column < horizontal.last; ++column) {
                    const float weight = vertical.weight(row) * horizontal.weight(column);
                    for (u32 channel = 0; channel < 4; ++channel)
                        channels[channel] += ((source[column] >> (channel * 8)) & 0xff) * weight;
                    total += weight;
                }
            }
            u32 pixel = 0;
            for (u32 channel = 0; channel < 4; ++channel)
                pixel |= static_cast<u32>(channels[channel] / total + 0.5f) << (channel * 8);
            output[static_cast<usize>(y) * width + x] = pixel;
        }
    }
}

bool loadFromStrike(SfntTable strike, u32 glyphCount, u32 glyph, Picture& picture, i16& originX, i16& originY)
{
    constexpr u32 kMaximumReferences = 4;
    for (u32 reference = 0; reference < kMaximumReferences && glyph < glyphCount; ++reference) {
        const u32 start = readU32(strike.data + 4 + glyph * 4), end = readU32(strike.data + 8 + glyph * 4);
        if (end > strike.length || start > end || end - start < kGlyphHeader)
            return false;
        const u8* data = strike.data + start;
        const u8* body = data + kGlyphHeader;
        const usize size = end - start - kGlyphHeader;
        originX = readI16(data);
        originY = readI16(data + 2);
        const u32 type = readU32(data + 4);
        if (type == makeTag('r', 'g', 'b', 'l'))
            return readRawPixels(body, size, picture);
        if (type == makeTag('p', 'n', 'g', ' '))
            return readPng(body, size, picture);
        if (type != makeTag('d', 'u', 'p', 'e') || size < 2)
            return false;
        glyph = readU16(body);
    }
    return false;
}

void outlineOrigin(const SfntFont& font, u32 glyph, float size, float& x, float& y)
{
    constexpr u32 kHeadLength = 54;
    constexpr u32 kBoxEnd = 6;
    const SfntTable head = font.table(makeTag('h', 'e', 'a', 'd')), offsets = font.table(makeTag('l', 'o', 'c', 'a')), outlines = font.table(makeTag('g', 'l', 'y', 'f'));
    if (head.length < kHeadLength)
        return;
    const u32 unitsPerEm = readU16(head.data + 18);
    const bool wide = readU16(head.data + 50);
    const u32 entry = wide ? 4 : 2;
    if (!unitsPerEm || offsets.length / entry < glyph + 2)
        return;
    const auto offset = [&](u32 index) { return wide ? readU32(offsets.data + index * 4) : readU16(offsets.data + index * 2) * 2u; };
    const u32 start = offset(glyph), end = offset(glyph + 1);
    if (end <= start || end > outlines.length || end - start < kBoxEnd)
        return;
    x = readI16(outlines.data + start + 2) * size / unitsPerEm;
    y = readI16(outlines.data + start + 4) * size / unitsPerEm;
}

}

bool loadColorGlyph(const SfntFont& font, u32 glyph, float size, ColorGlyph& result)
{
    const SfntTable bitmaps = font.table(makeTag('s', 'b', 'i', 'x')), profile = font.table(makeTag('m', 'a', 'x', 'p'));
    const u32 glyphCount = profile.length < 6 ? 0 : readU16(profile.data + 4);
    if (bitmaps.length < 8 || !(size > 0) || glyph >= glyphCount)
        return false;
    const u32 available = readU32(bitmaps.data + 4);
    if (available > kMaximumStrikes || available * 4 > bitmaps.length - 8)
        return false;
    const u32 header = 4 + (glyphCount + 1) * 4;
    u32 tried = 0;
    while (true) {
        u32 best = available, bestSize = 0;
        for (u32 index = 0; index < available; ++index) {
            const u32 offset = readU32(bitmaps.data + 8 + index * 4);
            if ((tried >> index & 1) || offset > bitmaps.length || bitmaps.length - offset < header)
                continue;
            const u32 pixels = readU16(bitmaps.data + offset);
            const bool enough = pixels >= size, bestEnough = bestSize >= size;
            if (pixels && (best == available || (enough != bestEnough ? enough : enough ? pixels < bestSize : pixels > bestSize))) {
                best = index;
                bestSize = pixels;
            }
        }
        if (best == available)
            return false;
        tried |= 1u << best;
        const u32 offset = readU32(bitmaps.data + 8 + best * 4);
        Picture picture;
        i16 originX = 0, originY = 0;
        if (!loadFromStrike({ bitmaps.data + offset, bitmaps.length - offset }, glyphCount, glyph, picture, originX, originY))
            continue;
        const float scale = size / bestSize;
        result.width = static_cast<u32>(fmaxf(1, roundf(picture.width * scale)));
        result.height = static_cast<u32>(fmaxf(1, roundf(picture.height * scale)));
        if (!acceptableSize(result.width, result.height))
            return false;
        outlineOrigin(font, glyph, size, result.left, result.bottom);
        result.left += originX * scale;
        result.bottom += originY * scale;
        if (result.width == picture.width && result.height == picture.height)
            result.pixels = move(picture.pixels);
        else
            resample(picture, result.width, result.height, result.pixels);
        return true;
    }
}

}
