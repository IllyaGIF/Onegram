#include "text/sfnt.h"

#include <string.h>

namespace mh::text {

namespace {

constexpr u32 kTagTrueType = 0x00010000;
constexpr u32 kTagOpenType = makeTag('O', 'T', 'T', 'O');
constexpr u32 kTagApple = makeTag('t', 'r', 'u', 'e');
constexpr u32 kTagCollection = makeTag('t', 't', 'c', 'f');

constexpr u16 kMacRoman[128] = {
    0x00c4, 0x00c5, 0x00c7, 0x00c9, 0x00d1, 0x00d6, 0x00dc, 0x00e1, 0x00e0, 0x00e2, 0x00e4, 0x00e3, 0x00e5, 0x00e7, 0x00e9, 0x00e8,
    0x00ea, 0x00eb, 0x00ed, 0x00ec, 0x00ee, 0x00ef, 0x00f1, 0x00f3, 0x00f2, 0x00f4, 0x00f6, 0x00f5, 0x00fa, 0x00f9, 0x00fb, 0x00fc,
    0x2020, 0x00b0, 0x00a2, 0x00a3, 0x00a7, 0x2022, 0x00b6, 0x00df, 0x00ae, 0x00a9, 0x2122, 0x00b4, 0x00a8, 0x2260, 0x00c6, 0x00d8,
    0x221e, 0x00b1, 0x2264, 0x2265, 0x00a5, 0x00b5, 0x2202, 0x2211, 0x220f, 0x03c0, 0x222b, 0x00aa, 0x00ba, 0x03a9, 0x00e6, 0x00f8,
    0x00bf, 0x00a1, 0x00ac, 0x221a, 0x0192, 0x2248, 0x2206, 0x00ab, 0x00bb, 0x2026, 0x00a0, 0x00c0, 0x00c3, 0x00d5, 0x0152, 0x0153,
    0x2013, 0x2014, 0x201c, 0x201d, 0x2018, 0x2019, 0x00f7, 0x25ca, 0x00ff, 0x0178, 0x2044, 0x20ac, 0x2039, 0x203a, 0xfb01, 0xfb02,
    0x2021, 0x00b7, 0x201a, 0x201e, 0x2030, 0x00c2, 0x00ca, 0x00c1, 0x00cb, 0x00c8, 0x00cd, 0x00ce, 0x00cf, 0x00cc, 0x00d3, 0x00d4,
    0xf8ff, 0x00d2, 0x00da, 0x00db, 0x00d9, 0x0131, 0x02c6, 0x02dc, 0x00af, 0x02d8, 0x02d9, 0x02da, 0x00b8, 0x02dd, 0x02db, 0x02c7,
};

bool isSfntTag(u32 tag)
{
    return tag == kTagTrueType || tag == kTagOpenType || tag == kTagApple;
}

usize appendUtf8(char* output, usize capacity, usize length, u32 code)
{
    u8 bytes[4];
    usize count;
    if (code < 0x80) {
        bytes[0] = static_cast<u8>(code);
        count = 1;
    } else if (code < 0x800) {
        bytes[0] = static_cast<u8>(0xc0 | (code >> 6));
        bytes[1] = static_cast<u8>(0x80 | (code & 0x3f));
        count = 2;
    } else if (code < 0x10000) {
        bytes[0] = static_cast<u8>(0xe0 | (code >> 12));
        bytes[1] = static_cast<u8>(0x80 | ((code >> 6) & 0x3f));
        bytes[2] = static_cast<u8>(0x80 | (code & 0x3f));
        count = 3;
    } else {
        bytes[0] = static_cast<u8>(0xf0 | (code >> 18));
        bytes[1] = static_cast<u8>(0x80 | ((code >> 12) & 0x3f));
        bytes[2] = static_cast<u8>(0x80 | ((code >> 6) & 0x3f));
        bytes[3] = static_cast<u8>(0x80 | (code & 0x3f));
        count = 4;
    }
    if (length + count >= capacity)
        return length;
    memcpy(output + length, bytes, count);
    return length + count;
}

void decodeName(const u8* data, u32 length, u16 platform, u16 encoding, char* output, usize capacity)
{
    usize written = 0;
    bool utf16 = platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10 || encoding == 0));
    if (utf16) {
        for (u32 offset = 0; offset + 1 < length; offset += 2) {
            u32 code = readU16(data + offset);
            if (code >= 0xd800 && code < 0xdc00 && offset + 3 < length) {
                u32 low = readU16(data + offset + 2);
                if (low >= 0xdc00 && low < 0xe000) {
                    code = 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00);
                    offset += 2;
                }
            }
            if (code == 0 || (code >= 0xd800 && code < 0xe000))
                continue;
            written = appendUtf8(output, capacity, written, code);
        }
    } else {
        for (u32 offset = 0; offset < length; ++offset) {
            u8 byte = data[offset];
            if (!byte)
                continue;
            written = appendUtf8(output, capacity, written, byte < 0x80 ? byte : kMacRoman[byte - 0x80]);
        }
    }
    output[written] = 0;
}

int nameScore(u16 platform, u16 encoding, u16 language)
{
    if (platform == 3 && (encoding == 1 || encoding == 10))
        return language == 0x0409 ? 6 : 4;
    if (platform == 3 && encoding == 0)
        return language == 0x0409 ? 3 : 2;
    if (platform == 0)
        return 5;
    if (platform == 1 && encoding == 0)
        return language == 0 ? 3 : 1;
    return 0;
}

void readNames(const SfntFont& font, FaceDescription& description)
{
    for (u32 name = 0; name < kFaceNameCount; ++name)
        description.names[name][0] = 0;
    SfntTable table = font.table(makeTag('n', 'a', 'm', 'e'));
    if (!table || table.length < 6)
        return;
    u16 count = readU16(table.data + 2);
    u32 storage = readU16(table.data + 4);
    if (6 + static_cast<u32>(count) * 12 > table.length)
        count = static_cast<u16>((table.length - 6) / 12);
    int best[kFaceNameCount] = {};
    for (u32 index = 0; index < count; ++index) {
        const u8* record = table.data + 6 + index * 12;
        u16 nameId = readU16(record + 6);
        int slot;
        switch (nameId) {
        case 1:
            slot = kFaceNameFamily;
            break;
        case 16:
            slot = kFaceNameTypographicFamily;
            break;
        case 4:
            slot = kFaceNameFull;
            break;
        case 6:
            slot = kFaceNamePostscript;
            break;
        default:
            continue;
        }
        u16 platform = readU16(record);
        u16 encoding = readU16(record + 2);
        int score = nameScore(platform, encoding, readU16(record + 4));
        if (score <= best[slot])
            continue;
        u32 length = readU16(record + 8);
        u32 offset = storage + readU16(record + 10);
        if (!length || offset > table.length || length > table.length - offset)
            continue;
        decodeName(table.data + offset, length, platform, encoding, description.names[slot], sizeof(description.names[slot]));
        if (description.names[slot][0])
            best[slot] = score;
    }
    if (!description.names[kFaceNameTypographicFamily][0])
        memcpy(description.names[kFaceNameTypographicFamily], description.names[kFaceNameFamily], sizeof(description.names[kFaceNameFamily]));
}

float fixedToFloat(u32 value)
{
    return static_cast<float>(static_cast<i32>(value)) / 65536.0f;
}

}

FontFormat detectFontFormat(const u8* data, usize size)
{
    if (size < 12)
        return FontFormat::Unknown;
    u32 tag = readU32(data);
    if (isSfntTag(tag))
        return FontFormat::Sfnt;
    if (tag == kTagCollection)
        return FontFormat::Collection;
    if (tag == makeTag('w', 'O', 'F', 'F'))
        return FontFormat::Woff;
    if (tag == makeTag('w', 'O', 'F', '2'))
        return FontFormat::Woff2;
    return FontFormat::Unknown;
}

u32 sfntFaceCount(const u8* data, usize size)
{
    FontFormat format = detectFontFormat(data, size);
    if (format == FontFormat::Sfnt)
        return 1;
    if (format != FontFormat::Collection)
        return 0;
    u32 count = readU32(data + 8);
    if (count > (size - 12) / 4)
        return 0;
    return count;
}

bool SfntFont::open(const u8* data, usize size, u32 faceIndex)
{
    m_data = nullptr;
    m_count = 0;
    if (size < 12)
        return false;
    u32 offset = 0;
    if (readU32(data) == kTagCollection) {
        u32 count = sfntFaceCount(data, size);
        if (faceIndex >= count)
            return false;
        offset = readU32(data + 12 + faceIndex * 4);
        if (offset > size || size - offset < 12)
            return false;
    } else if (faceIndex) {
        return false;
    }
    if (!isSfntTag(readU32(data + offset)))
        return false;
    u16 count = readU16(data + offset + 4);
    if (static_cast<usize>(count) * 16 > size - offset - 12)
        return false;
    m_data = data;
    m_size = size;
    m_records = data + offset + 12;
    m_count = count;
    return true;
}

SfntTable SfntFont::table(u32 tag) const
{
    u32 low = 0;
    u32 high = m_count;
    while (low < high) {
        u32 middle = (low + high) / 2;
        const u8* record = m_records + middle * 16;
        u32 candidate = readU32(record);
        if (candidate == tag) {
            u32 offset = readU32(record + 8);
            u32 length = readU32(record + 12);
            if (offset > m_size || length > m_size - offset)
                return {};
            return { m_data + offset, length };
        }
        if (candidate < tag)
            low = middle + 1;
        else
            high = middle;
    }
    for (u32 index = 0; index < m_count; ++index) {
        const u8* record = m_records + index * 16;
        if (readU32(record) == tag) {
            u32 offset = readU32(record + 8);
            u32 length = readU32(record + 12);
            if (offset > m_size || length > m_size - offset)
                return {};
            return { m_data + offset, length };
        }
    }
    return {};
}

float stretchFromWidthClass(u16 widthClass)
{
    static constexpr float kStretch[9] = { 50, 62.5f, 75, 87.5f, 100, 112.5f, 125, 150, 200 };
    if (widthClass < 1 || widthClass > 9)
        return 100;
    return kStretch[widthClass - 1];
}

bool readFaceMetrics(const SfntFont& font, FaceMetrics& metrics)
{
    memset(&metrics, 0, sizeof(metrics));
    SfntTable head = font.table(makeTag('h', 'e', 'a', 'd'));
    if (!head || head.length < 54)
        return false;
    metrics.unitsPerEm = readU16(head.data + 18);
    if (metrics.unitsPerEm < 16 || metrics.unitsPerEm > 16384)
        return false;
    const i32 boundsWidth = readI16(head.data + 40) - readI16(head.data + 36);
    metrics.boundsWidth = boundsWidth > 0 ? static_cast<u16>(boundsWidth) : 0;
    SfntTable hhea = font.table(makeTag('h', 'h', 'e', 'a'));
    SfntTable os2 = font.table(makeTag('O', 'S', '/', '2'));
    SfntTable post = font.table(makeTag('p', 'o', 's', 't'));
    i16 hheaAscent = 0;
    i16 hheaDescent = 0;
    i16 hheaGap = 0;
    if (hhea && hhea.length >= 36) {
        hheaAscent = readI16(hhea.data + 4);
        hheaDescent = readI16(hhea.data + 6);
        hheaGap = readI16(hhea.data + 8);
    }
    bool useTypo = false;
    i16 typoAscent = 0;
    i16 typoDescent = 0;
    i16 typoGap = 0;
    i16 winAscent = 0;
    i16 winDescent = 0;
    if (os2 && os2.length >= 78) {
        u16 selection = readU16(os2.data + 62);
        useTypo = (selection & 0x80) != 0;
        typoAscent = readI16(os2.data + 68);
        typoDescent = readI16(os2.data + 70);
        typoGap = readI16(os2.data + 72);
        winAscent = static_cast<i16>(readU16(os2.data + 74));
        winDescent = static_cast<i16>(-static_cast<i32>(readU16(os2.data + 76)));
        metrics.averageAdvance = readI16(os2.data + 2);
        metrics.subscriptOffset = readI16(os2.data + 16);
        metrics.superscriptOffset = readI16(os2.data + 24);
        metrics.strikeoutThickness = readI16(os2.data + 26);
        metrics.strikeoutPosition = readI16(os2.data + 28);
        if (readU16(os2.data) >= 2 && os2.length >= 90) {
            metrics.xHeight = readI16(os2.data + 86);
            metrics.capHeight = readI16(os2.data + 88);
        }
    }
    if (useTypo && (typoAscent || typoDescent)) {
        metrics.ascent = typoAscent;
        metrics.descent = typoDescent;
        metrics.lineGap = typoGap;
    } else if (hheaAscent || hheaDescent) {
        metrics.ascent = hheaAscent;
        metrics.descent = hheaDescent;
        metrics.lineGap = hheaGap;
    } else if (typoAscent || typoDescent) {
        metrics.ascent = typoAscent;
        metrics.descent = typoDescent;
        metrics.lineGap = typoGap;
    } else {
        metrics.ascent = winAscent;
        metrics.descent = winDescent;
    }
    if (metrics.descent > 0)
        metrics.descent = static_cast<i16>(-metrics.descent);
    if (post && post.length >= 12) {
        metrics.underlinePosition = readI16(post.data + 8);
        metrics.underlineThickness = readI16(post.data + 10);
    }
    return true;
}

bool describeFace(const SfntFont& font, FaceDescription& description)
{
    memset(&description, 0, sizeof(description));
    if (!readFaceMetrics(font, description.metrics))
        return false;
    readNames(font, description);
    SfntTable os2 = font.table(makeTag('O', 'S', '/', '2'));
    SfntTable head = font.table(makeTag('h', 'e', 'a', 'd'));
    float weight = 400;
    float stretch = 100;
    if (os2 && os2.length >= 64) {
        u16 weightClass = readU16(os2.data + 4);
        if (weightClass >= 1 && weightClass <= 1000)
            weight = weightClass;
        stretch = stretchFromWidthClass(readU16(os2.data + 6));
        u16 selection = readU16(os2.data + 62);
        if (selection & 1)
            description.flags |= kFaceItalic;
        if (selection & 0x200)
            description.flags |= kFaceOblique;
    } else if (head && (readU16(head.data + 44) & 1)) {
        weight = 700;
    }
    if (head && (readU16(head.data + 44) & 2))
        description.flags |= kFaceItalic;
    description.weightMin = description.weightMax = description.weightDefault = weight;
    description.stretchMin = description.stretchMax = description.stretchDefault = stretch;
    description.slopeMin = description.slopeMax = 0;
    if (description.flags & (kFaceItalic | kFaceOblique)) {
        float angle = 14;
        SfntTable post = font.table(makeTag('p', 'o', 's', 't'));
        if (post && post.length >= 8) {
            float italicAngle = fixedToFloat(readU32(post.data + 4));
            if (italicAngle < -0.5f && italicAngle > -90.0f)
                angle = -italicAngle;
        }
        description.slopeMin = description.slopeMax = angle;
    }

    SfntTable fvar = font.table(makeTag('f', 'v', 'a', 'r'));
    if (fvar && fvar.length >= 16) {
        u16 axesOffset = readU16(fvar.data + 4);
        u16 axisCount = readU16(fvar.data + 8);
        u16 axisSize = readU16(fvar.data + 10);
        if (axisSize >= 20 && axesOffset <= fvar.length && static_cast<u32>(axisCount) * axisSize <= fvar.length - axesOffset) {
            for (u32 axis = 0; axis < axisCount; ++axis) {
                const u8* record = fvar.data + axesOffset + axis * axisSize;
                u32 tag = readU32(record);
                float minimum = fixedToFloat(readU32(record + 4));
                float initial = fixedToFloat(readU32(record + 8));
                float maximum = fixedToFloat(readU32(record + 12));
                if (minimum > maximum)
                    continue;
                description.flags |= kFaceVariable;
                if (tag == makeTag('w', 'g', 'h', 't')) {
                    description.weightMin = minimum < 1 ? 1 : minimum;
                    description.weightMax = maximum > 1000 ? 1000 : maximum;
                    description.weightDefault = initial;
                } else if (tag == makeTag('w', 'd', 't', 'h')) {
                    description.stretchMin = minimum;
                    description.stretchMax = maximum;
                    description.stretchDefault = initial;
                } else if (tag == makeTag('s', 'l', 'n', 't')) {
                    description.slopeMin = -maximum;
                    description.slopeMax = -minimum;
                    if (description.slopeMax > 0)
                        description.flags |= kFaceOblique;
                } else if (tag == makeTag('i', 't', 'a', 'l') && maximum >= 1) {
                    description.flags |= kFaceItalicAxis;
                }
            }
        }
    }

    if (font.hasTable(makeTag('C', 'O', 'L', 'R')) || font.hasTable(makeTag('C', 'B', 'D', 'T')) || font.hasTable(makeTag('s', 'b', 'i', 'x')) || font.hasTable(makeTag('S', 'V', 'G', ' ')))
        description.flags |= kFaceColor;
    SfntTable post = font.table(makeTag('p', 'o', 's', 't'));
    if (post && post.length >= 16 && readU32(post.data + 12))
        description.flags |= kFaceMonospace;
    SfntTable cmap = font.table(makeTag('c', 'm', 'a', 'p'));
    if (cmap && cmap.length >= 4) {
        u16 count = readU16(cmap.data + 2);
        bool unicode = false;
        bool symbol = false;
        for (u32 index = 0; index < count && 4 + index * 8 + 8 <= cmap.length; ++index) {
            u16 platform = readU16(cmap.data + 4 + index * 8);
            u16 encoding = readU16(cmap.data + 6 + index * 8);
            if (platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10)))
                unicode = true;
            if (platform == 3 && encoding == 0)
                symbol = true;
        }
        if (symbol && !unicode)
            description.flags |= kFaceSymbol;
    }
    return true;
}

}
