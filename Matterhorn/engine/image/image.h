#pragma once

#include "base/hash_map.h"
#include "base/ref.h"
#include "base/vector.h"
#include "image/live_surface.h"
#include "platform/thread.h"

namespace mh::image {

enum class ImageFormat : u8 {
    Unknown,
    Png,
    Jpeg,
    Gif,
    Webp,
#ifdef MH_AVIF
    Avif,
#endif
    Svg,
};

enum class AlphaMode : u8 {
    Premultiplied,
    Straight,
};

struct ImageInfo {
    u32 width;
    u32 height;
    ImageFormat format;
    u8 orientation { 1 };
    bool hasNaturalSize { true };
    bool hasNaturalRatio { true };
};

struct Bitmap {
    u32* pixels;
    u32 width;
    u32 height;
};

struct BitmapRecipe {
    bool (*paint)(void* context, Bitmap& bitmap);
    void (*release)(void* context);
    void* context;
};

struct VideoPlanes {
    const u8* luma;
    const u8* chroma;
    usize lumaPitch;
    usize chromaPitch;
    u32 width;
    u32 height;
    bool standardDefinition;
};

ImageFormat sniffImageFormat(const u8* data, usize length);
bool readImageInfo(const u8* data, usize length, ImageInfo& info);
bool decodeImage(const u8* data, usize length, const ImageInfo& info, u32 level, Bitmap& bitmap, AlphaMode alpha = AlphaMode::Premultiplied);
void releaseBitmap(Bitmap& bitmap);
void premultiplyRgba(const u8* bytes, u32* pixels, usize count);
u32 scaledDimension(u32 dimension, u32 level);

inline constexpr u32 kMaximumDimension = 16384;
#ifdef MH_AVIF
inline constexpr bool kDecodesAvif = true;
#else
inline constexpr bool kDecodesAvif = false;
#endif
inline constexpr u32 kMaximumLevel = 3;
ImageInfo unturned(ImageInfo info);
u32 levelWithin(const ImageInfo& info, u64 pixels);
inline constexpr usize kMaximumEncodedSize = 32u << 20;

class ImageCache;

class ImageLifetime {
public:
    static Ref<ImageLifetime> create();
    static void destroy(ImageLifetime* lifetime);

    void end();
    bool hasEnded() const { return __atomic_load_n(&m_ended, __ATOMIC_ACQUIRE); }

    AtomicRefCount refCount { 1 };

private:
    bool m_ended { false };
};

class Image {
public:
    Image() = default;

    static Ref<Image> create();
    static Ref<Image> createFromRgba(u32 width, u32 height, const u8* bytes);
    static Ref<Image> createFromOpaqueBgra(const u8* bytes, usize pitch, u32 width, u32 height, u32 step);
    static Ref<Image> createFromVideo(const VideoPlanes& planes, u32 step);
    static Ref<Image> createFromRecipe(u32 width, u32 height, const BitmapRecipe& recipe);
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
    LiveSurface* liveSurface() const { return m_liveSurface.get(); }
    void setLiveSurface(const Ref<LiveSurface>& surface) { m_liveSurface = surface; }
    const Bitmap* decoded(u32 level, ImageCache& cache) const;
    bool copyPixels(const ImageInfo& info, u32 level, Bitmap& bitmap) const;

    AtomicRefCount refCount { 1 };

private:
    static Ref<Image> createFromPixels(const Bitmap& bitmap);
    const Bitmap* rawBitmap() const;

    Vector<u8, Pool::Image> m_data;
    Ref<ImageLifetime> m_lifetime;
    Ref<LiveSurface> m_liveSurface;
    mutable platform::Mutex m_recipeMutex;
    mutable BitmapRecipe m_recipe {};
    mutable Bitmap m_bitmap {};
    mutable bool m_awaitsRecipe { false };
    mutable bool m_decodeFailed { false };
    ImageInfo m_info {};
    u32 m_id { 0 };
    bool m_hasInfo { false };
    usize m_nextInfoSize { 0 };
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
    void discardEndedImages();
    usize bytes() const { return m_bytes; }
    usize budget() const { return m_budget; }

private:
    friend class Image;

    struct Entry {
        u32 id;
        u32 level;
        Bitmap bitmap;
        Ref<ImageLifetime> lifetime;
        Entry* previous;
        Entry* next;
    };

    static u64 keyOf(u32 id, u32 level) { return static_cast<u64>(id) << 32 | level; }

    const Bitmap* find(u32 id, u32 level);
    const Bitmap* insert(u32 id, u32 level, Bitmap bitmap, const Ref<ImageLifetime>& lifetime);
    void unlink(Entry& entry);
    void prepend(Entry& entry);
    void evict(Entry& entry);

    HashMap<u64, Entry*, DefaultHash<u64>, Pool::Image> m_entries;
    Entry* m_head { nullptr };
    Entry* m_tail { nullptr };
    usize m_bytes { 0 };
    usize m_budget;
    u32 m_endedImagesSeen { 0 };
};

}
