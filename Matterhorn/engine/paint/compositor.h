#pragma once

#include "paint/display_list.h"

namespace mh::paint {

inline constexpr u32 kDocumentPlane = 0;
inline constexpr u32 kFixedPlane = 1;

struct ScenePlane {
    u32 id { 0 };
    bool fixed { false };
    bool swept { false };
    bool covered { false };
    float resolution { 1 };
    Rect bounds {};
    Rect window {};
    PlaneTransform base;
    PlaneTransform total;
    Vector<PlaneRange, Pool::Raster> ranges;

    bool tilesWholePage() const { return id == kDocumentPlane || id == kFixedPlane; }
    PixelRect pixelBounds(float scale) const;
    PixelRect tileArea(i32 column, i32 row, i32 size, float scale) const;
};

enum class SceneLayerKind : u8 { Clip, Surface, Plane, Live };

enum class ScrollBindingKind : u8 { None, Scroller, Fixed, Sticky, Bottom };

struct ScrollBinding {
    ScrollBindingKind kind { ScrollBindingKind::None };
    u64 port { 0 };
    float scrollX { 0 };
    float scrollY { 0 };
    StickyRange horizontal;
    StickyRange vertical;
    u64 container { 0 };
    float containerX { 0 };
    float containerY { 0 };
    bool followsBottom { false };
    float revealedHeight { 0 };

    bool follows(u64 scroller) const { return kind != ScrollBindingKind::None && (port == scroller || (container && container == scroller)); }
    PlanePoint shift(float x, float y) const;
};

struct SceneLayer {
    u32 id { 0 };
    i32 parent { -1 };
    i32 plane { -1 };
    SceneLayerKind kind { SceneLayerKind::Plane };
    bool fixed { false };
    float opacity { 1 };
    PlaneTransform transform;
    Rect clip {};
    Radii radii {};
    PlaneTransform motion;
    const SurfaceAnimation* animation { nullptr };
    image::LiveSurface* live { nullptr };
    u32 backdrop { 0 };
    ScrollBinding binding;
};

class Scene {
public:
    static Ref<Scene> create();
    static void destroy(Scene* scene);

    const ScenePlane* plane(u32 id) const;
    PlaneContent content(const ScenePlane& plane) const;
    void compare(const ScenePlane& plane, const Scene& previous, PaintDamage& damage) const;

    AtomicRefCount refCount { 1 };
    Ref<DisplayList> list;
    float scrollX { 0 };
    float scrollY { 0 };
    Vector<ScenePlane, Pool::Raster> planes;
    Vector<SceneLayer, Pool::Raster> layers;
};

struct SceneView {
    Rect visible {};
    float scale { 1 };
    u32 canvasColor { 0 };
};

class Compositor {
public:
    ~Compositor() { reset(); }

    Ref<Scene> compose(const Ref<DisplayList>& list, float scrollX, float scrollY, const SceneView& view, u64 now);
    void reset();
    void reduceMemory(u64 now);
    u64 nextExpiry() const { return m_nextExpiry; }
    bool takeWithdrawnAnimations();
    bool takeWithdrawnSurfaces();
    bool anchorsDetached() const { return m_anchorsDetached; }

private:
    struct Track {
        PlaneTransform transform;
        float opacity { 1 };
        float resolution { 1 };
        u32 serial { 0 };
        u32 changes { 0 };
        u32 pass { 0 };
        u64 changedAt { 0 };
        u64 deniedUntil { 0 };
        u64 parent { 0 };
        Rect reach {};
        bool promoted { false };
    };

    struct Surface {
        SurfaceCommand command;
        i32 parent;
        bool blocked;
        bool wanted;
        bool finite;
        Rect bounds;
        const AnimatedSurface* animated;
        bool overflows;
        const StickySurface* sticky;
        bool attached;
        bool active;
        bool carries;
        bool swept;
        float pixels;
        bool followsBottom;

        bool anchored() const { return sticky || (command.flags & kSurfaceFixed); }
    };

    struct Builder;

    void collect(const DisplayList& list, float scrollX, float scrollY);
    void observe(u64 now);
    void selectSurfaces();
    void reportAnimations();
    void countLiveSurface(image::Image* image);
    void settleLiveSurfaces();
    Ref<Scene> build(const Ref<DisplayList>& list, float scrollX, float scrollY, const SceneView& view, float& cost, float& anchoredCost);
    i32 dearestSurface(float excess) const;

    HashMap<u64, Track, DefaultHash<u64>, Pool::Raster> m_tracks;
    Vector<Surface, Pool::Raster> m_surfaces;
    u32 m_nextSerial { 0 };
    u32 m_pass { 0 };
    u64 m_nextExpiry { 0 };
    u64 m_nextSweep { 0 };
    u64 m_reducedUntil { 0 };
    bool m_withdrawn { false };
    bool m_withdrawnSurfaces { false };
    Vector<Ref<image::LiveSurface>, Pool::Raster> m_liveSurfaces;
    Vector<Ref<image::LiveSurface>, Pool::Raster> m_requestedSurfaces;
    Vector<const image::LiveSurface*, Pool::Raster> m_drawnSurfaces;
    Vector<const image::LiveSurface*, Pool::Raster> m_repeatedSurfaces;
    bool m_reportPlanes { false };
    u64 m_nextPlaneReport { 0 };
    bool m_anchorsDetached { false };
};

}
