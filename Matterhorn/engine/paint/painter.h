#pragma once

#include "layout/inline_content.h"
#include "layout/layout_context.h"
#include "paint/box_background.h"
#include "paint/display_list.h"
#include "paint/paint_order.h"
#include "paint/text_selection.h"
#include "paint/svg.h"

namespace mh::layout { struct StickyAxis; }

namespace mh::style { class StyleResolver; struct VisualTimeline; struct VisualMotion; enum class VisualPart : u8; }
namespace mh::layout { struct SpatialContext; }

namespace mh::paint {

using style::ComputedStyle;

u64 scrollerIdentity(const dom::Element* element);
StickyRange stickyRange(const layout::StickyAxis& axis);

struct MotionPoint {
    float time { 0 };
    float opacity { 1 };
    PlaneTransform transform;
    bool sampled { false };
    bool settled { false };
};

class PaintCache {
public:
    bool isEmpty() const { return !m_valid || m_records.isEmpty(); }
    void clear()
    {
        m_valid = false;
        m_rebuilt = false;
        m_svgMutation = false;
        m_svgDependencies.clear();
    }
    class Rebuild {
    public:
        void capture(PaintCache& cache, layout::Box* root);
        void restore(PaintCache& cache, layout::Box* root);

    private:
        struct Node {
            usize start;
            usize decorations;
            usize end;
            u32 limit;
            u32 content;
            u32 decoration;
        };
        void visit(PaintCache& cache, layout::Box* root, bool restoring);
        Vector<Node, Pool::Raster> m_nodes;
        HashMap<dom::Node*, u32, DefaultHash<dom::Node*>, Pool::Raster> m_roots;
        Vector<u8, Pool::Raster> m_inputs;
        Vector<style::StyleRef, Pool::Raster> m_styles;
        Vector<Ref<text::Font>, Pool::Raster> m_fonts;
    };

    bool animatesIndependently(const dom::Element* element) const;
    bool delegatesAnimation(const dom::Element* element) const;
    void noteSvgMutation() { m_svgMutation = true; }
    bool invalidateSvg(const style::StyleResolver& resolver);
    SvgCache svg;
    BoxImageCache boxImages;

private:
    friend class Painter;

    enum class Part : u8 { Context, Decorations, Inline, Layer };
    struct Record {
        layout::FlowBox* box;
        float x;
        float y;
        usize start;
        usize end;
        u32 next;
        Part part;
    };
    Vector<Record, Pool::Raster> m_records;
    PaintLists m_viewportOrder;
    struct Motion {
        Ref<SurfaceAnimation> animation;
        Vector<MotionPoint, Pool::Raster> shape;
        Vector<MotionPoint, Pool::Raster> shift;
        PlaneRect reference {};
        PlaneTransform outer;
        u32 pass { 0 };
        bool unsupported { false };
        bool delegated { false };
    };
    HashMap<u64, Motion, DefaultHash<u64>, Pool::Raster> m_motions;
    u32 m_motionPass { 0 };
    u64 m_motionTime { 0 };
    HashMap<layout::Box*, SvgDependencies, DefaultHash<layout::Box*>, Pool::Raster> m_svgDependencies;
    u32 m_orderRevision { 0 };
    bool m_valid { false };
    bool m_svgMutation { false };
    const dom::Node* m_canvasSource { nullptr };
    bool m_rebuilt { false };
    const dom::Element* m_editor { nullptr };
    u64 m_nextReport { 0 };
    u64 m_nextRebuildReport { 0 };
};

class Painter {
public:
    Painter(DisplayList& list, layout::LayoutContext& context, style::StyleResolver& resolver, float scrollX = 0, float scrollY = 0, float deviceScale = 1, const dom::Element* nativeEditor = nullptr, bool dynamicFixed = false, const TextSelection& selection = {});

    void paint(layout::Box& viewport, PaintCache* cache = nullptr, const DisplayList* previous = nullptr);
    u32 canvasColor() const { return m_canvasColor; }

private:
    template <class Draw> void paintPart(layout::Box& box, float x, float y, PaintCache::Part part, Draw draw);
    struct DepthClip {
        const DepthClip* parent;
        PlaneTransform transform;
        Rect rect;
        Radii radii;
    };
    void paintStackingContext(layout::Box& box, float x, float y, bool inDepthGroup = false, const DepthClip* depthClips = nullptr);
    bool detachSticky(const layout::Box& box, bool inDepthGroup, StickySurface& sticky, float& scrollX, float& scrollY);
    void paintContextContents(layout::Box& box, float x, float y, bool inDepthGroup, const DepthClip* depthClips, bool layerContent);
    void paintContextBody(layout::Box& box, float x, float y, bool hiddenBack, bool preserve, bool flat, DepthClip& ownClip, PaintLists& lists);
    bool sampleMotion(layout::Box& box, PaintCache::Motion& motion, const style::VisualTimeline& timeline, style::VisualPart part, bool local);
    void animateSurface(layout::Box& box, const style::VisualMotion& visualMotion, const PlaneTransform& transform, float opacity, bool local);
    void pushDepthClips(const DepthClip* clips);
    void popDepthClips(const DepthClip* clips);
    void paintCollapsedBorders(const layout::TableBox& table, float x, float y);
    BoxFrame frameFor(const layout::Box& box, float x, float y) const;
    BoxImageSources imageSources(BoxImageCache& transient);
    void paintBoxDecorations(layout::Box& box, float x, float y);
    void paintReplaced(layout::Box& box, const Rect& borderBox);
    bool paintFormControl(layout::Box& box, const Rect& borderBox);
    void paintBorder(const ComputedStyle& style, const Rect& rect, const Radii& radii, const layout::BoxStrut& widths, bool startEdge, bool endEdge);
    void paintInlineContent(layout::BlockBox& block, float x, float y);
    void paintText(layout::BlockBox& block, const layout::FragmentItem& fragment, float x, float y, bool selectedPass = false, u32 selectedColor = 0);

    DisplayList& m_list;
    PaintCache* m_cache { nullptr };
    PaintCache* m_documentCache { nullptr };
    const DisplayList* m_previous { nullptr };
    Vector<PaintCache::Record, Pool::Raster> m_previousRecords;
    usize m_reusedBytes { 0 };
    u32 m_reusedParts { 0 };
    u32 m_reusedLayers { 0 };
    style::StyleResolver& m_resolver;
    layout::LayoutContext& m_context;
    float m_scrollX;
    float m_deviceScale;
    float m_scrollY;
    const dom::Element* m_nativeEditor;
    bool m_dynamicFixed;
    SelectedText m_selectedText;
    bool m_inFixedContext { false };
    bool m_inFixedScroller { false };
    PlaneTransform m_worldTransform;
    const layout::SpatialContext* m_spatialContext { nullptr };
    layout::Box* m_canvasSource { nullptr };
    u32 m_canvasColor { 0xffffffffu };
};

}
