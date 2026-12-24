#include "layout/algorithms.h"
#include "layout/box_model.h"
#include "layout/inline_content.h"

#include <stdlib.h>

namespace mh::layout {

namespace {

struct TableColumn {
    LayoutUnit minimum;
    LayoutUnit maximum;
    Length width;
    bool constrained { false };
    bool collapsed { false };
    Box* box { nullptr };
    Box* section { nullptr };
};

struct TableRow {
    Box* box;
    Box* section;
    LayoutUnit height;
    LayoutUnit position;
    bool collapsed;
    LayoutUnit baseline {};
    LayoutUnit descent {};
};

struct TableCell {
    Box* box;
    usize row;
    usize column;
    usize rows;
    usize columns;
    LayoutUnit naturalHeight {};
    LayoutUnit baseline {};
};

struct TableGrid {
    Vector<TableColumn, Pool::Layout> columns;
    Vector<TableRow, Pool::Layout> rows;
    Vector<TableCell, Pool::Layout> cells;
    struct Section {
        Box* box;
        usize firstRow;
        usize rows;
    };
    Vector<Section, Pool::Layout> sections;
    LayoutUnit horizontalSpacing;
    LayoutUnit verticalSpacing;
};

usize span(const Box& box, StringView attribute, usize maximum, bool allowZero)
{
    if (!dom::isElement(box.node) || !dom::isHtml(dom::asElement(box.node)))
        return 1;
    auto text = dom::attribute(dom::asElement(box.node), attribute).trimmedAsciiWhitespace();
    if (text.startsWith("+"))
        text = text.substring(1);
    if (text.isEmpty() || !isAsciiDigit(text[0]))
        return 1;
    usize value = 0;
    for (const char digit : text) {
        if (!isAsciiDigit(digit))
            break;
        value = value * 10 + static_cast<usize>(digit - '0');
        if (value >= maximum)
            return maximum;
    }
    return !allowZero && !value ? 1 : value;
}

void addColumns(TableGrid& grid, Box& box, const Length& inherited, bool groupCollapsed = false, Box* section = nullptr)
{
    const auto& own = box.computed().box().width;
    const auto& width = !isAutoSize(own) ? own : inherited;
    const bool collapsed = groupCollapsed || box.computed().text().visibility == Keyword::Collapse;
    if (box.firstChild) {
        for (auto* column = box.firstChild; column; column = column->next) {
            if (column->kind == BoxKind::TableColumn)
                addColumns(grid, *column, width, collapsed, &box);
        }
        return;
    }
    const auto count = span(box, "span", 1000, false);
    const bool group = box.computed().display() == Keyword::TableColumnGroup;
    for (usize index = 0; index < count; ++index)
        grid.columns.push({ {}, {}, width, !isAutoSize(width), collapsed, group ? nullptr : &box, group ? &box : section });
}

void addSection(TableGrid& grid, Box* section, Box* first, Box* end)
{
    const auto firstRow = grid.rows.size();
    const bool groupCollapsed = section && section->computed().text().visibility == Keyword::Collapse;
    for (auto* row = first; row != end; row = row->next) {
        if (row->kind == BoxKind::TableRow)
            grid.rows.push({ row, section, {}, {}, groupCollapsed || row->computed().text().visibility == Keyword::Collapse });
    }
    if (section)
        grid.sections.push({ section, firstRow, grid.rows.size() - firstRow });
    Vector<usize, Pool::Layout> coveredUntil;
    for (usize row = firstRow; row < grid.rows.size(); ++row) {
        usize column = 0;
        for (auto* cell = grid.rows[row].box->firstChild; cell; cell = cell->next) {
            if (cell->kind != BoxKind::TableCell || cell->isOutOfFlow())
                continue;
            const auto columns = span(*cell, "colspan", 1000, false);
            const auto requestedRows = span(*cell, "rowspan", 65534, true);
            const auto remainingRows = grid.rows.size() - row;
            const auto rows = requestedRows && requestedRows < remainingRows ? requestedRows : remainingRows;
            for (usize index = column; index < coveredUntil.size() && index < column + columns; ++index) {
                if (coveredUntil[index] > row)
                    column = index + 1;
            }
            if (coveredUntil.size() < column + columns)
                coveredUntil.resize(column + columns);
            for (usize index = column; index < column + columns; ++index)
                if (coveredUntil[index] < row + rows)
                    coveredUntil[index] = row + rows;
            grid.cells.push({ cell, row, column, rows, columns });
            column += columns;
        }
    }
    if (grid.columns.size() < coveredUntil.size())
        grid.columns.resize(coveredUntil.size());
}

TableGrid buildGrid(Box& box)
{
    TableGrid grid;
    if (box.computed().text().borderCollapse != Keyword::Collapse) {
        const auto& spacing = box.computed().text().borderSpacing;
        grid.horizontalSpacing = resolveLength(spacing.first, {});
        grid.verticalSpacing = resolveLength(spacing.second, {});
    }
    Box* header = nullptr;
    Box* footer = nullptr;
    for (auto* child = box.firstChild; child; child = child->next) {
        if (child->kind == BoxKind::TableColumn) {
            addColumns(grid, *child, child->computed().box().width);
        } else if (child->kind == BoxKind::TableSection) {
            const auto display = child->computed().display();
            if (!header && display == Keyword::TableHeaderGroup)
                header = child;
            if (!footer && display == Keyword::TableFooterGroup)
                footer = child;
        }
    }
    if (header)
        addSection(grid, header, header->firstChild, nullptr);
    for (auto* child = box.firstChild; child;) {
        if (child->kind == BoxKind::TableRow) {
            auto* end = child->next;
            while (end && end->kind == BoxKind::TableRow)
                end = end->next;
            addSection(grid, nullptr, child, end);
            child = end;
            continue;
        }
        if (child->kind == BoxKind::TableSection && child != header && child != footer)
            addSection(grid, child, child->firstChild, nullptr);
        child = child->next;
    }
    if (footer)
        addSection(grid, footer, footer->firstChild, nullptr);
    return grid;
}

enum class BorderOrigin : u8 { Table, ColumnGroup, Column, RowGroup, Row, Cell };

struct GridEdge {
    usize line;
    usize track;
    bool horizontal;

    bool operator==(const GridEdge&) const = default;
};

struct GridEdgeHash {
    static u32 hash(const GridEdge& edge)
    {
        return combineHash(combineHash(static_cast<u32>(edge.line), static_cast<u32>(edge.track)), edge.horizontal);
    }
    static bool equal(const GridEdge& a, const GridEdge& b) { return a == b; }
};

struct TableBorder {
    LayoutUnit width;
    Keyword style;
    u32 color;
    BorderOrigin origin;
    usize row;
    usize column;
};

u8 borderRank(Keyword style)
{
    switch (style) {
    case Keyword::Hidden: return 10;
    case Keyword::Double: return 9;
    case Keyword::Solid: return 8;
    case Keyword::Dashed: return 7;
    case Keyword::Dotted: return 6;
    case Keyword::Ridge: return 5;
    case Keyword::Outset: return 4;
    case Keyword::Groove: return 3;
    case Keyword::Inset: return 2;
    default: return 0;
    }
}

bool winsBorder(const TableBorder& candidate, const TableBorder& current)
{
    const bool hidden = candidate.style == Keyword::Hidden;
    if (hidden != (current.style == Keyword::Hidden))
        return hidden;
    if (candidate.width != current.width)
        return candidate.width > current.width;
    const auto a = borderRank(candidate.style);
    const auto b = borderRank(current.style);
    if (a != b)
        return a > b;
    if (candidate.origin != current.origin)
        return candidate.origin > current.origin;
    if (candidate.column != current.column)
        return candidate.column < current.column;
    return candidate.row < current.row;
}

using GridBorders = HashMap<GridEdge, TableBorder, GridEdgeHash, Pool::Layout>;

void addBorders(GridBorders& borders, const Box& box, usize row, usize column, usize rows, usize columns,
    BorderOrigin origin, bool rtl)
{
    const auto& style = box.computed();
    const auto& border = style.border();
    const LayoutUnit widths[] {
        LayoutUnit::fromFloat(border.borderTopWidth.value()), LayoutUnit::fromFloat(border.borderRightWidth.value()),
        LayoutUnit::fromFloat(border.borderBottomWidth.value()), LayoutUnit::fromFloat(border.borderLeftWidth.value()),
    };
    const Keyword styles[] { border.borderTopStyle, border.borderRightStyle, border.borderBottomStyle, border.borderLeftStyle };
    const style::StyleColor colors[] { border.borderTopColor, border.borderRightColor, border.borderBottomColor, border.borderLeftColor };
    for (u32 side = 0; side < 4; ++side) {
        if (!borderRank(styles[side]) || (!widths[side].raw() && styles[side] != Keyword::Hidden))
            continue;
        const bool horizontal = !(side & 1);
        const auto first = horizontal ? column : row;
        const auto count = horizontal ? columns : rows;
        const auto line = horizontal ? row + (side == 2 ? rows : 0)
            : column + ((side == 1) != rtl ? columns : 0);
        const TableBorder candidate { widths[side], styles[side], colors[side].resolve(style.color()), origin, row, column };
        for (usize track = first; track < first + count; ++track) {
            const GridEdge edge { line, track, horizontal };
            auto found = borders.add(edge, candidate);
            if (!found.isNew && winsBorder(candidate, *found.value))
                *found.value = candidate;
        }
    }
}

LayoutUnit borderWidth(const GridBorders& borders, GridEdge edge)
{
    const auto* border = borders.find(edge);
    return border && border->style != Keyword::Hidden ? border->width : LayoutUnit();
}

BoxStrut borderInsets(const GridBorders& borders, usize row, usize column, usize rows, usize columns, bool rtl)
{
    LayoutUnit top, right, bottom, left;
    for (usize index = column; index < column + columns; ++index) {
        top = maxUnit(top, borderWidth(borders, { row, index, true }));
        bottom = maxUnit(bottom, borderWidth(borders, { row + rows, index, true }));
    }
    for (usize index = row; index < row + rows; ++index) {
        const auto start = borderWidth(borders, { column, index, false });
        const auto end = borderWidth(borders, { column + columns, index, false });
        left = maxUnit(left, rtl ? end : start);
        right = maxUnit(right, rtl ? start : end);
    }
    return { top / 2, right / 2, bottom / 2, left / 2 };
}

void addColumnBorders(GridBorders& borders, const Box& column, usize rows, usize& index, bool rtl)
{
    const auto start = index;
    bool group = column.computed().display() == Keyword::TableColumnGroup;
    if (column.firstChild && group) {
        for (const auto* child = column.firstChild; child; child = child->next) {
            if (child->kind == BoxKind::TableColumn)
                addColumnBorders(borders, *child, rows, index, rtl);
        }
    }
    if (start == index)
        index += span(column, "span", 1000, false);
    addBorders(borders, column, 0, start, rows, index - start,
        group ? BorderOrigin::ColumnGroup : BorderOrigin::Column, rtl);
}

GridBorders resolveCollapsedBorders(Box& table, const TableGrid& grid)
{
    GridBorders borders;
    const auto rowCount = grid.rows.size();
    const auto columnCount = grid.columns.size();
    const bool rtl = table.computed().rightToLeft();
    addBorders(borders, table, 0, 0, rowCount, columnCount, BorderOrigin::Table, rtl);
    usize column = 0;
    for (auto* child = table.firstChild; child; child = child->next) {
        if (child->kind == BoxKind::TableColumn)
            addColumnBorders(borders, *child, rowCount, column, rtl);
    }
    for (usize index = 0; index < rowCount;) {
        auto* section = grid.rows[index].section;
        const auto first = index;
        do {
            auto* row = grid.rows[index].box;
            row->flags |= kBoxCollapsedBorder;
            addBorders(borders, *row, index, 0, 1, columnCount, BorderOrigin::Row, rtl);
            ++index;
        } while (index < rowCount && grid.rows[index].section == section);
        if (section) {
            section->flags |= kBoxCollapsedBorder;
            addBorders(borders, *section, first, 0, index - first, columnCount, BorderOrigin::RowGroup, rtl);
        }
    }
    for (const auto& cell : grid.cells) {
        if (cell.rows > 1 || cell.columns > 1) {
            Vector<GridEdge, Pool::Layout> suppressed;
            borders.forEach([&](GridEdge edge, const TableBorder& border) {
                if (border.origin == BorderOrigin::Cell)
                    return;
                const auto lineStart = edge.horizontal ? cell.row : cell.column;
                const auto lineEnd = lineStart + (edge.horizontal ? cell.rows : cell.columns);
                const auto trackStart = edge.horizontal ? cell.column : cell.row;
                const auto trackEnd = trackStart + (edge.horizontal ? cell.columns : cell.rows);
                if (edge.line > lineStart && edge.line < lineEnd && edge.track >= trackStart && edge.track < trackEnd)
                    suppressed.push(edge);
            });
            for (const auto edge : suppressed)
                borders.remove(edge);
        }
        addBorders(borders, *cell.box, cell.row, cell.column, cell.rows, cell.columns, BorderOrigin::Cell, rtl);
    }
    for (const auto& cell : grid.cells) {
        cell.box->flags |= kBoxCollapsedBorder;
        cell.box->border = borderInsets(borders, cell.row, cell.column, cell.rows, cell.columns, rtl);
    }
    table.flags |= kBoxCollapsedBorder;
    table.border = borderInsets(borders, 0, 0, rowCount, columnCount, rtl);
    table.padding = {};
    return borders;
}

void buildBorderSegments(TableBox& table, const TableGrid& grid, const GridBorders& borders,
    const Vector<LayoutUnit, Pool::Layout>& offsets, LayoutUnit originX)
{
    table.collapsedBorders.clear();
    if (grid.rows.isEmpty() || grid.columns.isEmpty())
        return;
    const bool rtl = table.computed().rightToLeft();
    const auto rowEnd = grid.rows.last().position + grid.rows.last().height;
    const auto columnEnd = offsets.last();
    auto x = [&](usize column) { return originX + (rtl ? columnEnd - offsets[column] : offsets[column]); };
    auto y = [&](usize row) { return row < grid.rows.size() ? grid.rows[row].position : rowEnd; };
    borders.forEach([&](GridEdge edge, const TableBorder& border) {
        if ((edge.horizontal ? grid.columns[edge.track].collapsed : grid.rows[edge.track].collapsed)
            || !border.width.raw() || border.style == Keyword::Hidden || !(border.color & 255))
            return;
        auto cap = [&](usize line) {
            auto width = borderWidth(borders, { line, edge.line, !edge.horizontal });
            if (edge.line)
                width = maxUnit(width, borderWidth(borders, { line, edge.line - 1, !edge.horizontal }));
            return width / 2;
        };
        const auto half = border.width / 2;
        LayoutUnit left, top, width, height;
        if (edge.horizontal) {
            const auto a = x(edge.track);
            const auto b = x(edge.track + 1);
            const auto first = cap(edge.track + (rtl ? 1 : 0));
            const auto last = cap(edge.track + (rtl ? 0 : 1));
            left = minUnit(a, b) - first;
            width = maxUnit(a, b) - left + last;
            top = y(edge.line) - half;
            height = border.width;
        } else {
            left = x(edge.line) - half;
            width = border.width;
            top = y(edge.track) - cap(edge.track);
            height = y(edge.track + 1) - top + cap(edge.track + 1);
        }
        const auto precedence = (static_cast<i64>(border.width.raw()) << 8)
            | (static_cast<i64>(borderRank(border.style)) << 3) | static_cast<i64>(border.origin);
        table.collapsedBorders.push({ left, top, width, height, border.width, precedence, border.color, border.style, edge.horizontal });
    });
    if (table.collapsedBorders.size() > 1) {
        qsort(table.collapsedBorders.data(), table.collapsedBorders.size(), sizeof(CollapsedBorderSegment),
            [](const void* a, const void* b) {
                const auto& first = *static_cast<const CollapsedBorderSegment*>(a);
                const auto& second = *static_cast<const CollapsedBorderSegment*>(b);
                if (first.precedence != second.precedence)
                    return first.precedence < second.precedence ? -1 : 1;
                if (first.y != second.y)
                    return first.y > second.y ? -1 : 1;
                if (first.x != second.x)
                    return first.x > second.x ? -1 : 1;
                return int(first.horizontal) - int(second.horizontal);
            });
    }
}

void expandColumnSpan(TableGrid& grid, usize start, usize count, LayoutUnit total, bool minimum)
{
    auto member = minimum ? &TableColumn::minimum : &TableColumn::maximum;
    LayoutUnit delta = total - grid.horizontalSpacing * static_cast<i32>(count - 1);
    for (usize index = start; index < start + count; ++index)
        delta -= grid.columns[index].*member;
    if (delta <= LayoutUnit())
        return;
    for (usize offset = 0; offset < count; ++offset) {
        const auto share = delta / static_cast<i32>(count - offset);
        grid.columns[start + offset].*member += share;
        delta -= share;
    }
}

void measureColumns(TableGrid& grid, LayoutContext& context, LayoutUnit available, bool fixed)
{
    for (auto& column : grid.columns) {
        if (column.constrained && (!column.width.hasPercent() || !available.isIndefinite()))
            column.minimum = column.maximum = resolveLength(column.width, available);
    }
    for (const auto& cell : grid.cells) {
        if (fixed && cell.row)
            break;
        auto& box = *cell.box;
        if (fixed && isAutoSize(box.computed().box().width))
            continue;
        auto width = fixed ? IntrinsicSizes {} : intrinsicSizes(box, context);
        resolveBorderAndPadding(box, available);
        LayoutUnit specified;
        if (resolveBorderBoxWidth(box, available, specified)) {
            width.minimum = maxUnit(width.minimum, specified);
            width.maximum = maxUnit(width.maximum, specified);
        }
        if (cell.columns == 1) {
            auto& column = grid.columns[cell.column];
            if (fixed && column.constrained)
                continue;
            column.minimum = maxUnit(column.minimum, width.minimum);
            column.maximum = maxUnit(column.maximum, width.maximum);
            column.constrained |= fixed;
        }
        if (cell.columns > 1) {
            expandColumnSpan(grid, cell.column, cell.columns, width.minimum, true);
            expandColumnSpan(grid, cell.column, cell.columns, width.maximum, false);
        }
    }
    for (auto& column : grid.columns)
        column.maximum = maxUnit(column.maximum, column.minimum);
}

LayoutUnit spacingWidth(const TableGrid& grid)
{
    return grid.columns.isEmpty() ? LayoutUnit() : grid.horizontalSpacing * static_cast<i32>(grid.columns.size() + 1);
}

Vector<LayoutUnit, Pool::Layout> distributeColumns(const TableGrid& grid, LayoutUnit width, bool fixed)
{
    Vector<LayoutUnit, Pool::Layout> sizes;
    LayoutUnit space = width;
    LayoutUnit growth;
    usize flexible = 0;
    for (const auto& column : grid.columns) {
        sizes.push(column.minimum);
        space -= column.minimum;
        growth += column.maximum - column.minimum;
        if (!fixed || !column.constrained)
            ++flexible;
    }
    if (space <= LayoutUnit())
        return sizes;
    if (!fixed && growth > LayoutUnit()) {
        const float ratio = minUnit(space, growth).toFloat() / growth.toFloat();
        for (usize index = 0; index < sizes.size(); ++index) {
            const auto increment = minUnit(space, (grid.columns[index].maximum - grid.columns[index].minimum).mulFloat(ratio));
            sizes[index] += increment;
            space -= increment;
        }
    }
    const bool distributeToAll = !flexible;
    if (distributeToAll)
        flexible = sizes.size();
    for (usize index = 0; index < sizes.size(); ++index) {
        if (fixed && grid.columns[index].constrained && !distributeToAll)
            continue;
        const auto share = space / static_cast<i32>(flexible--);
        sizes[index] += share;
        space -= share;
    }
    return sizes;
}

}

IntrinsicSizes tableIntrinsicSizes(Box& box, LayoutContext& context)
{
    auto grid = buildGrid(box);
    if (box.computed().text().borderCollapse == Keyword::Collapse && !grid.rows.isEmpty() && !grid.columns.isEmpty())
        resolveCollapsedBorders(box, grid);
    measureColumns(grid, context, LayoutUnit::indefinite(), false);
    IntrinsicSizes sizes { spacingWidth(grid), spacingWidth(grid) };
    for (const auto& column : grid.columns) {
        sizes.minimum += column.minimum;
        sizes.maximum += column.maximum;
    }
    for (auto* child = box.firstChild; child; child = child->next) {
        if (child->kind != BoxKind::TableCaption)
            continue;
        const auto caption = intrinsicSizes(*child, context);
        sizes.minimum = maxUnit(sizes.minimum, caption.minimum);
        sizes.maximum = maxUnit(sizes.maximum, caption.maximum);
    }
    return sizes;
}

void layoutTable(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    auto grid = buildGrid(box);
    const bool collapsed = box.computed().text().borderCollapse == Keyword::Collapse && !grid.rows.isEmpty() && !grid.columns.isEmpty();
    auto borders = collapsed ? resolveCollapsedBorders(box, grid) : GridBorders();
    const bool fixed = box.computed().box().tableLayout == Keyword::Fixed && !isAutoSize(box.computed().box().width);
    const auto spacing = spacingWidth(grid);
    measureColumns(grid, context, maxUnit({}, box.contentWidth() - spacing), fixed);
    auto widths = distributeColumns(grid, box.contentWidth() - spacing, fixed);
    Vector<LayoutUnit, Pool::Layout> offsets;
    LayoutUnit inlineEnd = widths.isEmpty() ? LayoutUnit() : grid.horizontalSpacing;
    offsets.push(inlineEnd);
    for (auto width : widths) {
        inlineEnd += width + grid.horizontalSpacing;
        offsets.push(inlineEnd);
    }
    box.width = maxUnit(box.width, inlineEnd + borderPaddingWidth(box));
    const auto fullGridWidth = box.contentWidth();
    Vector<LayoutUnit, Pool::Layout> visibleOffsets;
    visibleOffsets.push(widths.isEmpty() ? LayoutUnit() : grid.horizontalSpacing);
    LayoutUnit collapsedWidth;
    for (usize index = 0; index < widths.size(); ++index) {
        const auto advance = widths[index] + grid.horizontalSpacing;
        if (grid.columns[index].collapsed)
            collapsedWidth += advance;
        visibleOffsets.push(offsets[index + 1] - collapsedWidth);
    }
    box.width = maxUnit(borderPaddingWidth(box), box.width - collapsedWidth);
    const auto gridWidth = box.contentWidth();
    const auto contentX = box.border.left + box.padding.left;
    LayoutUnit cursor = box.border.top + box.padding.top;
    auto captions = [&](bool bottom) {
        for (auto* child = box.firstChild; child; child = child->next) {
            if (child->kind != BoxKind::TableCaption || (child->computed().text().captionSide == Keyword::Bottom) != bottom)
                continue;
            layoutFormattingRoot(*child, context, gridWidth, containingHeight, false);
            child->x = contentX + child->margin.left;
            child->y = cursor + child->margin.top;
            cursor += child->marginBoxHeight();
        }
    };
    captions(false);
    for (auto& row : grid.rows) {
        resolveBorderAndPadding(*row.box, gridWidth);
        resolveBorderBoxHeight(*row.box, LayoutUnit::indefinite(), row.height);
    }
    for (auto& cell : grid.cells) {
        const auto width = offsets[cell.column + cell.columns] - offsets[cell.column] - grid.horizontalSpacing;
        resolveBorderAndPadding(*cell.box, fullGridWidth);
        layoutWithSize(*cell.box, context, width, LayoutUnit::indefinite(), LayoutUnit::indefinite());
        auto contentBottom = cell.box->border.top + cell.box->padding.top;
        if (cell.box->childrenInline()) {
            if (const auto* content = asBlock(cell.box)->inlineContent) {
                for (const auto& fragment : content->fragments) {
                    if (fragment.type == FragmentType::Line)
                        contentBottom = maxUnit(contentBottom, fragment.y + fragment.height);
                }
            }
        } else {
            for (const auto* child = cell.box->firstChild; child; child = child->next) {
                if (child->isInFlow())
                    contentBottom = maxUnit(contentBottom, child->y + child->height + child->margin.bottom);
            }
        }
        cell.naturalHeight = contentBottom + cell.box->border.bottom + cell.box->padding.bottom;
        cell.baseline = firstLineBaseline(*cell.box);
        if (cell.baseline.isIndefinite())
            cell.baseline = cell.box->height - cell.box->border.bottom - cell.box->padding.bottom;
        const auto align = cell.box->computed().box().verticalAlign.keywordValue();
        if (align != Keyword::Top && align != Keyword::Middle && align != Keyword::Bottom) {
            auto& row = grid.rows[cell.row];
            row.baseline = maxUnit(row.baseline, cell.baseline);
            if (cell.rows == 1)
                row.descent = maxUnit(row.descent, cell.naturalHeight - cell.baseline);
        }
        if (cell.rows == 1)
            grid.rows[cell.row].height = maxUnit(grid.rows[cell.row].height, cell.box->height);
    }
    for (auto& row : grid.rows)
        row.height = maxUnit(row.height, row.baseline + row.descent);
    for (auto& cell : grid.cells) {
        if (cell.rows < 2)
            continue;
        auto remaining = cell.box->height - grid.verticalSpacing * static_cast<i32>(cell.rows - 1);
        for (usize index = 0; index < cell.rows; ++index)
            remaining -= grid.rows[cell.row + index].height;
        for (usize index = 0; remaining > LayoutUnit() && index < cell.rows; ++index) {
            const auto addition = remaining / static_cast<i32>(cell.rows - index);
            grid.rows[cell.row + index].height += addition;
            remaining -= addition;
        }
    }
    LayoutUnit minimumHeight = fixedHeight;
    if (minimumHeight.isIndefinite())
        resolveBorderBoxHeight(box, containingHeight, minimumHeight);
    LayoutUnit rowsHeight = grid.verticalSpacing * static_cast<i32>(grid.rows.size() + 1);
    LayoutUnit distributable;
    for (const auto& row : grid.rows) {
        rowsHeight += row.height;
        distributable += row.height;
    }
    const bool distributeByHeight = distributable > LayoutUnit();
    auto free = maxUnit({}, minimumHeight - borderPaddingHeight(box) - rowsHeight);
    if (!grid.rows.isEmpty())
        cursor += grid.verticalSpacing;
    Box* section = nullptr;
    LayoutUnit collapsedHeight;
    Vector<LayoutUnit, Pool::Layout> removedHeight;
    removedHeight.push(collapsedHeight);
    for (usize index = 0; index < grid.rows.size(); ++index) {
        auto& row = grid.rows[index];
        if (section != row.section) {
            section = row.section;
            if (section) {
                section->x = contentX + grid.horizontalSpacing;
                section->y = cursor;
                section->width = maxUnit({}, gridWidth - grid.horizontalSpacing * 2);
                section->height = {};
            }
        }
        LayoutUnit share;
        if (distributeByHeight && row.height > LayoutUnit() && distributable > LayoutUnit()) {
            share = LayoutUnit::fromRaw(static_cast<i64>(free.raw()) * row.height.raw() / distributable.raw());
            distributable -= row.height;
        } else if (!distributeByHeight) {
            share = free / static_cast<i32>(grid.rows.size() - index);
        }
        free -= share;
        row.height += share;
        if (row.collapsed) {
            collapsedHeight += row.height + grid.verticalSpacing;
            row.height = {};
        }
        removedHeight.push(collapsedHeight);
        row.position = cursor;
        row.box->x = section ? LayoutUnit() : contentX + grid.horizontalSpacing;
        row.box->y = section ? cursor - section->y : cursor;
        row.box->width = maxUnit({}, gridWidth - grid.horizontalSpacing * 2);
        row.box->height = row.height;
        if (section)
            section->height = row.box->y + row.height;
        if (!row.collapsed)
            cursor += row.height + grid.verticalSpacing;
    }
    for (const auto& entry : grid.sections) {
        if (entry.rows)
            continue;
        auto& empty = *entry.box;
        empty.x = contentX + grid.horizontalSpacing;
        empty.y = entry.firstRow < grid.rows.size() ? grid.rows[entry.firstRow].position : cursor;
        empty.width = {};
        empty.height = {};
    }
    const auto columnTop = grid.rows.isEmpty() ? cursor : grid.rows.first().position;
    const auto columnBottom = grid.rows.isEmpty() ? cursor : grid.rows.last().position + grid.rows.last().height;
    auto assignColumns = [&](bool groups) {
        for (usize first = 0; first < grid.columns.size();) {
            auto* part = groups ? grid.columns[first].section : grid.columns[first].box;
            usize end = first + 1;
            while (end < grid.columns.size() && (groups ? grid.columns[end].section : grid.columns[end].box) == part)
                ++end;
            if (part) {
                const auto left = visibleOffsets[first];
                const auto width = maxUnit({}, visibleOffsets[end] - left - grid.horizontalSpacing);
                const auto x = contentX + (box.computed().rightToLeft() ? gridWidth - left - width : left);
                const auto* parent = groups ? nullptr : grid.columns[first].section;
                part->x = x - (parent ? parent->x : LayoutUnit());
                part->y = parent ? LayoutUnit() : columnTop;
                part->width = width;
                part->height = maxUnit({}, columnBottom - columnTop);
            }
            first = end;
        }
    };
    assignColumns(true);
    assignColumns(false);
    for (auto& cell : grid.cells) {
        const auto& first = grid.rows[cell.row];
        const auto& last = grid.rows[cell.row + cell.rows - 1];
        const auto left = visibleOffsets[cell.column];
        const auto right = visibleOffsets[cell.column + cell.columns] - grid.horizontalSpacing;
        const auto fullWidth = offsets[cell.column + cell.columns] - offsets[cell.column] - grid.horizontalSpacing;
        auto& part = *cell.box;
        part.flags &= ~(kBoxCollapsedCell | kBoxClippedTableSpan);
        part.x = box.computed().rightToLeft() ? gridWidth - right - grid.horizontalSpacing : left - grid.horizontalSpacing;
        part.y = {};
        part.height = maxUnit({}, last.position + last.height - first.position - (last.collapsed ? grid.verticalSpacing : LayoutUnit()));
        const bool noColumns = visibleOffsets[cell.column] == visibleOffsets[cell.column + cell.columns] && fullWidth.raw();
        bool noRows = first.collapsed;
        for (usize index = 1; noRows && index < cell.rows; ++index)
            noRows = grid.rows[cell.row + index].collapsed;
        if (noColumns || noRows)
            part.flags |= kBoxCollapsedCell;
        if (right - left < fullWidth || removedHeight[cell.row] != removedHeight[cell.row + cell.rows])
            part.flags |= kBoxClippedTableSpan;
        part.width = maxUnit({}, right - left);
        const auto align = part.computed().box().verticalAlign.keywordValue();
        LayoutUnit shift;
        const auto extra = maxUnit({}, part.height - cell.naturalHeight);
        if (align == Keyword::Bottom)
            shift = extra;
        else if (align == Keyword::Middle)
            shift = extra / 2;
        else if (align != Keyword::Top)
            shift = maxUnit({}, first.baseline - cell.baseline);
        if (shift > LayoutUnit()) {
            if (part.childrenInline()) {
                if (auto* content = asBlock(&part)->inlineContent) {
                    for (auto& fragment : content->fragments)
                        fragment.y += shift;
                    for (auto& ellipsis : content->ellipses)
                        ellipsis.y += shift;
                }
            }
            for (auto* child = part.firstChild; child; child = child->next) {
                child->y += shift;
                child->staticY += shift;
            }
        }
        part.baseline = cell.baseline + shift;
    }
    if (collapsed)
        buildBorderSegments(static_cast<TableBox&>(box), grid, borders, visibleOffsets, contentX);
    captions(true);
    box.height = maxUnit(minimumHeight - collapsedHeight, cursor + box.border.bottom + box.padding.bottom);
    layoutOutOfFlowDescendants(box, context);
}

}
