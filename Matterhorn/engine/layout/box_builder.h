#pragma once

#include "dom/document.h"
#include "layout/box.h"
#include "layout/layout_context.h"
#include "layout/replaced_content.h"
#include "style/style_resolver.h"

namespace mh::layout {

dom::Element* viewportOverflowSource(dom::Element* root);

class BoxBuilder {
public:
    BoxBuilder(style::StyleResolver& resolver, LayoutContext& context);

    Box* build(dom::Document& document, bool reuseBoxes);
    u32 reusedBoxes() const { return m_reusedBoxes; }
    bool readsCounters() const { return m_counterReads > 0; }
    bool reusedStaleCounters() const { return m_reusedCounterWriters > 0 && !m_countersVisible && m_counterReads > 0; }
    void setCountersVisible(bool visible) { m_countersVisible = visible; }
    StyleRef anonymousStyle(const ComputedStyle& parent, Keyword display);
    StyleRef anonymousBlockStyle(const ComputedStyle& parent);

private:
    struct Counter {
        u32 hash;
        StringView name;
        i32 value;
        u32 depth;
        bool reversed;
    };

    void buildContents(dom::Element* element, Box* parent, const ComputedStyle& style);
    void buildDetails(dom::Element* element, Box* parent, const ComputedStyle& style);
    void buildChildren(dom::Node* node, Box* parent, const ComputedStyle& parentStyle, const dom::Node* placed = nullptr);
    void buildElement(dom::Element* element, Box* parent);
    bool insideChangedShadowTree(dom::Element* element) const;
    Box* takeUnchangedBox(dom::Element* element, const dom::ElementData& data, const Box& parent);
    void buildText(dom::Node* node, Box* parent, const ComputedStyle& parentStyle);
    Box* createElementBox(dom::Element* element, StyleRef style);
    void addFieldText(dom::Element* element, const ComputedStyle& style, Box* parent);
    void addFileSelector(dom::Element* element, const ComputedStyle& style, Box* parent);
    void addPseudo(dom::Element* element, const ComputedStyle& style, css::PseudoElement pseudo, Box* parent);
    void addMarker(dom::Element* element, const ComputedStyle& style, Box* parent);
    void addContent(dom::Element* element, const style::TreeRef& tree, Box* parent, const ComputedStyle& style);
    void appendImage(Box* parent, const ComputedStyle& style, const GeneratedImage& image, const style::TreeRef& tree, u32 index, bool marker);
    void appendText(Box* parent, const ComputedStyle& style, StringView text);
    void applyCounters(dom::Element* element, const ComputedStyle& style, bool listItem);
    Counter* findCounter(StringView name);
    Counter& instantiate(StringView name, i32 value, bool reversed);
    i32 counterValue(StringView name);
    usize formatCounters(StringView name, StringView separator, Keyword style, char* output, usize capacity);
    void popCounters();
    void fixup(Box* box);
    void fixupBlockChildren(Box* box);
    void fixupTableChildren(Box* box);
    void wrapTableItems(Box* box);
    void fixupFlexChildren(Box* box);
    bool isCollapsibleWhitespace(const Box* box) const;
    void setFlags(Box* box, const ComputedStyle& style);

    style::StyleResolver& m_resolver;
    const ReplacedContent* m_replaced;
    LayoutContext& m_context;
    dom::Element* m_buildingTopLayer { nullptr };
    dom::Node* m_overflowSource { nullptr };
    Vector<Counter, Pool::Layout> m_counters;
    i32 m_quoteDepth { 0 };
    u32 m_depth { 0 };
    u32 m_counterWrites { 0 };
    u32 m_counterReads { 0 };
    u32 m_reusedCounterWriters { 0 };
    bool m_countersVisible { false };
    Vector<dom::Node*, Pool::Layout> m_changedShadowTrees;
    HashMap<const ComputedStyle*, StyleRef, DefaultHash<const ComputedStyle*>, Pool::Layout> m_anonymousBlocks;
    u32 m_layoutEpoch { 0 };
    u32 m_reusedBoxes { 0 };
    bool m_reuseBoxes { false };
};

inline constexpr u32 kMaxBoxDepth = 512;

}
