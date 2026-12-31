#pragma once

#include "dom/node_release.h"
#include "layout/inline_content.h"
#include "layout/layout_context.h"
#include "paint/box_background.h"
#include "paint/display_list.h"
#include "paint/paint_order.h"
#include "paint/text_selection.h"
#include "paint/svg.h"

#include <string.h>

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

class PaintFingerprint {
public:
    bool operator==(const PaintFingerprint&) const = default;

    template <typename T> MH_ALWAYS_INLINE void add(const T& value)
    {
        u32 words[(sizeof(T) + sizeof(u32) - 1) / sizeof(u32)] {};
        memcpy(words, &value, sizeof(T));
        for (const u32 word : words)
            mix(word);
    }

    template <typename T> void addArray(const T* data, usize count)
    {
        add(count);
        const auto* bytes = reinterpret_cast<const u8*>(data);
        usize remaining = count * sizeof(T);
        for (; remaining >= sizeof(u32); remaining -= sizeof(u32), bytes += sizeof(u32)) {
            u32 word;
            memcpy(&word, bytes, sizeof(word));
            mix(word);
        }
        if (remaining) {
            u32 word = 0;
            memcpy(&word, bytes, remaining);
            mix(word);
        }
    }

private:
    MH_ALWAYS_INLINE void mix(u32 word)
    {
        m_first = (m_first ^ word) * 0x9e3779b1u;
        m_first ^= m_first >> 15;
        m_second = ((m_second << 13 | m_second >> 19) + word) * 0x85ebca77u;
    }

    u32 m_first { 0x243f6a88 };
    u32 m_second { 0x85a308d3 };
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
        m_replaced.clear();
    }
    void styleImagesArrived() { m_styleImagesArrived = true; }

private:
    struct ReplacedState {
        PaintFingerprint content;
        Vector<style::StyleRef, Pool::Raster> styles;
        bool restorable { false };
    };
    static bool describeReplaced(const layout::Box& box, const layout::ReplacedContent* content, PaintFingerprint& state, Vector<style::StyleRef, Pool::Raster>* styles);

public:
    class Rebuild {
    public:
        void capture(PaintCache& cache, layout::Box* root);
        void restore(PaintCache& cache, layout::Box* root, const layout::ReplacedContent* content);
        void forgetNodes(const dom::DetachedTree& tree);

    private:
        struct Node {
            PaintFingerprint decorations;
            PaintFingerprint complete;
            u32 limit;
            u32 content;
            u32 decoration;
            u32 scrollerPainting;
        };
        void visit(PaintCache& cache, layout::Box* root, const layout::ReplacedContent* content, bool restoring);
        Vector<Node, Pool::Raster> m_nodes;
        HashMap<dom::Node*, u32, DefaultHash<dom::Node*>, Pool::Raster> m_roots;
        Vector<style::StyleRef, Pool::Raster> m_styles;
        Vector<Ref<text::Font>, Pool::Raster> m_fonts;
        HashMap<dom::Node*, SvgDependencies, DefaultHash<dom::Node*>, Pool::Raster> m_svgDependencies;
        HashMap<dom::Node*, ReplacedState, DefaultHash<dom::Node*>, Pool::Raster> m_replaced;
    };

    bool animatesIndependently(const dom::Element* element) const;
    bool delegatesAnimation(const dom::Element* element) const;
    void noteSvgMutation() { m_svgMutation = true; }
    bool invalidateSvg(const style::StyleResolver& resolver);
    void forgetNodes(const dom::DetachedTree& tree);
    SvgCache svg;
    BoxImageCache boxImages;

private:
    friend class Painter;

    enum class Part : u8 { Context, Decorations, Inline, Layer };
    struct Record {
        layout::PaintRecordBox* box;
        float x;
        float y;
        usize start;
        usize end;
        u32 next;
        Part part;
        bool awaitsImages;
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
    HashMap<layout::Box*, ReplacedState, DefaultHash<layout::Box*>, Pool::Raster> m_replaced;
    u32 m_orderRevision { 0 };
    bool m_valid { false };
    bool m_svgMutation { false };
    u32 m_matchingVersion { 0 };
    bool m_styleImagesArrived { false };
    float m_deviceScale { 0 };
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
    u32 canvasBackground() const { return m_canvasBackground; }

private:
    template <class Draw> void paintPart(layout::Box& box, float x, float y, PaintCache::Part part, Draw draw);
    struct DepthClip {
        const DepthClip* parent;
        PlaneTransform transform;
        Rect rect;
        Radii radii;
    };
    struct EntryClips {
        i32 clip { -1 };
        u32 count { 0 };
        float scrollX { 0 };
        float scrollY { 0 };
    };
    void enterClips(const PaintClips& clips, i32 index, EntryClips& entered);
    void paintDepthEntry(const PaintEntry& entry, const PaintClips& clips, const PlaneTransform& transform, const DepthClip* depthClips);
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
    BoxFrame snappedFrame(const layout::Box& box, float x, float y) const;
    Rect snapped(const Rect& rect) const;
    float snappedBorder(float width) const;
    BoxEdges snappedBorders(const BoxEdges& border) const;
    BoxImageSources imageSources(BoxImageCache& transient);
    void paintBoxDecorations(layout::Box& box, float x, float y);
    void paintReplaced(layout::Box& box, const Rect& borderBox);
    bool paintFormControl(layout::Box& box, const Rect& borderBox);
    struct BorderStroke {
        float widths[4];
        u32 colors[4];
        style::Keyword styles[4];
    };
    enum class TextPass : u8 { Content, Selected, Silhouette };
    struct TextPaint {
        TextPass pass;
        u32 color;
    };
    void paintBorder(const ComputedStyle& style, const BoxFrame& frame);
    void strokeFrame(const Rect& rect, const Radii& radii, const BorderStroke& stroke);
    void strokePattern(const PolygonPoint* points, u32 count, float thickness, u32 color, bool dotted, bool closed);
    void paintOutline(const ComputedStyle& style, const Rect& rect, const Radii& radii);
    void paintBoxOutline(const layout::Box& box, float x, float y);
    template <class PaintText> void paintFrameDecorations(const ComputedStyle& style, const BoxFrame& frame, bool collapsed, PaintText paintText);
    void paintInlineDecorations(layout::BlockBox& block, const layout::FragmentItem& fragment, float x, float y);
    void paintTextSilhouette(layout::Box& box, float x, float y);
    const layout::Box* decoratedBox(const layout::BlockBox& block, const layout::Box* box);
    static float decorationBaseline(const layout::InlineContent& content, const layout::FragmentItem& fragment, const layout::Box& owner);
    void paintDecorationLines(const layout::BlockBox& block, const layout::Box& owner, float start, float baseline, float length, const u32* silhouette);
    void strokeWave(float start, float middle, float length, float thickness, u32 color);
    void paintTextShadows(layout::BlockBox& block, const layout::FragmentItem& fragment, float x, float y);
    void paintInlineContent(layout::BlockBox& block, float x, float y, const layout::Box* layer = nullptr);
    void paintEntry(const PaintEntry& entry, float scrollX, float scrollY);
    void paintText(layout::BlockBox& block, const layout::FragmentItem& fragment, float x, float y, const TextPaint& paint);

    DisplayList& m_list;
    PaintCache* m_cache { nullptr };
    PaintCache* m_documentCache { nullptr };
    const DisplayList* m_previous { nullptr };
    Vector<PaintCache::Record, Pool::Raster> m_previousRecords;
    usize m_reusedBytes { 0 };
    u32 m_reusedParts { 0 };
    u32 m_reusedLayers { 0 };
    u32 m_awaitedImages { 0 };
    bool m_styleImagesArrived { false };
    style::StyleResolver& m_resolver;
    layout::LayoutContext& m_context;
    float m_scrollX;
    float m_deviceScale;
    float m_scrollY;
    const dom::Element* m_nativeEditor;
    bool m_dynamicFixed;
    SelectedText m_selectedText;
    bool m_marksFoundText { false };
    bool m_inFixedContext { false };
    bool m_inFixedScroller { false };
    PlaneTransform m_worldTransform;
    const layout::SpatialContext* m_spatialContext { nullptr };
    layout::Box* m_canvasSource { nullptr };
    const layout::Box* m_decorationBlock { nullptr };
    const layout::Box* m_decorationOwner { nullptr };
    u32 m_canvasColor { 0xffffffffu };
    u32 m_canvasBackground { 0 };
};

}
