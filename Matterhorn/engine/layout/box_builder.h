#pragma once

#include "dom/document.h"
#include "layout/box.h"
#include "layout/replaced_content.h"
#include "style/style_resolver.h"

namespace mh::layout {

class BoxBuilder {
public:
    BoxBuilder(style::StyleResolver& resolver, const ReplacedContent* replaced);

    Box* build(dom::Document& document, bool reuseBoxes);
    u32 reusedBoxes() const { return m_reusedBoxes; }
    StyleRef anonymousStyle(const ComputedStyle& parent, Keyword display);

private:
    struct Counter {
        u32 hash;
        StringView name;
        i32 value;
        u32 depth;
        bool reversed;
    };

    void buildChildren(dom::Node* node, Box* parent, const ComputedStyle& parentStyle);
    void buildElement(dom::Element* element, Box* parent);
    Box* takeUnchangedBox(dom::Element* element, const dom::ElementData& data, const Box& parent);
    void buildText(dom::Node* node, Box* parent, const ComputedStyle& parentStyle);
    Box* createElementBox(dom::Element* element, StyleRef style);
    void addPseudo(dom::Element* element, const ComputedStyle& style, css::PseudoElement pseudo, Box* parent);
    void addMarker(dom::Element* element, const ComputedStyle& style, Box* parent);
    void addContent(dom::Element* element, const style::Value& content, Box* parent, const ComputedStyle& style);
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
    dom::Node* viewportOverflowSource(dom::Element* root) const;

    style::StyleResolver& m_resolver;
    const ReplacedContent* m_replaced;
    dom::Element* m_buildingTopLayer { nullptr };
    dom::Node* m_overflowSource { nullptr };
    Vector<Counter, Pool::Layout> m_counters;
    i32 m_quoteDepth { 0 };
    u32 m_depth { 0 };
    u32 m_counterUses { 0 };
    u32 m_layoutEpoch { 0 };
    u32 m_reusedBoxes { 0 };
    bool m_reuseBoxes { false };
};

inline constexpr u32 kMaxBoxDepth = 512;

}
