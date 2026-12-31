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
    float percent { -1 };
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
        grid.columns.push({ {}, {}, width, !isAutoSize(width), collapsed, -1, group ? nullptr : &box, group ? &box : section });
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

using TrackSizes = Vector<LayoutUnit, Pool::Layout>;

struct CellWidths {
    LayoutUnit minimum;
    LayoutUnit maximum;
    float percent { -1 };
    bool constrained { false };
};

constexpr LayoutUnit kUnboundedTableWidth = LayoutUnit(1000000);

template<typename Weight>
void spreadSpace(TrackSizes& sizes, LayoutUnit space, Weight weight)
{
    double total = 0;
    usize last = 0;
    for (usize index = 0; index < sizes.size(); ++index) {
        if (const double share = weight(index); share > 0) {
            total += share;
            last = index;
        }
    }
    if (!(total > 0))
        return;
    LayoutUnit rest = space;
    for (usize index = 0; index < sizes.size(); ++index) {
        const double share = weight(index);
        if (!(share > 0))
            continue;
        const auto addition = index == last ? rest : LayoutUnit::fromRaw(static_cast<i32>(space.raw() * (share / total)));
        sizes[index] += addition;
        rest -= addition;
    }
}

TrackSizes distributeWidth(const TableColumn* columns, usize count, LayoutUnit target)
{
    TrackSizes minimum, percentage, specified, maximum;
    LayoutUnit totals[4];
    LayoutUnit fixedTotal, autoMaximum, constrainedMaximum;
    float percentTotal = 0;
    usize automatic = 0;
    for (usize index = 0; index < count; ++index) {
        const auto& column = columns[index];
        const auto largest = maxUnit(column.minimum, column.maximum);
        minimum.push(column.minimum);
        if (column.percent >= 0) {
            const auto size = maxUnit(column.minimum, target.mulFloat(column.percent / 100));
            percentage.push(size);
            specified.push(size);
            maximum.push(size);
            fixedTotal += size;
            percentTotal += column.percent;
        } else {
            percentage.push(column.minimum);
            specified.push(column.constrained ? largest : column.minimum);
            maximum.push(largest);
            if (column.constrained) {
                fixedTotal += largest;
                constrainedMaximum += column.maximum;
            } else {
                autoMaximum += column.maximum;
                ++automatic;
            }
        }
        totals[0] += minimum.last();
        totals[1] += percentage.last();
        totals[2] += specified.last();
        totals[3] += maximum.last();
    }
    if (target <= totals[0])
        return minimum;
    const TrackSizes* guesses[] { &minimum, &percentage, &specified, &maximum };
    for (usize step = 1; step < 4; ++step) {
        if (target > totals[step])
            continue;
        TrackSizes sizes;
        for (const auto size : *guesses[step - 1])
            sizes.push(size);
        spreadSpace(sizes, target - totals[step - 1], [&](usize index) { return ((*guesses[step])[index] - (*guesses[step - 1])[index]).toFloat(); });
        return sizes;
    }
    const auto space = target - totals[3];
    if (automatic && autoMaximum > LayoutUnit()) {
        TrackSizes sizes;
        bool fits = true;
        for (usize index = 0; index < count; ++index)
            sizes.push(columns[index].percent >= 0 || columns[index].constrained ? maximum[index] : LayoutUnit());
        const auto weight = [&](usize index) { return columns[index].percent >= 0 || columns[index].constrained ? 0.f : columns[index].maximum.toFloat(); };
        spreadSpace(sizes, target - fixedTotal, weight);
        for (usize index = 0; index < count; ++index)
            fits = fits && sizes[index] >= columns[index].minimum;
        if (fits)
            return sizes;
        spreadSpace(maximum, space, weight);
    } else if (automatic) {
        spreadSpace(maximum, space, [&](usize index) { return columns[index].percent < 0 && !columns[index].constrained ? 1.f : 0.f; });
    } else if (constrainedMaximum > LayoutUnit()) {
        spreadSpace(maximum, space, [&](usize index) { return columns[index].percent < 0 && columns[index].constrained ? columns[index].maximum.toFloat() : 0.f; });
    } else if (percentTotal > 0) {
        spreadSpace(maximum, space, [&](usize index) { return columns[index].percent; });
    } else {
        spreadSpace(maximum, space, [](usize) { return 1.f; });
    }
    return maximum;
}

void expandColumnSpan(TableGrid& grid, const TableCell& cell, const CellWidths& width)
{
    auto* columns = grid.columns.data() + cell.column;
    const auto spacing = grid.horizontalSpacing * static_cast<i32>(cell.columns - 1);
    if (width.percent >= 0) {
        float rest = width.percent;
        LayoutUnit weights;
        usize open = 0;
        for (usize index = 0; index < cell.columns; ++index) {
            if (columns[index].percent >= 0) {
                rest -= columns[index].percent;
            } else {
                weights += columns[index].maximum;
                ++open;
            }
        }
        if (rest > 0) {
            for (usize index = 0; index < cell.columns; ++index) {
                if (columns[index].percent < 0)
                    columns[index].percent = weights > LayoutUnit() ? rest * columns[index].maximum.toFloat() / weights.toFloat() : rest / open;
            }
        }
    }
    const auto minimum = distributeWidth(columns, cell.columns, maxUnit({}, width.minimum - spacing));
    const auto maximum = distributeWidth(columns, cell.columns, maxUnit({}, width.maximum - spacing));
    for (usize index = 0; index < cell.columns; ++index) {
        columns[index].minimum = maxUnit(columns[index].minimum, minimum[index]);
        columns[index].maximum = maxUnit(columns[index].maximum, maximum[index]);
    }
}

bool usesFixedLayout(const Box& box)
{
    const auto& style = box.computed().box();
    return style.tableLayout == Keyword::Fixed && !style.width.isAuto() && !style.width.isKeyword(Keyword::MaxContent);
}

CellWidths measureCell(Box& box, LayoutContext& context, bool fixed)
{
    const auto& style = box.computed().box();
    const auto content = contentIntrinsicSizes(box, context);
    resolveBorderAndPadding(box, {});
    CellWidths result { content.minimum, content.maximum };
    const auto limit = [&](const Length& length, LayoutUnit& width) {
        if (isAutoSize(length) || length.isKeyword() || length.hasPercent())
            return false;
        width = specifiedToBorderBox(box, maxUnit({}, resolveLength(length, {})), true);
        return true;
    };
    LayoutUnit width;
    if (limit(style.minWidth, width))
        result.minimum = maxUnit(result.minimum, width);
    const bool hasWidth = limit(style.width, width);
    if (fixed)
        result.minimum = hasWidth ? width : borderPaddingWidth(box);
    if (hasWidth) {
        result.constrained = true;
        result.maximum = width;
    }
    result.maximum = maxUnit(result.minimum, result.maximum);
    if (limit(style.maxWidth, width)) {
        result.minimum = minUnit(result.minimum, width);
        result.maximum = minUnit(result.maximum, width);
    }
    if (style.width.isPercent())
        result.percent = maxUnit({}, LayoutUnit::fromFloat(style.width.percentValue())).toFloat();
    return result;
}

void measureColumns(TableGrid& grid, LayoutContext& context, bool fixed)
{
    for (auto& column : grid.columns) {
        if (!column.constrained)
            continue;
        if (column.width.isPercent())
            column.percent = column.width.percentValue();
        else if (!column.width.hasPercent())
            column.maximum = resolveLength(column.width, {});
        column.constrained = !column.width.hasPercent();
    }
    Vector<const TableCell*, Pool::Layout> spans;
    for (const auto& cell : grid.cells) {
        if (cell.columns > 1) {
            usize at = spans.size();
            spans.push(&cell);
            for (; at && spans[at - 1]->columns > cell.columns; --at)
                spans[at] = spans[at - 1];
            spans[at] = &cell;
            continue;
        }
        const auto width = measureCell(*cell.box, context, fixed);
        auto& column = grid.columns[cell.column];
        column.minimum = maxUnit(column.minimum, width.minimum);
        if (width.constrained && !column.constrained) {
            column.constrained = true;
            column.maximum = maxUnit(column.maximum, width.maximum);
        } else {
            column.maximum = maxUnit(column.maximum, width.maximum);
        }
        column.percent = fmaxf(column.percent, width.percent);
    }
    for (const auto* cell : spans)
        expandColumnSpan(grid, *cell, measureCell(*cell->box, context, fixed));
    float remaining = 100;
    for (auto& column : grid.columns) {
        if (column.percent < 0)
            continue;
        column.percent = fminf(column.percent, remaining);
        remaining -= column.percent;
    }
}

void measureFixedColumns(TableGrid& grid, LayoutContext& context, LayoutUnit available)
{
    for (auto& column : grid.columns) {
        if (column.constrained)
            column.minimum = column.maximum = resolveLength(column.width, available);
    }
    for (const auto& cell : grid.cells) {
        if (cell.row)
            break;
        auto& box = *cell.box;
        const Length& specified = box.computed().box().width;
        if (isAutoSize(specified) || (specified.hasPercent() && !specified.isPercent()))
            continue;
        resolveBorderAndPadding(box, available);
        LayoutUnit width;
        if (!resolveBorderBoxWidth(box, context, available, width))
            continue;
        LayoutUnit rest = box.computed().box().width.hasPercent() ? width : width - grid.horizontalSpacing * static_cast<i32>(cell.columns - 1);
        usize open = 0;
        for (usize index = cell.column; index < cell.column + cell.columns; ++index) {
            if (grid.columns[index].constrained)
                rest -= grid.columns[index].maximum;
            else
                ++open;
        }
        for (usize index = cell.column; index < cell.column + cell.columns; ++index) {
            auto& column = grid.columns[index];
            if (column.constrained)
                continue;
            const auto share = maxUnit({}, rest / static_cast<i32>(open--));
            column.minimum = column.maximum = share;
            column.constrained = true;
            column.width = box.computed().box().width;
            rest -= share;
        }
    }
}

LayoutUnit cellContentHeight(const Box& cell)
{
    auto bottom = cell.border.top + cell.padding.top;
    if (cell.childrenInline()) {
        if (const auto* content = asBlock(&cell)->inlineContent) {
            for (const auto& fragment : content->fragments) {
                if (fragment.type == FragmentType::Line)
                    bottom = maxUnit(bottom, fragment.y + fragment.height);
            }
            for (const auto& item : content->items) {
                if (item.type == InlineItemType::Floating)
                    bottom = maxUnit(bottom, item.box->y + item.box->height + item.box->margin.bottom);
            }
        }
    } else {
        for (const auto* child = cell.firstChild; child; child = child->next) {
            if (!child->isOutOfFlow())
                bottom = maxUnit(bottom, positionInFlow(*child) + child->height + child->margin.bottom);
        }
    }
    return bottom + cell.border.bottom + cell.padding.bottom;
}

LayoutUnit cellBaseline(Box& cell)
{
    const auto baseline = firstLineBaseline(cell);
    return baseline.isIndefinite() ? cell.height - cell.border.bottom - cell.padding.bottom : baseline;
}

template<typename Matches>
bool hasContent(const Box& cell, Matches matches)
{
    if (cell.childrenInline()) {
        const auto* content = asBlock(&cell)->inlineContent;
        if (!content)
            return false;
        for (const auto& item : content->items) {
            if ((item.type == InlineItemType::Atomic || item.type == InlineItemType::BlockInInline) && matches(*item.box))
                return true;
        }
        return false;
    }
    for (const auto* child = cell.firstChild; child; child = child->next) {
        if (child->isInFlow() && matches(*child))
            return true;
    }
    return false;
}

bool hasPercentHeight(const Box& box)
{
    return box.computed().box().height.hasPercent();
}

bool scrollsPercentHeight(const Box& box)
{
    return hasPercentHeight(box) && isScrollContainer(box);
}

bool hasFixedHeight(const Box& cell)
{
    return isDefiniteHeight(cell.computed().box().height, LayoutUnit::indefinite());
}

LayoutUnit spacingWidth(const TableGrid& grid)
{
    return grid.columns.isEmpty() ? LayoutUnit() : grid.horizontalSpacing * static_cast<i32>(grid.columns.size() + 1);
}

TrackSizes distributeFixedColumns(const TableGrid& grid, LayoutUnit width)
{
    TrackSizes sizes;
    LayoutUnit space = width;
    usize flexible = 0;
    LayoutUnit percentTotal;
    for (const auto& column : grid.columns) {
        sizes.push(column.maximum);
        space -= column.maximum;
        flexible += !column.constrained;
        if (column.constrained && column.width.hasPercent())
            percentTotal += column.maximum;
    }
    if (space < LayoutUnit() && percentTotal > LayoutUnit()) {
        LayoutUnit left = maxUnit({}, percentTotal + space);
        float weight = percentTotal.toFloat();
        for (usize index = 0; index < sizes.size(); ++index) {
            if (!grid.columns[index].constrained || !grid.columns[index].width.hasPercent())
                continue;
            const float own = sizes[index].toFloat();
            const LayoutUnit share = weight > 0 ? LayoutUnit::fromFloat(left.toFloat() * own / weight) : LayoutUnit();
            weight -= own;
            left -= share;
            sizes[index] = share;
        }
        return sizes;
    }
    if (space <= LayoutUnit())
        return sizes;
    if (flexible || space == width) {
        spreadSpace(sizes, space, [&](usize index) { return flexible && grid.columns[index].constrained ? 0.f : 1.f; });
        return sizes;
    }
    const bool percent = [&] {
        for (const auto& column : grid.columns) {
            if (!column.width.hasPercent())
                return false;
        }
        return true;
    }();
    spreadSpace(sizes, space, [&](usize index) { return percent || !grid.columns[index].width.hasPercent() ? grid.columns[index].maximum.toFloat() : 0.f; });
    return sizes;
}

}

IntrinsicSizes tableIntrinsicSizes(Box& box, LayoutContext& context)
{
    auto grid = buildGrid(box);
    if (box.computed().text().borderCollapse == Keyword::Collapse && !grid.rows.isEmpty() && !grid.columns.isEmpty())
        resolveCollapsedBorders(box, grid);
    measureColumns(grid, context, usesFixedLayout(box));
    LayoutUnit minimum, maximum, percentMaximum, rest;
    float percent = 0;
    for (const auto& column : grid.columns) {
        const auto largest = maxUnit(column.minimum, column.maximum);
        minimum += column.minimum;
        maximum += largest;
        if (column.percent > 0) {
            percent += column.percent;
            percentMaximum = maxUnit(percentMaximum, minUnit(kUnboundedTableWidth, LayoutUnit::fromFloat(fminf(largest.toFloat() * 100 / column.percent, 1000000))));
        } else {
            rest += largest;
        }
    }
    const bool ignoresPercent = box.parent && box.parent->kind == BoxKind::Flex;
    if (ignoresPercent)
        percentMaximum = {};
    else if (percent >= 100 && rest > LayoutUnit())
        percentMaximum = kUnboundedTableWidth;
    else if (percent > 0 && percent < 100)
        percentMaximum = maxUnit(percentMaximum, LayoutUnit::fromFloat(fminf(rest.toFloat() * 100 / (100 - percent), 1000000)));
    IntrinsicSizes sizes { spacingWidth(grid) + minimum, spacingWidth(grid) + maxUnit(maximum, percentMaximum) };
    for (auto* child = box.firstChild; child; child = child->next) {
        if (child->kind != BoxKind::TableCaption)
            continue;
        const auto caption = intrinsicSizes(*child, context);
        sizes.minimum = maxUnit(sizes.minimum, caption.minimum);
        sizes.maximum = maxUnit(sizes.maximum, caption.maximum);
    }
    return sizes;
}

static void queuePositionedParts(Box& part, LayoutUnit x, LayoutUnit y, LayoutContext& context)
{
    for (Box* child = part.firstChild; child; child = child->next) {
        if (child->isOutOfFlow()) {
            child->staticX = x;
            child->staticY = y;
            queueOutOfFlow(*child, context);
        } else if (child->kind == BoxKind::TableCell) {
            x = child->x + child->width;
        } else {
            if (child->kind == BoxKind::TableRow || child->kind == BoxKind::TableSection)
                queuePositionedParts(*child, LayoutUnit(), LayoutUnit(), context);
            if (child->kind != BoxKind::TableColumn)
                y = child->y + child->height;
        }
    }
}

void layoutTable(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    auto grid = buildGrid(box);
    const bool collapsed = box.computed().text().borderCollapse == Keyword::Collapse && !grid.rows.isEmpty() && !grid.columns.isEmpty();
    auto borders = collapsed ? resolveCollapsedBorders(box, grid) : GridBorders();
    const bool fixed = usesFixedLayout(box);
    const auto spacing = spacingWidth(grid);
    const auto columnSpace = maxUnit({}, box.contentWidth() - spacing);
    if (fixed)
        measureFixedColumns(grid, context, columnSpace);
    else
        measureColumns(grid, context, false);
    auto widths = fixed ? distributeFixedColumns(grid, columnSpace) : distributeWidth(grid.columns.data(), grid.columns.size(), columnSpace);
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
    LayoutUnit minimumHeight = fixedHeight;
    if (minimumHeight.isIndefinite()) {
        resolveBorderBoxHeight(box, containingHeight, minimumHeight);
        const LayoutUnit least = clampBorderBoxHeight(box, LayoutUnit(), containingHeight);
        if (context.measuredContent != &box && least > borderPaddingHeight(box))
            minimumHeight = maxUnit(minimumHeight, least);
    }
    for (auto& row : grid.rows) {
        resolveBorderAndPadding(*row.box, gridWidth);
        resolveBorderBoxHeight(*row.box, LayoutUnit::indefinite(), row.height);
    }
    for (auto& cell : grid.cells) {
        const auto width = offsets[cell.column + cell.columns] - offsets[cell.column] - grid.horizontalSpacing;
        resolveBorderAndPadding(*cell.box, fullGridWidth);
        const bool scrolls = !minimumHeight.isIndefinite() && !hasFixedHeight(*cell.box) && hasContent(*cell.box, scrollsPercentHeight);
        layoutWithSize(*cell.box, context, width, scrolls ? borderPaddingHeight(*cell.box) : LayoutUnit::indefinite(), LayoutUnit::indefinite());
        cell.naturalHeight = cellContentHeight(*cell.box);
        if (scrolls)
            cell.box->height = cell.naturalHeight;
        cell.baseline = cellBaseline(*cell.box);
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
    for (const auto& entry : grid.sections) {
        LayoutUnit height;
        if (!entry.rows || !resolveBorderBoxHeight(*entry.box, LayoutUnit::indefinite(), height))
            continue;
        TrackSizes heights;
        height -= grid.verticalSpacing * static_cast<i32>(entry.rows - 1);
        for (usize index = entry.firstRow; index < entry.firstRow + entry.rows; ++index) {
            heights.push(grid.rows[index].height);
            height -= grid.rows[index].height;
        }
        if (height <= LayoutUnit())
            continue;
        const bool empty = [&] {
            for (const auto size : heights) {
                if (size > LayoutUnit())
                    return false;
            }
            return true;
        }();
        spreadSpace(heights, height, [&](usize index) { return empty ? 1.f : grid.rows[entry.firstRow + index].height.toFloat(); });
        for (usize index = 0; index < entry.rows; ++index)
            grid.rows[entry.firstRow + index].height = heights[index];
    }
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
    const bool withoutRows = grid.rows.isEmpty();
    const auto isBody = [](const Box& part) { return part.computed().display() == Keyword::TableRowGroup; };
    i32 bodies = 0;
    if (withoutRows) {
        free = maxUnit({}, free - grid.verticalSpacing);
        for (const auto& entry : grid.sections)
            bodies += isBody(*entry.box);
    }
    for (const auto& entry : grid.sections) {
        if (entry.rows)
            continue;
        auto& empty = *entry.box;
        empty.x = contentX + (withoutRows ? LayoutUnit() : grid.horizontalSpacing);
        empty.y = entry.firstRow < grid.rows.size() ? grid.rows[entry.firstRow].position : cursor;
        empty.width = withoutRows ? LayoutUnit() : maxUnit({}, gridWidth - grid.horizontalSpacing * 2);
        empty.height = {};
        if (withoutRows && isBody(empty)) {
            empty.height = free / bodies--;
            free -= empty.height;
            cursor += empty.height;
        }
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
        if ((!minimumHeight.isIndefinite() || hasFixedHeight(part)) && hasContent(part, hasPercentHeight)) {
            layoutWithSize(part, context, fullWidth, part.height, LayoutUnit::indefinite());
            cell.naturalHeight = cellContentHeight(part);
            cell.baseline = cellBaseline(part);
        }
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
        if (shift > LayoutUnit())
            shiftContents(part, shift);
        part.baseline = cell.baseline + shift;
    }
    if (collapsed)
        buildBorderSegments(static_cast<TableBox&>(box), grid, borders, visibleOffsets, contentX);
    captions(true);
    box.height = maxUnit(minimumHeight - collapsedHeight, cursor + box.border.bottom + box.padding.bottom);
    queuePositionedParts(box, box.border.left + box.padding.left, box.border.top + box.padding.top, context);
    layoutOutOfFlowDescendants(box, context);
}

}
