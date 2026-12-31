#include "layout/algorithms.h"

#include "layout/box_model.h"

namespace mh::layout {

namespace {

enum class BreakAvoidance : u8 {
    None,
    Preferred,
    Required,
};

struct ColumnShift {
    LayoutUnit x;
    LayoutUnit y;
};

struct ColumnPiece {
    LayoutUnit top;
    LayoutUnit bottom;
    LayoutUnit start;
    ColumnShift shift;
    u32 region;
    BreakAvoidance avoidance;
    bool forced;
    bool spans;
};

struct ColumnNode {
    Box* box;
    LayoutUnit top;
    u32 first;
    u32 last;
    u32 end;
};

bool forcesColumnBreak(Keyword value)
{
    return value == Keyword::Column || value == Keyword::Always || value == Keyword::All;
}

bool avoidsColumnBreak(Keyword value)
{
    return value == Keyword::Avoid || value == Keyword::AvoidColumn;
}

bool scrollsVisibly(Keyword overflow)
{
    return overflow == Keyword::Auto || overflow == Keyword::Scroll || overflow == Keyword::Overlay;
}

bool splitsAcrossColumns(const Box& box)
{
    if ((box.kind != BoxKind::Block && box.kind != BoxKind::Flex && box.kind != BoxKind::Grid)
        || box.isOutOfFlow() || box.isFloating() || box.has(kBoxMultiColumn | kBoxButton | kBoxFieldset))
        return false;
    const ComputedStyle& style = box.computed();
    if (style.text().writingMode != Keyword::HorizontalTb || lineClampOf(style) || containsSize(box, false))
        return false;
    if (box.has(kBoxClipsOverflow) && (scrollsVisibly(style.box().overflowX) || scrollsVisibly(style.box().overflowY)))
        return false;
    return box.kind != BoxKind::Block || !box.childrenInline() || asBlock(&box)->inlineContent;
}

class ColumnFlow {
public:
    ColumnFlow(Box& container, const ColumnGeometry& geometry, LayoutUnit top)
        : m_container(container)
        , m_geometry(geometry)
        , m_top(top)
        , m_floatBottom(top)
    {
    }

    void collect()
    {
        if (m_container.childrenInline()) {
            collectLines(m_container, LayoutUnit());
            return;
        }
        const Box* legend = renderedLegend(m_container);
        for (Box* child = m_container.firstChild; child; child = child->next) {
            if (child != legend)
                collectBox(*child, LayoutUnit(), LayoutUnit());
        }
    }

    LayoutUnit distribute(LayoutUnit bottom, LayoutUnit available, bool balance)
    {
        const u32 count = static_cast<u32>(m_pieces.size());
        LayoutUnit segmentTop = m_top, offset;
        u32 region = 0;
        for (u32 first = 0; first < count;) {
            ColumnPiece& leading = m_pieces[first];
            if (leading.spans) {
                leading.shift.y = offset;
                leading.region = region++;
                segmentTop = leading.start;
                ++first;
                continue;
            }
            u32 end = first + 1;
            while (end < count && !m_pieces[end].spans)
                ++end;
            const LayoutUnit extent = maxUnit(LayoutUnit(), (end < count ? m_pieces[end].top : bottom) - segmentTop);
            const LayoutUnit remaining = available.isIndefinite() ? available : maxUnit(LayoutUnit(), available - (segmentTop + offset - m_top));
            const LayoutUnit height = distributeSegment(first, end, segmentTop, offset, extent, remaining, balance, region);
            offset += height - extent;
            first = end;
        }
        return bottom + offset - m_top;
    }

    void relocate()
    {
        if (m_pieces.isEmpty())
            return;
        if (m_container.childrenInline())
            relocateLines(m_container, 0, static_cast<u32>(m_pieces.size()) - 1, LayoutUnit(), {});
        for (u32 index = 0; index < m_nodes.size(); index = m_nodes[index].end)
            relocateNode(index, {});
    }

private:
    LayoutUnit startOf(u32 column) const { return column ? m_pieces[m_starts[column]].start : m_segmentTop; }

    LayoutUnit columnOffset(u32 column) const
    {
        const i64 stride = static_cast<i64>((m_geometry.width + m_geometry.gap).raw()) * column;
        const LayoutUnit offset = LayoutUnit::fromRaw(static_cast<i32>(stride > LayoutUnit::kMaxRaw ? LayoutUnit::kMaxRaw : stride));
        return m_container.has(kBoxRtl) ? m_container.contentWidth() - m_geometry.width - offset : offset;
    }

    LayoutUnit distributeSegment(u32 first, u32 end, LayoutUnit top, LayoutUnit offset, LayoutUnit extent, LayoutUnit available, bool balance, u32& region)
    {
        m_first = first;
        m_end = end;
        m_segmentTop = top;
        LayoutUnit height = available.isIndefinite() ? LayoutUnit::max() : maxUnit(available, LayoutUnit::fromRaw(1));
        if (balance)
            height = minUnit(height, balancedHeight(extent));
        const u32 columns = place(height);
        LayoutUnit used = extent;
        for (u32 column = 0; column < columns; ++column) {
            const u32 limit = column + 1 < columns ? m_starts[column + 1] : end;
            const ColumnShift shift { columnOffset(column), top + offset - startOf(column) };
            for (u32 index = m_starts[column]; index < limit; ++index) {
                m_pieces[index].shift = shift;
                m_pieces[index].region = region;
                used = maxUnit(used, m_pieces[index].bottom - top);
            }
            ++region;
        }
        return minUnit(used, height);
    }

    void addPiece(LayoutUnit top, LayoutUnit bottom)
    {
        const BreakAvoidance avoidance = !m_pieces.isEmpty() && top < m_floatBottom ? BreakAvoidance::Required : BreakAvoidance::None;
        m_pieces.push({ top, maxUnit(top, bottom), top, {}, 0, avoidance, false, false });
    }

    void avoidBreakBefore(u32 piece)
    {
        if (m_pieces[piece].avoidance == BreakAvoidance::None)
            m_pieces[piece].avoidance = BreakAvoidance::Preferred;
    }

    void collectLines(Box& box, LayoutUnit y)
    {
        const InlineContent& content = *asBlock(&box)->inlineContent;
        const u32 first = static_cast<u32>(m_pieces.size());
        for (const FragmentItem& fragment : content.fragments) {
            if (fragment.type == FragmentType::Line)
                addPiece(y + fragment.y, y + fragment.y + fragment.height);
        }
        const u32 count = static_cast<u32>(m_pieces.size()) - first;
        const auto& text = box.computed().text();
        const u32 orphans = text.orphans > 0 ? static_cast<u32>(text.orphans) : 1;
        const u32 widows = text.widows > 0 ? static_cast<u32>(text.widows) : 1;
        for (u32 line = 1; line < count; ++line) {
            if (line < orphans || count - line < widows)
                avoidBreakBefore(first + line);
        }
        for (const InlineItem& item : content.items) {
            if (item.type != InlineItemType::Floating)
                continue;
            const LayoutUnit top = y + item.box->y - item.box->margin.top;
            const LayoutUnit bottom = top + item.box->marginBoxHeight();
            if (!count) {
                addPiece(top, bottom);
            } else {
                for (u32 line = first; line < first + count; ++line) {
                    if (m_pieces[line].top > top && m_pieces[line].top < bottom)
                        m_pieces[line].avoidance = BreakAvoidance::Required;
                }
                m_pieces.last().bottom = maxUnit(m_pieces.last().bottom, bottom);
            }
            m_floatBottom = maxUnit(m_floatBottom, bottom);
        }
    }

    void collectRows(Box& box, LayoutUnit y)
    {
        Vector<Box*, Pool::Layout> items;
        for (Box* child = box.firstChild; child; child = child->next) {
            if (child->isOutOfFlow()) {
                const u32 index = static_cast<u32>(m_nodes.size());
                const u32 piece = static_cast<u32>(m_pieces.size());
                m_nodes.push({ child, y, piece, piece, index + 1 });
                continue;
            }
            usize position = items.size();
            items.push(child);
            for (; position && items[position - 1]->y > child->y; --position)
                items[position] = items[position - 1];
            items[position] = child;
        }
        LayoutUnit rowBottom;
        for (usize position = 0; position < items.size(); ++position) {
            Box& item = *items[position];
            const LayoutUnit top = y + item.y - item.margin.top;
            const LayoutUnit bottom = y + item.y + item.height;
            const auto& style = item.computed().layout();
            if (!position || top >= rowBottom) {
                addPiece(top, bottom);
                m_pieces.last().forced = m_breakAfter;
                if (m_avoidAfter)
                    avoidBreakBefore(static_cast<u32>(m_pieces.size()) - 1);
                m_breakAfter = m_avoidAfter = false;
            } else {
                m_pieces.last().bottom = maxUnit(m_pieces.last().bottom, bottom);
            }
            rowBottom = m_pieces.last().bottom;
            m_pieces.last().forced |= forcesColumnBreak(style.breakBefore);
            if (avoidsColumnBreak(style.breakBefore))
                avoidBreakBefore(static_cast<u32>(m_pieces.size()) - 1);
            m_breakAfter |= forcesColumnBreak(style.breakAfter);
            m_avoidAfter |= avoidsColumnBreak(style.breakAfter);
            const u32 index = static_cast<u32>(m_nodes.size());
            const u32 piece = static_cast<u32>(m_pieces.size()) - 1;
            m_nodes.push({ &item, top, piece, piece, index + 1 });
        }
    }

    void collectBox(Box& box, LayoutUnit x, LayoutUnit y)
    {
        const u32 node = static_cast<u32>(m_nodes.size());
        const u32 first = static_cast<u32>(m_pieces.size());
        LayoutUnit offsetX, offsetY;
        if (box.has(kBoxRelative))
            relativeOffset(box, m_geometry.width, LayoutUnit::indefinite(), offsetX, offsetY);
        const LayoutUnit top = y + box.y - offsetY;
        m_nodes.push({ &box, top, first, first, node + 1 });
        if (box.isOutOfFlow() || box.has(kBoxOutsideMarker))
            return;
        if (box.has(kBoxColumnSpan) && spannedColumns(box) == &m_container) {
            const Box& parent = *box.parent;
            ColumnPiece piece {};
            piece.top = top - box.margin.top;
            piece.bottom = top + box.height;
            piece.start = piece.bottom + box.margin.bottom;
            piece.shift.x = m_container.border.left + m_container.padding.left - x - parent.border.left - parent.padding.left;
            piece.spans = true;
            m_pieces.push(piece);
            m_breakAfter = m_avoidAfter = false;
            m_floatBottom = piece.bottom;
            return;
        }
        const auto& style = box.computed().layout();
        const bool forced = m_breakAfter || forcesColumnBreak(style.breakBefore);
        const bool avoided = m_avoidAfter || avoidsColumnBreak(style.breakBefore);
        m_breakAfter = m_avoidAfter = false;
        LayoutUnit bottom = top + box.height;
        if (box.isFloating()) {
            bottom += box.margin.bottom;
            addPiece(top - box.margin.top, bottom);
            m_floatBottom = maxUnit(m_floatBottom, bottom);
        } else if (splitsAcrossColumns(box)) {
            if (box.kind != BoxKind::Block) {
                collectRows(box, top);
            } else if (box.childrenInline()) {
                collectLines(box, top);
            } else {
                for (Box* child = box.firstChild; child; child = child->next)
                    collectBox(*child, x + box.x - offsetX, top);
            }
        }
        if (m_pieces.size() == first)
            addPiece(top, bottom);
        const u32 last = static_cast<u32>(m_pieces.size()) - 1;
        ColumnPiece& leading = m_pieces[first];
        if (!leading.spans) {
            leading.top = minUnit(leading.top, top);
            leading.start = minUnit(leading.start, leading.top);
        }
        if (!m_pieces[last].spans)
            m_pieces[last].bottom = maxUnit(m_pieces[last].bottom, bottom);
        if (forced && !leading.spans) {
            leading.forced = true;
            leading.start = minUnit(leading.start, top - box.margin.top);
        } else if (avoided) {
            avoidBreakBefore(first);
        }
        if (avoidsColumnBreak(style.breakInside)) {
            for (u32 index = first + 1; index <= last; ++index)
                avoidBreakBefore(index);
        }
        m_breakAfter |= forcesColumnBreak(style.breakAfter);
        m_avoidAfter |= avoidsColumnBreak(style.breakAfter);
        m_nodes[node].last = last;
        m_nodes[node].end = static_cast<u32>(m_nodes.size());
    }

    u32 place(LayoutUnit height)
    {
        m_starts.clear();
        m_starts.push(m_first);
        u32 first = m_first, open = 0, avoided = 0;
        for (u32 index = first + 1; index < m_end; ++index) {
            const ColumnPiece& piece = m_pieces[index];
            u32 next = 0;
            if (index > first) {
                if (piece.avoidance == BreakAvoidance::None)
                    open = index;
                else if (piece.avoidance == BreakAvoidance::Preferred)
                    avoided = index;
                if (piece.forced)
                    next = index;
                else if (piece.bottom - startOf(static_cast<u32>(m_starts.size()) - 1) > height)
                    next = open > first ? open : avoided > first ? avoided : 0;
            }
            if (!next)
                continue;
            m_starts.push(next);
            first = index = next;
        }
        return static_cast<u32>(m_starts.size());
    }

    LayoutUnit balancedHeight(LayoutUnit extent)
    {
        LayoutUnit tallest = LayoutUnit::fromRaw(1), total = extent, groupTop = m_segmentTop;
        for (u32 index = m_first; index < m_end; ++index) {
            const ColumnPiece& piece = m_pieces[index];
            if (index > m_first && (piece.forced || piece.avoidance == BreakAvoidance::None))
                groupTop = piece.start;
            tallest = maxUnit(tallest, piece.bottom - groupTop);
            total = maxUnit(total, piece.bottom - m_segmentTop);
        }
        total = maxUnit(total, tallest);
        const u32 forced = place(total);
        const u32 target = forced > m_geometry.count ? forced : m_geometry.count;
        const i32 share = static_cast<i32>((static_cast<i64>(extent.raw()) + target - 1) / target);
        i32 low = tallest.raw() > share ? tallest.raw() : share, high = total.raw();
        while (low < high) {
            const i32 middle = low + (high - low) / 2;
            if (place(LayoutUnit::fromRaw(middle)) <= target)
                high = middle;
            else
                low = middle + 1;
        }
        return LayoutUnit::fromRaw(low);
    }

    static void shiftBox(Box& box, const ColumnShift& shift)
    {
        box.x += shift.x;
        box.y += shift.y;
        box.staticX += shift.x;
        box.staticY += shift.y;
    }

    ColumnShift relativeShift(u32 piece, const ColumnShift& parent) const
    {
        const ColumnShift& shift = m_pieces[piece].shift;
        return { shift.x - parent.x, shift.y - parent.y };
    }

    void relocateLines(Box& box, u32 first, u32 last, LayoutUnit y, const ColumnShift& parent)
    {
        InlineContent& content = *asBlock(&box)->inlineContent;
        const auto pieceAt = [&](LayoutUnit top) {
            u32 piece = first;
            while (piece < last && m_pieces[piece + 1].top <= top)
                ++piece;
            return piece;
        };
        for (InlineItem& item : content.items) {
            if (item.type == InlineItemType::Floating || item.type == InlineItemType::BlockInInline)
                shiftBox(*item.box, relativeShift(pieceAt(y + item.box->y - item.box->margin.top), parent));
            else if (item.type == InlineItemType::OutOfFlow)
                shiftBox(*item.box, relativeShift(pieceAt(y + item.box->staticY), parent));
        }
        for (FragmentItem& ellipsis : content.ellipses) {
            const ColumnShift shift = relativeShift(pieceAt(y + ellipsis.y + ellipsis.height / 2), parent);
            ellipsis.x += shift.x;
            ellipsis.y += shift.y;
        }
        u32 piece = first;
        ColumnShift shift;
        for (FragmentItem& fragment : content.fragments) {
            if (fragment.type == FragmentType::Line)
                shift = relativeShift(piece++, parent);
            fragment.x += shift.x;
            fragment.y += shift.y;
            if (fragment.type == FragmentType::Atomic)
                shiftBox(*fragment.box, shift);
        }
    }

    void relocateNode(u32 index, const ColumnShift& parent)
    {
        const ColumnNode& node = m_nodes[index];
        Box& box = *node.box;
        const u32 limit = static_cast<u32>(m_pieces.size()) - 1;
        const u32 first = node.first < limit ? node.first : limit;
        const u32 last = node.last < limit ? node.last : limit;
        if (m_pieces[first].region == m_pieces[last].region && (!m_pieces[first].spans || node.end == index + 1)) {
            shiftBox(box, relativeShift(first, parent));
            return;
        }
        ColumnShift lowest { columnOffset(0), LayoutUnit() }, highest = lowest;
        bool located = false;
        LayoutUnit top = LayoutUnit::max(), bottom = LayoutUnit::min();
        const LayoutUnit boxBottom = node.top + box.height;
        for (u32 piece = first; piece <= last; ++piece) {
            if (piece != first && m_pieces[piece].top >= boxBottom)
                break;
            const ColumnShift& shift = m_pieces[piece].shift;
            if (!m_pieces[piece].spans) {
                lowest.x = located ? minUnit(lowest.x, shift.x) : shift.x;
                highest.x = located ? maxUnit(highest.x, shift.x) : shift.x;
                located = true;
            }
            top = minUnit(top, (piece == first ? node.top : m_pieces[piece].top) + shift.y);
            bottom = maxUnit(bottom, (piece == last ? boxBottom : minUnit(m_pieces[piece].bottom, boxBottom)) + shift.y);
        }
        lowest.y = top - node.top;
        shiftBox(box, { lowest.x - parent.x, lowest.y - parent.y });
        box.width += highest.x - lowest.x;
        box.height = maxUnit(LayoutUnit(), bottom - top);
        box.flags = (box.flags | kBoxNeedsLayout) & ~kBoxOverflowValid;
        static_cast<FlowBox&>(box).clearPaintRecords();
        if (box.kind == BoxKind::Block && box.childrenInline())
            relocateLines(box, first, last, node.top, lowest);
        for (u32 child = index + 1; child < node.end; child = m_nodes[child].end)
            relocateNode(child, lowest);
    }

    Box& m_container;
    ColumnGeometry m_geometry;
    LayoutUnit m_top;
    LayoutUnit m_floatBottom;
    LayoutUnit m_segmentTop;
    u32 m_first { 0 };
    u32 m_end { 0 };
    Vector<ColumnPiece, Pool::Layout> m_pieces;
    Vector<ColumnNode, Pool::Layout> m_nodes;
    Vector<u32, Pool::Layout> m_starts;
    bool m_breakAfter { false };
    bool m_avoidAfter { false };
};

}

LayoutUnit columnGapOf(const ComputedStyle& style, LayoutUnit contentWidth)
{
    const Length& gap = style.layout().columnGap;
    if (gap.isKeyword())
        return LayoutUnit::fromFloat(style.font().fontSize);
    return maxUnit(LayoutUnit(), resolveLength(gap, contentWidth));
}

ColumnGeometry columnGeometry(const Box& box, LayoutUnit contentWidth)
{
    const auto& style = box.computed().layout();
    const LayoutUnit gap = columnGapOf(box.computed(), contentWidth);
    i64 count = style.columnCount > 0 ? style.columnCount : LayoutUnit::kMaxRaw;
    if (!style.columnWidth.isAuto()) {
        const i64 wanted = maxUnit(LayoutUnit::fromRaw(1), resolveLength(style.columnWidth, LayoutUnit())).raw();
        const i64 fitting = (static_cast<i64>(contentWidth.raw()) + gap.raw()) / (wanted + gap.raw());
        count = fitting < count ? fitting : count;
    }
    if (count < 1)
        count = 1;
    const i64 width = (contentWidth.raw() - (count - 1) * gap.raw()) / count;
    return { static_cast<u32>(count), LayoutUnit::fromRaw(width > 0 ? static_cast<i32>(width) : 0), gap };
}

Box* spannedColumns(const Box& box)
{
    if (!box.isInFlow())
        return nullptr;
    for (Box* parent = box.parent; parent; parent = parent->parent) {
        if (parent->has(kBoxMultiColumn))
            return parent;
        if (parent->kind != BoxKind::Block || parent->has(kBoxFormattingRoot) || !splitsAcrossColumns(*parent) || establishesTransformContext(*parent))
            return nullptr;
    }
    return nullptr;
}

void includeSpanningSizes(Box& box, LayoutContext& context, IntrinsicSizes& sizes)
{
    if (box.childrenInline())
        return;
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->has(kBoxColumnSpan) && spannedColumns(*child)) {
            const IntrinsicSizes own = intrinsicSizes(*child, context);
            const BoxStrut saved = child->margin;
            resolveMargins(*child, LayoutUnit());
            const LayoutUnit margins = child->margin.horizontal();
            child->margin = saved;
            sizes.minimum = maxUnit(sizes.minimum, own.minimum + margins);
            sizes.maximum = maxUnit(sizes.maximum, own.maximum + margins);
        } else if (child->kind == BoxKind::Block && !child->has(kBoxFormattingRoot)) {
            includeSpanningSizes(*child, context, sizes);
        }
    }
}

LayoutUnit distributeColumns(Box& box, const ColumnGeometry& geometry, LayoutUnit top, LayoutUnit bottom, LayoutUnit available)
{
    ColumnFlow flow(box, geometry, top);
    flow.collect();
    const LayoutUnit height = flow.distribute(bottom, available, box.computed().layout().columnFill != Keyword::Auto);
    flow.relocate();
    return height;
}

}
