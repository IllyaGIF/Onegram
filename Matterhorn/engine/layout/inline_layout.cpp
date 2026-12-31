#include "layout/algorithms.h"
#include "base/memory.h"
#include "base/utf8.h"
#include "layout/box_model.h"
#include "layout/inline_items.h"
#include "layout/writing_axes.h"
#include "text/bidi.h"
#include "text/line_break.h"
#include "text/segmentation.h"
#include "text/utf16.h"

#include <math.h>

namespace mh::layout {

namespace {

using css::ValueKind;
using style::Value;

struct LinePiece {
    u32 item;
    u32 start;
    u32 end;
    LayoutUnit width;
    LayoutUnit x;
    LayoutUnit expansion;
    u8 level;
    bool edge;
};

struct PieceExtent {
    u32 start;
    u32 end;
    bool hidden;
};

struct LineSpace {
    LayoutUnit left;
    LayoutUnit right;
    LayoutUnit top;

    LayoutUnit available() const { return right - left; }
};

struct BoxState {
    u32 piece;
    LayoutUnit baseline;
    LayoutUnit top;
    LayoutUnit bottom;
    LayoutUnit ascent;
    LayoutUnit descent;
    Keyword align;
    u32 parent;
    bool counts;
};

struct AtomicState {
    u32 piece;
    LayoutUnit top;
    LayoutUnit bottom;
    Keyword align;
    u32 parent;
};

struct LineState {
    Vector<LinePiece, Pool::Layout>& pieces;
    LayoutUnit width;
    bool forcedBreak;
    bool hasContent;
    bool blockInInline;
    bool last;
};

struct BreakPoint {
    bool valid;
    u32 pieceCount;
    u32 lastPieceEnd;
    LayoutUnit lastPieceWidth;
    u32 itemIndex;
    u32 offset;
    LayoutUnit width;
    bool hasContent;
};

BoxStrut lineEdges(BoxStrut physical, Keyword mode)
{
    if (mode == Keyword::HorizontalTb || mode == Keyword::Invalid)
        return physical;
    if (mode == Keyword::SidewaysLr)
        return { physical.left, physical.top, physical.right, physical.bottom };
    const bool reverse = mode == Keyword::VerticalRl || mode == Keyword::SidewaysRl;
    return { reverse ? physical.right : physical.left, physical.bottom,
        reverse ? physical.left : physical.right, physical.top };
}

LayoutUnit startEdge(const Box& box, Keyword mode)
{
    const auto margin = lineEdges(box.margin, mode);
    const auto border = lineEdges(box.border, mode);
    const auto padding = lineEdges(box.padding, mode);
    const bool rtl = box.has(kBoxRtl);
    return rtl ? margin.right + border.right + padding.right : margin.left + border.left + padding.left;
}

LayoutUnit endEdge(const Box& box, Keyword mode)
{
    const auto margin = lineEdges(box.margin, mode);
    const auto border = lineEdges(box.border, mode);
    const auto padding = lineEdges(box.padding, mode);
    const bool rtl = box.has(kBoxRtl);
    return rtl ? margin.left + border.left + padding.left : margin.right + border.right + padding.right;
}

bool overflowWrapAnywhere(const ComputedStyle& style)
{
    Keyword wrap = style.text().overflowWrap;
    return wrap == Keyword::Anywhere || wrap == Keyword::BreakWord || style.text().wordBreak == Keyword::BreakWord;
}

MH_ALWAYS_INLINE bool isSpaceUnit(u16 unit)
{
    return unit == ' ' || unit == '\t' || unit == 0x3000;
}

bool isBreakOpportunity(const InlineContent& content, const InlineItem& item)
{
    return item.type == InlineItemType::Control && content.text[item.start] == kZeroWidthSpace && content.breaks[item.end] == text::kLineBreakAllowed;
}

bool spaceHangs(const InlineContent& content, const InlineItem& item, u32 offset)
{
    u16 unit = content.text[offset];
    if (!isSpaceUnit(unit))
        return false;
    if (item.flags & kItemBreakSpaces)
        return false;
    if ((item.flags & kItemPreserveSpaces) && (item.flags & kItemNoWrap))
        return false;
    return true;
}

LayoutUnit textIndent(const ComputedStyle& style, LayoutUnit contentWidth, bool& eachLine, bool& hanging)
{
    eachLine = false;
    hanging = false;
    const Value* value = style.text().textIndent.get();
    if (!value)
        return LayoutUnit();
    const Value* items = value->kind == ValueKind::List ? value->items() : value;
    u32 count = value->kind == ValueKind::List ? value->count : 1;
    LayoutUnit indent;
    for (u32 index = 0; index < count; ++index) {
        const Value& item = items[index];
        if (item.isKeyword(Keyword::EachLine))
            eachLine = true;
        else if (item.isKeyword(Keyword::Hanging))
            hanging = true;
        else if (item.kind == ValueKind::Dimension)
            indent = item.unit == css::Unit::Percent ? LayoutUnit::fromFloatTruncated(contentWidth.toFloat() * item.number / 100) : LayoutUnit::fromFloatTruncated(item.number);
    }
    return indent;
}

struct FontBox {
    LayoutUnit ascent;
    LayoutUnit descent;
    LayoutUnit lineHeight;
    LayoutUnit xHeight;
    float fontSize;
};

FontBox fontBox(LayoutContext& context, const ComputedStyle& style)
{
    FontBox result {};
    result.fontSize = style.fontSize();
    text::Font* font = context.primaryFont(style);
    i32 spacing = 0;
    if (font) {
        const text::FontMetrics& metrics = font->metrics();
        result.ascent = LayoutUnit(metrics.roundedAscent);
        result.descent = LayoutUnit(metrics.roundedDescent);
        result.xHeight = LayoutUnit::fromFloat(metrics.xHeight);
        spacing = metrics.lineSpacing;
    }
    result.lineHeight = lineHeightOf(style, spacing);
    return result;
}

const Value* overflowMarker(const BlockBox& block)
{
    const Box* owner = &block;
    if (block.has(kBoxAnonymous) && block.parent && block.parent->kind == BoxKind::Block)
        owner = block.parent;
    if (!owner->has(kBoxClipsOverflow))
        return nullptr;
    const Value* marker = owner->computed().box().textOverflow.get();
    return marker && (marker->isKeyword(Keyword::Ellipsis) || marker->kind == ValueKind::String) ? marker : nullptr;
}

}

struct LineStorage {
    LineStorage* next { nullptr };
    Vector<LinePiece, Pool::Layout> pieces;
    Vector<u32, Pool::Layout> openStack;
    Vector<u32, Pool::Layout> lineStartStack;
    Vector<u32, Pool::Layout> pendingFloats;
    Vector<u32, Pool::Layout> uncommitted;
    Vector<u8, Pool::Layout> atomicDone;
    Vector<BoxState, Pool::Layout> boxes;
    Vector<u32, Pool::Layout> stack;
    Vector<AtomicState, Pool::Layout> atomics;
    Vector<u32, Pool::Layout> pieceBox;
    Vector<FontBox, Pool::Layout> fonts;
};

void releaseLineStorage(LineStorage* storage)
{
    while (storage) {
        LineStorage* next = storage->next;
        destroyAt(storage);
        memory::deallocate(Pool::Layout, storage, sizeof(LineStorage));
        storage = next;
    }
}

namespace {

LineStorage& takeLineStorage(LayoutContext& context)
{
    LineStorage* storage = context.lineStorage;
    if (!storage)
        return *constructAt<LineStorage>(memory::allocate(Pool::Layout, sizeof(LineStorage)));
    context.lineStorage = storage->next;
    storage->openStack.clear();
    storage->lineStartStack.clear();
    storage->pendingFloats.clear();
    storage->uncommitted.clear();
    return *storage;
}

static bool startsContainer(const Box& block)
{
    for (const Box* sibling = block.has(kBoxAnonymous) ? block.previous : nullptr; sibling; sibling = sibling->previous) {
        if (sibling->isInFlow() && !sibling->has(kBoxOutsideMarker))
            return false;
    }
    return true;
}

class LineBuilder {
public:
    LineBuilder(BlockBox& block, LayoutContext& context, const BlockSpace& space, LayoutUnit contentLeft, LayoutUnit contentTop, LayoutUnit contentWidth)
        : m_block(block)
        , m_content(*block.inlineContent)
        , m_context(context)
        , m_mode(block.computed().text().writingMode)
        , m_space(space)
        , m_contentLeft(contentLeft)
        , m_contentTop(contentTop)
        , m_contentWidth(contentWidth)
        , m_storage(takeLineStorage(context))
    {
        m_atomicDone.resize(m_content.items.size());
        for (u8& done : m_atomicDone)
            done = 0;
        m_root = fontBox(context, block.computed());
        if (startsContainer(block))
            m_indent = textIndent(block.computed(), contentWidth, m_indentEachLine, m_indentHanging);
        m_overflowMarker = overflowMarker(block);
        m_lineClamp = space.clamp && !space.clamp->reached ? space.clamp : nullptr;
        m_ignoresEmptyInlines = !inStandardsMode(block);
    }

    ~LineBuilder()
    {
        m_storage.next = m_context.lineStorage;
        m_context.lineStorage = &m_storage;
    }

    LineBuilder(const LineBuilder&) = delete;
    LineBuilder& operator=(const LineBuilder&) = delete;

    InlineResult run();

private:
    LineSpace lineSpaceAt(LayoutUnit top, LayoutUnit height) const;
    void prepareItem(u32 index);
    void breakLine(LineState& line, LineSpace& space, bool firstLine);
    void rollback(LineState& line, const BreakPoint& point);
    void placeFloatItem(u32 index, LineState& line, LineSpace& space);
    void positionFloat(Box& box, LayoutUnit blockOffset);
    void finishLine(LineState& line, LineSpace& space, bool firstLine, bool clamped);
    void truncateLine(const LineState& line, const LineSpace& space, const u32* order, bool clamped, PieceExtent* extents, FragmentItem& ellipsis);
    void layoutBlockInInline(LineState& line);
    LayoutUnit blockPosition(const BlockResult& result) const;
    LayoutUnit clearedPosition(const Box& box) const;
    bool followsContent(const LineState& line, u32 index) const;
    bool endsUnwrapped(const LineState& line) const;
    LayoutUnit pendingMargin() const { return m_space.collapsesTop && !m_result.hasLines ? LayoutUnit() : m_strut.sum(); }
    void settleMargins();
    LayoutUnit trailingHang(const LineState& line) const;
    LayoutUnit available(const LineSpace& space) const { return minUnit(space.available(), m_balancedWidth); }
    LayoutUnit hyphenWidth(const InlineItem& item);
    void restart();
    u32 countLines(LayoutUnit width, u32 limit);
    void balanceLines();

    BlockBox& m_block;
    InlineContent& m_content;
    LayoutContext& m_context;
    Keyword m_mode;
    const BlockSpace& m_space;
    LayoutUnit m_contentLeft;
    LayoutUnit m_contentTop;
    LayoutUnit m_contentWidth;
    LayoutUnit m_cursor;
    MarginStrut m_strut;
    FontBox m_root;
    LayoutUnit m_indent;
    bool m_besideEarlierFloats { false };
    bool m_indentEachLine { false };
    bool m_indentHanging { false };
    bool m_afterForcedBreak { false };
    const Value* m_overflowMarker { nullptr };
    LineClamp* m_lineClamp { nullptr };
    bool m_ignoresEmptyInlines { false };
    LayoutUnit m_balancedWidth { LayoutUnit::max() };
    const InlineItem* m_hyphenItem { nullptr };
    LayoutUnit m_hyphenWidth;
    u32 m_itemIndex { 0 };
    u32 m_offset { 0 };
    LineStorage& m_storage;
    Vector<u32, Pool::Layout>& m_openStack { m_storage.openStack };
    Vector<u32, Pool::Layout>& m_lineStartStack { m_storage.lineStartStack };
    Vector<u32, Pool::Layout>& m_pendingFloats { m_storage.pendingFloats };
    Vector<u32, Pool::Layout>& m_uncommitted { m_storage.uncommitted };
    Vector<u8, Pool::Layout>& m_atomicDone { m_storage.atomicDone };
    u32 m_committedMark { 0 };
    LayoutUnit inlineOuterSize(const Box& box) const { return m_content.vertical ? box.marginBoxHeight() : box.marginBoxWidth(); }
    LayoutUnit blockOuterSize(const Box& box) const { return m_content.vertical ? box.marginBoxWidth() : box.marginBoxHeight(); }
    void positionAtomic(Box& box, LayoutUnit inlineOffset, LayoutUnit blockOffset);
    void recordAtomic(Box& box, const LinePiece& piece);
    InlineResult m_result {};
};

LineSpace LineBuilder::lineSpaceAt(LayoutUnit top, LayoutUnit height) const
{
    LineSpace result { m_contentLeft, m_contentLeft + m_contentWidth, top };
    if (!m_space.exclusions || m_space.exclusions->isEmpty())
        return result;
    LayoutOpportunity opportunity = m_space.exclusions->opportunity(m_space.bfcTop + top, height, m_space.bfcLeft + m_contentLeft, m_space.bfcLeft + m_contentLeft + m_contentWidth);
    result.left = opportunity.left - m_space.bfcLeft;
    result.right = opportunity.right - m_space.bfcLeft;
    return result;
}

void LineBuilder::prepareItem(u32 index)
{
    InlineItem& item = m_content.items[index];
    if (m_atomicDone[index])
        return;
    m_atomicDone[index] = 1;
    Box& box = *item.box;
    if (item.type == InlineItemType::OpenTag) {
        resolveBorderAndPadding(box, m_contentWidth);
        resolveMargins(box, m_contentWidth);
    } else if (item.type == InlineItemType::Atomic) {
        if (m_content.vertical)
            layoutAtomicInline(box, m_context, m_space.containingHeight, m_contentWidth);
        else
            layoutAtomicInline(box, m_context, m_contentWidth, m_space.containingHeight);
    }
}

void LineBuilder::rollback(LineState& line, const BreakPoint& point)
{
    line.pieces.resize(point.pieceCount);
    if (point.pieceCount) {
        LinePiece& last = line.pieces[point.pieceCount - 1];
        last.end = point.lastPieceEnd;
        last.width = point.lastPieceWidth;
    }
    line.width = point.width;
    line.hasContent = point.hasContent;
    m_itemIndex = point.itemIndex;
    m_offset = point.offset;
    m_openStack.clear();
    for (u32 open : m_lineStartStack)
        m_openStack.push(open);
    for (const LinePiece& piece : line.pieces) {
        InlineItemType type = m_content.items[piece.item].type;
        if (type == InlineItemType::OpenTag && piece.edge)
            m_openStack.push(piece.item);
        else if (type == InlineItemType::CloseTag && !m_openStack.isEmpty())
            m_openStack.pop();
    }
    while (m_itemIndex < m_content.items.size()) {
        InlineItem& next = m_content.items[m_itemIndex];
        if (next.end != next.start || (next.type != InlineItemType::CloseTag && next.type != InlineItemType::OutOfFlow))
            break;
        if (next.start != m_offset)
            break;
        LayoutUnit edge;
        if (next.type == InlineItemType::CloseTag) {
            edge = endEdge(*next.box, m_mode);
            if (!m_openStack.isEmpty())
                m_openStack.pop();
        }
        line.pieces.push({ m_itemIndex, next.start, next.end, edge, LayoutUnit(), LayoutUnit(), next.bidiLevel, true });
        line.width += edge;
        ++m_itemIndex;
    }
}

void LineBuilder::positionFloat(Box& box, LayoutUnit blockOffset)
{
    if (!m_content.vertical) {
        placeFloat(box, m_context, m_space, blockOffset, m_contentLeft, m_contentWidth);
        return;
    }
    if (!m_space.exclusions)
        return;
    const bool rtl = m_block.has(kBoxRtl);
    const auto side = [&](Keyword value) {
        return value == Keyword::Right || (value == Keyword::InlineEnd && !rtl)
            || (value == Keyword::InlineStart && rtl);
    };
    const auto clear = box.computed().box().clear;
    if (clear != Keyword::None)
        blockOffset = maxUnit(blockOffset, m_space.exclusions->clearance(clear == Keyword::Both || !side(clear),
            clear == Keyword::Both || side(clear)));
    const auto floating = side(box.computed().box().floating) ? FloatSide::Right : FloatSide::Left;
    const auto rect = m_space.exclusions->place(floating, inlineOuterSize(box), blockOuterSize(box), blockOffset,
        m_contentLeft, m_contentLeft + m_contentWidth);
    const auto margin = lineEdges(box.margin, m_mode);
    positionAtomic(box, rect.x + margin.left, rect.y + margin.top);
    if (box.has(kBoxRelative))
        applyRelativeOffset(box, m_space.containingHeight, m_contentWidth);
}

void LineBuilder::placeFloatItem(u32 index, LineState& line, LineSpace& space)
{
    InlineItem& item = m_content.items[index];
    Box& box = *item.box;
    if (m_atomicDone[index] == 2)
        return;
    layoutFormattingRoot(box, m_context, m_content.vertical ? m_space.containingHeight : m_contentWidth,
        m_content.vertical ? m_contentWidth : m_space.containingHeight, true);
    LayoutUnit width = inlineOuterSize(box);
    if (!m_pendingFloats.isEmpty() || (line.hasContent && line.width + width > space.available())) {
        m_pendingFloats.push(index);
        return;
    }
    positionFloat(box, space.top);
    m_atomicDone[index] = 2;
    if (!line.hasContent && m_uncommitted.isEmpty() && m_space.exclusions)
        m_committedMark = m_space.exclusions->mark();
    else
        m_uncommitted.push(index);
    LineSpace updated = lineSpaceAt(space.top, m_root.lineHeight);
    space.left = updated.left;
    space.right = updated.right;
    if (m_uncommitted.isEmpty())
        m_besideEarlierFloats = space.available() < m_contentWidth;
}

void LineBuilder::breakLine(LineState& line, LineSpace& space, bool firstLine)
{
    line.pieces.clear();
    line.width = LayoutUnit();
    line.forcedBreak = false;
    line.hasContent = false;
    line.blockInInline = false;
    line.last = false;
    m_lineStartStack.clear();
    for (u32 open : m_openStack) {
        m_lineStartStack.push(open);
        line.pieces.push({ open, m_content.items[open].start, m_content.items[open].start, LayoutUnit(), LayoutUnit(), LayoutUnit(), m_content.items[open].bidiLevel, false });
    }
    if (firstLine || (m_indentEachLine && m_afterForcedBreak)) {
        if (!m_indentHanging)
            line.width += m_indent;
    } else if (m_indentHanging) {
        line.width += m_indent;
    }
    BreakPoint point {};
    const InlineContent& content = m_content;
    u32 count = static_cast<u32>(content.items.size());
    while (m_itemIndex < count) {
        InlineItem& item = m_content.items[m_itemIndex];
        switch (item.type) {
        case InlineItemType::OpenTag: {
            prepareItem(m_itemIndex);
            LayoutUnit edge = startEdge(*item.box, m_mode);
            line.pieces.push({ m_itemIndex, item.start, item.end, edge, LayoutUnit(), LayoutUnit(), item.bidiLevel, true });
            line.width += edge;
            if (!line.hasContent) {
                const Box& box = *item.box;
                const auto margin = lineEdges(box.margin, m_mode), border = lineEdges(box.border, m_mode), padding = lineEdges(box.padding, m_mode);
                line.hasContent = margin.left != LayoutUnit() || margin.right != LayoutUnit() || border.horizontal() + padding.horizontal() > LayoutUnit();
            }
            m_openStack.push(m_itemIndex);
            ++m_itemIndex;
            continue;
        }
        case InlineItemType::CloseTag: {
            LayoutUnit edge = endEdge(*item.box, m_mode);
            line.pieces.push({ m_itemIndex, item.start, item.end, edge, LayoutUnit(), LayoutUnit(), item.bidiLevel, true });
            line.width += edge;
            line.hasContent = line.hasContent || edge != LayoutUnit();
            if (!m_openStack.isEmpty())
                m_openStack.pop();
            ++m_itemIndex;
            if (item.end < content.breaks.size() && content.breaks[item.end] == text::kLineBreakAllowed && point.valid && point.offset == item.end)
                point = { true, static_cast<u32>(line.pieces.size()), line.pieces.last().end, line.pieces.last().width, m_itemIndex, item.end, line.width, line.hasContent };
            continue;
        }
        case InlineItemType::Control:
        case InlineItemType::OutOfFlow:
            line.pieces.push({ m_itemIndex, item.start, item.end, LayoutUnit(), LayoutUnit(), LayoutUnit(), item.bidiLevel, false });
            ++m_itemIndex;
            if (isBreakOpportunity(content, item) && line.hasContent)
                point = { true, static_cast<u32>(line.pieces.size()), item.end, LayoutUnit(), m_itemIndex, item.end, line.width, true };
            continue;
        case InlineItemType::Floating:
            placeFloatItem(m_itemIndex, line, space);
            ++m_itemIndex;
            continue;
        case InlineItemType::ForcedBreak:
            line.pieces.push({ m_itemIndex, item.start, item.end, LayoutUnit(), LayoutUnit(), LayoutUnit(), item.bidiLevel, false });
            line.forcedBreak = true;
            line.hasContent = true;
            ++m_itemIndex;
            m_offset = item.end;
            for (; m_itemIndex < count && content.items[m_itemIndex].type == InlineItemType::CloseTag; ++m_itemIndex) {
                const InlineItem& closing = content.items[m_itemIndex];
                const LayoutUnit edge = endEdge(*closing.box, m_mode);
                line.pieces.push({ m_itemIndex, closing.start, closing.end, edge, LayoutUnit(), LayoutUnit(), closing.bidiLevel, true });
                line.width += edge;
                if (!m_openStack.isEmpty())
                    m_openStack.pop();
            }
            return;
        case InlineItemType::BlockInInline:
            if (line.hasContent || line.pieces.size() > m_lineStartStack.size())
                return;
            line.pieces.push({ m_itemIndex, item.start, item.end, LayoutUnit(), LayoutUnit(), LayoutUnit(), item.bidiLevel, false });
            line.blockInInline = true;
            ++m_itemIndex;
            m_offset = item.end;
            return;
        case InlineItemType::Atomic: {
            prepareItem(m_itemIndex);
            if (item.flags & kItemOutsideMarker) {
                line.pieces.push({ m_itemIndex, item.start, item.end, LayoutUnit(), LayoutUnit(), LayoutUnit(), item.bidiLevel, false });
                ++m_itemIndex;
                continue;
            }
            LayoutUnit width = inlineOuterSize(*item.box);
            bool breakBefore = content.breaks[item.start] == text::kLineBreakAllowed;
            if (breakBefore && line.hasContent && !(point.valid && point.offset == item.start))
                point = { true, static_cast<u32>(line.pieces.size()), line.pieces.isEmpty() ? 0 : line.pieces.last().end, line.pieces.isEmpty() ? LayoutUnit() : line.pieces.last().width, m_itemIndex, item.start, line.width, line.hasContent };
            if (line.hasContent && line.width + width > available(space) && point.valid) {
                rollback(line, point);
                return;
            }
            line.pieces.push({ m_itemIndex, item.start, item.end, width, LayoutUnit(), LayoutUnit(), item.bidiLevel, false });
            line.width += width;
            line.hasContent = true;
            ++m_itemIndex;
            m_offset = item.end;
            if (content.breaks[item.end] == text::kLineBreakAllowed)
                point = { true, static_cast<u32>(line.pieces.size()), line.pieces.last().end, line.pieces.last().width, m_itemIndex, item.end, line.width, line.hasContent };
            continue;
        }
        case InlineItemType::Text:
            break;
        }

        u32 position = m_offset > item.start ? m_offset : item.start;
        if (!line.hasContent) {
            while (position < item.end && isCollapsibleSpaceAt(content, item, position))
                ++position;
        }
        bool noWrap = item.flags & kItemNoWrap;
        bool breakSpaces = item.flags & kItemBreakSpaces;
        bool anywhere = !noWrap && overflowWrapAnywhere(item.box->computed());
        const LayoutUnit limit = available(space);
        if (item.flags & kItemTabs)
            placeTabs(item, position, line.width + (m_block.has(kBoxRtl) ? m_contentLeft + m_contentWidth - space.right : space.left - m_contentLeft));
        u32 pieceIndex = static_cast<u32>(line.pieces.size());
        line.pieces.push({ m_itemIndex, position, position, LayoutUnit(), LayoutUnit(), LayoutUnit(), item.bidiLevel, false });
        while (position < item.end) {
            u32 next = position + 1;
            while (next < item.end) {
                bool opportunity = content.breaks[next] == text::kLineBreakAllowed || (breakSpaces && content.text[next - 1] == ' ');
                if (opportunity && !noWrap)
                    break;
                ++next;
            }
            u32 trimmed = next;
            while (trimmed > position && spaceHangs(content, item, trimmed - 1))
                --trimmed;
            LayoutUnit segment = itemWidth(item, position, next);
            LayoutUnit visible = itemWidth(item, position, trimmed);
            if (line.width + visible > limit && (line.hasContent || trimmed > position)) {
                if (point.valid && line.hasContent) {
                    if (line.pieces[pieceIndex].end == line.pieces[pieceIndex].start && pieceIndex + 1 == line.pieces.size() && point.pieceCount <= pieceIndex)
                        line.pieces.pop();
                    rollback(line, point);
                    return;
                }
                if (anywhere) {
                    text::GraphemeBreaker breaker;
                    u32 cut = position;
                    u32 scan = position;
                    while (scan < trimmed) {
                        usize after;
                        u32 code = text::codePointAt(content.text.data(), item.end, scan, after);
                        if (breaker.boundaryBefore(code) && scan > position) {
                            if (line.width + itemWidth(item, position, scan) > limit)
                                break;
                            cut = scan;
                        }
                        scan = static_cast<u32>(after);
                    }
                    if (cut == position && !line.hasContent) {
                        text::GraphemeBreaker single;
                        u32 forward = position;
                        while (forward < trimmed) {
                            usize after;
                            u32 code = text::codePointAt(content.text.data(), item.end, forward, after);
                            if (single.boundaryBefore(code) && forward > position)
                                break;
                            forward = static_cast<u32>(after);
                        }
                        cut = forward;
                    }
                    if (cut > position) {
                        LinePiece& piece = line.pieces[pieceIndex];
                        piece.end = cut;
                        piece.width += itemWidth(item, position, cut);
                        line.width += itemWidth(item, position, cut);
                        line.hasContent = true;
                        m_offset = cut;
                        return;
                    }
                }
            }
            LinePiece& piece = line.pieces[pieceIndex];
            piece.end = next;
            piece.width += segment;
            line.width += segment;
            if (trimmed > position || (item.flags & kItemPreserveSpaces))
                line.hasContent = true;
            position = next;
            bool opportunity = next < content.breaks.size() && (content.breaks[next] == text::kLineBreakAllowed || (breakSpaces && content.text[next - 1] == ' ')) && !noWrap;
            if (opportunity && content.text[next - 1] == kSoftHyphen && line.hasContent && point.valid && breaksAtSoftHyphen(content, item, next)
                && line.width + hyphenWidth(item) > limit)
                opportunity = false;
            if (opportunity && line.hasContent) {
                u32 resumeItem = next == item.end ? m_itemIndex + 1 : m_itemIndex;
                point = { true, static_cast<u32>(line.pieces.size()), piece.end, piece.width, resumeItem, next, line.width, line.hasContent };
            }
        }
        if (line.pieces[pieceIndex].start == line.pieces[pieceIndex].end)
            line.pieces.remove(pieceIndex);
        ++m_itemIndex;
        m_offset = item.end;
    }
    line.last = true;
}

LayoutUnit LineBuilder::trailingHang(const LineState& line) const
{
    for (u32 index = static_cast<u32>(line.pieces.size()); index > 0; --index) {
        const LinePiece& piece = line.pieces[index - 1];
        const InlineItem& item = m_content.items[piece.item];
        if (item.type == InlineItemType::Text) {
            u32 trimmed = piece.end;
            while (trimmed > piece.start && spaceHangs(m_content, item, trimmed - 1))
                --trimmed;
            return itemWidth(item, trimmed, piece.end);
        }
        if (item.type == InlineItemType::Atomic && !(item.flags & kItemOutsideMarker))
            break;
    }
    return LayoutUnit();
}

LayoutUnit LineBuilder::blockPosition(const BlockResult& result) const
{
    if (m_space.collapsesTop && !m_result.hasLines)
        return m_contentTop;
    MarginStrut collapsed = m_strut;
    collapsed.append(result.before);
    return m_cursor + collapsed.sum();
}

LayoutUnit LineBuilder::clearedPosition(const Box& box) const
{
    const Keyword clear = box.computed().box().clear;
    if (clear == Keyword::None || !m_space.exclusions)
        return LayoutUnit::indefinite();
    const bool rtl = m_block.computed().rightToLeft();
    const LayoutUnit floatBottom = m_space.exclusions->clearance(clearsLeft(clear, rtl), clearsRight(clear, rtl));
    if (floatBottom == LayoutUnit::min())
        return LayoutUnit::indefinite();
    BlockResult margins {};
    margins.before.append(box.margin.top);
    const LayoutUnit position = floatBottom - m_space.bfcTop;
    return blockPosition(margins) < position ? position : LayoutUnit::indefinite();
}

bool LineBuilder::followsContent(const LineState& line, u32 index) const
{
    while (index-- > 0) {
        const InlineItem& item = m_content.items[line.pieces[index].item];
        const InlineItemType type = item.type;
        if ((type == InlineItemType::Atomic && !(item.flags & kItemOutsideMarker)) || (type == InlineItemType::Text && line.pieces[index].width > LayoutUnit()))
            return true;
    }
    return false;
}

bool LineBuilder::endsUnwrapped(const LineState& line) const
{
    for (u32 index = static_cast<u32>(line.pieces.size()); index > 0; --index) {
        const InlineItem& item = m_content.items[line.pieces[index - 1].item];
        if (item.type == InlineItemType::Text)
            return item.flags & kItemNoWrap;
        if (item.type == InlineItemType::Atomic)
            return false;
    }
    return false;
}

void LineBuilder::settleMargins()
{
    m_cursor += pendingMargin();
    if (m_space.collapsesTop && !m_result.hasLines)
        m_result.before.append(m_strut);
    m_strut = {};
}

void LineBuilder::layoutBlockInInline(LineState& line)
{
    InlineItem& item = m_content.items[line.pieces.last().item];
    Box& box = *item.box;
    BlockResult result {};
    LayoutUnit top = m_cursor;
    LayoutUnit height;
    if (m_content.vertical) {
        layoutFormattingRoot(box, m_context, m_space.containingHeight, m_contentWidth, false);
        const auto margin = lineEdges(box.margin, m_mode);
        positionAtomic(box, m_contentLeft + margin.left, m_cursor + margin.top);
        height = blockOuterSize(box);
        m_cursor += height;
        m_result.hasLines = true;
    } else {
        resolveBorderAndPadding(box, m_contentWidth);
        resolveMargins(box, m_contentWidth);
        LayoutUnit width;
        if (!resolveUsedWidth(box, m_context, m_contentWidth, width))
            width = shrinksInFlow(box) ? shrinkToFit(box, m_context, m_contentWidth)
                : clampBorderBoxWidth(box, m_context, m_contentWidth - box.margin.horizontal(), m_contentWidth);
        box.width = width;
        alignInFlow(box, m_block, m_contentLeft, m_contentWidth);
        box.y = m_cursor + box.margin.top;
        LayoutUnit cleared = clearedPosition(box);
        if (box.has(kBoxFormattingRoot) || box.kind != BoxKind::Block) {
            layoutFormattingRoot(box, m_context, m_contentWidth, m_space.containingHeight, shrinksInFlow(box));
            result.before.append(box.margin.top);
            result.after.append(box.margin.bottom);
            box.y = cleared.isIndefinite() ? blockPosition(result) : cleared;
            LayoutUnit left = m_contentLeft, available = m_contentWidth;
            if (m_space.exclusions && !m_space.exclusions->isEmpty()) {
                const LayoutUnit start = m_space.bfcLeft + m_contentLeft, end = start + m_contentWidth;
                LayoutOpportunity opportunity = m_space.exclusions->opportunity(m_space.bfcTop + box.y, LayoutUnit::fromRaw(1), start, end);
                if (opportunity.width() < m_contentWidth && isAutoSize(box.computed().box().width))
                    layoutFormattingRoot(box, m_context, opportunity.width(), m_space.containingHeight, shrinksInFlow(box));
                const LayoutUnit fitted = m_space.exclusions->fitBlock(m_space.bfcTop + box.y, box.marginBoxWidth(), box.marginBoxHeight(), start, end, opportunity) - m_space.bfcTop;
                if (fitted > box.y)
                    box.y = cleared = fitted;
                left = opportunity.left - m_space.bfcLeft;
                available = opportunity.width();
            }
            alignInFlow(box, m_block, left, available);
        } else if (!cleared.isIndefinite()) {
            box.y = cleared;
            BlockSpace space { m_contentWidth, m_space.containingHeight, m_space.bfcLeft + box.x, m_space.bfcTop + box.y, m_space.exclusions, LayoutUnit::indefinite() };
            layoutBlockFlow(box, m_context, space, result);
        } else {
            const auto layoutAt = [&](LayoutUnit y) {
                box.y = y;
                BlockSpace space { m_contentWidth, m_space.containingHeight, m_space.bfcLeft + box.x, m_space.bfcTop + box.y, m_space.exclusions, LayoutUnit::indefinite() };
                layoutBlockFlow(box, m_context, space, result);
            };
            const u32 mark = m_space.exclusions ? m_space.exclusions->mark() : 0;
            BlockResult expected {};
            expected.before = expectedTopMargins(box, m_contentWidth);
            layoutAt(blockPosition(expected));
            const LayoutUnit settled = blockPosition(result);
            if (settled != box.y && m_space.exclusions && !m_space.exclusions->isEmpty()) {
                m_space.exclusions->rewind(mark);
                layoutAt(settled);
            }
            box.y = settled;
        }
        top = box.y;
        height = box.height;
        if (!cleared.isIndefinite()) {
            settleMargins();
            m_cursor = result.selfCollapsing ? box.y : box.y + box.height;
            m_strut = result.after;
            m_result.hasLines = true;
        } else if (result.selfCollapsing) {
            m_strut.append(result.before);
            m_strut.append(result.after);
        } else {
            m_strut.append(result.before);
            settleMargins();
            m_cursor = box.y + box.height;
            m_strut = result.after;
            m_result.hasLines = true;
        }
    }
    FragmentItem fragment {};
    fragment.type = FragmentType::Line;
    fragment.x = m_contentLeft;
    fragment.y = top;
    fragment.width = m_contentWidth;
    fragment.height = height;
    fragment.box = &box;
    m_content.fragments.push(fragment);
}

void LineBuilder::truncateLine(const LineState& line, const LineSpace& space, const u32* order, bool clamped, PieceExtent* extents, FragmentItem& ellipsis)
{
    const InlineContent& content = m_content;
    const bool reverse = content.baseLevel & 1;
    Vector<u16, Pool::Layout> marker;
    if (!clamped && m_overflowMarker->kind == ValueKind::String) {
        const StringView text = m_overflowMarker->text();
        decodeUtf8ToUtf16(reinterpret_cast<const u8*>(text.data()), text.length(), marker);
    } else {
        marker.push(0x2026);
    }
    auto* shape = constructAt<text::ShapeResult>(memory::allocate(Pool::Layout, sizeof(text::ShapeResult)));
    m_content.extraShapes.push(shape);
    if (!marker.isEmpty())
        m_context.shaper().shape(marker.data(), marker.size(), 0, static_cast<u32>(marker.size()), m_context.fontsFor(m_block.computed()), reverse, *shape);
    const LayoutUnit markerWidth = LayoutUnit::fromRaw(shape->width);
    const LayoutUnit edge = reverse ? space.left + markerWidth : space.right - markerWidth;
    LayoutUnit position = reverse ? space.right : space.left;
    const u32 count = static_cast<u32>(line.pieces.size());
    u32 owner = ~0u;
    bool cut = false;
    bool shown = false;
    for (u32 step = 0; step < count; ++step) {
        const u32 index = order[reverse ? count - 1 - step : step];
        const LinePiece& piece = line.pieces[index];
        const InlineItem& item = content.items[piece.item];
        const bool textual = item.type == InlineItemType::Text && piece.end > piece.start;
        if (!textual && (item.type != InlineItemType::Atomic || (item.flags & kItemOutsideMarker)))
            continue;
        PieceExtent& extent = extents[index];
        if (textual && owner == ~0u)
            owner = index;
        if (cut) {
            extent.hidden = true;
            continue;
        }
        const LayoutUnit far = reverse ? piece.x : piece.x + piece.width;
        if (reverse ? far >= edge : far <= edge) {
            shown = true;
            position = far;
            if (textual)
                owner = index;
            continue;
        }
        cut = true;
        if (!textual) {
            if (shown)
                extent.hidden = true;
            else
                position = far;
            shown = true;
            continue;
        }
        const auto widthOf = [&](u32 start, u32 end) {
            LayoutUnit width = itemWidth(item, start, end);
            if (piece.expansion != LayoutUnit()) {
                for (u32 offset = start; offset < end; ++offset) {
                    if (content.text[offset] == ' ')
                        width += piece.expansion;
                }
            }
            return width;
        };
        const LayoutUnit room = reverse ? piece.x + piece.width - edge : edge - piece.x;
        const bool forward = static_cast<bool>(piece.level & 1) == reverse;
        const u32 origin = forward ? piece.start : piece.end;
        u32 kept = origin;
        LayoutUnit width;
        while (kept != (forward ? piece.end : piece.start)) {
            u32 next;
            if (forward)
                next = min(static_cast<u32>(text::nextGraphemeBoundary(content.text.data(), content.text.size(), kept)), piece.end);
            else
                next = max(static_cast<u32>(text::previousGraphemeBoundary(content.text.data(), content.text.size(), kept)), piece.start);
            const LayoutUnit reached = forward ? widthOf(piece.start, next) : widthOf(next, piece.end);
            if (reached > room && (shown || kept != origin))
                break;
            kept = next;
            width = reached;
        }
        if (kept == origin) {
            extent.hidden = true;
            continue;
        }
        if (forward)
            extent.end = kept;
        else
            extent.start = kept;
        shown = true;
        owner = index;
        position = reverse ? piece.x + piece.width - width : piece.x + width;
    }
    if (owner == ~0u || marker.isEmpty())
        return;
    const u32 source = line.pieces[owner].item;
    const u32 start = content.items[source].start;
    for (text::ShapedGlyph& glyph : shape->glyphs)
        glyph.cluster = start;
    ellipsis.type = FragmentType::Text;
    ellipsis.bidiLevel = content.baseLevel;
    ellipsis.x = reverse ? position - markerWidth : position;
    ellipsis.width = markerWidth;
    ellipsis.start = ellipsis.visibleStart = start;
    ellipsis.end = ellipsis.visibleEnd = start + 1;
    ellipsis.item = source;
    ellipsis.shape = shape;
}

void LineBuilder::finishLine(LineState& line, LineSpace& space, bool firstLine, bool clamped)
{
    const InlineContent& content = m_content;
    const ComputedStyle& blockStyle = m_block.computed();
    const bool rtlBlock = content.baseLevel & 1;
    u32 lastText = ~0u;
    LayoutUnit hanging;
    for (u32 index = static_cast<u32>(line.pieces.size()); index > 0; --index) {
        LinePiece& piece = line.pieces[index - 1];
        const InlineItem& item = content.items[piece.item];
        if (item.type == InlineItemType::Atomic && !(item.flags & kItemOutsideMarker))
            break;
        if (item.type != InlineItemType::Text)
            continue;

        u32 end = piece.end;
        while (end > piece.start && isCollapsibleSpaceAt(content, item, end - 1))
            --end;
        if (end != piece.end) {
            const auto removed = itemWidth(item, end, piece.end);
            line.width -= removed;
            piece.width -= removed;
            piece.end = end;
        }
        if (piece.start == piece.end) {
            line.pieces.remove(index - 1);
            continue;
        }

        lastText = index - 1;
        u32 trimmed = piece.end;
        while (trimmed > piece.start && spaceHangs(content, item, trimmed - 1))
            --trimmed;
        hanging = itemWidth(item, trimmed, piece.end);
        if (trimmed < piece.end && content.bidi) {
            LinePiece trailing = piece;
            trailing.start = trimmed;
            trailing.width = hanging;
            trailing.level = content.baseLevel;
            piece.end = trimmed;
            piece.width -= hanging;
            line.pieces.insert(index, trailing);
        }
        break;
    }
    text::ShapeResult* hyphen = nullptr;
    if (lastText != ~0u && !line.last && !line.forcedBreak) {
        LinePiece& piece = line.pieces[lastText];
        const InlineItem& item = content.items[piece.item];
        if (breaksAtSoftHyphen(content, item, piece.end)) {
            hyphen = shapeHyphen(item, m_context);
            m_content.extraShapes.push(hyphen);
            for (text::ShapedGlyph& glyph : hyphen->glyphs)
                glyph.cluster = piece.start;
            piece.width += LayoutUnit::fromRaw(hyphen->width);
            line.width += LayoutUnit::fromRaw(hyphen->width);
        }
    }
    LayoutUnit indent;
    if (firstLine || (m_indentEachLine && m_afterForcedBreak))
        indent = m_indentHanging ? LayoutUnit() : m_indent;
    else if (m_indentHanging)
        indent = m_indent;

    u32 count = static_cast<u32>(line.pieces.size());
    Arena& scratch = m_context.scratch();
    Arena::Marker marker = scratch.mark();
    u32* order = static_cast<u32*>(scratch.allocate(sizeof(u32) * (count ? count : 1), alignof(u32)));
    if (content.bidi && count) {
        u8* levels = static_cast<u8*>(scratch.allocate(count, 1));
        for (u32 index = 0; index < count; ++index)
            levels[index] = line.pieces[index].level;
        text::reorderBidiLine(levels, count, order);
    } else {
        for (u32 index = 0; index < count; ++index)
            order[index] = index;
    }

    LayoutUnit contentWidth = line.width - hanging;
    LayoutUnit free = space.available() - contentWidth;
    Keyword align = blockStyle.text().textAlign;
    bool lastLine = line.last || line.forcedBreak;
    if (lastLine && blockStyle.text().textAlignLast != Keyword::Auto && blockStyle.text().textAlignLast != Keyword::Invalid)
        align = blockStyle.text().textAlignLast;
    else if (lastLine && align == Keyword::Justify)
        align = Keyword::Start;
    if (align == Keyword::Start || align == Keyword::Invalid)
        align = rtlBlock ? Keyword::Right : Keyword::Left;
    else if (align == Keyword::End)
        align = rtlBlock ? Keyword::Left : Keyword::Right;
    else if (align == Keyword::WebkitLeft)
        align = Keyword::Left;
    else if (align == Keyword::WebkitRight)
        align = Keyword::Right;
    else if (align == Keyword::WebkitCenter)
        align = Keyword::Center;
    LayoutUnit offset;
    if (align == Keyword::Justify && free > LayoutUnit()) {
        u32 opportunities = 0;
        for (const LinePiece& piece : line.pieces) {
            const InlineItem& item = content.items[piece.item];
            if (item.type != InlineItemType::Text)
                continue;
            for (u32 position = piece.start; position < piece.end; ++position) {
                if (content.text[position] == ' ' && !(lastText != ~0u && &piece == &line.pieces[lastText]
                    && position >= piece.end - (hanging > LayoutUnit() ? 1 : 0)))
                    ++opportunities;
            }
        }
        if (opportunities) {
            LayoutUnit each = LayoutUnit::fromRaw(free.raw() / static_cast<i32>(opportunities));
            for (LinePiece& piece : line.pieces) {
                const InlineItem& item = content.items[piece.item];
                if (item.type != InlineItemType::Text)
                    continue;
                u32 spaces = 0;
                for (u32 position = piece.start; position < piece.end; ++position) {
                    if (content.text[position] == ' ')
                        ++spaces;
                }
                piece.expansion = each;
                piece.width += each * static_cast<i32>(spaces);
            }
        }
    } else if (align == Keyword::Right) {
        offset = free;
    } else if (align == Keyword::Center) {
        offset = free / 2;
    }
    if (offset < LayoutUnit() && align != Keyword::Center)
        offset = rtlBlock ? offset : LayoutUnit();
    if (align == Keyword::Center && offset < LayoutUnit())
        offset = LayoutUnit();
    if (rtlBlock)
        offset -= hanging;
    LayoutUnit x = space.left + (rtlBlock ? LayoutUnit() : indent) + offset;
    for (u32 visual = 0; visual < count; ++visual) {
        LinePiece& piece = line.pieces[order[visual]];
        piece.x = x;
        x += piece.width;
    }

    auto* extents = static_cast<PieceExtent*>(scratch.allocate(sizeof(PieceExtent) * (count ? count : 1), alignof(PieceExtent)));
    for (u32 index = 0; index < count; ++index)
        extents[index] = { line.pieces[index].start, line.pieces[index].end, false };
    FragmentItem ellipsis {};
    if (clamped || (m_overflowMarker && contentWidth > space.available()))
        truncateLine(line, space, order, clamped, extents, ellipsis);

    auto& boxes = m_storage.boxes;
    auto& stack = m_storage.stack;
    boxes.clear();
    stack.clear();
    LayoutUnit rootLeading = m_root.lineHeight - (m_root.ascent + m_root.descent);
    LayoutUnit rootTopLeading((rootLeading / 2).floor());
    boxes.push({ ~0u, LayoutUnit(), -(m_root.ascent + rootTopLeading), m_root.descent + (rootLeading - rootTopLeading), m_root.ascent, m_root.descent, Keyword::Baseline, ~0u, !m_ignoresEmptyInlines });
    stack.push(0);
    u32 visibleCount = count;
    while (m_ignoresEmptyInlines && visibleCount > 0) {
        const LinePiece& piece = line.pieces[visibleCount - 1];
        const InlineItem& item = content.items[piece.item];
        bool collapsed = item.type == InlineItemType::OpenTag || item.type == InlineItemType::CloseTag
            || (item.type == InlineItemType::Text && !(item.flags & kItemPreserveSpaces));
        for (u32 offset = piece.start; collapsed && item.type == InlineItemType::Text && offset < piece.end; ++offset)
            collapsed = spaceHangs(content, item, offset);
        if (!collapsed)
            break;
        --visibleCount;
    }
    auto& atomics = m_storage.atomics;
    auto& pieceBox = m_storage.pieceBox;
    atomics.clear();
    pieceBox.resize(count);
    auto shiftFor = [&](const ComputedStyle& style, const BoxState& parent, const FontBox& parentFont, LayoutUnit boxTop, LayoutUnit boxBottom, LayoutUnit ownLineHeight, Keyword& keyword) {
        const Length& alignment = style.box().verticalAlign;
        keyword = alignment.isKeyword() ? alignment.keywordValue() : Keyword::Invalid;
        LayoutUnit baseline = parent.baseline;
        switch (keyword) {
        case Keyword::Sub:
            return baseline + LayoutUnit::fromFloatFloor(parentFont.fontSize / 5 + 1);
        case Keyword::Super:
            return baseline - LayoutUnit::fromFloatFloor(parentFont.fontSize / 3 + 1);
        case Keyword::TextTop:
            return baseline - parent.ascent - boxTop;
        case Keyword::TextBottom:
            return baseline + parent.descent - boxBottom;
        case Keyword::Middle:
            return baseline - parentFont.xHeight / 2 - (boxTop + boxBottom) / 2;
        case Keyword::Invalid:
            return baseline - LayoutUnit::fromFloat(alignment.resolve(ownLineHeight.toFloat()));
        default:
            return baseline;
        }
    };
    auto& fonts = m_storage.fonts;
    fonts.clear();
    fonts.push(m_root);
    for (u32 index = 0; index < count; ++index) {
        LinePiece& piece = line.pieces[index];
        const InlineItem& item = content.items[piece.item];
        u32 current = stack.last();
        pieceBox[index] = current;
        if (item.type == InlineItemType::OpenTag) {
            FontBox font = fontBox(m_context, item.box->computed());
            LayoutUnit leading = font.lineHeight - (font.ascent + font.descent);
            LayoutUnit topLeading((leading / 2).floor());
            LayoutUnit top = -(font.ascent + topLeading);
            LayoutUnit bottom = font.descent + (leading - topLeading);
            Keyword keyword;
            LayoutUnit baseline = shiftFor(item.box->computed(), boxes[current], fonts[current], top, bottom, font.lineHeight, keyword);
            boxes.push({ index, baseline, baseline + top, baseline + bottom, font.ascent, font.descent, keyword, current, !m_ignoresEmptyInlines || (piece.edge && (startEdge(*item.box, m_mode) != LayoutUnit() || endEdge(*item.box, m_mode) != LayoutUnit())) });
            fonts.push(font);
            stack.push(static_cast<u32>(boxes.size() - 1));
            pieceBox[index] = stack.last();
        } else if (item.type == InlineItemType::CloseTag) {
            if (stack.size() > 1)
                stack.pop();
        } else if (item.type == InlineItemType::ForcedBreak) {
            const auto within = [&](u32 inner) {
                while (inner != ~0u && inner != current)
                    inner = boxes[inner].parent;
                return inner == current;
            };
            bool occupied = false;
            for (const AtomicState& atomic : atomics)
                occupied |= within(atomic.parent);
            for (u32 inner = 0; inner < boxes.size(); ++inner)
                occupied |= boxes[inner].counts && within(inner);
            boxes[current].counts |= !occupied;
        } else if (item.type == InlineItemType::Text || item.type == InlineItemType::Control) {
            boxes[current].counts |= index < visibleCount;
        }
        if (item.type == InlineItemType::Text && item.shape && item.fonts && item.box->computed().text().lineHeight.isKeyword() && piece.end > piece.start) {
            text::Font* primary = item.fonts->primaryFont();
            BoxState& state = boxes[current];
            for (const text::ShapedRun& run : item.shape->runs) {
                if (run.font.get() == primary || run.end <= piece.start || run.start >= piece.end)
                    continue;
                const text::FontMetrics& metrics = run.font->metrics();
                state.top = minUnit(state.top, state.baseline - LayoutUnit(metrics.roundedAscent));
                state.bottom = maxUnit(state.bottom, state.baseline + LayoutUnit(metrics.roundedDescent));
            }
        } else if (item.type == InlineItemType::Atomic) {
            Box& box = *item.box;
            const auto margin = lineEdges(box.margin, m_mode);
            const auto size = blockOuterSize(box);
            LayoutUnit ascent = m_content.vertical ? size / 2 :
                !box.baseline.isIndefinite()
                    ? margin.top + box.baseline : size;
            LayoutUnit top = -ascent;
            LayoutUnit bottom = size - ascent;
            Keyword keyword;
            LayoutUnit baseline = shiftFor(item.box->computed(), boxes[current], fonts[current], top, bottom, size, keyword);
            atomics.push({ index, baseline + top, baseline + bottom, keyword, current });
        }
    }
    LayoutUnit lineTop;
    LayoutUnit lineBottom;
    bool any = false;
    auto include = [&](LayoutUnit top, LayoutUnit bottom) {
        if (!any) {
            lineTop = top;
            lineBottom = bottom;
            any = true;
            return;
        }
        lineTop = minUnit(lineTop, top);
        lineBottom = maxUnit(lineBottom, bottom);
    };
    if (line.hasContent) {
        for (const BoxState& box : boxes) {
            if (box.counts && box.align != Keyword::Top && box.align != Keyword::Bottom)
                include(box.top, box.bottom);
        }
        for (const AtomicState& atomic : atomics) {
            if (atomic.align != Keyword::Top && atomic.align != Keyword::Bottom)
                include(atomic.top, atomic.bottom);
        }
        for (const BoxState& box : boxes) {
            if (box.counts && (box.align == Keyword::Top || box.align == Keyword::Bottom)) {
                LayoutUnit height = box.bottom - box.top;
                if (lineBottom - lineTop < height)
                    lineBottom = lineTop + height;
            }
        }
        for (const AtomicState& atomic : atomics) {
            if (atomic.align == Keyword::Top || atomic.align == Keyword::Bottom) {
                LayoutUnit height = atomic.bottom - atomic.top;
                if (lineBottom - lineTop < height)
                    lineBottom = lineTop + height;
            }
        }
    }
    for (BoxState& box : boxes) {
        if (box.align == Keyword::Top) {
            LayoutUnit delta = lineTop - box.top;
            box.top += delta;
            box.bottom += delta;
            box.baseline += delta;
        } else if (box.align == Keyword::Bottom) {
            LayoutUnit delta = lineBottom - box.bottom;
            box.top += delta;
            box.bottom += delta;
            box.baseline += delta;
        }
    }
    LayoutUnit lineHeight = line.hasContent ? lineBottom - lineTop : LayoutUnit();
    LayoutUnit baseline = line.hasContent ? -lineTop : LayoutUnit();
    LayoutUnit top = m_cursor;

    u32 lineFragment = static_cast<u32>(m_content.fragments.size());
    FragmentItem lineItem {};
    lineItem.type = FragmentType::Line;
    lineItem.x = space.left;
    lineItem.y = top;
    lineItem.width = space.available();
    lineItem.height = lineHeight;
    lineItem.baseline = baseline;
    lineItem.bidiLevel = content.baseLevel;
    m_content.fragments.push(lineItem);

    for (u32 boxIndex = 1; boxIndex < boxes.size(); ++boxIndex) {
        const BoxState& state = boxes[boxIndex];
        const LinePiece& open = line.pieces[state.piece];
        const InlineItem& item = content.items[open.item];
        Box& box = *item.box;
        LayoutUnit left = LayoutUnit::max();
        LayoutUnit right = LayoutUnit::min();
        bool closed = false;
        u32 depth = 0;
        for (u32 index = state.piece; index < count; ++index) {
            const LinePiece& piece = line.pieces[index];
            const InlineItem& inner = content.items[piece.item];
            left = minUnit(left, piece.x);
            right = maxUnit(right, piece.x + piece.width);
            if (inner.type == InlineItemType::OpenTag && index != state.piece)
                ++depth;
            if (inner.type == InlineItemType::CloseTag) {
                if (depth == 0) {
                    closed = inner.box == item.box;
                    break;
                }
                --depth;
            }
        }
        bool rtl = box.computed().rightToLeft();
        bool hasStart = open.edge;
        bool hasEnd = closed;
        const auto margin = lineEdges(box.margin, m_mode);
        LayoutUnit startMargin = rtl ? margin.right : margin.left;
        LayoutUnit endMargin = rtl ? margin.left : margin.right;
        if (hasStart) {
            if (rtl)
                right -= startMargin;
            else
                left += startMargin;
        }
        if (hasEnd) {
            if (rtl)
                left += endMargin;
            else
                right -= endMargin;
        }
        FragmentItem fragment {};
        fragment.type = FragmentType::InlineBox;
        fragment.flags = static_cast<u8>((hasStart ? kFragmentStartEdge : 0) | (hasEnd ? kFragmentEndEdge : 0));
        fragment.x = left;
        fragment.width = maxUnit(LayoutUnit(), right - left);
        const auto border = lineEdges(box.border, m_mode);
        const auto padding = lineEdges(box.padding, m_mode);
        fragment.y = top + baseline + state.baseline - state.ascent - border.top - padding.top;
        fragment.height = state.ascent + state.descent + border.vertical() + padding.vertical();
        fragment.baseline = state.ascent + border.top + padding.top;
        if (!line.hasContent) {
            fragment.y = top;
            fragment.height = fragment.baseline = LayoutUnit();
        }
        fragment.box = &box;
        fragment.item = open.item;
        fragment.bidiLevel = open.level;
        m_content.fragments.push(fragment);
    }
    u32 atomicIndex = 0;
    for (u32 visual = 0; visual < count; ++visual) {
        u32 index = order[visual];
        const LinePiece& piece = line.pieces[index];
        const InlineItem& item = content.items[piece.item];
        if (item.type == InlineItemType::Text && piece.end > piece.start) {
            const BoxState& state = boxes[pieceBox[index]];
            text::Font* font = item.fonts ? item.fonts->primaryFont() : nullptr;
            LayoutUnit ascent = font ? LayoutUnit(font->metrics().roundedAscent) : state.ascent;
            LayoutUnit descent = font ? LayoutUnit(font->metrics().roundedDescent) : state.descent;
            FragmentItem fragment {};
            fragment.type = FragmentType::Text;
            fragment.x = piece.x;
            fragment.width = piece.width;
            if (hyphen && index == lastText && (piece.level & 1)) {
                fragment.x += LayoutUnit::fromRaw(hyphen->width);
                fragment.width -= LayoutUnit::fromRaw(hyphen->width);
            }
            fragment.y = top + baseline + state.baseline - ascent;
            fragment.height = ascent + descent;
            fragment.baseline = ascent;
            fragment.start = piece.start;
            fragment.end = piece.end;
            fragment.item = piece.item;
            fragment.box = item.box;
            fragment.shape = item.shape;
            fragment.bidiLevel = piece.level;
            fragment.expansion = piece.expansion;
            fragment.visibleStart = extents[index].hidden ? piece.end : extents[index].start;
            fragment.visibleEnd = extents[index].end;
            m_content.fragments.push(fragment);
            if (hyphen && index == lastText && fragment.visibleEnd == piece.end) {
                fragment.width = LayoutUnit::fromRaw(hyphen->width);
                fragment.x = piece.level & 1 ? piece.x : piece.x + piece.width - fragment.width;
                fragment.end = fragment.visibleEnd = piece.start + 1;
                fragment.visibleStart = piece.start;
                fragment.shape = hyphen;
                fragment.box = nullptr;
                fragment.expansion = LayoutUnit();
                m_content.ellipses.push(fragment);
            }
        } else if (item.type == InlineItemType::Atomic) {
            Box& box = *item.box;
            const auto margin = lineEdges(box.margin, m_mode);
            if (item.flags & kItemOutsideMarker) {
                const auto inlineSize = m_content.vertical ? box.height : box.width;
                const auto blockSize = m_content.vertical ? box.width : box.height;
                LayoutUnit ascent = margin.top + (m_content.vertical ? blockSize / 2 : box.baseline.isIndefinite() ? blockSize : box.baseline);
                positionAtomic(box, rtlBlock ? space.right + margin.left : space.left - inlineSize - margin.right,
                    top + baseline - ascent + margin.top);
                recordAtomic(box, piece);
                continue;
            }
            while (atomicIndex < atomics.size() && atomics[atomicIndex].piece != index)
                ++atomicIndex;
            if (atomicIndex >= atomics.size()) {
                atomicIndex = 0;
                while (atomicIndex < atomics.size() && atomics[atomicIndex].piece != index)
                    ++atomicIndex;
            }
            const AtomicState& state = atomics[atomicIndex];
            LayoutUnit atomTop = state.top;
            if (state.align == Keyword::Top)
                atomTop = lineTop;
            else if (state.align == Keyword::Bottom)
                atomTop = lineBottom - (state.bottom - state.top);
            positionAtomic(box, piece.x + margin.left, top + baseline + atomTop + margin.top);
            recordAtomic(box, piece);
            if (extents[index].hidden)
                m_content.fragments.last().flags |= kFragmentEllipsized;
        } else if (item.type == InlineItemType::OutOfFlow) {
            Box& box = *item.box;
            if (m_content.vertical) {
                const WritingAxes axes(m_block.computed());
                box.staticX = axes.blockReverse ? m_block.width - top : top;
                box.staticY = m_content.sidewaysLeft ? m_block.height - piece.x : piece.x;
            } else {
                const bool inlineOrigin = box.computed().flags & style::kStyleBlockified;
                box.staticX = inlineOrigin ? piece.x : rtlBlock ? m_contentLeft + m_contentWidth : m_contentLeft;
                box.staticY = top + (line.hasContent ? LayoutUnit() : pendingMargin());
                if (!inlineOrigin && followsContent(line, index))
                    box.staticY += lineHeight;
            }
            queueOutOfFlow(box, m_context);
        }
    }
    m_content.fragments[lineFragment].descendants = static_cast<u32>(m_content.fragments.size() - lineFragment - 1);
    if (ellipsis.shape) {
        ellipsis.y = top + baseline - m_root.ascent;
        ellipsis.height = m_root.ascent + m_root.descent;
        ellipsis.baseline = m_root.ascent;
        m_content.ellipses.push(ellipsis);
    }
    scratch.rewind(marker);
    if (line.hasContent) {
        if (!m_result.hasLines)
            m_result.firstBaseline = top + baseline;
        m_result.lastBaseline = top + baseline;
        m_result.hasLines = true;
    }
    m_cursor += lineHeight;
    for (u32 pending : m_pendingFloats)
        positionFloat(*m_content.items[pending].box, m_cursor);
    m_pendingFloats.clear();
}

void LineBuilder::positionAtomic(Box& box, LayoutUnit inlineOffset, LayoutUnit blockOffset)
{
    if (!m_content.vertical) {
        box.x = inlineOffset;
        box.y = blockOffset;
        return;
    }
    const WritingAxes axes(m_block.computed());
    box.x = axes.blockReverse ? m_block.width - blockOffset - box.width : blockOffset;
    box.y = m_content.sidewaysLeft ? m_block.height - inlineOffset - box.height : inlineOffset;
}

void LineBuilder::recordAtomic(Box& box, const LinePiece& piece)
{
    FragmentItem fragment {};
    fragment.type = FragmentType::Atomic;
    fragment.x = box.x;
    fragment.y = box.y;
    fragment.width = box.width;
    fragment.height = box.height;
    fragment.box = &box;
    fragment.item = piece.item;
    fragment.bidiLevel = piece.level;
    m_content.fragments.push(fragment);
}

LayoutUnit LineBuilder::hyphenWidth(const InlineItem& item)
{
    if (m_hyphenItem != &item) {
        text::ShapeResult* shape = shapeHyphen(item, m_context);
        m_hyphenWidth = LayoutUnit::fromRaw(shape->width);
        m_hyphenItem = &item;
        destroyAt(shape);
        memory::deallocate(Pool::Layout, shape, sizeof(text::ShapeResult));
    }
    return m_hyphenWidth;
}

void LineBuilder::restart()
{
    m_itemIndex = 0;
    m_offset = 0;
    m_openStack.clear();
}

u32 LineBuilder::countLines(LayoutUnit width, u32 limit)
{
    m_balancedWidth = width;
    restart();
    LineState line { m_storage.pieces, LayoutUnit(), false, false, false, false };
    u32 lines = 0;
    while (m_itemIndex < m_content.items.size() && lines <= limit) {
        LineSpace space { m_contentLeft, m_contentLeft + m_contentWidth, m_contentTop };
        const u32 item = m_itemIndex, offset = m_offset;
        breakLine(line, space, !lines);
        if (m_itemIndex == item && m_offset == offset)
            return limit + 1;
        if (line.hasContent)
            ++lines;
    }
    return lines;
}

void LineBuilder::balanceLines()
{
    constexpr u32 kMaximumLines = 6;
    if (m_block.computed().text().textWrapStyle != Keyword::Balance || m_lineClamp
        || (m_space.exclusions && !m_space.exclusions->isEmpty()))
        return;
    for (const InlineItem& item : m_content.items) {
        if (item.type == InlineItemType::Floating || item.type == InlineItemType::BlockInInline || item.type == InlineItemType::ForcedBreak)
            return;
    }
    const u32 lines = countLines(LayoutUnit::max(), kMaximumLines);
    LayoutUnit fits = LayoutUnit::max();
    if (lines > 1 && lines <= kMaximumLines) {
        LayoutUnit low = m_contentWidth / static_cast<i32>(lines);
        fits = m_contentWidth;
        while (fits - low > LayoutUnit::fromRaw(1)) {
            const LayoutUnit middle = low + (fits - low) / 2;
            if (countLines(middle, lines) <= lines)
                fits = middle;
            else
                low = middle;
        }
    }
    m_balancedWidth = fits;
}

InlineResult LineBuilder::run()
{
    clearFragments(m_content);
    m_cursor = m_contentTop;
    balanceLines();
    restart();
    LineState line { m_storage.pieces, LayoutUnit(), false, false, false, false };
    bool first = true;
    LayoutUnit clampedBottom = LayoutUnit::indefinite();
    u32 guard = 0;
    while (m_itemIndex < m_content.items.size() && guard++ < 1000000) {
        LineSpace space = lineSpaceAt(m_cursor + pendingMargin(), m_root.lineHeight);
        u32 before = m_itemIndex;
        u32 beforeOffset = m_offset;
        m_committedMark = m_space.exclusions ? m_space.exclusions->mark() : 0;
        m_uncommitted.clear();
        m_besideEarlierFloats = space.available() < m_contentWidth;
        breakLine(line, space, first);
        if (line.blockInInline) {
            layoutBlockInInline(line);
            first = false;
            continue;
        }
        if (line.hasContent || line.forcedBreak)
            settleMargins();
        if (m_itemIndex == before && m_offset == beforeOffset && !line.forcedBreak && line.pieces.size() <= m_lineStartStack.size()) {
            if (space.available() < m_contentWidth && m_space.exclusions) {
                LayoutUnit next = m_space.exclusions->nextChange(m_space.bfcTop + m_cursor, m_root.lineHeight, m_space.bfcLeft + m_contentLeft, m_space.bfcLeft + m_contentLeft + m_contentWidth);
                if (next != LayoutUnit::max()) {
                    m_cursor = next - m_space.bfcTop;
                    continue;
                }
            }
            break;
        }
        const LayoutUnit overflowing = line.hasContent && m_besideEarlierFloats && !endsUnwrapped(line) ? line.width - trailingHang(line) : LayoutUnit();
        if (overflowing > LayoutUnit() && overflowing > space.available() && m_space.exclusions && !m_space.exclusions->isEmpty()) {
            LayoutUnit next = m_space.exclusions->nextChange(m_space.bfcTop + m_cursor, m_root.lineHeight, m_space.bfcLeft + m_contentLeft, m_space.bfcLeft + m_contentLeft + m_contentWidth);
            if (next != LayoutUnit::max()) {
                m_itemIndex = before;
                m_offset = beforeOffset;
                m_space.exclusions->rewind(m_committedMark);
                for (u32 placed : m_uncommitted)
                    m_atomicDone[placed] = 1;
                m_pendingFloats.clear();
                m_openStack.clear();
                for (u32 open : m_lineStartStack)
                    m_openStack.push(open);
                m_cursor = next - m_space.bfcTop;
                continue;
            }
        }
        const bool last = m_lineClamp && !m_lineClamp->reached && line.hasContent && --m_lineClamp->remaining == 0;
        finishLine(line, space, first, last && m_itemIndex < m_content.items.size());
        if (last) {
            m_lineClamp->reached = true;
            clampedBottom = m_cursor;
        }
        m_afterForcedBreak = line.forcedBreak;
        first = false;
    }
    for (u32 pending : m_pendingFloats)
        positionFloat(*m_content.items[pending].box, m_cursor + pendingMargin());
    m_pendingFloats.clear();
    if (!m_space.passesMargins)
        settleMargins();
    m_result.after = m_strut;
    m_result.height = (clampedBottom.isIndefinite() ? m_cursor : clampedBottom) - m_contentTop;
    return m_result;
}

}

static void shiftRelativeInlines(BlockBox& block, const BlockSpace& space, LayoutUnit contentWidth)
{
    auto& content = *block.inlineContent;
    if (!content.relative)
        return;
    LayoutUnit x, y;
    const auto shift = [&](FragmentItem& fragment, const Box* box) {
        if (box && inlineRelativeOffset(*box, block, contentWidth, space.containingHeight, x, y)) {
            fragment.x += x;
            fragment.y += y;
        }
    };
    for (auto& fragment : content.fragments)
        shift(fragment, fragment.box);
    for (auto& ellipsis : content.ellipses) {
        if (ellipsis.end > ellipsis.start)
            shift(ellipsis, content.items[ellipsis.item].box);
    }
    for (auto& item : content.items) {
        if (item.type != InlineItemType::Atomic && item.type != InlineItemType::Floating && item.type != InlineItemType::OutOfFlow && item.type != InlineItemType::BlockInInline)
            continue;
        if (!inlineRelativeOffset(*item.box, block, contentWidth, space.containingHeight, x, y))
            continue;
        item.box->x += x;
        item.box->y += y;
        item.box->staticX += x;
        item.box->staticY += y;
    }
}

InlineResult layoutInlineContent(BlockBox& block, LayoutContext& context, const BlockSpace& space, LayoutUnit contentLeft, LayoutUnit contentTop, LayoutUnit contentWidth)
{
    collectInlineItems(block, context);
    auto& content = *block.inlineContent;
    const WritingAxes axes(block.computed());
    content.vertical = axes.vertical;
    content.sidewaysLeft = block.computed().text().writingMode == Keyword::SidewaysLr;
    if (!axes.vertical) {
        LineBuilder builder(block, context, space, contentLeft, contentTop, contentWidth);
        const InlineResult result = builder.run();
        shiftRelativeInlines(block, space, contentWidth);
        return result;
    }
    const bool reverseInline = content.sidewaysLeft;
    const LayoutUnit inlineStart = reverseInline ? block.border.bottom + block.padding.bottom : contentTop;
    const LayoutUnit blockStart = axes.blockReverse ? block.border.right + block.padding.right : contentLeft;
    ExclusionSpace exclusions;
    BlockSpace logical { block.contentHeight(), contentWidth, LayoutUnit(), LayoutUnit(), &exclusions };
    auto result = LineBuilder(block, context, logical, inlineStart, blockStart, maxUnit(LayoutUnit(), block.contentHeight())).run();
    const auto orient = [&](FragmentItem& fragment) {
        const LayoutUnit x = axes.blockReverse ? block.width - fragment.y - fragment.height : fragment.y;
        const LayoutUnit y = reverseInline ? block.height - fragment.x - fragment.width : fragment.x;
        fragment.x = x;
        fragment.y = y;
        swap(fragment.width, fragment.height);
    };
    for (auto& fragment : content.fragments) {
        if (fragment.type != FragmentType::Atomic)
            orient(fragment);
    }
    for (auto& ellipsis : content.ellipses)
        orient(ellipsis);
    shiftRelativeInlines(block, space, contentWidth);
    return result;
}

namespace {

bool sameEdges(const BoxStrut& first, const BoxStrut& second)
{
    return first.top == second.top && first.right == second.right && first.bottom == second.bottom && first.left == second.left;
}

}

IntrinsicSizes inlineIntrinsicSizes(BlockBox& block, LayoutContext& context, bool& changedEdges)
{
    collectInlineItems(block, context);
    InlineContent& content = *block.inlineContent;
    const auto mode = block.computed().text().writingMode;
    const bool vertical = WritingAxes(block.computed()).vertical;
    bool eachLine;
    bool hanging;
    const auto hasLine = [&] {
        for (const InlineItem& item : content.items) {
            if (item.type != InlineItemType::Floating && item.type != InlineItemType::OutOfFlow && item.type != InlineItemType::BlockInInline && !(item.flags & kItemOutsideMarker))
                return true;
        }
        return false;
    };
    LayoutUnit indent = startsContainer(block) && hasLine() ? textIndent(block.computed(), LayoutUnit(), eachLine, hanging) : LayoutUnit();
    IntrinsicSizes result {};
    LayoutUnit line = indent;
    LayoutUnit run = indent;
    LayoutUnit trailingSpaces;
    bool atLineStart = true;
    auto finishLine = [&]() {
        result.maximum = maxUnit(result.maximum, line - trailingSpaces);
        result.minimum = maxUnit(result.minimum, run);
        line = LayoutUnit();
        run = LayoutUnit();
        trailingSpaces = LayoutUnit();
        atLineStart = true;
    };
    const auto resolveEdges = [&](Box& box, bool withPadding) {
        const BoxStrut margin = box.margin, border = box.border, padding = box.padding;
        if (withPadding)
            resolveBorderAndPadding(box, LayoutUnit());
        resolveMargins(box, LayoutUnit());
        changedEdges |= !sameEdges(margin, box.margin) || !sameEdges(border, box.border) || !sameEdges(padding, box.padding);
    };
    for (InlineItem& item : content.items) {
        switch (item.type) {
        case InlineItemType::OpenTag:
            resolveEdges(*item.box, true);
            line += startEdge(*item.box, mode);
            run += startEdge(*item.box, mode);
            break;
        case InlineItemType::CloseTag:
            line += endEdge(*item.box, mode);
            run += endEdge(*item.box, mode);
            break;
        case InlineItemType::ForcedBreak:
        case InlineItemType::BlockInInline:
            if (item.type == InlineItemType::BlockInInline) {
                IntrinsicSizes child = intrinsicSizes(*item.box, context);
                resolveEdges(*item.box, false);
                if (vertical) {
                    layoutAtomicInline(*item.box, context, context.viewportWidth(), LayoutUnit::indefinite());
                    child.minimum = child.maximum = item.box->height;
                }
                const auto margin = lineEdges(item.box->margin, mode).horizontal();
                result.maximum = maxUnit(result.maximum, child.maximum + margin);
                result.minimum = maxUnit(result.minimum, child.minimum + margin);
            }
            finishLine();
            break;
        case InlineItemType::Atomic:
        case InlineItemType::Floating: {
            if (item.flags & kItemOutsideMarker)
                break;
            IntrinsicSizes child = intrinsicSizes(*item.box, context);
            resolveEdges(*item.box, false);
            if (vertical) {
                layoutAtomicInline(*item.box, context, context.viewportWidth(), LayoutUnit::indefinite());
                child.minimum = child.maximum = item.box->height;
            }
            LayoutUnit margins = lineEdges(item.box->margin, mode).horizontal();
            line += child.maximum + margins;
            bool before = item.type == InlineItemType::Floating || content.breaks[item.start] == text::kLineBreakAllowed;
            if (before) {
                result.minimum = maxUnit(result.minimum, run);
                run = LayoutUnit();
            } else {
                run += trailingSpaces;
            }
            run += child.minimum + margins;
            trailingSpaces = LayoutUnit();
            atLineStart = false;
            if (item.type == InlineItemType::Floating || content.breaks[item.end] == text::kLineBreakAllowed) {
                result.minimum = maxUnit(result.minimum, run);
                run = LayoutUnit();
            }
            break;
        }
        case InlineItemType::Text: {
            if (item.flags & kItemTabs)
                placeTabs(item, item.start, line);
            bool noWrap = item.flags & kItemNoWrap;
            bool anywhere = !noWrap && item.box->computed().text().overflowWrap == Keyword::Anywhere;
            for (u32 position = item.start; position < item.end; ++position) {
                const u32 first = position;
                if (!anywhere && !isSpaceUnit(content.text[position])) {
                    while (position + 1 < item.end && !isSpaceUnit(content.text[position + 1])
                        && (noWrap || content.breaks[position + 1] != text::kLineBreakAllowed))
                        ++position;
                }
                LayoutUnit width = itemWidth(item, first, position + 1);
                bool space = spaceHangs(content, item, position);
                bool collapsible = isCollapsibleSpaceAt(content, item, position);
                if (collapsible && atLineStart)
                    continue;
                atLineStart = false;
                line += width;
                if (space) {
                    trailingSpaces += width;
                } else {
                    run += trailingSpaces + width;
                    trailingSpaces = LayoutUnit();
                }
                u32 next = position + 1;
                bool opportunity = next < content.breaks.size() && content.breaks[next] == text::kLineBreakAllowed && !noWrap;
                if (!opportunity && anywhere && next < item.end && !text::isTrailSurrogate(content.text[next]))
                    opportunity = text::nextGraphemeBoundary(content.text.data() + item.start, item.end - item.start, position - item.start) == next - item.start;
                if (opportunity) {
                    if (breaksAtSoftHyphen(content, item, next)) {
                        text::ShapeResult* hyphen = shapeHyphen(item, context);
                        content.extraShapes.push(hyphen);
                        run += LayoutUnit::fromRaw(hyphen->width);
                    }
                    result.minimum = maxUnit(result.minimum, run);
                    run = LayoutUnit();
                    trailingSpaces = LayoutUnit();
                }
            }
            break;
        }
        case InlineItemType::Control:
            if (isBreakOpportunity(content, item)) {
                result.minimum = maxUnit(result.minimum, run);
                run = LayoutUnit();
                trailingSpaces = LayoutUnit();
            }
            break;
        default:
            break;
        }
    }
    finishLine();
    return result;
}

}
