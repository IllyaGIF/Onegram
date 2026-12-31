#pragma once

#include "base/arena.h"
#include "base/hash_map.h"
#include "layout/box.h"
#include "layout/replaced_content.h"
#include "style/value_converter.h"
#include "text/shaper.h"

namespace mh::layout {

void describeFont(const ComputedStyle& style, text::FontDescription& description);
void describeFont(const style::StyleFontData& font, text::FontDescription& description);

struct LineStorage;
void releaseLineStorage(LineStorage* storage);

struct OutOfFlowBox {
    Box* box;
    Box* containingBlock;
};

class LayoutContext final : public style::FontUnitSource {
public:
    explicit LayoutContext(text::FontContext& fonts);
    ~LayoutContext();

    LayoutContext(const LayoutContext&) = delete;
    LayoutContext& operator=(const LayoutContext&) = delete;

    text::FontContext& fontContext() { return m_fonts; }
    text::Shaper& shaper() { return m_shaper; }
    Arena& scratch() { return m_scratch; }
    bool fontUnits(const style::StyleFontData& font, style::FontUnits& units) override;
    u32 fontUnitGeneration() const override { return m_selector ? m_selector->generation() : 0; }
    text::FontCascade& fontsFor(const ComputedStyle& style);
    text::Font* primaryFont(const ComputedStyle& style) { return fontsFor(style).primaryFont(); }
    void setSelector(text::FontSelector* selector) { m_selector = selector; }
    void setReplacedContent(const ReplacedContent* content) { m_replaced = content; }
    const ReplacedContent* replacedContent() const { return m_replaced; }
    void setViewport(LayoutUnit width, LayoutUnit height);
    LayoutUnit viewportWidth() const { return m_viewportWidth; }
    LayoutUnit viewportHeight() const { return m_viewportHeight; }
    void setRevealedHeight(LayoutUnit height) { m_revealedHeight = height; }
    LayoutUnit revealedHeight() const { return m_revealedHeight; }
    void releaseCaches();

    Vector<OutOfFlowBox, Pool::Layout> outOfFlow;
    HashMap<Box*, LayoutRect, DefaultHash<Box*>, Pool::Layout> gridContainingBlocks;
    const Box* measuredContent { nullptr };
    LineStorage* lineStorage { nullptr };
    u32 pass { 1 };
    u32 paintOrderRevision { 0 };
    u32 reusedSubtrees { 0 };
    u32 measuredSubtrees { 0 };

private:
    text::FontContext& m_fonts;
    text::Shaper& m_shaper;
    text::FontSelector* m_selector { nullptr };
    const ReplacedContent* m_replaced { nullptr };
    Arena m_scratch;
    HashMap<void*, Ref<text::FontCascade>, DefaultHash<void*>, Pool::Layout> m_cascades;
    LayoutUnit m_viewportWidth;
    LayoutUnit m_viewportHeight;
    LayoutUnit m_revealedHeight;
};

}
