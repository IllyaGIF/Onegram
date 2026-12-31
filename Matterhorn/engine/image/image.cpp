#include "image/image.h"

#include "base/memory.h"
#ifdef MH_AVIF
#include "image/avif.h"
#endif
#include "image/svg_image.h"

#include <src/webp/decode.h>
#include <string.h>

#if defined(__ARM_NEON__) || defined(__ARM_NEON)
#include <arm_neon.h>
#endif

namespace mh::image {

namespace {

u32 g_nextImageId = 1;
u32 g_endedImages = 0;
constexpr usize kEagerInfoSize = 64u << 10;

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

u8 readExifOrientation(const u8* data, usize length)
{
    if (length < 14 || memcmp(data, "Exif\0\0", 6) != 0)
        return 1;
    const u8* base = data + 6;
    const usize size = length - 6;
    const bool little = base[0] == 'I';
    const auto read16 = [&](usize offset) { return little ? base[offset] | (static_cast<u32>(base[offset + 1]) << 8) : readBigEndian16(base + offset); };
    const auto read32 = [&](usize offset) { return little ? read16(offset) | (read16(offset + 2) << 16) : readBigEndian32(base + offset); };
    constexpr usize kEntrySize = 12;
    constexpr u32 kOrientationTag = 0x112;
    const usize directory = read32(4);
    if (read16(2) != 42 || directory > size || size - directory < 2)
        return 1;
    const usize count = read16(directory);
    for (usize index = 0; index < count && directory + 2 + (index + 1) * kEntrySize <= size; ++index) {
        const usize entry = directory + 2 + index * kEntrySize;
        if (read16(entry) != kOrientationTag)
            continue;
        const u32 value = read16(entry + 8);
        return value >= 1 && value <= 8 ? static_cast<u8>(value) : 1;
    }
    return 1;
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
            if (info.orientation >= 5) {
                const u32 width = info.width;
                info.width = info.height;
                info.height = width;
            }
            return true;
        }
        constexpr u8 kExifMarker = 0xe1;
        if (marker == kExifMarker && info.orientation == 1 && offset + 2 + segment <= length)
            info.orientation = readExifOrientation(data + offset + 4, segment - 2);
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
#ifdef MH_AVIF
    if (isAvif(data, length))
        return ImageFormat::Avif;
#endif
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
#ifdef MH_AVIF
    case ImageFormat::Avif:
        if (!readAvifInfo(data, length, info))
            return false;
        break;
#endif
    case ImageFormat::Svg:
        if (!readSvgInfo(data, length, info))
            return false;
        break;
    case ImageFormat::Unknown:
        return false;
    }
    return info.width > 0 && info.height > 0 && info.width <= kMaximumDimension && info.height <= kMaximumDimension;
}

ImageInfo unturned(ImageInfo info)
{
    if (info.orientation >= 5) {
        const u32 width = info.width;
        info.width = info.height;
        info.height = width;
    }
    info.orientation = 1;
    return info;
}

u32 levelWithin(const ImageInfo& info, u64 pixels)
{
    u32 level = 0;
    while (level < kMaximumLevel && static_cast<u64>(scaledDimension(info.width, level)) * scaledDimension(info.height, level) > pixels)
        ++level;
    return level;
}

void premultiplyRgba(const u8* bytes, u32* pixels, usize count)
{
    usize index = 0;
#if defined(__ARM_NEON__) || defined(__ARM_NEON)
    constexpr usize kPrefetchDistance = 256;
    for (; index + 8 <= count; index += 8, bytes += 32) {
        __builtin_prefetch(bytes + kPrefetchDistance);
        u32 words[8];
        memcpy(words, bytes, sizeof(words));
        const u32 any = words[0] | words[1] | words[2] | words[3] | words[4] | words[5] | words[6] | words[7];
        if (!(any >> 24)) {
            memset(pixels + index, 0, sizeof(words));
            continue;
        }
        const u32 common = words[0] & words[1] & words[2] & words[3] & words[4] & words[5] & words[6] & words[7];
        const uint8x8x4_t source = vld4_u8(bytes);
        uint8x8x4_t output { { source.val[2], source.val[1], source.val[0], source.val[3] } };
        if (common >> 24 != 0xff) {
            for (u32 channel = 0; channel < 3; ++channel) {
                const uint16x8_t product = vaddq_u16(vmull_u8(output.val[channel], source.val[3]), vdupq_n_u16(127));
                output.val[channel] = vshrn_n_u16(vaddq_u16(vsraq_n_u16(product, product, 8), vdupq_n_u16(1)), 8);
            }
        }
        vst4_u8(reinterpret_cast<u8*>(pixels + index), output);
    }
#endif
    for (; index < count; ++index, bytes += 4) {
        const u32 alpha = bytes[3];
        const auto channel = [alpha](u32 value) { return (value * alpha + 127) / 255; };
        pixels[index] = (alpha << 24) | (channel(bytes[0]) << 16) | (channel(bytes[1]) << 8) | channel(bytes[2]);
    }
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

Ref<ImageLifetime> ImageLifetime::create()
{
    return Ref<ImageLifetime>::adopt(constructAt<ImageLifetime>(memory::allocate(Pool::Image, sizeof(ImageLifetime))));
}

void ImageLifetime::destroy(ImageLifetime* lifetime)
{
    destroyAt(lifetime);
    memory::deallocate(Pool::Image, lifetime, sizeof(ImageLifetime));
}

void ImageLifetime::end()
{
    __atomic_store_n(&m_ended, true, __ATOMIC_RELEASE);
    __atomic_add_fetch(&g_endedImages, 1u, __ATOMIC_RELEASE);
}

Ref<Image> Image::create()
{
    Image* image = constructAt<Image>(memory::allocate(Pool::Image, sizeof(Image)));
    image->m_id = __atomic_fetch_add(&g_nextImageId, 1u, __ATOMIC_RELAXED);
    return Ref<Image>::adopt(image);
}

Ref<Image> Image::createFromRgba(u32 width, u32 height, const u8* bytes)
{
    usize count = static_cast<usize>(width) * height;
    auto* pixels = static_cast<u32*>(memory::tryAllocate(Pool::Image, count * sizeof(u32)));
    if (!pixels)
        return {};
    premultiplyRgba(bytes, pixels, count);
    return createFromPixels({ pixels, width, height });
}

Ref<Image> Image::createFromOpaqueBgra(const u8* bytes, usize pitch, u32 width, u32 height, u32 step)
{
    const u32 columns = (width + step - 1) / step;
    const u32 rows = (height + step - 1) / step;
    auto* pixels = static_cast<u32*>(memory::tryAllocate(Pool::Image, static_cast<usize>(columns) * rows * sizeof(u32)));
    if (!pixels)
        return {};
    Vector<u32, Pool::Image> source;
    source.resize(width);
    for (u32 row = 0; row < rows; ++row) {
        memcpy(source.data(), bytes + row * step * pitch, width * sizeof(u32));
        u32* output = pixels + static_cast<usize>(row) * columns;
        for (u32 column = 0; column < columns; ++column)
            output[column] = source[column * step] | 0xff000000u;
    }
    return createFromPixels({ pixels, columns, rows });
}

Ref<Image> Image::createFromVideo(const VideoPlanes& planes, u32 step)
{
    struct Matrix {
        int redV, greenU, greenV, blueU;
    };
    static constexpr Matrix kStandardDefinition { 409, 100, 208, 516 };
    static constexpr Matrix kHighDefinition { 459, 55, 136, 541 };
    const Matrix matrix = planes.standardDefinition ? kStandardDefinition : kHighDefinition;
    const u32 columns = (planes.width + step - 1) / step;
    const u32 rows = (planes.height + step - 1) / step;
    auto* pixels = static_cast<u32*>(memory::tryAllocate(Pool::Image, static_cast<usize>(columns) * rows * sizeof(u32)));
    if (!pixels)
        return {};
    const auto channel = [](int value) { return static_cast<u32>(max(0, min(255, value >> 8))); };
    for (u32 row = 0; row < rows; ++row) {
        const u8* const luma = planes.luma + static_cast<usize>(row) * step * planes.lumaPitch;
        const u8* const chroma = planes.chroma + static_cast<usize>(row * step / 2) * planes.chromaPitch;
        u32* const output = pixels + static_cast<usize>(row) * columns;
        for (u32 column = 0; column < columns; ++column) {
            const u32 x = column * step;
            const int light = (luma[x] - 16) * 298 + 128;
            const int u = chroma[x & ~1u] - 128;
            const int v = chroma[x | 1u] - 128;
            output[column] = 0xff000000u | channel(light + matrix.redV * v) << 16 | channel(light - matrix.greenU * u - matrix.greenV * v) << 8
                | channel(light + matrix.blueU * u);
        }
    }
    return createFromPixels({ pixels, columns, rows });
}

Ref<Image> Image::createFromPixels(const Bitmap& bitmap)
{
    Ref<Image> image = create();
    image->m_info = { bitmap.width, bitmap.height, ImageFormat::Unknown };
    image->m_bitmap = bitmap;
    image->m_hasInfo = image->m_complete = image->m_rawBitmap = true;
    return image;
}

Ref<Image> Image::createFromRecipe(u32 width, u32 height, const BitmapRecipe& recipe)
{
    Ref<Image> image = create();
    image->m_info = { width, height, ImageFormat::Unknown };
    image->m_recipe = recipe;
    image->m_awaitsRecipe = true;
    image->m_hasInfo = image->m_complete = image->m_rawBitmap = true;
    return image;
}

const Bitmap* Image::rawBitmap() const
{
    if (__atomic_load_n(&m_awaitsRecipe, __ATOMIC_ACQUIRE)) {
        platform::MutexLocker locker(m_recipeMutex);
        if (m_awaitsRecipe) {
            const usize bytes = static_cast<usize>(m_info.width) * m_info.height * sizeof(u32);
            Bitmap bitmap { static_cast<u32*>(memory::tryAllocate(Pool::Image, bytes)), m_info.width, m_info.height };
            if (bitmap.pixels && !m_recipe.paint(m_recipe.context, bitmap))
                releaseBitmap(bitmap);
            m_recipe.release(m_recipe.context);
            m_recipe = {};
            m_bitmap = bitmap;
            __atomic_store_n(&m_awaitsRecipe, false, __ATOMIC_RELEASE);
        }
    }
    return m_bitmap.pixels ? &m_bitmap : nullptr;
}

void Image::destroy(Image* image)
{
    if (image->m_lifetime)
        image->m_lifetime->end();
    releaseBitmap(image->m_bitmap);
    if (image->m_recipe.release)
        image->m_recipe.release(image->m_recipe.context);
    destroyAt(image);
    memory::deallocate(Pool::Image, image, sizeof(Image));
}

bool Image::append(const u8* data, usize length)
{
    if (m_data.size() + length > kMaximumEncodedSize)
        return false;
    m_data.append(data, length);
    if (!m_hasInfo && m_data.size() >= m_nextInfoSize) {
        m_hasInfo = readImageInfo(m_data.data(), m_data.size(), m_info);
        m_nextInfoSize = m_data.size() < kEagerInfoSize ? 0 : m_data.size() + m_data.size() / 4;
    }
    return true;
}

void Image::finish(bool success)
{
    if (success && !m_hasInfo && m_nextInfoSize)
        m_hasInfo = readImageInfo(m_data.data(), m_data.size(), m_info);
    m_complete = true;
    if (!success) {
        m_hasInfo = false;
        m_info = {};
        m_data = Vector<u8, Pool::Image>();
    } else if (m_hasInfo) {
        m_lifetime = ImageLifetime::create();
    }
    m_data.shrinkToFit();
}

const Bitmap* Image::decoded(u32 level, ImageCache& cache) const
{
    if (!isDecodable() || m_decodeFailed)
        return nullptr;
    if (m_rawBitmap)
        return rawBitmap();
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
    return cache.insert(m_id, level, bitmap, m_lifetime);
}

bool Image::copyPixels(const ImageInfo& info, u32 level, Bitmap& bitmap) const
{
    if (!m_rawBitmap)
        return decodeImage(m_data.data(), m_data.size(), info, level, bitmap);
    const Bitmap* const source = rawBitmap();
    if (!source)
        return false;
    const u32 columns = scaledDimension(source->width, level);
    const u32 rows = scaledDimension(source->height, level);
    auto* pixels = static_cast<u32*>(memory::tryAllocate(Pool::Image, static_cast<usize>(columns) * rows * sizeof(u32)));
    if (!pixels)
        return false;
    for (u32 row = 0; row < rows; ++row) {
        const u32* const input = source->pixels + static_cast<usize>(min(row << level, source->height - 1)) * source->width;
        u32* const output = pixels + static_cast<usize>(row) * columns;
        if (!level) {
            memcpy(output, input, columns * sizeof(u32));
            continue;
        }
        for (u32 column = 0; column < columns; ++column)
            output[column] = input[min(column << level, source->width - 1)];
    }
    bitmap = { pixels, columns, rows };
    return true;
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

void ImageCache::discardEndedImages()
{
    const u32 ended = __atomic_load_n(&g_endedImages, __ATOMIC_ACQUIRE);
    if (m_endedImagesSeen == ended)
        return;
    m_endedImagesSeen = ended;
    for (Entry* entry = m_head; entry;) {
        Entry* next = entry->next;
        if (entry->lifetime->hasEnded())
            evict(*entry);
        entry = next;
    }
}

const Bitmap* ImageCache::find(u32 id, u32 level)
{
    Entry** found = m_entries.find(keyOf(id, level));
    if (!found)
        return nullptr;
    Entry& entry = **found;
    if (m_head != &entry) {
        unlink(entry);
        prepend(entry);
    }
    return &entry.bitmap;
}

const Bitmap* ImageCache::insert(u32 id, u32 level, Bitmap bitmap, const Ref<ImageLifetime>& lifetime)
{
    usize size = static_cast<usize>(bitmap.width) * bitmap.height * sizeof(u32);
    while (m_tail && m_bytes + size > m_budget)
        evict(*m_tail);
    void* storage = memory::tryAllocate(Pool::Image, sizeof(Entry));
    if (!storage) {
        releaseBitmap(bitmap);
        return nullptr;
    }
    auto* entry = constructAt<Entry>(storage, Entry { id, level, bitmap, lifetime, nullptr, nullptr });
    m_entries.add(keyOf(id, level), entry);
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
    m_entries.remove(keyOf(entry.id, entry.level));
    m_bytes -= static_cast<usize>(entry.bitmap.width) * entry.bitmap.height * sizeof(u32);
    releaseBitmap(entry.bitmap);
    destroyAt(&entry);
    memory::deallocate(Pool::Image, &entry, sizeof(Entry));
}

}
