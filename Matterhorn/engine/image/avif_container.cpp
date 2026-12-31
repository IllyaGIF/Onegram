#include "image/avif_container.h"

#include "image/image.h"

#include <string.h>

namespace mh::image {

namespace {

constexpr u32 kMaximumItems = 1024;
constexpr u32 kMaximumRecords = 8192;
constexpr u32 kMaximumGridSide = 256;

constexpr u32 fourCharacters(const char (&text)[5])
{
    return (static_cast<u32>(static_cast<u8>(text[0])) << 24) | (static_cast<u32>(static_cast<u8>(text[1])) << 16)
        | (static_cast<u32>(static_cast<u8>(text[2])) << 8) | static_cast<u8>(text[3]);
}

class Reader {
public:
    Reader(const u8* data, usize size)
        : m_data(data)
        , m_size(size)
    {
    }

    bool isValid() const { return m_valid; }
    usize remaining() const { return m_size - m_position; }
    const u8* current() const { return m_data + m_position; }

    u64 number(u32 bytes)
    {
        if (!m_valid || remaining() < bytes) {
            m_valid = false;
            return 0;
        }
        u64 value = 0;
        for (u32 index = 0; index < bytes; ++index)
            value = (value << 8) | m_data[m_position++];
        return value;
    }

    u32 word(u32 bytes) { return static_cast<u32>(number(bytes)); }

    void skip(usize bytes)
    {
        if (!m_valid || remaining() < bytes)
            m_valid = false;
        else
            m_position += bytes;
    }

private:
    const u8* m_data;
    usize m_size;
    usize m_position { 0 };
    bool m_valid { true };
};

struct Box {
    u32 type;
    const u8* data;
    usize size;
};

bool nextBox(Reader& reader, Box& box)
{
    if (reader.remaining() < 8)
        return false;
    const usize available = reader.remaining();
    u64 size = reader.number(4);
    box.type = reader.word(4);
    usize header = 8;
    if (size == 1) {
        size = reader.number(8);
        header = 16;
    } else if (size == 0) {
        size = available;
    }
    if (!reader.isValid() || size < header || size > available)
        return false;
    box.data = reader.current();
    box.size = static_cast<usize>(size) - header;
    reader.skip(box.size);
    return true;
}

bool wholeQuotient(i64 numerator, i64 denominator, i64& result)
{
    if (denominator <= 0 || numerator % denominator)
        return false;
    result = numerator / denominator;
    return true;
}

bool centeredStart(u32 full, i64 size, const AvifFraction& offset, i64& start)
{
    if (offset.denominator <= 0)
        return false;
    const i64 doubled = static_cast<i64>(offset.numerator) * 2 + (static_cast<i64>(full) - size) * offset.denominator;
    return wholeQuotient(doubled, static_cast<i64>(offset.denominator) * 2, start) && start >= 0 && start + size <= full;
}

}

bool AvifContainer::isAvif(const u8* data, usize length)
{
    Reader reader(data, length);
    const u32 size = reader.word(4);
    if (reader.word(4) != fourCharacters("ftyp") || !reader.isValid() || size < 16)
        return false;
    const u32 major = reader.word(4);
    reader.skip(4);
    if (!reader.isValid())
        return false;
    const auto isKnown = [](u32 brand) { return brand == fourCharacters("avif") || brand == fourCharacters("avis"); };
    if (isKnown(major))
        return true;
    for (u32 offset = 16; offset + 4 <= size && reader.remaining() >= 4; offset += 4) {
        if (isKnown(reader.word(4)))
            return true;
    }
    return false;
}

AvifContainer::Item* AvifContainer::item(u32 id)
{
    for (Item& candidate : m_items) {
        if (candidate.id == id)
            return &candidate;
    }
    if (m_items.size() >= kMaximumItems)
        return nullptr;
    m_items.push({ id, 0, 0, 0, 0, false, false });
    return &m_items.last();
}

const AvifContainer::Item* AvifContainer::find(u32 id) const
{
    for (const Item& candidate : m_items) {
        if (candidate.id == id)
            return &candidate;
    }
    return nullptr;
}

bool AvifContainer::parse(const u8* data, usize length)
{
    if (!isAvif(data, length))
        return false;
    m_data = data;
    m_length = length;
    Reader reader(data, length);
    Box box;
    while (nextBox(reader, box)) {
        if (box.type == fourCharacters("meta"))
            return parseMeta(box.data, box.size);
    }
    return false;
}

bool AvifContainer::parseMeta(const u8* data, usize size)
{
    Reader reader(data, size);
    reader.skip(4);
    Box box;
    while (reader.isValid() && nextBox(reader, box)) {
        Reader content(box.data, box.size);
        bool valid = true;
        switch (box.type) {
        case fourCharacters("pitm"): {
            const u32 version = content.word(1);
            content.skip(3);
            m_primary = content.word(version ? 4 : 2);
            m_hasPrimary = valid = content.isValid();
            break;
        }
        case fourCharacters("iloc"):
            valid = parseLocations(box.data, box.size);
            break;
        case fourCharacters("iinf"):
            valid = parseItems(box.data, box.size);
            break;
        case fourCharacters("iprp"):
            valid = parseProperties(box.data, box.size);
            break;
        case fourCharacters("iref"):
            valid = parseReferences(box.data, box.size);
            break;
        case fourCharacters("idat"):
            m_inlineData = box.data;
            m_inlineSize = box.size;
            break;
        }
        if (!valid)
            return false;
    }
    const Item* primary = m_hasPrimary ? find(m_primary) : nullptr;
    Description description {};
    if (!primary || !describe(m_primary, description) || !open(*primary, description, m_color))
        return false;
    m_colorDescription = description.color;
    m_quarterTurns = description.quarterTurns;
    m_mirrored = description.isMirrored;
    m_mirrorAxis = description.mirrorAxis;
    applyAperture(description);
    for (const Reference& reference : m_references) {
        if (reference.type != fourCharacters("auxl") || reference.to != m_primary)
            continue;
        const Item* auxiliary = find(reference.from);
        Description details {};
        if (!auxiliary || !describe(reference.from, details) || !details.isAlpha)
            continue;
        if (!open(*auxiliary, details, m_alpha) || m_alpha.width != m_color.width || m_alpha.height != m_color.height)
            return false;
        m_hasAlpha = true;
        break;
    }
    for (const Reference& reference : m_references)
        m_premultiplied |= m_hasAlpha && reference.type == fourCharacters("prem") && reference.from == m_primary && reference.to == m_alpha.item;
    return true;
}

bool AvifContainer::parseLocations(const u8* data, usize size)
{
    Reader reader(data, size);
    const u32 version = reader.word(1);
    reader.skip(3);
    const u32 sizes = reader.word(2);
    const u32 offsetSize = sizes >> 12;
    const u32 lengthSize = (sizes >> 8) & 15;
    const u32 baseSize = (sizes >> 4) & 15;
    const u32 indexSize = version ? sizes & 15 : 0;
    const auto isAllowed = [](u32 bytes) { return bytes == 0 || bytes == 4 || bytes == 8; };
    if (version > 2 || !isAllowed(offsetSize) || !isAllowed(lengthSize) || !isAllowed(baseSize) || !isAllowed(indexSize))
        return false;
    const u32 count = reader.word(version == 2 ? 4 : 2);
    for (u32 index = 0; index < count && reader.isValid(); ++index) {
        Item* entry = item(reader.word(version == 2 ? 4 : 2));
        const u32 construction = version ? reader.word(2) & 15 : 0;
        const u32 source = reader.word(2);
        const u64 base = reader.number(baseSize);
        const u32 extents = reader.word(2);
        if (!reader.isValid() || !entry || entry->hasLocation || m_extents.size() + extents > kMaximumRecords)
            return false;
        entry->hasLocation = !source;
        entry->construction = static_cast<u8>(construction);
        entry->firstExtent = static_cast<u32>(m_extents.size());
        entry->extentCount = extents;
        for (u32 extent = 0; extent < extents; ++extent) {
            reader.skip(indexSize);
            u64 offset;
            const u64 relative = reader.number(offsetSize);
            const u64 length = reader.number(lengthSize);
            if (__builtin_add_overflow(base, relative, &offset))
                return false;
            m_extents.push({ offset, length });
        }
    }
    return reader.isValid();
}

bool AvifContainer::parseItems(const u8* data, usize size)
{
    Reader reader(data, size);
    const u32 version = reader.word(1);
    reader.skip(3);
    reader.skip(version ? 4 : 2);
    Box box;
    while (reader.isValid() && nextBox(reader, box)) {
        if (box.type != fourCharacters("infe"))
            continue;
        Reader content(box.data, box.size);
        const u32 entryVersion = content.word(1);
        content.skip(3);
        if (entryVersion < 2)
            continue;
        const u32 id = content.word(entryVersion == 2 ? 2 : 4);
        const u32 protection = content.word(2);
        const u32 type = content.word(4);
        Item* entry = content.isValid() ? item(id) : nullptr;
        if (!entry)
            return false;
        entry->type = type;
        entry->isProtected = protection != 0;
    }
    return reader.isValid();
}

bool AvifContainer::parseProperties(const u8* data, usize size)
{
    Reader reader(data, size);
    Box box;
    while (nextBox(reader, box)) {
        if (box.type == fourCharacters("ipma")) {
            if (!parseAssociations(box.data, box.size))
                return false;
            continue;
        }
        if (box.type != fourCharacters("ipco") || !m_properties.isEmpty())
            continue;
        Reader content(box.data, box.size);
        Box property;
        while (nextBox(content, property)) {
            if (m_properties.size() >= kMaximumItems)
                return false;
            m_properties.push({ property.type, property.data, property.size });
        }
    }
    return true;
}

bool AvifContainer::parseAssociations(const u8* data, usize size)
{
    Reader reader(data, size);
    const u32 version = reader.word(1);
    const u32 flags = reader.word(3);
    const u32 count = reader.word(4);
    for (u32 index = 0; index < count && reader.isValid(); ++index) {
        const u32 id = reader.word(version ? 4 : 2);
        const u32 properties = reader.word(1);
        if (m_associations.size() + properties > kMaximumRecords)
            return false;
        for (u32 position = 0; position < properties; ++position) {
            const u32 bits = flags & 1 ? 15 : 7;
            const u32 value = reader.word(flags & 1 ? 2 : 1);
            m_associations.push({ id, static_cast<u16>(value & ((1u << bits) - 1)), (value >> bits) != 0 });
        }
    }
    return reader.isValid();
}

bool AvifContainer::parseReferences(const u8* data, usize size)
{
    Reader reader(data, size);
    const u32 bytes = reader.word(1) ? 4 : 2;
    reader.skip(3);
    Box box;
    while (reader.isValid() && nextBox(reader, box)) {
        Reader content(box.data, box.size);
        const u32 from = content.word(bytes);
        const u32 count = content.word(2);
        if (m_references.size() + count > kMaximumRecords)
            return false;
        for (u32 index = 0; index < count; ++index)
            m_references.push({ box.type, from, content.word(bytes) });
        if (!content.isValid())
            return false;
    }
    return reader.isValid();
}

bool AvifContainer::describe(u32 id, Description& description) const
{
    for (const Association& association : m_associations) {
        if (association.item != id || !association.property)
            continue;
        if (association.property > m_properties.size())
            return false;
        const Property& property = m_properties[association.property - 1];
        Reader reader(property.data, property.size);
        switch (property.type) {
        case fourCharacters("ispe"):
            reader.skip(4);
            description.width = reader.word(4);
            description.height = reader.word(4);
            description.hasSize = true;
            break;
        case fourCharacters("av1C"):
            description.hasCodec = true;
            break;
        case fourCharacters("a1op"):
            description.operatingPoint = static_cast<u8>(reader.word(1));
            if (description.operatingPoint > 31)
                return false;
            break;
        case fourCharacters("lsel"):
            if (reader.word(2) != 0xffff)
                return false;
            break;
        case fourCharacters("irot"):
            description.quarterTurns = reader.word(1) & 3;
            break;
        case fourCharacters("imir"):
            description.mirrorAxis = reader.word(1) & 1;
            description.isMirrored = true;
            break;
        case fourCharacters("clap"): {
            AvifAperture& aperture = description.aperture;
            AvifFraction* const fractions[] { &aperture.width, &aperture.height, &aperture.left, &aperture.top };
            for (AvifFraction* fraction : fractions) {
                fraction->numerator = static_cast<i32>(reader.word(4));
                fraction->denominator = static_cast<i32>(reader.word(4));
            }
            description.hasAperture = true;
            break;
        }
        case fourCharacters("colr"):
            if (reader.word(4) == fourCharacters("nclx")) {
                description.color.primaries = static_cast<u16>(reader.word(2));
                reader.skip(2);
                description.color.matrix = static_cast<u16>(reader.word(2));
                description.color.fullRange = reader.word(1) >> 7;
                description.color.isPresent = true;
            }
            break;
        case fourCharacters("auxC"): {
            reader.skip(4);
            const auto matches = [&reader](const char* name) {
                const usize length = strlen(name) + 1;
                return reader.isValid() && reader.remaining() >= length && !memcmp(reader.current(), name, length);
            };
            description.isAlpha = matches("urn:mpeg:mpegB:cicp:systems:auxiliary:alpha") || matches("urn:mpeg:hevc:2015:auxid:1");
            break;
        }
        default:
            if (association.isEssential)
                return false;
        }
        if (!reader.isValid() && property.type != fourCharacters("colr") && property.type != fourCharacters("auxC"))
            return false;
    }
    return true;
}

bool AvifContainer::open(const Item& item, const Description& description, AvifPicture& picture) const
{
    if (item.isProtected || !item.hasLocation || !description.hasSize || !description.width || !description.height
        || description.width > kMaximumDimension || description.height > kMaximumDimension)
        return false;
    picture = { item.id, description.width, description.height, 1, 1, description.width, description.height, description.operatingPoint, false };
    if (item.type == fourCharacters("av01"))
        return description.hasCodec;
    picture.isGrid = item.type == fourCharacters("grid");
    return picture.isGrid;
}

void AvifContainer::applyAperture(const Description& description)
{
    m_region = { 0, 0, m_color.width, m_color.height };
    const AvifAperture& aperture = description.aperture;
    i64 width, height, left, top;
    if (!description.hasAperture || !wholeQuotient(aperture.width.numerator, aperture.width.denominator, width)
        || !wholeQuotient(aperture.height.numerator, aperture.height.denominator, height) || width <= 0 || height <= 0
        || !centeredStart(m_color.width, width, aperture.left, left) || !centeredStart(m_color.height, height, aperture.top, top))
        return;
    m_region = { static_cast<u32>(left), static_cast<u32>(top), static_cast<u32>(width), static_cast<u32>(height) };
}

bool AvifContainer::resolveGrid(AvifPicture& picture) const
{
    if (!picture.isGrid)
        return true;
    Vector<u8, Pool::Image> storage;
    const u8* bytes;
    usize size;
    if (!payload(picture.item, storage, bytes, size))
        return false;
    Reader reader(bytes, size);
    const u32 version = reader.word(1);
    const u32 fieldSize = reader.word(1) & 1 ? 4 : 2;
    picture.rows = reader.word(1) + 1;
    picture.columns = reader.word(1) + 1;
    const u32 width = reader.word(fieldSize);
    const u32 height = reader.word(fieldSize);
    if (!reader.isValid() || version || width != picture.width || height != picture.height || picture.rows > kMaximumGridSide || picture.columns > kMaximumGridSide)
        return false;
    u32 tiles = 0;
    for (const Reference& reference : m_references) {
        if (reference.type != fourCharacters("dimg") || reference.from != picture.item)
            continue;
        const Item* source = find(reference.to);
        Description description {};
        AvifPicture tile {};
        if (!source || !describe(reference.to, description) || !open(*source, description, tile) || tile.isGrid
            || (tiles && (tile.width != picture.tileWidth || tile.height != picture.tileHeight)))
            return false;
        picture.tileWidth = tile.width;
        picture.tileHeight = tile.height;
        picture.operatingPoint = tile.operatingPoint;
        ++tiles;
    }
    return tiles == picture.rows * picture.columns && static_cast<u64>(picture.tileWidth) * picture.columns >= width
        && static_cast<u64>(picture.tileHeight) * picture.rows >= height && static_cast<u64>(picture.tileWidth) * (picture.columns - 1) < width
        && static_cast<u64>(picture.tileHeight) * (picture.rows - 1) < height;
}

u32 AvifContainer::tileItem(const AvifPicture& picture, u32 index) const
{
    if (!picture.isGrid)
        return picture.item;
    for (const Reference& reference : m_references) {
        if (reference.type == fourCharacters("dimg") && reference.from == picture.item && !index--)
            return reference.to;
    }
    return picture.item;
}

bool AvifContainer::payload(u32 id, Vector<u8, Pool::Image>& storage, const u8*& bytes, usize& size) const
{
    const Item* source = find(id);
    if (!source || !source->hasLocation || !source->extentCount || source->construction > 1)
        return false;
    const u8* data = source->construction ? m_inlineData : m_data;
    const usize available = source->construction ? m_inlineSize : m_length;
    usize total = 0;
    for (u32 index = 0; index < source->extentCount; ++index) {
        const Extent& extent = m_extents[source->firstExtent + index];
        if (extent.offset > available)
            return false;
        const u64 length = extent.length ? extent.length : available - extent.offset;
        if (length > available - extent.offset || length > available - total)
            return false;
        total += static_cast<usize>(length);
        bytes = data + extent.offset;
        if (source->extentCount > 1)
            storage.append(bytes, static_cast<usize>(length));
    }
    if (source->extentCount > 1)
        bytes = storage.data();
    size = total;
    return size > 0;
}

}
