#pragma once

#include "base/hash_map.h"
#include "base/spatial_transform.h"

#include "dom/document.h"
#include "dom/node_release.h"
#include "layout/algorithms.h"
#include "style/style_resolver.h"

namespace mh::layout {

struct BoxGeometry {
    LayoutUnit x;
    LayoutUnit y;
    LayoutUnit width;
    LayoutUnit height;
};

struct SpatialContext {
    const Box* box;
    SpatialTransform transform;
    bool fixed;
    const Box* localOrigin { nullptr };

    SpatialTransform viewportTransform(float scrollX, float scrollY) const
    {
        return fixed ? SpatialTransform::translation(scrollX, scrollY) * transform : transform;
    }
};

struct StickyAxis {
    LayoutUnit start;
    LayoutUnit end;
    LayoutUnit minimum;
    LayoutUnit maximum;
    bool hasStart { false };
    bool hasEnd { false };

    LayoutUnit offset(LayoutUnit scroll) const;
};

struct StickyConstraint {
    const Box* port { nullptr };
    StickyAxis horizontal;
    StickyAxis vertical;
};

class LayoutEngine {
public:
    explicit LayoutEngine(text::FontContext& fonts);
    ~LayoutEngine();

    LayoutEngine(const LayoutEngine&) = delete;
    LayoutEngine& operator=(const LayoutEngine&) = delete;

    void build(dom::Document& document, style::StyleResolver& resolver);
    void layout(LayoutUnit width, LayoutUnit height);
    bool restyle(const style::StyleResolver::RestyledElements& restyled, const style::StyleResolver::GeneratedRestyles& generated);
    void setRevealedHeight(LayoutUnit height);
    void adoptStyles(dom::Document& document, const style::StyleResolver::RestyledElements& restyled);
    void clear();

    Box* root() const { return m_root; }
    LayoutUnit contentWidth() const { return m_contentWidth; }
    LayoutUnit contentHeight() const { return m_contentHeight; }
    LayoutContext& context() { return m_context; }
    bool hasFixedContent() const { return m_fixedBoxes > 0; }
    void invalidateElementPaint(const dom::ElementData* owner);
    void invalidateDecoratedText(const dom::ElementData* owner);
    bool usesNodes(const dom::DetachedTree& tree) const;
    bool hasStickyContent() const { return m_stickyBoxes > 0; }
    void invalidateStickyPaint();
    static bool absoluteGeometry(const Box& box, BoxGeometry& geometry, float scrollX = 0, float scrollY = 0);
    static PlaneTransform absoluteTransform(const Box& box, float scrollX = 0, float scrollY = 0);
    static SpatialContext spatialContext(const Box& box, float scrollX, float scrollY, const SpatialContext* ancestor);
    static SpatialTransform absoluteSpatialTransform(const Box& box, float scrollX, float scrollY, bool viewportTranslation = true);
    bool updateFieldText(dom::Element* element);
    bool fieldCaret(dom::Element* element, u32 offset, LayoutUnit& top, LayoutUnit& bottom) const;
    void scrollExtent(const Box& box, LayoutUnit& width, LayoutUnit& height);
    void scrollRange(const Box& box, LayoutUnit& x, LayoutUnit& y);
    static void scrollOffset(const Box& box, float& x, float& y);
    static void stickyOffset(const Box& box, float scrollX, float scrollY, LayoutUnit& x, LayoutUnit& y);
    static bool stickyConstraint(const Box& box, float scrollX, float scrollY, StickyConstraint& constraint);
    static void inlineStickyOffset(const Box* box, float scrollX, float scrollY, LayoutUnit& x, LayoutUnit& y);

private:
    struct ScrollLimits {
        LayoutUnit x;
        LayoutUnit y;
    };

    void reset();
    void linkStyleOwners();
    void unlinkStyleOwner(Box& box);
    void discardTree(Box* root);
    void layoutTree(LayoutUnit width, LayoutUnit height);
    void measureContent();
    ScrollLimits measureScroll(const Box& box);

    LayoutContext m_context;
    Box* m_root { nullptr };
    HashMap<const dom::ElementData*, Box*, DefaultHash<const dom::ElementData*>, Pool::Layout> m_styleBoxes;
    LayoutUnit m_contentWidth;
    LayoutUnit m_contentHeight;
    HashMap<const Box*, ScrollLimits, DefaultHash<const Box*>, Pool::Layout> m_scrollLimits;
    u64 m_nextSubtreeReport { 0 };
    u32 m_reusedBoxes { 0 };
    bool m_retainedBoxes { false };
    bool m_hadTopLayer { false };
    bool m_countersVisible { true };
    u32 m_fixedBoxes { 0 };
    u32 m_stickyBoxes { 0 };
    bool m_hasSizeContainers { false };
};

}
