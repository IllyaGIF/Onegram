#include "layout/algorithms.h"
#include "layout/box_model.h"
#include "layout/writing_axes.h"

namespace mh::layout {

namespace {

using css::ValueKind;
using style::Value;

struct Alignment {
    Keyword position;
    bool last;
    bool safe;
};

Alignment alignmentOf(const style::TreeRef& tree, Keyword fallback)
{
    Alignment result { fallback, false, false };
    const Value* value = tree.get();
    if (!value)
        return result;
    if (value->isKeyword()) {
        result.position = value->keywordValue();
        return result;
    }
    if (value->kind != ValueKind::List)
        return result;
    for (u32 index = 0; index < value->count; ++index) {
        const Value& item = value->items()[index];
        if (!item.isKeyword())
            continue;
        Keyword keyword = item.keywordValue();
        if (keyword == Keyword::Last)
            result.last = true;
        else if (keyword == Keyword::Safe)
            result.safe = true;
        else if (keyword != Keyword::Unsafe && keyword != Keyword::First && keyword != Keyword::Legacy)
            result.position = keyword;
    }
    return result;
}

struct FlexItem {
    Box* box;
    LayoutUnit base;
    LayoutUnit hypothetical;
    LayoutUnit target;
    LayoutUnit minimum;
    LayoutUnit maximum;
    LayoutUnit mainMargins;
    LayoutUnit crossMargins;
    LayoutUnit cross;
    LayoutUnit baseline;
    float grow;
    float shrink;
    bool frozen;
    bool deferredMinimum;
    bool autoMainStart;
    bool autoMainEnd;
    bool autoCrossStart;
    bool autoCrossEnd;
    Alignment align;
    i32 order;
};

struct FlexLine {
    u32 start;
    u32 end;
    LayoutUnit cross;
    LayoutUnit offset;
    LayoutUnit baseline;
    LayoutUnit endBaseline {};
};

bool isRowDirection(Keyword direction)
{
    return direction != Keyword::Column && direction != Keyword::ColumnReverse;
}

LayoutUnit gapValue(const Length& gap, LayoutUnit basis)
{
    if (gap.isKeyword())
        return LayoutUnit();
    return maxUnit(LayoutUnit(), resolveLength(gap, basis));
}

LayoutUnit mainMinimum(Box& item, LayoutContext& context, bool row, LayoutUnit containerMain)
{
    const style::StyleBoxData& data = item.computed().box();
    const Length& minimum = row ? data.minWidth : data.minHeight;
    if (!minimum.isAuto()) {
        if (isAutoSize(minimum) || (minimum.hasPercent() && containerMain.isIndefinite()))
            return row ? borderPaddingWidth(item) : borderPaddingHeight(item);
        return specifiedToBorderBox(item, resolveLength(minimum, containerMain), row);
    }
    if (item.has(kBoxClipsOverflow))
        return row ? borderPaddingWidth(item) : borderPaddingHeight(item);
    if (!row)
        return borderPaddingHeight(item);
    LayoutUnit content = contentIntrinsicSizes(item, context).minimum;
    LayoutUnit specified;
    if (resolveBorderBoxWidth(item, containerMain, specified))
        content = minUnit(content, specified);
    const Length& maximum = data.maxWidth;
    if (!isAutoSize(maximum) && !(maximum.hasPercent() && containerMain.isIndefinite()))
        content = minUnit(content, specifiedToBorderBox(item, resolveLength(maximum, containerMain), true));
    return content;
}

LayoutUnit mainMaximum(Box& item, bool row, LayoutUnit containerMain)
{
    const style::StyleBoxData& data = item.computed().box();
    const Length& maximum = row ? data.maxWidth : data.maxHeight;
    if (isAutoSize(maximum) || (maximum.hasPercent() && containerMain.isIndefinite()))
        return LayoutUnit::max();
    return specifiedToBorderBox(item, resolveLength(maximum, containerMain), row);
}

LayoutUnit crossSizeOf(Box& item, LayoutContext& context, bool row, LayoutUnit main, LayoutUnit crossAvailable, LayoutUnit containingHeight, LayoutUnit fixedCross)
{
    if (row) {
        layoutWithSize(item, context, main, fixedCross, containingHeight);
        return item.height;
    }
    LayoutUnit width = fixedCross;
    if (width.isIndefinite()) {
        if (!resolveUsedWidth(item, context, crossAvailable, width))
            width = shrinkToFit(item, context, crossAvailable);
    }
    layoutWithSize(item, context, width, main, containingHeight);
    return item.width;
}

void resolveFlexibleLengths(FlexItem* items, u32 count, LayoutUnit available)
{
    LayoutUnit used;
    for (u32 index = 0; index < count; ++index)
        used += items[index].hypothetical + items[index].mainMargins;
    bool growing = used < available;
    for (u32 index = 0; index < count; ++index) {
        FlexItem& item = items[index];
        item.target = item.hypothetical;
        item.frozen = (growing ? item.grow : item.shrink) == 0 || (growing && item.base > item.hypothetical) || (!growing && item.base < item.hypothetical);
    }
    LayoutUnit initialFree = available;
    for (u32 index = 0; index < count; ++index)
        initialFree -= items[index].frozen ? items[index].target + items[index].mainMargins : items[index].base + items[index].mainMargins;
    for (u32 iteration = 0; iteration < count + 1; ++iteration) {
        bool unfrozen = false;
        float factors = 0;
        LayoutUnit free = available;
        for (u32 index = 0; index < count; ++index) {
            const FlexItem& item = items[index];
            free -= (item.frozen ? item.target : item.base) + item.mainMargins;
            if (!item.frozen) {
                unfrozen = true;
                factors += growing ? item.grow : item.shrink * item.base.toFloat();
            }
        }
        if (!unfrozen)
            break;
        if (growing) {
            float sum = 0;
            for (u32 index = 0; index < count; ++index) {
                if (!items[index].frozen)
                    sum += items[index].grow;
            }
            if (sum < 1) {
                LayoutUnit scaled = LayoutUnit::fromFloat(initialFree.toFloat() * sum);
                if (scaled < free)
                    free = scaled;
            }
        } else {
            float sum = 0;
            for (u32 index = 0; index < count; ++index) {
                if (!items[index].frozen)
                    sum += items[index].shrink;
            }
            if (sum < 1) {
                LayoutUnit scaled = LayoutUnit::fromFloat(initialFree.toFloat() * sum);
                if (scaled > free)
                    free = scaled;
            }
        }
        LayoutUnit totalViolation;
        for (u32 index = 0; index < count; ++index) {
            FlexItem& item = items[index];
            if (item.frozen)
                continue;
            LayoutUnit size = item.base;
            if (factors > 0) {
                float ratio = growing ? item.grow / factors : item.shrink * item.base.toFloat() / factors;
                size = item.base + LayoutUnit::fromFloat(free.toFloat() * ratio);
            }
            LayoutUnit clamped = clampUnit(size, item.minimum, maxUnit(item.minimum, item.maximum));
            totalViolation += clamped - size;
            item.target = clamped;
        }
        for (u32 index = 0; index < count; ++index) {
            FlexItem& item = items[index];
            if (item.frozen)
                continue;
            LayoutUnit size = item.base;
            if (factors > 0) {
                float ratio = growing ? item.grow / factors : item.shrink * item.base.toFloat() / factors;
                size = item.base + LayoutUnit::fromFloat(free.toFloat() * ratio);
            }
            if (totalViolation == LayoutUnit())
                item.frozen = true;
            else if (totalViolation > LayoutUnit() && item.target > size)
                item.frozen = true;
            else if (totalViolation < LayoutUnit() && item.target < size)
                item.frozen = true;
        }
        if (totalViolation == LayoutUnit())
            break;
    }
}

}

IntrinsicSizes flexIntrinsicSizes(Box& box, LayoutContext& context)
{
    const style::StyleLayoutData& layout = box.computed().layout();
    const WritingAxes axes(box.computed());
    const bool columnGap = isRowDirection(layout.flexDirection);
    const bool row = columnGap != axes.vertical;
    bool wrap = layout.flexWrap != Keyword::Nowrap;
    IntrinsicSizes result {};
    LayoutUnit gap = gapValue(columnGap ? layout.columnGap : layout.rowGap, LayoutUnit());
    u32 count = 0;
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->isOutOfFlow())
            continue;
        IntrinsicSizes sizes = intrinsicSizes(*child, context);
        BoxStrut saved = child->margin;
        resolveMargins(*child, LayoutUnit());
        LayoutUnit margins = child->margin.horizontal();
        child->margin = saved;
        if (row) {
            result.maximum += sizes.maximum + margins + (count ? gap : LayoutUnit());
            if (wrap)
                result.minimum = maxUnit(result.minimum, sizes.minimum + margins);
            else
                result.minimum += sizes.minimum + margins + (count ? gap : LayoutUnit());
        } else {
            result.maximum = maxUnit(result.maximum, sizes.maximum + margins);
            result.minimum = maxUnit(result.minimum, sizes.minimum + margins);
        }
        ++count;
    }
    return result;
}

void layoutFlex(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    const ComputedStyle& style = box.computed();
    const style::StyleLayoutData& layout = style.layout();
    Keyword direction = layout.flexDirection;
    const WritingAxes axes(style);
    const bool inlineMain = isRowDirection(direction);
    const bool row = inlineMain != axes.vertical;
    const bool reverse = direction == Keyword::RowReverse || direction == Keyword::ColumnReverse;
    const bool logicalMainReverse = inlineMain ? axes.inlineReverse : axes.blockReverse;
    const bool mainReverse = reverse != logicalMainReverse;
    const bool logicalCrossReverse = inlineMain ? axes.blockReverse : axes.inlineReverse;
    bool wrap = layout.flexWrap != Keyword::Nowrap;
    bool wrapReverse = layout.flexWrap == Keyword::WrapReverse;
    LayoutUnit contentWidth = maxUnit(LayoutUnit(), box.contentWidth());
    LayoutUnit specifiedHeight;
    bool definiteHeight = resolveOwnHeight(box, context, containingHeight, specifiedHeight);
    if (!fixedHeight.isIndefinite()) {
        definiteHeight = true;
        specifiedHeight = fixedHeight;
    }
    LayoutUnit contentHeight = definiteHeight ? maxUnit(LayoutUnit(), specifiedHeight - borderPaddingHeight(box)) : LayoutUnit::indefinite();
    LayoutUnit mainSize = row ? contentWidth : contentHeight;
    LayoutUnit crossSize = row ? contentHeight : contentWidth;
    LayoutUnit mainGap = gapValue(inlineMain ? layout.columnGap : layout.rowGap, mainSize);
    LayoutUnit crossGap = gapValue(inlineMain ? layout.rowGap : layout.columnGap, crossSize);
    const bool crossReverse = wrapReverse != logicalCrossReverse;
    const auto inlineBasis = axes.inlineSize(contentWidth, contentHeight);
    Alignment alignItems = alignmentOf(layout.alignItems, Keyword::Stretch);
    if (alignItems.position == Keyword::Normal)
        alignItems.position = Keyword::Stretch;

    const auto columnItemWidth = [&](const FlexItem& entry) {
        Box& item = *entry.box;
        LayoutUnit width;
        if (resolveUsedWidth(item, context, contentWidth, width))
            return width;
        const bool stretch = entry.align.position == Keyword::Stretch && !entry.autoCrossStart && !entry.autoCrossEnd;
        return stretch ? clampBorderBoxWidth(item, contentWidth - item.margin.horizontal(), contentWidth) : shrinkToFit(item, context, contentWidth);
    };
    Vector<FlexItem, Pool::Layout> items;
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->isOutOfFlow()) {
            child->staticX = box.border.left + box.padding.left;
            child->staticY = box.border.top + box.padding.top;
            queueOutOfFlow(*child, context);
            continue;
        }
        Box& item = *child;
        resolveBorderAndPadding(item, inlineBasis);
        resolveMargins(item, inlineBasis);
        const style::StyleLayoutData& itemLayout = item.computed().layout();
        const style::StyleSurroundData& surround = item.computed().surround();
        FlexItem entry {};
        entry.box = &item;
        entry.grow = itemLayout.flexGrow;
        entry.shrink = itemLayout.flexShrink;
        entry.order = itemLayout.order;
        entry.mainMargins = row ? item.margin.horizontal() : item.margin.vertical();
        entry.crossMargins = row ? item.margin.vertical() : item.margin.horizontal();
        entry.autoMainStart = row ? (mainReverse ? surround.marginRight : surround.marginLeft).isAuto()
            : (mainReverse ? surround.marginBottom : surround.marginTop).isAuto();
        entry.autoMainEnd = row ? (mainReverse ? surround.marginLeft : surround.marginRight).isAuto()
            : (mainReverse ? surround.marginTop : surround.marginBottom).isAuto();
        entry.autoCrossStart = row ? (crossReverse ? surround.marginBottom : surround.marginTop).isAuto()
            : (crossReverse ? surround.marginRight : surround.marginLeft).isAuto();
        entry.autoCrossEnd = row ? (crossReverse ? surround.marginTop : surround.marginBottom).isAuto()
            : (crossReverse ? surround.marginLeft : surround.marginRight).isAuto();
        entry.align = alignmentOf(itemLayout.alignSelf, Keyword::Auto);
        if (entry.align.position == Keyword::Auto || entry.align.position == Keyword::Normal)
            entry.align = alignItems;
        const Length& basis = itemLayout.flexBasis;
        LayoutUnit base;
        bool resolved = false;
        if (!isAutoSize(basis) && !(basis.hasPercent() && mainSize.isIndefinite())) {
            base = specifiedToBorderBox(item, maxUnit(LayoutUnit(), resolveLength(basis, mainSize)), row);
            resolved = true;
        } else if (basis.isAuto()) {
            resolved = row ? resolveBorderBoxWidth(item, mainSize, base) : resolveBorderBoxHeight(item, mainSize, base);
        }
        if (!resolved) {
            if (row) {
                const bool stretches = !wrap && !contentHeight.isIndefinite() && entry.align.position == Keyword::Stretch
                    && !entry.autoCrossStart && !entry.autoCrossEnd && item.computed().box().width.isAuto() && item.computed().box().height.isAuto();
                if (!ratioUsedWidth(item, context, contentHeight, base)
                    && !(stretches && ratioWidth(item, clampBorderBoxHeight(item, contentHeight - item.margin.vertical(), contentHeight), base)))
                    base = intrinsicSizes(item, context).maximum;
            } else {
                const LayoutUnit width = columnItemWidth(entry);
                if (ratioHeight(item, width, contentHeight, base)) {
                    resolved = true;
                    const usize pending = context.outOfFlow.size();
                    layoutWithSize(item, context, width, LayoutUnit::indefinite(), contentHeight);
                    context.outOfFlow.resize(pending);
                    base = item.height;
                } else {
                    base = naturalHeight(item, context, width, contentHeight);
                }
            }
        }
        entry.base = base;
        entry.minimum = mainMinimum(item, context, row, mainSize);
        if (!row && item.computed().box().minHeight.isAuto() && !item.has(kBoxClipsOverflow)) {
            if (!resolved) {
                entry.minimum = base;
            } else if (basis.isAuto()) {
                entry.deferredMinimum = true;
            } else {
                entry.minimum = naturalHeight(item, context, columnItemWidth(entry), contentHeight);
                LayoutUnit specified;
                if (resolveBorderBoxHeight(item, mainSize, specified))
                    entry.minimum = minUnit(entry.minimum, specified);
            }
        }
        entry.maximum = mainMaximum(item, row, mainSize);
        entry.hypothetical = clampUnit(base, entry.minimum, maxUnit(entry.minimum, entry.maximum));
        items.push(entry);
    }
    for (usize index = 1; index < items.size(); ++index) {
        FlexItem value = items[index];
        usize position = index;
        while (position > 0 && items[position - 1].order > value.order) {
            items[position] = items[position - 1];
            --position;
        }
        items[position] = value;
    }

    LayoutUnit lineLimit = mainSize.isIndefinite() ? LayoutUnit::max() : mainSize;
    if (!row && mainSize.isIndefinite()) {
        LayoutUnit maximumHeight;
        const Length& maximum = style.box().maxHeight;
        if (isDefiniteHeight(maximum, containingHeight)) {
            maximumHeight = specifiedToBorderBox(box, resolveLength(maximum, containingHeight), false) - borderPaddingHeight(box);
            lineLimit = maximumHeight;
        }
    }
    if (!row && !items.isEmpty()) {
        LayoutUnit total = mainGap * static_cast<i32>(items.size() - 1);
        for (const FlexItem& item : items)
            total += item.hypothetical + item.mainMargins;
        if (total > lineLimit) {
            for (FlexItem& item : items) {
                if (item.deferredMinimum && item.shrink > 0)
                    item.minimum = minUnit(item.base, naturalHeight(*item.box, context, columnItemWidth(item), contentHeight));
            }
        }
    }
    Vector<FlexLine, Pool::Layout> lines;
    u32 lineStart = 0;
    LayoutUnit lineUsed;
    for (u32 index = 0; index < items.size(); ++index) {
        LayoutUnit outer = items[index].hypothetical + items[index].mainMargins;
        LayoutUnit added = index > lineStart ? outer + mainGap : outer;
        if (wrap && index > lineStart && lineUsed + added > lineLimit) {
            lines.push({ lineStart, index, LayoutUnit(), LayoutUnit(), LayoutUnit() });
            lineStart = index;
            lineUsed = outer;
        } else {
            lineUsed += added;
        }
    }
    if (!items.isEmpty() || lines.isEmpty())
        lines.push({ lineStart, static_cast<u32>(items.size()), LayoutUnit(), LayoutUnit(), LayoutUnit() });

    LayoutUnit usedMain = mainSize;
    if (usedMain.isIndefinite()) {
        LayoutUnit largest;
        for (const FlexLine& line : lines) {
            LayoutUnit sum;
            for (u32 index = line.start; index < line.end; ++index)
                sum += items[index].hypothetical + items[index].mainMargins + (index > line.start ? mainGap : LayoutUnit());
            largest = maxUnit(largest, sum);
        }
        usedMain = row ? largest : clampBorderBoxHeight(box, largest + borderPaddingHeight(box), containingHeight) - borderPaddingHeight(box);
    }

    for (FlexLine& line : lines) {
        u32 count = line.end - line.start;
        LayoutUnit gaps = count > 1 ? mainGap * static_cast<i32>(count - 1) : LayoutUnit();
        resolveFlexibleLengths(items.data() + line.start, count, usedMain - gaps);
        LayoutUnit baselineStart[2] {};
        LayoutUnit baselineEnd[2] {};
        for (u32 index = line.start; index < line.end; ++index) {
            FlexItem& item = items[index];
            Box& child = *item.box;
            LayoutUnit fixedCross = LayoutUnit::indefinite();
            if (!row) {
                LayoutUnit width;
                if (resolveUsedWidth(child, context, contentWidth, width))
                    fixedCross = width;
                else if (item.align.position == Keyword::Stretch && !item.autoCrossStart && !item.autoCrossEnd && !wrap)
                    fixedCross = clampBorderBoxWidth(child, contentWidth - child.margin.horizontal(), contentWidth);
            }
            item.cross = crossSizeOf(child, context, row, item.target, contentWidth, contentHeight, fixedCross);
            if (item.align.position == Keyword::Baseline && inlineMain && !item.autoCrossStart && !item.autoCrossEnd) {
                const bool last = item.align.last;
                LayoutUnit baseline = row ? (last ? lastLineBaseline(child) : firstLineBaseline(child))
                    : verticalLineBaseline(child, last);
                if (baseline.isIndefinite())
                    baseline = row ? child.height : child.width / 2;
                const bool reversed = crossReverse != last;
                if (reversed)
                    baseline = item.cross - baseline;
                const auto margin = row ? (reversed ? child.margin.bottom : child.margin.top)
                    : (reversed ? child.margin.right : child.margin.left);
                item.baseline = baseline + margin;
                baselineStart[last] = maxUnit(baselineStart[last], item.baseline);
                baselineEnd[last] = maxUnit(baselineEnd[last], item.cross + item.crossMargins - item.baseline);
            } else {
                line.cross = maxUnit(line.cross, item.cross + item.crossMargins);
            }
        }
        line.baseline = baselineStart[0];
        line.endBaseline = baselineStart[1];
        line.cross = maxUnit(line.cross, maxUnit(baselineStart[0] + baselineEnd[0], baselineStart[1] + baselineEnd[1]));
    }

    LayoutUnit totalCross;
    for (usize index = 0; index < lines.size(); ++index)
        totalCross += lines[index].cross + (index ? crossGap : LayoutUnit());
    const bool grows = definiteHeight && fixedHeight.isIndefinite() && ratioHeightGrows(box, containingHeight);
    if (grows && row && totalCross > contentHeight) {
        specifiedHeight = clampBorderBoxHeight(box, totalCross + borderPaddingHeight(box), containingHeight);
        contentHeight = crossSize = maxUnit(LayoutUnit(), specifiedHeight - borderPaddingHeight(box));
    }
    if (!wrap && lines.size() == 1 && !crossSize.isIndefinite())
        lines[0].cross = crossSize;
    LayoutUnit usedCross = crossSize;
    if (usedCross.isIndefinite()) {
        usedCross = totalCross;
        if (!wrap && lines.size() == 1)
            lines[0].cross = usedCross;
    }
    if (row && !definiteHeight) {
        LayoutUnit clamped = clampBorderBoxHeight(box, usedCross + borderPaddingHeight(box), containingHeight) - borderPaddingHeight(box);
        if (clamped != usedCross) {
            usedCross = clamped;
            if (!wrap && lines.size() == 1)
                lines[0].cross = usedCross;
        }
    }

    Alignment alignContent = alignmentOf(layout.alignContent, Keyword::Normal);
    LayoutUnit crossFree = usedCross - totalCross;
    LayoutUnit crossStart;
    LayoutUnit crossBetween = crossGap;
    if (wrap && lines.size() >= 1) {
        u32 count = static_cast<u32>(lines.size());
        switch (alignContent.position) {
        case Keyword::FlexEnd:
        case Keyword::End:
            crossStart = crossFree;
            break;
        case Keyword::Center:
            crossStart = crossFree / 2;
            break;
        case Keyword::SpaceBetween:
            if (count > 1 && crossFree > LayoutUnit())
                crossBetween += LayoutUnit::fromRaw(crossFree.raw() / static_cast<i32>(count - 1));
            break;
        case Keyword::SpaceAround:
            if (crossFree > LayoutUnit()) {
                LayoutUnit each = LayoutUnit::fromRaw(crossFree.raw() / static_cast<i32>(count));
                crossStart = each / 2;
                crossBetween += each;
            } else {
                crossStart = crossFree / 2;
            }
            break;
        case Keyword::SpaceEvenly:
            if (crossFree > LayoutUnit()) {
                LayoutUnit each = LayoutUnit::fromRaw(crossFree.raw() / static_cast<i32>(count + 1));
                crossStart = each;
                crossBetween += each;
            } else {
                crossStart = crossFree / 2;
            }
            break;
        case Keyword::Normal:
        case Keyword::Stretch:
            if (crossFree > LayoutUnit()) {
                LayoutUnit each = LayoutUnit::fromRaw(crossFree.raw() / static_cast<i32>(count));
                for (FlexLine& line : lines)
                    line.cross += each;
            }
            break;
        default:
            break;
        }
    }
    LayoutUnit crossCursor = crossStart;
    for (FlexLine& line : lines) {
        line.offset = crossCursor;
        crossCursor += line.cross + crossBetween;
    }

    Alignment justify = alignmentOf(layout.justifyContent, Keyword::FlexStart);
    LayoutUnit contentLeft = box.border.left + box.padding.left;
    LayoutUnit contentTop = box.border.top + box.padding.top;
    for (FlexLine& line : lines) {
        u32 count = line.end - line.start;
        if (!count)
            continue;
        LayoutUnit used;
        u32 autoMargins = 0;
        for (u32 index = line.start; index < line.end; ++index) {
            used += items[index].target + items[index].mainMargins;
            autoMargins += (items[index].autoMainStart ? 1 : 0) + (items[index].autoMainEnd ? 1 : 0);
        }
        used += count > 1 ? mainGap * static_cast<i32>(count - 1) : LayoutUnit();
        LayoutUnit free = usedMain - used;
        LayoutUnit start;
        LayoutUnit between = mainGap;
        LayoutUnit autoMargin;
        if (autoMargins && free > LayoutUnit()) {
            autoMargin = LayoutUnit::fromRaw(free.raw() / static_cast<i32>(autoMargins));
        } else {
            Keyword position = justify.position;
            if (position == Keyword::Normal || position == Keyword::Stretch)
                position = Keyword::FlexStart;
            else if (position == Keyword::Start)
                position = reverse ? Keyword::FlexEnd : Keyword::FlexStart;
            else if (position == Keyword::End)
                position = reverse ? Keyword::FlexStart : Keyword::FlexEnd;
            else if (position == Keyword::Left)
                position = row && mainReverse ? Keyword::FlexEnd : Keyword::FlexStart;
            else if (position == Keyword::Right)
                position = !row ? Keyword::FlexStart : mainReverse ? Keyword::FlexStart : Keyword::FlexEnd;
            switch (position) {
            case Keyword::FlexEnd:
                start = free;
                break;
            case Keyword::Center:
                start = free / 2;
                break;
            case Keyword::SpaceBetween:
                if (count > 1 && free > LayoutUnit())
                    between += LayoutUnit::fromRaw(free.raw() / static_cast<i32>(count - 1));
                break;
            case Keyword::SpaceAround:
                if (free > LayoutUnit()) {
                    LayoutUnit each = LayoutUnit::fromRaw(free.raw() / static_cast<i32>(count));
                    start = each / 2;
                    between += each;
                } else {
                    start = free / 2;
                }
                break;
            case Keyword::SpaceEvenly:
                if (free > LayoutUnit()) {
                    LayoutUnit each = LayoutUnit::fromRaw(free.raw() / static_cast<i32>(count + 1));
                    start = each;
                    between += each;
                } else {
                    start = free / 2;
                }
                break;
            default:
                break;
            }
            if (justify.safe && free < LayoutUnit())
                start = LayoutUnit();
        }
        LayoutUnit cursor = start;
        for (u32 step = 0; step < count; ++step) {
            FlexItem& item = items[line.start + step];
            Box& child = *item.box;
            LayoutUnit marginStart = row ? (mainReverse ? child.margin.right : child.margin.left)
                : (mainReverse ? child.margin.bottom : child.margin.top);
            LayoutUnit marginEnd = row ? (mainReverse ? child.margin.left : child.margin.right)
                : (mainReverse ? child.margin.top : child.margin.bottom);
            if (item.autoMainStart)
                marginStart += autoMargin;
            if (item.autoMainEnd)
                marginEnd += autoMargin;
            LayoutUnit mainPosition = cursor + marginStart;
            cursor += marginStart + item.target + marginEnd + between;

            LayoutUnit lineCross = line.cross;
            LayoutUnit crossFreeItem = lineCross - item.cross - item.crossMargins;
            LayoutUnit crossOffset;
            Keyword position = item.align.position;
            if (position == Keyword::Start || position == Keyword::End) {
                const bool opposite = position == Keyword::End;
                position = opposite != wrapReverse ? Keyword::FlexEnd : Keyword::FlexStart;
            } else if (position == Keyword::SelfStart || position == Keyword::SelfEnd) {
                const WritingAxes childAxes(child.computed());
                const bool childReverse = row ? childAxes.yReverse() : childAxes.xReverse();
                const bool opposite = position == Keyword::SelfEnd;
                position = ((childReverse != crossReverse) != opposite) ? Keyword::FlexEnd : Keyword::FlexStart;
            }
            if (item.autoCrossStart || item.autoCrossEnd) {
                if (crossFreeItem > LayoutUnit()) {
                    if (item.autoCrossStart && item.autoCrossEnd)
                        crossOffset = crossFreeItem / 2;
                    else if (item.autoCrossStart)
                        crossOffset = crossFreeItem;
                }
            } else {
                const Length& crossProperty = row ? child.computed().box().height : child.computed().box().width;
                if (position == Keyword::Stretch && isAutoSize(crossProperty)) {
                    LayoutUnit stretched = row ? clampBorderBoxHeight(child, lineCross - item.crossMargins, usedCross) : clampBorderBoxWidth(child, lineCross - item.crossMargins, contentWidth);
                    if (stretched != item.cross) {
                        if (row)
                            layoutWithSize(child, context, item.target, stretched, usedCross);
                        else
                            layoutWithSize(child, context, stretched, item.target, contentHeight);
                        item.cross = stretched;
                    }
                } else if (position == Keyword::FlexEnd || position == Keyword::End || position == Keyword::SelfEnd) {
                    crossOffset = crossFreeItem;
                } else if (position == Keyword::Center) {
                    crossOffset = crossFreeItem / 2;
                } else if (position == Keyword::Baseline && inlineMain) {
                    crossOffset = item.align.last ? crossFreeItem - (line.endBaseline - item.baseline) : line.baseline - item.baseline;
                }
                if (item.align.safe && crossOffset < LayoutUnit())
                    crossOffset = LayoutUnit();
            }
            LayoutUnit crossMarginStart = row ? (crossReverse ? child.margin.bottom : child.margin.top)
                : (crossReverse ? child.margin.right : child.margin.left);
            LayoutUnit crossPosition = line.offset + crossOffset + crossMarginStart;
            if (mainReverse)
                mainPosition = usedMain - mainPosition - item.target;
            if (crossReverse)
                crossPosition = usedCross - crossPosition - item.cross;
            child.x = contentLeft + (row ? mainPosition : crossPosition);
            child.y = contentTop + (row ? crossPosition : mainPosition);
            applyRelativeOffset(child, contentWidth, contentHeight);
        }
    }
    if (grows && !row) {
        LayoutUnit extent;
        for (const FlexLine& line : lines) {
            LayoutUnit used;
            for (u32 index = line.start; index < line.end; ++index)
                used += items[index].target + items[index].mainMargins + (index > line.start ? mainGap : LayoutUnit());
            extent = maxUnit(extent, used);
        }
        if (extent > contentHeight)
            specifiedHeight = clampBorderBoxHeight(box, extent + borderPaddingHeight(box), containingHeight);
    }
    if (definiteHeight)
        box.height = specifiedHeight;
    else
        box.height = clampBorderBoxHeight(box, (row ? usedCross : usedMain) + borderPaddingHeight(box), containingHeight);
    if (box.has(kBoxPositionedContainer))
        layoutOutOfFlowDescendants(box, context);
}

}
