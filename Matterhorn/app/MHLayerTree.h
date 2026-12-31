#import <QuartzCore/QuartzCore.h>

#include "engine_host.h"

CGImageRef MHCreateTileImage(mh::app::TileImage& tile, CGColorSpaceRef colorSpace, bool opaque);

class MHLayerTree final : private mh::page::TouchScrollSource {
public:
    MHLayerTree(CALayer* documentPlane, CALayer* fixedPlane, CGColorSpaceRef colorSpace);
    ~MHLayerTree();

    MHLayerTree(const MHLayerTree&) = delete;
    MHLayerTree& operator=(const MHLayerTree&) = delete;

    void clear();
    void update(const mh::app::PageState& state, bool incremental, float scale, int tileSize);
    void setPageScale(float pageScale, float scale);
    void collectMissing(const mh::paint::Rect& visible, float margin, mh::Vector<mh::app::TileCoordinate>& missing) const;
    void evict(const mh::paint::Rect& visible, float margin);
    bool addTile(mh::app::TileImage& tile);
    bool isPending() const { return m_pending; }
    void present();
    void setViewportScroll(float x, float y);
    void setRevealedHeight(float height);
    bool setScrollOffset(mh::u64 scroller, float x, float y);
    void finishScroll(mh::u64 scroller, mh::u32 pan);
    mh::page::TouchDecision decidePan(const mh::page::TouchQuery& query) const;
    bool holdsX() const { return m_touchMap && m_touchMap->holdsX; }
    bool holdsY() const { return m_touchMap && m_touchMap->holdsY; }

private:
    bool scrollPosition(mh::u64 scroller, float& x, float& y) const override;

    struct Tile {
        int column;
        int row;
        mh::paint::PixelRect area;
        CALayer* layer;
    };

    struct Node {
        mh::u32 id { 0 };
        mh::paint::SceneLayerKind kind { mh::paint::SceneLayerKind::Plane };
        CALayer* layer { nil };
        mh::Vector<Tile> tiles;
        mh::paint::Rect clip {};
        mh::paint::Radii radii {};
        mh::PlaneTransform transform;
        float opacity { 1 };
        mh::PlaneTransform motion;
        mh::Ref<mh::paint::SurfaceAnimation> animation;
        mh::paint::ScrollBinding binding;
        bool attached { false };
        mh::Ref<mh::image::LiveSurface> live;
        mh::u32 backdrop { 0 };
    };

    struct ScrollOverride {
        mh::u64 scroller;
        float x;
        float y;
        mh::u32 finishedPan;
        double settlingAt;
        float directionX;
        float directionY;
    };

    struct Placement {
        mh::u32 id;
        mh::u32 parent;
        bool operator==(const Placement&) const = default;
    };

    template <class Visit> void visitTiles(const mh::paint::ScenePlane& plane, const mh::paint::Rect& visible, float margin, Visit visit) const;
    Node* node(mh::u32 id);
    const Node* node(mh::u32 id) const;
    const ScrollOverride* scrollOverride(mh::u64 scroller) const;
    mh::PlaneTransform placedTransform(const mh::PlaneTransform& transform, const mh::paint::ScrollBinding& binding) const;
    void placeBound(mh::u64 port);
    bool visibleWindow(const mh::paint::ScenePlane& plane, const mh::paint::Rect& visible, float margin, mh::paint::Rect& window) const;
    void settleScrolls();
    void retire(Tile& tile);
    void discard(Node& node);
    void applyMotion(Node& node, const mh::paint::SceneLayer& source);
    void applyGeometry(Node& node, const mh::paint::SceneLayer& source, bool grouped);

    CALayer* m_documentRoot;
    CALayer* m_fixedRoot;
    CGColorSpaceRef m_colorSpace;
    mh::Ref<mh::paint::Scene> m_scene;
    mh::Ref<mh::page::TouchMap> m_touchMap;
    mh::Ref<mh::page::TouchMap> m_nextTouchMap;
    mh::Vector<Node> m_nodes;
    mh::Vector<CALayer*> m_stale;
    mh::Vector<Placement> m_placements;
    mh::Vector<ScrollOverride> m_scrolls;
    mh::PlanePoint m_viewportScroll { 0, 0 };
    bool m_viewportKnown { false };
    float m_revealedHeight { 0 };
    mh::u32 m_finishedPan { 0 };
    float m_scale { 1 };
    int m_tileSize { 256 };
    bool m_pending { false };
};
