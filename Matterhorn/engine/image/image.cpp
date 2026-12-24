#include "image/image.h"

#include "base/memory.h"
#include "image/svg_image.h"

#include <src/webp/decode.h>
#include <string.h>

namespace mh::image {

namespace {

u32 g_nextImageId = 1;

u32 readBigEndian16(const u8* data)
{
    return (static_cast<u32>(data[0]) << 8) | data[1];
}

u32 readBigEndian32(const u8* data)
{
    return (static_cast<u32>(data[0]) << 24) | (static_cast<u32>(data[1]) << 16) | (static_cast<u32>(data[2]) << 8) | data[3];
}

bool isStartOfFrame(u8 marker)
{
    return marker >= 0xc0 && marker <= 0xcf && marker != 0xc4 && marker != 0xc8 && marker != 0xcc;
}

bool readJpegInfo(const u8* data, usize length, ImageInfo& info)
{
    usize offset = 2;
    while (offset + 4 <= length) {
        if (data[offset] != 0xff)
            return false;
        u8 marker = data[offset + 1];
        if (marker == 0xff) {
            ++offset;
            continue;
        }
        if (marker == 0xd8 || marker == 0x01 || (marker >= 0xd0 && marker <= 0xd7)) {
            offset += 2;
            continue;
        }
        u32 segment = readBigEndian16(data + offset + 2);
        if (segment < 2)
            return false;
        if (isStartOfFrame(marker)) {
            if (offset + 9 > length)
                return false;
            info.height = readBigEndian16(data + offset + 5);
            info.width = readBigEndian16(data + offset + 7);
            return true;
        }
        offset += 2 + segment;
    }
    return false;
}

}

ImageFormat sniffImageFormat(const u8* data, usize length)
{
    if (length >= 8 && memcmp(data, "\x89PNG\r\n\x1a\n", 8) == 0)
        return ImageFormat::Png;
    if (length >= 3 && data[0] == 0xff && data[1] == 0xd8 && data[2] == 0xff)
        return ImageFormat::Jpeg;
    if (length >= 6 && (memcmp(data, "GIF87a", 6) == 0 || memcmp(data, "GIF89a", 6) == 0))
        return ImageFormat::Gif;
    if (length >= 14 && memcmp(data, "RIFF", 4) == 0 && memcmp(data + 8, "WEBPVP", 6) == 0)
        return ImageFormat::Webp;
    if (isSvg(data, length))
        return ImageFormat::Svg;
    return ImageFormat::Unknown;
}

bool readImageInfo(const u8* data, usize length, ImageInfo& info)
{
    info = {};
    info.format = sniffImageFormat(data, length);
    switch (info.format) {
    case ImageFormat::Png:
        if (length < 24 || memcmp(data + 12, "IHDR", 4) != 0)
            return false;
        info.width = readBigEndian32(data + 16);
        info.height = readBigEndian32(data + 20);
        break;
    case ImageFormat::Gif:
        if (length < 10)
            return false;
        info.width = data[6] | (static_cast<u32>(data[7]) << 8);
        info.height = data[8] | (static_cast<u32>(data[9]) << 8);
        break;
    case ImageFormat::Jpeg:
        if (!readJpegInfo(data, length, info))
            return false;
        break;
    case ImageFormat::Webp: {
        int width = 0;
        int height = 0;
        if (!WebPGetInfo(data, length, &width, &height))
            return false;
        info.width = static_cast<u32>(width);
        info.height = static_cast<u32>(height);
        break;
    }
    case ImageFormat::Svg:
        if (!readSvgInfo(data, length, info))
            return false;
        break;
    case ImageFormat::Unknown:
        return false;
    }
    return info.width > 0 && info.height > 0 && info.width <= kMaximumDimension && info.height <= kMaximumDimension;
}

u32 scaledDimension(u32 dimension, u32 level)
{
    u32 factor = 1u << level;
    return (dimension + factor - 1) / factor;
}

void releaseBitmap(Bitmap& bitmap)
{
    if (bitmap.pixels)
        memory::deallocate(Pool::Image, bitmap.pixels, static_cast<usize>(bitmap.width) * bitmap.height * sizeof(u32));
    bitmap = {};
}

Ref<Image> Image::create()
{
    Image* image = constructAt<Image>(memory::allocate(Pool::Image, sizeof(Image)));
    image->m_id = g_nextImageId++;
    return Ref<Image>::adopt(image);
}

Ref<Image> Image::createFromRgba(u32 width, u32 height, const u8* bytes)
{
    usize count = static_cast<usize>(width) * height;
    auto* pixels = static_cast<u32*>(memory::tryAllocate(Pool::Image, count * sizeof(u32)));
    if (!pixels)
        return {};
    for (usize index = 0; index < count; ++index, bytes += 4) {
        u32 alpha = bytes[3];
        auto channel = [alpha](u32 value) { return (value * alpha + 127) / 255; };
        pixels[index] = (alpha << 24) | (channel(bytes[0]) << 16) | (channel(bytes[1]) << 8) | channel(bytes[2]);
    }
    Ref<Image> image = create();
    image->m_info = { width, height, ImageFormat::Unknown };
    image->m_bitmap = { pixels, width, height };
    image->m_hasInfo = image->m_complete = image->m_rawBitmap = true;
    return image;
}

void Image::destroy(Image* image)
{
    releaseBitmap(image->m_bitmap);
    destroyAt(image);
    memory::deallocate(Pool::Image, image, sizeof(Image));
}

bool Image::append(const u8* data, usize length)
{
    if (m_data.size() + length > kMaximumEncodedSize)
        return false;
    m_data.append(data, length);
    if (!m_hasInfo)
        m_hasInfo = readImageInfo(m_data.data(), m_data.size(), m_info);
    return true;
}

void Image::finish(bool success)
{
    m_complete = true;
    if (!success) {
        m_hasInfo = false;
        m_info = {};
        m_data = Vector<u8, Pool::Image>();
    }
    m_data.shrinkToFit();
}

const Bitmap* Image::decoded(u32 level, ImageCache& cache) const
{
    if (!isDecodable() || m_decodeFailed)
        return nullptr;
    if (m_rawBitmap)
        return &m_bitmap;
    if (level > kMaximumLevel)
        level = kMaximumLevel;
    while (level < kMaximumLevel && static_cast<u64>(scaledDimension(m_info.width, level)) * scaledDimension(m_info.height, level) * sizeof(u32) > cache.budget())
        ++level;
    if (const Bitmap* bitmap = cache.find(m_id, level))
        return bitmap;
    Bitmap bitmap {};
    if (!decodeImage(m_data.data(), m_data.size(), m_info, level, bitmap)) {
        m_decodeFailed = true;
        return nullptr;
    }
    return cache.insert(m_id, level, bitmap);
}

ImageCache::ImageCache(usize budget)
    : m_budget(budget)
{
}

ImageCache::~ImageCache()
{
    clear();
}

void ImageCache::clear()
{
    while (m_tail)
        evict(*m_tail);
}

const Bitmap* ImageCache::find(u32 id, u32 level)
{
    Entry** found = m_entries.find(id);
    if (!found)
        return nullptr;
    Entry& entry = **found;
    if (entry.level != level) {
        evict(entry);
        return nullptr;
    }
    if (m_head != &entry) {
        unlink(entry);
        prepend(entry);
    }
    return &entry.bitmap;
}

const Bitmap* ImageCache::insert(u32 id, u32 level, Bitmap bitmap)
{
    usize size = static_cast<usize>(bitmap.width) * bitmap.height * sizeof(u32);
    while (m_tail && m_bytes + size > m_budget)
        evict(*m_tail);
    void* storage = memory::tryAllocate(Pool::Image, sizeof(Entry));
    if (!storage) {
        releaseBitmap(bitmap);
        return nullptr;
    }
    auto* entry = constructAt<Entry>(storage, Entry { id, level, bitmap, nullptr, nullptr });
    m_entries.add(id, entry);
    prepend(*entry);
    m_bytes += size;
    return &entry->bitmap;
}

void ImageCache::unlink(Entry& entry)
{
    if (entry.previous)
        entry.previous->next = entry.next;
    else
        m_head = entry.next;
    if (entry.next)
        entry.next->previous = entry.previous;
    else
        m_tail = entry.previous;
}

void ImageCache::prepend(Entry& entry)
{
    entry.previous = nullptr;
    entry.next = m_head;
    if (m_head)
        m_head->previous = &entry;
    else
        m_tail = &entry;
    m_head = &entry;
}

void ImageCache::evict(Entry& entry)
{
    unlink(entry);
    m_entries.remove(entry.id);
    m_bytes -= static_cast<usize>(entry.bitmap.width) * entry.bitmap.height * sizeof(u32);
    releaseBitmap(entry.bitmap);
    destroyAt(&entry);
    memory::deallocate(Pool::Image, &entry, sizeof(Entry));
}

}
