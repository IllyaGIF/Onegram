#include "text/woff.h"

#include "base/memory.h"
#include "text/sfnt.h"

#include <brotli/decode.h>
#include <string.h>
#include <zlib.h>

namespace mh::text {

namespace {

constexpr u32 kTagGlyf = makeTag('g', 'l', 'y', 'f');
constexpr u32 kTagLoca = makeTag('l', 'o', 'c', 'a');
constexpr u32 kTagHmtx = makeTag('h', 'm', 't', 'x');
constexpr u32 kTagHhea = makeTag('h', 'h', 'e', 'a');
constexpr u32 kTagHead = makeTag('h', 'e', 'a', 'd');
constexpr u32 kTagCollection = makeTag('t', 't', 'c', 'f');
constexpr u32 kMaxTables = 512;

constexpr u32 kKnownTags[63] = {
    makeTag('c', 'm', 'a', 'p'), makeTag('h', 'e', 'a', 'd'), makeTag('h', 'h', 'e', 'a'), makeTag('h', 'm', 't', 'x'),
    makeTag('m', 'a', 'x', 'p'), makeTag('n', 'a', 'm', 'e'), makeTag('O', 'S', '/', '2'), makeTag('p', 'o', 's', 't'),
    makeTag('c', 'v', 't', ' '), makeTag('f', 'p', 'g', 'm'), makeTag('g', 'l', 'y', 'f'), makeTag('l', 'o', 'c', 'a'),
    makeTag('p', 'r', 'e', 'p'), makeTag('C', 'F', 'F', ' '), makeTag('V', 'O', 'R', 'G'), makeTag('E', 'B', 'D', 'T'),
    makeTag('E', 'B', 'L', 'C'), makeTag('g', 'a', 's', 'p'), makeTag('h', 'd', 'm', 'x'), makeTag('k', 'e', 'r', 'n'),
    makeTag('L', 'T', 'S', 'H'), makeTag('P', 'C', 'L', 'T'), makeTag('V', 'D', 'M', 'X'), makeTag('v', 'h', 'e', 'a'),
    makeTag('v', 'm', 't', 'x'), makeTag('B', 'A', 'S', 'E'), makeTag('G', 'D', 'E', 'F'), makeTag('G', 'P', 'O', 'S'),
    makeTag('G', 'S', 'U', 'B'), makeTag('E', 'B', 'S', 'C'), makeTag('J', 'S', 'T', 'F'), makeTag('M', 'A', 'T', 'H'),
    makeTag('C', 'B', 'D', 'T'), makeTag('C', 'B', 'L', 'C'), makeTag('C', 'O', 'L', 'R'), makeTag('C', 'P', 'A', 'L'),
    makeTag('S', 'V', 'G', ' '), makeTag('s', 'b', 'i', 'x'), makeTag('a', 'c', 'n', 't'), makeTag('a', 'v', 'a', 'r'),
    makeTag('b', 'd', 'a', 't'), makeTag('b', 'l', 'o', 'c'), makeTag('b', 's', 'l', 'n'), makeTag('c', 'v', 'a', 'r'),
    makeTag('f', 'd', 's', 'c'), makeTag('f', 'e', 'a', 't'), makeTag('f', 'm', 't', 'x'), makeTag('f', 'v', 'a', 'r'),
    makeTag('g', 'v', 'a', 'r'), makeTag('h', 's', 't', 'y'), makeTag('j', 'u', 's', 't'), makeTag('l', 'c', 'a', 'r'),
    makeTag('m', 'o', 'r', 't'), makeTag('m', 'o', 'r', 'x'), makeTag('o', 'p', 'b', 'd'), makeTag('p', 'r', 'o', 'p'),
    makeTag('t', 'r', 'a', 'k'), makeTag('Z', 'a', 'p', 'f'), makeTag('S', 'i', 'l', 'f'), makeTag('G', 'l', 'a', 't'),
    makeTag('G', 'l', 'o', 'c'), makeTag('F', 'e', 'a', 't'), makeTag('S', 'i', 'l', 'l'),
};

class Reader {
public:
    Reader(const u8* data, usize size)
        : m_data(data)
        , m_size(size)
    {
    }

    usize offset() const { return m_offset; }
    usize remaining() const { return m_size - m_offset; }
    const u8* current() const { return m_data + m_offset; }

    bool skip(usize count)
    {
        if (count > remaining())
            return false;
        m_offset += count;
        return true;
    }

    bool readU8(u8& value)
    {
        if (!remaining())
            return false;
        value = m_data[m_offset++];
        return true;
    }

    bool readU16(u16& value)
    {
        if (remaining() < 2)
            return false;
        value = text::readU16(m_data + m_offset);
        m_offset += 2;
        return true;
    }

    bool readI16(i16& value)
    {
        u16 raw;
        if (!readU16(raw))
            return false;
        value = static_cast<i16>(raw);
        return true;
    }

    bool readU32(u32& value)
    {
        if (remaining() < 4)
            return false;
        value = text::readU32(m_data + m_offset);
        m_offset += 4;
        return true;
    }

    bool readBase128(u32& value)
    {
        u32 result = 0;
        for (int index = 0; index < 5; ++index) {
            u8 byte;
            if (!readU8(byte))
                return false;
            if (index == 0 && byte == 0x80)
                return false;
            if (result & 0xfe000000u)
                return false;
            result = (result << 7) | (byte & 0x7f);
            if (!(byte & 0x80)) {
                value = result;
                return true;
            }
        }
        return false;
    }

    bool read255(u16& value)
    {
        u8 code;
        if (!readU8(code))
            return false;
        if (code == 253)
            return readU16(value);
        if (code == 254 || code == 255) {
            u8 next;
            if (!readU8(next))
                return false;
            value = static_cast<u16>(next + (code == 254 ? 506 : 253));
            return true;
        }
        value = code;
        return true;
    }

private:
    const u8* m_data;
    usize m_size;
    usize m_offset { 0 };
};

u32 tableChecksum(const u8* data, usize length)
{
    u32 sum = 0;
    usize whole = length & ~static_cast<usize>(3);
    for (usize offset = 0; offset < whole; offset += 4)
        sum += readU32(data + offset);
    if (length > whole) {
        u8 tail[4] = {};
        memcpy(tail, data + whole, length - whole);
        sum += readU32(tail);
    }
    return sum;
}

struct OutputTable {
    u32 tag;
    u32 offset;
    u32 length;
};

void writeOffsetTable(u8* output, u32 flavor, const OutputTable* const* tables, u16 count, const u8* base)
{
    writeU32(output, flavor);
    writeU16(output + 4, count);
    u16 selector = 0;
    while ((2u << selector) <= count)
        ++selector;
    u16 range = static_cast<u16>((1u << selector) * 16);
    writeU16(output + 6, range);
    writeU16(output + 8, selector);
    writeU16(output + 10, static_cast<u16>(count * 16 - range));
    for (u16 index = 0; index < count; ++index) {
        const OutputTable& table = *tables[index];
        u8* record = output + 12 + index * 16;
        writeU32(record, table.tag);
        writeU32(record + 4, tableChecksum(base + table.offset, table.length));
        writeU32(record + 8, table.offset);
        writeU32(record + 12, table.length);
    }
}

void sortByTag(const OutputTable** tables, u32 count)
{
    for (u32 index = 1; index < count; ++index) {
        const OutputTable* value = tables[index];
        u32 position = index;
        while (position > 0 && tables[position - 1]->tag > value->tag) {
            tables[position] = tables[position - 1];
            --position;
        }
        tables[position] = value;
    }
}

void fixHeadChecksum(Vector<u8, Pool::Font>& output, const OutputTable* head)
{
    if (!head || head->length < 12)
        return;
    u8* adjustment = output.data() + head->offset + 8;
    writeU32(adjustment, 0);
    writeU32(adjustment, 0xb1b0afbau - tableChecksum(output.data(), output.size()));
}

void padTo4(Vector<u8, Pool::Font>& output)
{
    while (output.size() & 3)
        output.push(0);
}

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

void* brotliAllocate(void*, size_t size)
{
    return memory::tryAllocateSized(Pool::Font, size);
}

void brotliFree(void*, void* pointer)
{
    memory::deallocateSized(Pool::Font, pointer);
}

bool inflateExact(const u8* data, usize size, u8* output, usize outputSize)
{
    z_stream stream;
    memset(&stream, 0, sizeof(stream));
    stream.zalloc = &zlibAllocate;
    stream.zfree = &zlibFree;
    if (inflateInit(&stream) != Z_OK)
        return false;
    stream.next_in = const_cast<Bytef*>(data);
    stream.avail_in = static_cast<uInt>(size);
    stream.next_out = output;
    stream.avail_out = static_cast<uInt>(outputSize);
    int status = inflate(&stream, Z_FINISH);
    bool ok = status == Z_STREAM_END && stream.avail_out == 0;
    inflateEnd(&stream);
    return ok;
}

bool brotliExact(const u8* data, usize size, u8* output, usize outputSize)
{
    BrotliDecoderState* state = BrotliDecoderCreateInstance(&brotliAllocate, &brotliFree, nullptr);
    if (!state)
        return false;
    size_t availableIn = size;
    const u8* nextIn = data;
    size_t availableOut = outputSize;
    u8* nextOut = output;
    BrotliDecoderResult result = BrotliDecoderDecompressStream(state, &availableIn, &nextIn, &availableOut, &nextOut, nullptr);
    BrotliDecoderDestroyInstance(state);
    return result == BROTLI_DECODER_RESULT_SUCCESS && availableOut == 0;
}

struct Woff2Table {
    u32 tag;
    u32 originalLength;
    u32 sourceOffset;
    u32 sourceLength;
    u32 output;
    bool transformed;
    bool written;
};

struct Woff2Font {
    u32 flavor;
    u16 tableCount;
    u16 tables[kMaxTables];
};

struct GlyphPoint {
    i32 x;
    i32 y;
    bool onCurve;
};

class GlyfReconstructor {
public:
    GlyfReconstructor(const u8* data, u32 length, Vector<u8, Pool::Font>& output)
        : m_data(data)
        , m_length(length)
        , m_output(output)
    {
    }

    bool run(u32 expectedLocaLength, u32& glyfOffset, u32& glyfLength, u32& locaOffset, u32& locaLength)
    {
        Reader header(m_data, m_length);
        u16 reserved;
        u16 options;
        u16 indexFormat;
        u32 sizes[7];
        if (!header.readU16(reserved) || !header.readU16(options) || !header.readU16(m_glyphCount) || !header.readU16(indexFormat))
            return false;
        for (u32& size : sizes) {
            if (!header.readU32(size))
                return false;
        }
        if (indexFormat > 1)
            return false;
        if (expectedLocaLength != (static_cast<u32>(m_glyphCount) + 1) * (indexFormat ? 4 : 2))
            return false;
        usize cursor = header.offset();
        const u8* streams[8];
        usize lengths[8];
        for (int index = 0; index < 7; ++index) {
            if (sizes[index] > m_length - cursor)
                return false;
            streams[index] = m_data + cursor;
            lengths[index] = sizes[index];
            cursor += sizes[index];
        }
        const u8* overlap = nullptr;
        if (options & 1) {
            usize overlapLength = (m_glyphCount + 7u) >> 3;
            if (overlapLength > m_length - cursor)
                return false;
            overlap = m_data + cursor;
        }
        Reader contours(streams[0], lengths[0]);
        Reader points(streams[1], lengths[1]);
        Reader flags(streams[2], lengths[2]);
        Reader glyphs(streams[3], lengths[3]);
        Reader composites(streams[4], lengths[4]);
        usize bitmapLength = ((m_glyphCount + 31u) >> 5) * 4;
        if (bitmapLength > lengths[5])
            return false;
        const u8* bboxBitmap = streams[5];
        Reader boxes(streams[5] + bitmapLength, lengths[5] - bitmapLength);
        Reader instructions(streams[6], lengths[6]);

        padTo4(m_output);
        glyfOffset = static_cast<u32>(m_output.size());
        m_xMin.resize(m_glyphCount);
        Vector<u32, Pool::Font> loca;
        loca.resize(static_cast<usize>(m_glyphCount) + 1);
        Vector<GlyphPoint, Pool::Font> outline;
        Vector<u16, Pool::Font> endPoints;
        for (u32 glyph = 0; glyph < m_glyphCount; ++glyph) {
            loca[glyph] = static_cast<u32>(m_output.size()) - glyfOffset;
            i16 contourCount;
            if (!contours.readI16(contourCount))
                return false;
            bool explicitBox = (bboxBitmap[glyph >> 3] >> (7 - (glyph & 7))) & 1;
            m_xMin[glyph] = 0;
            if (contourCount == 0) {
                if (explicitBox)
                    return false;
                continue;
            }
            if (contourCount < 0) {
                if (contourCount != -1 || !explicitBox)
                    return false;
                if (!writeComposite(composites, glyphs, instructions, boxes, glyph))
                    return false;
            } else {
                bool overlapping = overlap && ((overlap[glyph >> 3] >> (7 - (glyph & 7))) & 1);
                if (!writeSimple(static_cast<u16>(contourCount), points, flags, glyphs, instructions, explicitBox ? &boxes : nullptr, overlapping, glyph, outline, endPoints))
                    return false;
            }
            padTo4(m_output);
            if (m_output.size() > kMaxDecodedFontSize)
                return false;
        }
        loca[m_glyphCount] = static_cast<u32>(m_output.size()) - glyfOffset;
        glyfLength = loca[m_glyphCount];
        if (!indexFormat && glyfLength > 0x1fffe)
            return false;
        padTo4(m_output);
        locaOffset = static_cast<u32>(m_output.size());
        locaLength = expectedLocaLength;
        u8* destination = m_output.appendUninitialized(locaLength);
        for (u32 glyph = 0; glyph <= m_glyphCount; ++glyph) {
            if (indexFormat)
                writeU32(destination + glyph * 4, loca[glyph]);
            else
                writeU16(destination + glyph * 2, loca[glyph] >> 1);
        }
        return true;
    }

    u16 glyphCount() const { return m_glyphCount; }
    const Vector<i16, Pool::Font>& xMins() const { return m_xMin; }

private:
    bool copyInstructions(Reader& glyphs, Reader& instructions)
    {
        u16 length;
        if (!glyphs.read255(length) || length > instructions.remaining())
            return false;
        writeU16(m_output.appendUninitialized(2), length);
        m_output.append(instructions.current(), length);
        return instructions.skip(length);
    }

    bool writeComposite(Reader& composites, Reader& glyphs, Reader& instructions, Reader& boxes, u32 glyph)
    {
        usize start = composites.offset();
        bool hasInstructions = false;
        u16 componentFlags;
        do {
            u16 index;
            if (!composites.readU16(componentFlags) || !composites.readU16(index))
                return false;
            usize argumentBytes = (componentFlags & 1) ? 4 : 2;
            if (componentFlags & 8)
                argumentBytes += 2;
            else if (componentFlags & 0x40)
                argumentBytes += 4;
            else if (componentFlags & 0x80)
                argumentBytes += 8;
            if (!composites.skip(argumentBytes))
                return false;
            if (componentFlags & 0x100)
                hasInstructions = true;
        } while (componentFlags & 0x20);
        usize compositeLength = composites.offset() - start;
        u8* head = m_output.appendUninitialized(10);
        writeU16(head, 0xffff);
        for (int index = 0; index < 4; ++index) {
            i16 value;
            if (!boxes.readI16(value))
                return false;
            writeU16(head + 2 + index * 2, static_cast<u16>(value));
            if (index == 0)
                m_xMin[glyph] = value;
        }
        m_output.append(composites.current() - compositeLength, compositeLength);
        if (hasInstructions)
            return copyInstructions(glyphs, instructions);
        return true;
    }

    static bool decodeTriplet(u8 flag, Reader& glyphs, i32& dx, i32& dy)
    {
        u8 data[4];
        u32 code = flag & 0x7f;
        usize bytes = code < 84 ? 1 : code < 120 ? 2 : code < 124 ? 3 : 4;
        for (usize index = 0; index < bytes; ++index) {
            if (!glyphs.readU8(data[index]))
                return false;
        }
        auto withSign = [](u32 sign, i32 value) { return (sign & 1) ? value : -value; };
        if (code < 10) {
            dx = 0;
            dy = withSign(code, static_cast<i32>(((code & 14) << 7) + data[0]));
        } else if (code < 20) {
            dx = withSign(code, static_cast<i32>((((code - 10) & 14) << 7) + data[0]));
            dy = 0;
        } else if (code < 84) {
            u32 base = code - 20;
            dx = withSign(code, static_cast<i32>(1 + (base & 0x30) + (data[0] >> 4)));
            dy = withSign(code >> 1, static_cast<i32>(1 + ((base & 0x0c) << 2) + (data[0] & 0x0f)));
        } else if (code < 120) {
            u32 base = code - 84;
            dx = withSign(code, static_cast<i32>(1 + ((base / 12) << 8) + data[0]));
            dy = withSign(code >> 1, static_cast<i32>(1 + (((base % 12) >> 2) << 8) + data[1]));
        } else if (code < 124) {
            dx = withSign(code, static_cast<i32>((data[0] << 4) + (data[1] >> 4)));
            dy = withSign(code >> 1, static_cast<i32>(((data[1] & 0x0f) << 8) + data[2]));
        } else {
            dx = withSign(code, static_cast<i32>((data[0] << 8) + data[1]));
            dy = withSign(code >> 1, static_cast<i32>((data[2] << 8) + data[3]));
        }
        return true;
    }

    bool writeSimple(u16 contourCount, Reader& points, Reader& flags, Reader& glyphs, Reader& instructions, Reader* boxes, bool overlapping, u32 glyph, Vector<GlyphPoint, Pool::Font>& outline, Vector<u16, Pool::Font>& endPoints)
    {
        outline.clear();
        endPoints.clear();
        u32 total = 0;
        for (u32 contour = 0; contour < contourCount; ++contour) {
            u16 count;
            if (!points.read255(count))
                return false;
            total += count;
            if (total > 0xffff)
                return false;
            endPoints.push(static_cast<u16>(total - 1));
        }
        if (flags.remaining() < total)
            return false;
        const u8* flagBytes = flags.current();
        flags.skip(total);
        i32 x = 0;
        i32 y = 0;
        for (u32 index = 0; index < total; ++index) {
            i32 dx;
            i32 dy;
            if (!decodeTriplet(flagBytes[index], glyphs, dx, dy))
                return false;
            x += dx;
            y += dy;
            if (x < -32768 || x > 32767 || y < -32768 || y > 32767)
                return false;
            outline.push({ x, y, !(flagBytes[index] & 0x80) });
        }
        i16 box[4] = {};
        if (boxes) {
            for (i16& value : box) {
                if (!boxes->readI16(value))
                    return false;
            }
        } else if (total) {
            i32 minimumX = outline[0].x;
            i32 maximumX = outline[0].x;
            i32 minimumY = outline[0].y;
            i32 maximumY = outline[0].y;
            for (const GlyphPoint& point : outline) {
                minimumX = point.x < minimumX ? point.x : minimumX;
                maximumX = point.x > maximumX ? point.x : maximumX;
                minimumY = point.y < minimumY ? point.y : minimumY;
                maximumY = point.y > maximumY ? point.y : maximumY;
            }
            box[0] = static_cast<i16>(minimumX);
            box[1] = static_cast<i16>(minimumY);
            box[2] = static_cast<i16>(maximumX);
            box[3] = static_cast<i16>(maximumY);
        }
        m_xMin[glyph] = box[0];
        u8* head = m_output.appendUninitialized(10 + 2 * static_cast<usize>(contourCount));
        writeU16(head, contourCount);
        for (int index = 0; index < 4; ++index)
            writeU16(head + 2 + index * 2, static_cast<u16>(box[index]));
        for (u32 contour = 0; contour < contourCount; ++contour)
            writeU16(head + 10 + contour * 2, endPoints[contour]);
        if (!copyInstructions(glyphs, instructions))
            return false;

        usize flagStart = m_output.size();
        u8* destination = m_output.appendUninitialized(total * 5);
        usize flagOffset = 0;
        i32 lastFlag = -1;
        u32 repeat = 0;
        i32 lastX = 0;
        i32 lastY = 0;
        usize xBytes = 0;
        for (u32 index = 0; index < total; ++index) {
            const GlyphPoint& point = outline[index];
            i32 flag = point.onCurve ? 1 : 0;
            if (index == 0 && overlapping)
                flag |= 0x40;
            i32 dx = point.x - lastX;
            i32 dy = point.y - lastY;
            if (dx == 0)
                flag |= 0x10;
            else if (dx > -256 && dx < 256) {
                flag |= 0x02 | (dx > 0 ? 0x10 : 0);
                xBytes += 1;
            } else {
                xBytes += 2;
            }
            if (dy == 0)
                flag |= 0x20;
            else if (dy > -256 && dy < 256)
                flag |= 0x04 | (dy > 0 ? 0x20 : 0);
            if (flag == lastFlag && repeat != 255) {
                destination[flagOffset - 1] |= 0x08;
                ++repeat;
            } else {
                if (repeat)
                    destination[flagOffset++] = static_cast<u8>(repeat);
                destination[flagOffset++] = static_cast<u8>(flag);
                repeat = 0;
            }
            lastX = point.x;
            lastY = point.y;
            lastFlag = flag;
        }
        if (repeat)
            destination[flagOffset++] = static_cast<u8>(repeat);
        usize xOffset = flagOffset;
        usize yOffset = flagOffset + xBytes;
        lastX = 0;
        lastY = 0;
        for (u32 index = 0; index < total; ++index) {
            const GlyphPoint& point = outline[index];
            i32 dx = point.x - lastX;
            i32 dy = point.y - lastY;
            if (dx != 0) {
                if (dx > -256 && dx < 256) {
                    destination[xOffset++] = static_cast<u8>(dx < 0 ? -dx : dx);
                } else {
                    writeU16(destination + xOffset, static_cast<u16>(dx));
                    xOffset += 2;
                }
            }
            if (dy != 0) {
                if (dy > -256 && dy < 256) {
                    destination[yOffset++] = static_cast<u8>(dy < 0 ? -dy : dy);
                } else {
                    writeU16(destination + yOffset, static_cast<u16>(dy));
                    yOffset += 2;
                }
            }
            lastX = point.x;
            lastY = point.y;
        }
        m_output.resize(flagStart + yOffset);
        return true;
    }

    const u8* m_data;
    u32 m_length;
    Vector<u8, Pool::Font>& m_output;
    u16 m_glyphCount { 0 };
    Vector<i16, Pool::Font> m_xMin;
};

bool reconstructHmtx(const u8* data, u32 length, u32 originalLength, u16 glyphCount, u16 metricCount, const Vector<i16, Pool::Font>& xMins, Vector<u8, Pool::Font>& output)
{
    if (!metricCount || metricCount > glyphCount || xMins.size() != glyphCount)
        return false;
    if (originalLength != 4u * metricCount + 2u * (glyphCount - metricCount))
        return false;
    Reader reader(data, length);
    u8 flags;
    if (!reader.readU8(flags) || (flags & 0xfc) || !(flags & 3))
        return false;
    usize needed = 2u * metricCount + ((flags & 1) ? 0 : 2u * metricCount) + ((flags & 2) ? 0 : 2u * (glyphCount - metricCount));
    if (reader.remaining() != needed)
        return false;
    const u8* advances = reader.current();
    const u8* bearings = advances + 2u * metricCount;
    const u8* extra = bearings + ((flags & 1) ? 0 : 2u * metricCount);
    u8* destination = output.appendUninitialized(originalLength);
    for (u32 glyph = 0; glyph < metricCount; ++glyph) {
        writeU16(destination + glyph * 4, readU16(advances + glyph * 2));
        u16 bearing = (flags & 1) ? static_cast<u16>(xMins[glyph]) : readU16(bearings + glyph * 2);
        writeU16(destination + glyph * 4 + 2, bearing);
    }
    for (u32 glyph = metricCount; glyph < glyphCount; ++glyph) {
        u16 bearing = (flags & 2) ? static_cast<u16>(xMins[glyph]) : readU16(extra + (glyph - metricCount) * 2);
        writeU16(destination + 4u * metricCount + (glyph - metricCount) * 2, bearing);
    }
    return true;
}

u32 companionTable(const Vector<Woff2Font, Pool::Font>& fonts, const Vector<Woff2Table, Pool::Font>& tables, u32 index, u32 tag)
{
    for (const Woff2Font& font : fonts) {
        bool member = false;
        u32 companion = kMaxTables;
        for (u32 entry = 0; entry < font.tableCount; ++entry) {
            u32 table = font.tables[entry];
            if (table == index)
                member = true;
            if (tables[table].tag == tag)
                companion = table;
        }
        if (member)
            return companion;
    }
    return kMaxTables;
}

}

bool decodeWoff(const u8* data, usize size, Vector<u8, Pool::Font>& output)
{
    output.clear();
    Reader reader(data, size);
    u32 signature;
    u32 flavor;
    u32 length;
    u16 tableCount;
    u16 reserved;
    u32 totalSize;
    if (!reader.readU32(signature) || signature != makeTag('w', 'O', 'F', 'F') || !reader.readU32(flavor) || !reader.readU32(length) || !reader.readU16(tableCount) || !reader.readU16(reserved) || !reader.readU32(totalSize))
        return false;
    if (length != size || reserved || !tableCount || tableCount > kMaxTables || totalSize > kMaxDecodedFontSize || flavor == kTagCollection)
        return false;
    if (!reader.skip(24))
        return false;
    if (reader.remaining() < static_cast<usize>(tableCount) * 20)
        return false;
    const u8* directory = reader.current();
    usize total = 12 + 16u * tableCount;
    for (u32 index = 0; index < tableCount; ++index) {
        u32 originalLength = readU32(directory + index * 20 + 12);
        if (originalLength > kMaxDecodedFontSize)
            return false;
        total += (originalLength + 3u) & ~3u;
        if (total > kMaxDecodedFontSize)
            return false;
    }
    output.reserve(total);
    output.appendUninitialized(12 + 16u * tableCount);
    OutputTable tables[kMaxTables];
    const OutputTable* order[kMaxTables];
    const OutputTable* head = nullptr;
    for (u32 index = 0; index < tableCount; ++index) {
        const u8* entry = directory + index * 20;
        u32 tag = readU32(entry);
        u32 offset = readU32(entry + 4);
        u32 compressedLength = readU32(entry + 8);
        u32 originalLength = readU32(entry + 12);
        if (offset > size || compressedLength > size - offset || compressedLength > originalLength)
            return false;
        for (u32 previous = 0; previous < index; ++previous) {
            if (tables[previous].tag == tag)
                return false;
        }
        padTo4(output);
        tables[index] = { tag, static_cast<u32>(output.size()), originalLength };
        u8* destination = output.appendUninitialized(originalLength);
        if (compressedLength == originalLength)
            memcpy(destination, data + offset, originalLength);
        else if (!inflateExact(data + offset, compressedLength, destination, originalLength))
            return false;
        order[index] = &tables[index];
        if (tag == kTagHead)
            head = &tables[index];
    }
    padTo4(output);
    sortByTag(order, tableCount);
    writeOffsetTable(output.data(), flavor, order, tableCount, output.data());
    fixHeadChecksum(output, head);
    return true;
}

bool decodeWoff2(const u8* data, usize size, Vector<u8, Pool::Font>& output)
{
    output.clear();
    Reader reader(data, size);
    u32 signature;
    u32 flavor;
    u32 length;
    u16 tableCount;
    u16 reserved;
    u32 totalSize;
    u32 compressedSize;
    if (!reader.readU32(signature) || signature != makeTag('w', 'O', 'F', '2') || !reader.readU32(flavor) || !reader.readU32(length) || !reader.readU16(tableCount) || !reader.readU16(reserved) || !reader.readU32(totalSize) || !reader.readU32(compressedSize))
        return false;
    if (length != size || reserved || !tableCount || tableCount > kMaxTables || totalSize > kMaxDecodedFontSize)
        return false;
    if (!reader.skip(24))
        return false;

    Vector<Woff2Table, Pool::Font> tables;
    tables.resize(tableCount);
    u64 sourceTotal = 0;
    for (u32 index = 0; index < tableCount; ++index) {
        Woff2Table& table = tables[index];
        u8 flags;
        if (!reader.readU8(flags))
            return false;
        u32 tagIndex = flags & 63;
        if (tagIndex == 63) {
            if (!reader.readU32(table.tag))
                return false;
        } else {
            table.tag = kKnownTags[tagIndex];
        }
        u32 version = flags >> 6;
        if (table.tag == kTagGlyf || table.tag == kTagLoca) {
            if (version != 0 && version != 3)
                return false;
            table.transformed = version == 0;
        } else if (table.tag == kTagHmtx) {
            if (version > 1)
                return false;
            table.transformed = version == 1;
        } else {
            if (version)
                return false;
            table.transformed = false;
        }
        if (!reader.readBase128(table.originalLength) || table.originalLength > kMaxDecodedFontSize)
            return false;
        table.sourceLength = table.originalLength;
        if (table.transformed && !reader.readBase128(table.sourceLength))
            return false;
        if (table.tag == kTagLoca && table.transformed && table.sourceLength)
            return false;
        table.sourceOffset = static_cast<u32>(sourceTotal);
        table.output = 0;
        table.written = false;
        sourceTotal += table.sourceLength;
        if (sourceTotal > kMaxDecodedFontSize)
            return false;
    }

    Vector<Woff2Font, Pool::Font> fonts;
    bool collection = flavor == kTagCollection;
    u32 collectionVersion = 0;
    if (collection) {
        u16 fontCount;
        if (!reader.readU32(collectionVersion) || (collectionVersion != 0x00010000 && collectionVersion != 0x00020000) || !reader.read255(fontCount) || !fontCount || fontCount > 256)
            return false;
        fonts.resize(fontCount);
        for (Woff2Font& font : fonts) {
            if (!reader.read255(font.tableCount) || !font.tableCount || font.tableCount > tableCount || !reader.readU32(font.flavor))
                return false;
            for (u32 index = 0; index < font.tableCount; ++index) {
                if (!reader.read255(font.tables[index]) || font.tables[index] >= tableCount)
                    return false;
            }
        }
    } else {
        fonts.resize(1);
        fonts[0].flavor = flavor;
        fonts[0].tableCount = tableCount;
        for (u32 index = 0; index < tableCount; ++index)
            fonts[0].tables[index] = static_cast<u16>(index);
    }

    if (compressedSize > reader.remaining())
        return false;
    Vector<u8, Pool::Font> source;
    if (sourceTotal) {
        u8* destination = source.appendUninitialized(static_cast<usize>(sourceTotal));
        if (!brotliExact(reader.current(), compressedSize, destination, static_cast<usize>(sourceTotal)))
            return false;
    }

    usize headerSize = 0;
    if (collection)
        headerSize = 12 + 4 * fonts.size() + (collectionVersion == 0x00020000 ? 12 : 0);
    for (const Woff2Font& font : fonts)
        headerSize += 12 + 16u * font.tableCount;
    output.reserve(headerSize + (totalSize > sourceTotal ? totalSize : static_cast<usize>(sourceTotal)) + 64);
    memset(output.appendUninitialized(headerSize), 0, headerSize);

    struct GlyfState {
        u32 glyfIndex;
        u16 glyphCount;
        Vector<i16, Pool::Font> xMins;
    };
    Vector<OutputTable, Pool::Font> placed;
    placed.resize(tableCount);
    Vector<GlyfState, Pool::Font> glyfStates;
    for (u32 index = 0; index < tableCount; ++index) {
        Woff2Table& table = tables[index];
        if (table.written || (table.tag == kTagHmtx && table.transformed))
            continue;
        if (table.tag == kTagLoca && table.transformed)
            return false;
        const u8* bytes = source.data() + table.sourceOffset;
        if (table.tag == kTagGlyf && table.transformed) {
            u32 loca = companionTable(fonts, tables, index, kTagLoca);
            if (loca >= tableCount || !tables[loca].transformed || tables[loca].written)
                return false;
            GlyfReconstructor reconstructor(bytes, table.sourceLength, output);
            u32 glyfOffset;
            u32 glyfLength;
            u32 locaOffset;
            u32 locaLength;
            if (!reconstructor.run(tables[loca].originalLength, glyfOffset, glyfLength, locaOffset, locaLength))
                return false;
            placed[index] = { table.tag, glyfOffset, glyfLength };
            placed[loca] = { kTagLoca, locaOffset, locaLength };
            table.written = true;
            tables[loca].written = true;
            GlyfState& state = glyfStates.emplace();
            state.glyfIndex = index;
            state.glyphCount = reconstructor.glyphCount();
            state.xMins.append(reconstructor.xMins().data(), reconstructor.xMins().size());
            continue;
        }
        padTo4(output);
        placed[index] = { table.tag, static_cast<u32>(output.size()), table.originalLength };
        output.append(bytes, table.originalLength);
        table.written = true;
    }
    for (u32 index = 0; index < tableCount; ++index) {
        Woff2Table& table = tables[index];
        if (table.written)
            continue;
        u32 glyfIndex = companionTable(fonts, tables, index, kTagGlyf);
        u32 hheaIndex = companionTable(fonts, tables, index, kTagHhea);
        const GlyfState* glyf = nullptr;
        for (const GlyfState& state : glyfStates) {
            if (state.glyfIndex == glyfIndex)
                glyf = &state;
        }
        if (!glyf || hheaIndex >= tableCount || placed[hheaIndex].length < 36)
            return false;
        const OutputTable* hhea = &placed[hheaIndex];
        u16 metricCount = readU16(output.data() + hhea->offset + 34);
        padTo4(output);
        u32 offset = static_cast<u32>(output.size());
        if (!reconstructHmtx(source.data() + table.sourceOffset, table.sourceLength, table.originalLength, glyf->glyphCount, metricCount, glyf->xMins, output))
            return false;
        placed[index] = { table.tag, offset, table.originalLength };
        table.written = true;
    }
    padTo4(output);
    if (output.size() > kMaxDecodedFontSize)
        return false;

    usize directoryOffset = collection ? 12 + 4 * fonts.size() + (collectionVersion == 0x00020000 ? 12 : 0) : 0;
    if (collection) {
        writeU32(output.data(), kTagCollection);
        writeU32(output.data() + 4, collectionVersion);
        writeU32(output.data() + 8, static_cast<u32>(fonts.size()));
    }
    const OutputTable* head = nullptr;
    for (usize fontIndex = 0; fontIndex < fonts.size(); ++fontIndex) {
        const Woff2Font& font = fonts[fontIndex];
        const OutputTable* order[kMaxTables];
        for (u32 entry = 0; entry < font.tableCount; ++entry) {
            order[entry] = &placed[font.tables[entry]];
            for (u32 previous = 0; previous < entry; ++previous) {
                if (order[previous]->tag == order[entry]->tag)
                    return false;
            }
            if (order[entry]->tag == kTagHead)
                head = order[entry];
        }
        sortByTag(order, font.tableCount);
        if (collection)
            writeU32(output.data() + 12 + fontIndex * 4, static_cast<u32>(directoryOffset));
        writeOffsetTable(output.data() + directoryOffset, font.flavor, order, font.tableCount, output.data());
        directoryOffset += 12 + 16u * font.tableCount;
    }
    if (!collection)
        fixHeadChecksum(output, head);
    return true;
}

}
