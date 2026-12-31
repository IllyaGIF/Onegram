#pragma once

#include "base/vector.h"

namespace mh::image {

struct AvifFraction {
    i32 numerator;
    i32 denominator;
};

struct AvifAperture {
    AvifFraction width;
    AvifFraction height;
    AvifFraction left;
    AvifFraction top;
};

struct AvifPicture {
    u32 item;
    u32 width;
    u32 height;
    u32 rows;
    u32 columns;
    u32 tileWidth;
    u32 tileHeight;
    u8 operatingPoint;
    bool isGrid;
};

struct AvifColor {
    u16 matrix;
    u16 primaries;
    bool fullRange;
    bool isPresent;
};

struct AvifRegion {
    u32 left;
    u32 top;
    u32 width;
    u32 height;
};

class AvifContainer {
public:
    static bool isAvif(const u8* data, usize length);

    bool parse(const u8* data, usize length);

    const AvifPicture& color() const { return m_color; }
    const AvifPicture& alpha() const { return m_alpha; }
    bool hasAlpha() const { return m_hasAlpha; }
    bool isPremultiplied() const { return m_premultiplied; }
    const AvifColor& colorDescription() const { return m_colorDescription; }
    const AvifRegion& region() const { return m_region; }
    u32 quarterTurns() const { return m_quarterTurns; }
    bool isMirrored() const { return m_mirrored; }
    u32 mirrorAxis() const { return m_mirrorAxis; }
    u32 width() const { return m_quarterTurns & 1 ? m_region.height : m_region.width; }
    u32 height() const { return m_quarterTurns & 1 ? m_region.width : m_region.height; }

    bool resolveGrid(AvifPicture& picture) const;
    u32 tileItem(const AvifPicture& picture, u32 index) const;
    bool payload(u32 item, Vector<u8, Pool::Image>& storage, const u8*& bytes, usize& size) const;

private:
    struct Item {
        u32 id;
        u32 type;
        u32 firstExtent;
        u32 extentCount;
        u8 construction;
        bool isProtected;
        bool hasLocation;
    };

    struct Extent {
        u64 offset;
        u64 length;
    };

    struct Property {
        u32 type;
        const u8* data;
        usize size;
    };

    struct Association {
        u32 item;
        u16 property;
        bool isEssential;
    };

    struct Reference {
        u32 type;
        u32 from;
        u32 to;
    };

    struct Description {
        u32 width;
        u32 height;
        u8 operatingPoint;
        u8 quarterTurns;
        u8 mirrorAxis;
        bool hasSize;
        bool hasCodec;
        bool isMirrored;
        bool isAlpha;
        bool hasAperture;
        AvifAperture aperture;
        AvifColor color;
    };

    Item* item(u32 id);
    const Item* find(u32 id) const;
    bool parseMeta(const u8* data, usize size);
    bool parseLocations(const u8* data, usize size);
    bool parseItems(const u8* data, usize size);
    bool parseProperties(const u8* data, usize size);
    bool parseAssociations(const u8* data, usize size);
    bool parseReferences(const u8* data, usize size);
    bool describe(u32 id, Description& description) const;
    bool open(const Item& item, const Description& description, AvifPicture& picture) const;
    void applyAperture(const Description& description);

    const u8* m_data { nullptr };
    usize m_length { 0 };
    const u8* m_inlineData { nullptr };
    usize m_inlineSize { 0 };
    u32 m_primary { 0 };
    bool m_hasPrimary { false };
    Vector<Item, Pool::Image> m_items;
    Vector<Extent, Pool::Image> m_extents;
    Vector<Property, Pool::Image> m_properties;
    Vector<Association, Pool::Image> m_associations;
    Vector<Reference, Pool::Image> m_references;
    AvifPicture m_color {};
    AvifPicture m_alpha {};
    AvifColor m_colorDescription {};
    AvifRegion m_region {};
    u32 m_quarterTurns { 0 };
    u32 m_mirrorAxis { 0 };
    bool m_mirrored { false };
    bool m_hasAlpha { false };
    bool m_premultiplied { false };
};

}
