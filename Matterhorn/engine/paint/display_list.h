#pragma once

#include "base/ref.h"
#include "base/spatial_transform.h"
#include "base/hash_map.h"
#include "base/vector.h"
#include "image/image.h"
#include "text/font.h"

namespace mh::paint {

struct Rect {
    float x;
    float y;
    float width;
    float height;

    float right() const { return x + width; }
    float bottom() const { return y + height; }
    bool isEmpty() const { return !(width > 0) || !(height > 0); }
};

struct Radii {
    float topLeftX;
    float topLeftY;
    float topRightX;
    float topRightY;
    float bottomRightX;
    float bottomRightY;
    float bottomLeftX;
    float bottomLeftY;

    Radii constrained(float width, float height) const;
    bool isZero() const { return !(topLeftX > 0 || topLeftY > 0 || topRightX > 0 || topRightY > 0 || bottomRightX > 0 || bottomRightY > 0 || bottomLeftX > 0 || bottomLeftY > 0); }
};

enum class Op : u8 {
    FillRect,
    FillRoundedRect,
    FillRing,
    FillPolygon,
    Glyphs,
    PushClip,
    PushRoundedClip,
    PopClip,
    BeginLayer,
    EndLayer,
    DrawImage,
    BeginFixed,
    EndFixed,
    PushTransform,
    PushWorldTransform,
    BeginTransformSpace,
    EndTransformSpace,
    PopTransform,
    BeginDepthGroup,
    DepthSurface,
    EndDepthGroup,
    BeginSurface,
    EndSurface,
    BeginFilter,
    EndFilter,
};

struct FillRectCommand {
    Rect rect;
    u32 color;
};

struct FillRoundedRectCommand {
    Rect rect;
    Radii radii;
    u32 color;
};

struct FillRingCommand {
    Rect outer;
    Radii outerRadii;
    Rect inner;
    Radii innerRadii;
    u32 color;
};

struct PolygonPoint {
    float x;
    float y;
};

struct FillPolygonCommand {
    u32 color;
    u32 count;
    u32 evenOdd;
};

struct GlyphPosition {
    u32 glyph;
    float x;
    float y;
};

struct GlyphsCommand {
    Rect bounds;
    u32 font;
    u32 color;
    u32 count;
};

struct ClipCommand {
    Rect rect;
};

struct RoundedClipCommand {
    Rect rect;
    Radii radii;
};

enum class LayerBlend : u32 {
    SourceOver,
    DestinationIn,
    SourceIn,
    SourceOut,
    Exclude,
};

struct LayerCommand {
    float opacity;
    LayerBlend blend;
};

enum class FilterKind : u32 {
    Color,
    Blur,
    Shadow,
    DropShadow,
};

struct FilterStep {
    FilterKind kind;
    u32 color;
    float values[13];

    float sigma() const { return kind == FilterKind::Color ? 0 : values[0]; }
    float reach() const;
};

struct FilterCommand {
    Rect bounds;
    float reach;
    u32 bounded;
    u32 count;
};

enum SurfaceFlag : u32 {
    kSurfaceLocal = 1,
    kSurfaceScrolls = 2,
    kSurfaceScrollable = 4,
    kSurfaceSticky = 8,
    kSurfaceFixed = 16,
};

struct FixedCommand {
    u32 key[2];
    u32 followsBottom;
};

struct SurfaceCommand {
    u32 key[2];
    PlaneTransform transform;
    float opacity;
    u32 flags;
    float scrollX;
    float scrollY;

    bool local() const { return flags & kSurfaceLocal; }
    u64 identity() const { return static_cast<u64>(key[1]) << 32 | key[0]; }
};

struct SurfaceTimeline {
    double start { 0 };
    double duration { 0 };
    double iterations { 1 };
    double end { 0 };
    bool alternates { false };
};

struct SurfaceAnimation {
    static Ref<SurfaceAnimation> create();
    static void destroy(SurfaceAnimation* animation);

    AtomicRefCount refCount { 1 };
    SurfaceTimeline shape;
    SurfaceTimeline shift;
    bool composited { false };
    Vector<float, Pool::Raster> times;
    Vector<PlaneTransform, Pool::Raster> transforms;
    Vector<float, Pool::Raster> opacities;
    Vector<float, Pool::Raster> shiftTimes;
    Vector<PlanePoint, Pool::Raster> shifts;
    Rect shiftReach {};
};

struct StickyRange {
    float start { 0 };
    float end { 0 };
    float minimum { 0 };
    float maximum { 0 };
    bool hasStart { false };
    bool hasEnd { false };

    float offset(float scroll) const;
    float lowest() const { return offset(-kScrollReach); }
    float highest() const { return offset(kScrollReach); }
    bool moves() const { return lowest() != highest(); }

    static constexpr float kScrollReach = 1e9f;
};

struct StickySurface {
    u64 identity;
    u64 port;
    StickyRange horizontal;
    StickyRange vertical;
};

struct AnimatedSurface {
    u64 identity;
    PlaneTransform outer;
    Ref<SurfaceAnimation> animation;
};

struct DrawImageCommand {
    Rect destination;
    Rect clip;
    u32 image;
    u32 joined;
};

struct PixelRect {
    i32 x0 { 0 };
    i32 y0 { 0 };
    i32 x1 { 0 };
    i32 y1 { 0 };

    bool isEmpty() const { return x0 >= x1 || y0 >= y1; }
    void unite(const PixelRect& other);
};

struct PlaneRange {
    usize start;
    usize end;
};

struct PlaneContent {
    const PlaneRange* ranges { nullptr };
    usize count { 0 };
    PlaneTransform current;
    PlaneTransform base;
    float viewportX { 0 };
    float viewportY { 0 };
};

class PaintDamage {
public:
    void invalidate() { m_full = true; }
    void add(Rect rect);
    void merge(const PaintDamage& other);
    PixelRect tileRegion(i32 column, i32 row, i32 size, float scale) const;
    bool intersects(i32 column, i32 row, i32 size, float scale) const { return !tileRegion(column, row, size, scale).isEmpty(); }
    bool full() const { return m_full; }

private:
    Vector<Rect, Pool::Raster> m_regions;
    bool m_full { false };
};

class DisplayList {
public:
    static Ref<DisplayList> create();
    static void destroy(DisplayList* list);

    AtomicRefCount refCount { 1 };

    void clear();
    void appendTranslated(const DisplayList& source, float x, float y);
    void fillRect(const Rect& rect, u32 color);
    void fillRoundedRect(const Rect& rect, const Radii& radii, u32 color);
    void fillRing(const Rect& outer, const Radii& outerRadii, const Rect& inner, const Radii& innerRadii, u32 color);
    void fillPolygon(const PolygonPoint* points, u32 count, u32 color, bool evenOdd = false);
    GlyphPosition* glyphs(text::RasterFont& font, u32 color, u32 count, const Rect& bounds);
    void pushClip(const Rect& rect);
    void pushRoundedClip(const Rect& rect, const Radii& radii);
    void popClip();
    void beginLayer(float opacity, LayerBlend blend = LayerBlend::SourceOver);
    void endLayer();
    void beginFilter(const FilterStep* steps, u32 count, const Rect* bounds = nullptr);
    void endFilter();
    void beginSurface(u64 identity, const PlaneTransform& transform, float opacity, bool local);
    void beginScroller(u64 identity, const PlaneTransform& transform, float scrollX, float scrollY, bool scrollable);
    void endSurface();
    void animateSurface(u64 identity, const PlaneTransform& outer, const Ref<SurfaceAnimation>& animation);
    const AnimatedSurface* animatedSurface(u64 identity) const;
    void beginFixed(u64 identity, bool followsBottom);
    void beginSticky(const StickySurface& sticky, float scrollX, float scrollY);
    const StickySurface* stickySurface(u64 identity) const;
    void noteAttachedSticky() { m_attachedSticky = true; }
    bool hasAttachedSticky() const { return m_attachedSticky; }
    void finishFixedForeground();
    void comparePlane(const DisplayList& previous, bool fixed, PaintDamage& damage) const;
    void compareContent(const PlaneContent& content, const DisplayList& previous, const PlaneContent& previousContent, PaintDamage& damage) const;
    bool hasFixedForeground() const { return m_fixedStart < size() && m_separable; }
    usize fixedStart() const { return m_fixedStart; }
    Rect fixedBounds() const { return m_fixedBounds; }
    void endFixed();
    void pushTransform(const PlaneTransform& transform);
    void pushWorldTransform(const PlaneTransform& transform);
    void popTransform();
    void beginDepthGroup();
    void depthSurface(DepthPlane plane);
    void endDepthGroup();
    void setViewportOffset(float x, float y) { m_viewportX = x; m_viewportY = y; }
    float viewportX() const { return m_viewportX; }
    float viewportY() const { return m_viewportY; }
    void setRevealedHeight(float height) { m_revealedHeight = height; }
    float revealedHeight() const { return m_revealedHeight; }
    void drawImage(image::Image& image, const Rect& destination, const Rect& clip, bool joined = false);

    const u8* data() const { return m_bytes.data(); }
    usize size() const { return m_bytes.size(); }
    text::RasterFont* font(u32 index) const { return m_fonts[index].get(); }
    image::Image* image(u32 index) const { return m_images[index].get(); }
    bool isEmpty() const { return m_bytes.isEmpty(); }

private:
    friend class Painter;
    void appendRange(const DisplayList& source, usize start, usize end);
    u32 imageIndex(image::Image& image);
    u8* append(Op op, usize payload);
    u32 fontIndex(text::RasterFont& font);

    Vector<u8, Pool::Raster> m_bytes;
    Vector<Ref<text::RasterFont>, Pool::Raster> m_fonts;
    Vector<Ref<image::Image>, Pool::Raster> m_images;
    HashMap<void*, u32, DefaultHash<void*>, Pool::Raster> m_imageIndex;
    Vector<AnimatedSurface, Pool::Raster> m_animated;
    Vector<StickySurface, Pool::Raster> m_sticky;
    usize m_fixedStart { static_cast<usize>(-1) };
    bool m_attachedSticky { false };
    bool m_separable { false };
    Rect m_fixedBounds {};
    float m_viewportX { 0 };
    float m_viewportY { 0 };
    float m_revealedHeight { 0 };
};

struct CommandHeader {
    Op op;
    u8 reserved[3];
    u32 size;
};

Rect drawBounds(Op op, const u8* payload);
bool drawsContent(Op op);
float scaleOf(const PlaneTransform& transform);
Rect outset(const Rect& rect, float x, float y);

}
