#pragma once

#include "base/hash_map.h"
#include "base/ref.h"
#include "base/vector.h"

namespace mh::image {

enum class ImageFormat : u8 {
    Unknown,
    Png,
    Jpeg,
    Gif,
    Webp,
    Svg,
};

struct ImageInfo {
    u32 width;
    u32 height;
    ImageFormat format;
};

struct Bitmap {
    u32* pixels;
    u32 width;
    u32 height;
};

ImageFormat sniffImageFormat(const u8* data, usize length);
bool readImageInfo(const u8* data, usize length, ImageInfo& info);
bool decodeImage(const u8* data, usize length, const ImageInfo& info, u32 level, Bitmap& bitmap);
void releaseBitmap(Bitmap& bitmap);
u32 scaledDimension(u32 dimension, u32 level);

inline constexpr u32 kMaximumDimension = 16384;
inline constexpr u32 kMaximumLevel = 3;
inline constexpr usize kMaximumEncodedSize = 32u << 20;

class ImageCache;

class Image {
public:
    Image() = default;

    static Ref<Image> create();
    static Ref<Image> createFromRgba(u32 width, u32 height, const u8* bytes);
    static void destroy(Image* image);

    bool append(const u8* data, usize length);
    void finish(bool success);

    const u8* data() const { return m_data.data(); }
    usize size() const { return m_data.size(); }
    bool hasInfo() const { return m_hasInfo; }
    const ImageInfo& info() const { return m_info; }
    bool originClean() const { return m_originClean; }
    void setOriginClean(bool value) { m_originClean = value; }
    bool isComplete() const { return m_complete; }
    bool isDecodable() const { return m_complete && m_hasInfo; }
    u32 id() const { return m_id; }
    const Bitmap* decoded(u32 level, ImageCache& cache) const;

    AtomicRefCount refCount { 1 };

private:
    Vector<u8, Pool::Image> m_data;
    Bitmap m_bitmap {};
    mutable bool m_decodeFailed { false };
    ImageInfo m_info {};
    u32 m_id { 0 };
    bool m_hasInfo { false };
    bool m_complete { false };
    bool m_rawBitmap { false };
    bool m_originClean { false };
};

class ImageCache {
public:
    explicit ImageCache(usize budget);
    ~ImageCache();

    ImageCache(const ImageCache&) = delete;
    ImageCache& operator=(const ImageCache&) = delete;

    void clear();
    usize bytes() const { return m_bytes; }
    usize budget() const { return m_budget; }

private:
    friend class Image;

    struct Entry {
        u32 id;
        u32 level;
        Bitmap bitmap;
        Entry* previous;
        Entry* next;
    };

    const Bitmap* find(u32 id, u32 level);
    const Bitmap* insert(u32 id, u32 level, Bitmap bitmap);
    void unlink(Entry& entry);
    void prepend(Entry& entry);
    void evict(Entry& entry);

    HashMap<u32, Entry*, DefaultHash<u32>, Pool::Image> m_entries;
    Entry* m_head { nullptr };
    Entry* m_tail { nullptr };
    usize m_bytes { 0 };
    usize m_budget;
};

}
