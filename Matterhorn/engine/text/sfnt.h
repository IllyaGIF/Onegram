#pragma once

#include "base/compiler.h"
#include "base/string_view.h"

namespace mh::text {

MH_ALWAYS_INLINE u16 readU16(const u8* data)
{
    return static_cast<u16>((data[0] << 8) | data[1]);
}

MH_ALWAYS_INLINE i16 readI16(const u8* data)
{
    return static_cast<i16>(readU16(data));
}

MH_ALWAYS_INLINE u32 readU32(const u8* data)
{
    return (static_cast<u32>(data[0]) << 24) | (static_cast<u32>(data[1]) << 16) | (static_cast<u32>(data[2]) << 8) | data[3];
}

MH_ALWAYS_INLINE void writeU16(u8* data, u32 value)
{
    data[0] = static_cast<u8>(value >> 8);
    data[1] = static_cast<u8>(value);
}

MH_ALWAYS_INLINE void writeU32(u8* data, u32 value)
{
    data[0] = static_cast<u8>(value >> 24);
    data[1] = static_cast<u8>(value >> 16);
    data[2] = static_cast<u8>(value >> 8);
    data[3] = static_cast<u8>(value);
}

constexpr u32 makeTag(char a, char b, char c, char d)
{
    return (static_cast<u32>(static_cast<u8>(a)) << 24) | (static_cast<u32>(static_cast<u8>(b)) << 16) | (static_cast<u32>(static_cast<u8>(c)) << 8) | static_cast<u8>(d);
}

enum class FontFormat : u8 {
    Unknown,
    Sfnt,
    Collection,
    Woff,
    Woff2,
};

FontFormat detectFontFormat(const u8* data, usize size);
u32 sfntFaceCount(const u8* data, usize size);

struct SfntTable {
    const u8* data { nullptr };
    u32 length { 0 };

    explicit operator bool() const { return data != nullptr; }
};

class SfntFont {
public:
    bool open(const u8* data, usize size, u32 faceIndex);
    SfntTable table(u32 tag) const;
    bool hasTable(u32 tag) const { return static_cast<bool>(table(tag)); }

private:
    const u8* m_data { nullptr };
    usize m_size { 0 };
    const u8* m_records { nullptr };
    u16 m_count { 0 };
};

enum FaceNameId : u8 {
    kFaceNameFamily,
    kFaceNameTypographicFamily,
    kFaceNameFull,
    kFaceNamePostscript,
    kFaceNameCount,
};

struct FaceMetrics {
    u16 unitsPerEm;
    i16 ascent;
    i16 descent;
    i16 lineGap;
    i16 xHeight;
    i16 capHeight;
    i16 underlinePosition;
    i16 underlineThickness;
    i16 strikeoutPosition;
    i16 strikeoutThickness;
    i16 superscriptOffset;
    i16 subscriptOffset;
    i16 averageAdvance;
    u16 boundsWidth;
};

constexpr u8 kFaceItalic = 1;
constexpr u8 kFaceOblique = 2;
constexpr u8 kFaceItalicAxis = 4;
constexpr u8 kFaceColor = 8;
constexpr u8 kFaceMonospace = 16;
constexpr u8 kFaceVariable = 32;
constexpr u8 kFaceSymbol = 64;

struct FaceDescription {
    char names[kFaceNameCount][96];
    float weightMin;
    float weightMax;
    float weightDefault;
    float stretchMin;
    float stretchMax;
    float stretchDefault;
    float slopeMin;
    float slopeMax;
    u8 flags;
    FaceMetrics metrics;
};

bool describeFace(const SfntFont& font, FaceDescription& description);
bool readFaceMetrics(const SfntFont& font, FaceMetrics& metrics);
float stretchFromWidthClass(u16 widthClass);

}
