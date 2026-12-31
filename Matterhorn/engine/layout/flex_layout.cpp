#include "layout/algorithms.h"
#include "layout/box_model.h"
#include "layout/writing_axes.h"

namespace mh::layout {

namespace {

using css::ValueKind;
using style::Value;

bool isRowDirection(Keyword direction)
{
    return direction != Keyword::Column && direction != Keyword::ColumnReverse;
}

struct FlexAxes {
    explicit FlexAxes(const ComputedStyle& style)
        : axes(style)
        , inlineMain(isRowDirection(flexDirectionOf(style)))
        , row(inlineMain != axes.vertical)
        , reverse(flexDirectionOf(style) == Keyword::RowReverse || flexDirectionOf(style) == Keyword::ColumnReverse)
        , wrapReverse(style.layout().flexWrap == Keyword::WrapReverse)
        , mainReverse(reverse != (inlineMain ? axes.inlineReverse : axes.blockReverse))
        , crossReverse(wrapReverse != (inlineMain ? axes.blockReverse : axes.inlineReverse))
    {
    }

    Keyword mainPosition(Keyword position) const
    {
        switch (position) {
        case Keyword::Normal:
        case Keyword::Stretch:
            return Keyword::FlexStart;
        case Keyword::End:
            return reverse ? Keyword::FlexStart : Keyword::FlexEnd;
        case Keyword::Left:
        case Keyword::Right:
            if (row)
                return mainReverse != (position == Keyword::Right) ? Keyword::FlexEnd : Keyword::FlexStart;
            [[fallthrough]];
        case Keyword::Start:
            return reverse ? Keyword::FlexEnd : Keyword::FlexStart;
        default:
            return position;
        }
    }

    Keyword crossPosition(Keyword position, const Box& child) const
    {
        if (position == Keyword::Start || position == Keyword::End)
            return (position == Keyword::End) != wrapReverse ? Keyword::FlexEnd : Keyword::FlexStart;
        if (position == Keyword::SelfStart || position == Keyword::SelfEnd) {
            const WritingAxes childAxes(child.computed());
            const bool childReverse = row ? childAxes.yReverse() : childAxes.xReverse();
            return (childReverse != crossReverse) != (position == Keyword::SelfEnd) ? Keyword::FlexEnd : Keyword::FlexStart;
        }
        return position;
    }

    WritingAxes axes;
    bool inlineMain;
    bool row;
    bool reverse;
    bool wrapReverse;
    bool mainReverse;
    bool crossReverse;
};

Alignment itemAlignment(const style::StyleLayoutData& item, const style::StyleLayoutData& container)
{
    Alignment result = alignmentOf(item.alignSelf, Keyword::Auto);
    if (result.position == Keyword::Auto)
        result = alignmentOf(container.alignItems, Keyword::Stretch);
    if (result.position == Keyword::Normal)
        result.position = Keyword::Stretch;
    return result;
}

StaticEdge staticEdge(Keyword position, bool axisReverse)
{
    if (position == Keyword::Center)
        return StaticEdge::Center;
    return (position == Keyword::FlexEnd) != axisReverse ? StaticEdge::End : StaticEdge::Start;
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
    bool measuredOnly;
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

LayoutUnit gapValue(const Length& gap, LayoutUnit basis)
{
    if (gap.isKeyword())
        return LayoutUnit();
    return maxUnit(LayoutUnit(), resolveLength(gap, basis));
}

LayoutUnit mainMinimum(Box& item, LayoutContext& context, bool row, LayoutUnit containerMain, LayoutUnit transferred)
{
    const style::StyleBoxData& data = item.computed().box();
    const Length& minimum = row ? data.minWidth : data.minHeight;
    LayoutUnit limit;
    if (!minimum.isAuto()) {
        if (row)
            return resolveWidthLimit(item, context, minimum, containerMain, limit) ? maxUnit(limit, borderPaddingWidth(item)) : borderPaddingWidth(item);
        if (isAutoSize(minimum) || (minimum.hasPercent() && containerMain.isIndefinite()))
            return borderPaddingHeight(item);
        return specifiedToBorderBox(item, resolveLength(minimum, containerMain), false);
    }
    if (isScrollContainer(item))
        return row ? borderPaddingWidth(item) : borderPaddingHeight(item);
    if (!row)
        return borderPaddingHeight(item);
    LayoutUnit content = transferred.isIndefinite() ? contentIntrinsicSizes(item, context).minimum : transferred;
    LayoutUnit specified;
    if (resolveBorderBoxWidth(item, context, containerMain, specified))
        content = minUnit(content, specified);
    if (resolveWidthLimit(item, context, data.maxWidth, containerMain, limit))
        content = minUnit(content, limit);
    return content;
}

LayoutUnit mainMaximum(Box& item, LayoutContext& context, bool row, LayoutUnit containerMain)
{
    const style::StyleBoxData& data = item.computed().box();
    LayoutUnit limit;
    if (row)
        return resolveWidthLimit(item, context, data.maxWidth, containerMain, limit) ? limit : LayoutUnit::max();
    const Length& maximum = data.maxHeight;
    if (isAutoSize(maximum) || (maximum.hasPercent() && containerMain.isIndefinite()))
        return LayoutUnit::max();
    return specifiedToBorderBox(item, resolveLength(maximum, containerMain), false);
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

bool stretchesNaturalHeight(const FlexItem& item)
{
    const Box& box = *item.box;
    return item.align.position == Keyword::Stretch && !item.autoCrossStart && !item.autoCrossEnd && box.hasFlowStorage()
        && box.computed().box().height.isAuto() && !(aspectRatioOf(box) > 0) && !containsSize(box, false);
}

bool recallNaturalHeight(Box& box, const LayoutContext& context, LayoutUnit width, LayoutUnit containingHeight)
{
    if (box.has(kBoxNeedsLayout | kBoxChildNeedsLayout) || box.naturalHeightPass != context.pass
        || box.naturalHeightWidth != width || box.naturalHeightEdges != borderPaddingHeight(box)
        || (box.naturalHeightContaining != containingHeight && dependsOnContainingHeight(box)))
        return false;
    box.width = width;
    box.height = box.naturalHeight;
    return true;
}

void rememberNaturalHeight(Box& box, const LayoutContext& context, LayoutUnit containingHeight)
{
    box.naturalHeightPass = 0;
    if (box.has(kBoxNeedsLayout | kBoxChildNeedsLayout))
        return;
    box.naturalHeight = box.height;
    box.naturalHeightWidth = box.width;
    box.naturalHeightContaining = containingHeight;
    box.naturalHeightEdges = borderPaddingHeight(box);
    box.naturalHeightPass = context.pass;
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

StaticAlignment flexStaticAlignment(const Box& container, const Box& child)
{
    const style::StyleLayoutData& layout = container.computed().layout();
    const FlexAxes flex(container.computed());
    Alignment justify = alignmentOf(layout.justifyContent, Keyword::FlexStart);
    if (justify.position == Keyword::SpaceAround || justify.position == Keyword::SpaceEvenly)
        justify.position = Keyword::Center;
    Alignment align = itemAlignment(child.computed().layout(), layout);
    if (align.position == Keyword::Baseline)
        align.position = align.last ? Keyword::End : Keyword::Start;
    const StaticEdge main = staticEdge(flex.mainPosition(justify.position), flex.mainReverse);
    const StaticEdge cross = staticEdge(flex.crossPosition(align.position, child), flex.crossReverse);
    if (flex.row)
        return { main, cross, justify.safe, align.safe };
    return { cross, main, align.safe, justify.safe };
}

void clampToFlexBasis(Box& item, LayoutContext& context, IntrinsicSizes& sizes)
{
    const style::StyleLayoutData& layout = item.computed().layout();
    if (isAutoSize(layout.flexBasis) || layout.flexBasis.hasPercent())
        return;
    const BoxStrut border = item.border, padding = item.padding;
    resolveBorderAndPadding(item, LayoutUnit());
    const LayoutUnit base = specifiedToBorderBox(item, maxUnit(LayoutUnit(), resolveLength(layout.flexBasis, LayoutUnit())), true);
    const LayoutUnit minimum = mainMinimum(item, context, true, LayoutUnit::indefinite(), LayoutUnit::indefinite());
    const LayoutUnit maximum = maxUnit(minimum, mainMaximum(item, context, true, LayoutUnit::indefinite()));
    const auto contribution = [&](LayoutUnit size) {
        if (!(layout.flexGrow > 0))
            size = minUnit(size, base);
        if (!(layout.flexShrink > 0))
            size = maxUnit(size, base);
        return clampUnit(size, minimum, maximum);
    };
    sizes.minimum = contribution(sizes.minimum);
    sizes.maximum = contribution(sizes.maximum);
    item.border = border;
    item.padding = padding;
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
    LayoutUnit contentHeight;
    const bool knownHeight = row && !wrap && resolveBorderBoxHeight(box, LayoutUnit::indefinite(), contentHeight);
    contentHeight = maxUnit(LayoutUnit(), contentHeight - borderPaddingHeight(box));
    u32 count = 0;
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->isOutOfFlow())
            continue;
        IntrinsicSizes sizes = intrinsicSizes(*child, context);
        BoxStrut saved = child->margin;
        resolveMargins(*child, LayoutUnit());
        if (knownHeight && fillsWidthByRatio(*child) && child->computed().box().width.isAuto() && child->computed().box().height.isAuto()
            && itemAlignment(child->computed().layout(), layout).position == Keyword::Stretch
            && !child->computed().surround().marginTop.isAuto() && !child->computed().surround().marginBottom.isAuto()) {
            const BoxStrut border = child->border, padding = child->padding;
            resolveBorderAndPadding(*child, LayoutUnit());
            const LayoutUnit stretched = clampBorderBoxHeight(*child, contentHeight - child->margin.vertical(), LayoutUnit::indefinite());
            const LayoutUnit width = LayoutUnit::fromFloat((stretched - borderPaddingHeight(*child)).toFloat() * replacedRatio(*child)) + borderPaddingWidth(*child);
            sizes.minimum = sizes.maximum = clampBorderBoxWidth(*child, context, width, LayoutUnit::indefinite());
            child->border = border;
            child->padding = padding;
        }
        LayoutUnit margins = child->margin.horizontal();
        child->margin = saved;
        if (row) {
            const LayoutUnit unclamped = sizes.minimum;
            clampToFlexBasis(*child, context, sizes);
            result.maximum += sizes.maximum + margins + (count ? gap : LayoutUnit());
            if (wrap)
                result.minimum = maxUnit(result.minimum, unclamped + margins);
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

LayoutUnit percentageBasisHeight(const Box& box, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    const Box* parent = box.parent;
    if (!containingHeight.isIndefinite() || !parent || parent->kind != BoxKind::Flex || box.isOutOfFlow())
        return fixedHeight;
    const FlexAxes flex(parent->computed());
    if (flex.row || flex.inlineMain || WritingAxes(box.computed()).vertical || aspectRatioOf(box) > 0)
        return fixedHeight;
    const Length& basis = box.computed().layout().flexBasis;
    return isDefiniteHeight(basis.isAuto() ? box.computed().box().height : basis, containingHeight) ? fixedHeight : LayoutUnit::indefinite();
}

void layoutFlex(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    const ComputedStyle& style = box.computed();
    const style::StyleLayoutData& layout = style.layout();
    const FlexAxes flex(style);
    const WritingAxes& axes = flex.axes;
    const bool inlineMain = flex.inlineMain;
    const bool row = flex.row;
    const bool mainReverse = flex.mainReverse;
    const bool crossReverse = flex.crossReverse;
    bool wrap = layout.flexWrap != Keyword::Nowrap;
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
    LayoutUnit percentHeight = contentHeight;
    if (!fixedHeight.isIndefinite()) {
        const LayoutUnit height = percentageBasisHeight(box, containingHeight, fixedHeight);
        percentHeight = height.isIndefinite() ? height : maxUnit(LayoutUnit(), height - borderPaddingHeight(box));
    }
    const LayoutUnit percentMain = row ? contentWidth : percentHeight;
    LayoutUnit mainGap = gapValue(inlineMain ? layout.columnGap : layout.rowGap, percentMain);
    LayoutUnit crossGap = gapValue(inlineMain ? layout.rowGap : layout.columnGap, row ? percentHeight : contentWidth);
    const auto inlineBasis = axes.inlineSize(contentWidth, contentHeight);
    const auto columnItemWidth = [&](const FlexItem& entry) {
        Box& item = *entry.box;
        LayoutUnit width;
        if (resolveUsedWidth(item, context, contentWidth, width))
            return width;
        const bool stretch = entry.align.position == Keyword::Stretch && !entry.autoCrossStart && !entry.autoCrossEnd;
        return stretch ? clampBorderBoxWidth(item, context, contentWidth - item.margin.horizontal(), contentWidth) : shrinkToFit(item, context, contentWidth);
    };
    Vector<FlexItem, Pool::Layout> items;
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->isOutOfFlow()) {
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
        entry.align = itemAlignment(itemLayout, layout);
        const Length& basis = itemLayout.flexBasis;
        LayoutUnit base;
        LayoutUnit transferred = LayoutUnit::indefinite();
        bool resolved = false;
        if (!isAutoSize(basis) && !(basis.hasPercent() && percentMain.isIndefinite())) {
            base = specifiedToBorderBox(item, maxUnit(LayoutUnit(), resolveLength(basis, percentMain)), row);
            resolved = true;
        } else if (basis.isAuto()) {
            resolved = row ? resolveBorderBoxWidth(item, context, mainSize, base) : resolveBorderBoxHeight(item, percentMain, base);
        }
        if (!resolved) {
            if (row) {
                const bool stretches = !wrap && !contentHeight.isIndefinite() && entry.align.position == Keyword::Stretch
                    && !entry.autoCrossStart && !entry.autoCrossEnd && item.computed().box().width.isAuto() && item.computed().box().height.isAuto();
                if (stretches && replacedRatio(item) > 0)
                    base = transferred = LayoutUnit::fromFloat((clampBorderBoxHeight(item, contentHeight - item.margin.vertical(), percentHeight) - borderPaddingHeight(item)).toFloat() * replacedRatio(item)) + borderPaddingWidth(item);
                else if (!ratioUsedWidth(item, context, percentHeight, base)
                    && !(stretches && ratioWidth(item, clampBorderBoxHeight(item, contentHeight - item.margin.vertical(), percentHeight), base)))
                    base = basis.isAuto() && resolveUsedWidth(item, context, mainSize, base) ? base
                        : fillsWidthByRatio(item) ? shrinkToFit(item, context, mainSize) : intrinsicSizes(item, context).maximum;
                const float ratio = item.computed().box().width.isAuto() && item.computed().box().height.isAuto() ? replacedRatio(item) : 0;
                if (transferred.isIndefinite() && ratio > 0 && !percentHeight.isIndefinite()) {
                    const LayoutUnit natural = LayoutUnit::fromFloat((base - borderPaddingWidth(item)).toFloat() / ratio) + borderPaddingHeight(item);
                    const LayoutUnit clamped = clampBorderBoxHeight(item, natural, percentHeight);
                    if (clamped != natural)
                        base = transferred = LayoutUnit::fromFloat((clamped - borderPaddingHeight(item)).toFloat() * ratio) + borderPaddingWidth(item);
                }
            } else {
                const LayoutUnit width = columnItemWidth(entry);
                if (ratioHeight(item, width, percentHeight, base)) {
                    resolved = true;
                    const usize pending = context.outOfFlow.size();
                    layoutWithSize(item, context, width, LayoutUnit::indefinite(), percentHeight);
                    context.outOfFlow.resize(pending);
                    base = item.height;
                } else {
                    base = naturalHeight(item, context, width, percentHeight);
                }
            }
        }
        entry.base = base;
        entry.minimum = mainMinimum(item, context, row, percentMain, transferred);
        if (!row && item.computed().box().minHeight.isAuto() && !isScrollContainer(item)) {
            if (!resolved) {
                entry.minimum = base;
            } else if (basis.isAuto()) {
                entry.deferredMinimum = true;
            } else {
                entry.minimum = naturalHeight(item, context, columnItemWidth(entry), percentHeight);
                LayoutUnit specified;
                if (resolveBorderBoxHeight(item, percentMain, specified))
                    entry.minimum = minUnit(entry.minimum, specified);
            }
        }
        entry.maximum = mainMaximum(item, context, row, percentMain);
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
                    item.minimum = minUnit(item.base, naturalHeight(*item.box, context, columnItemWidth(item), percentHeight));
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
                    fixedCross = clampBorderBoxWidth(child, context, contentWidth - child.margin.horizontal(), contentWidth);
            }
            const bool stretchedRow = row && stretchesNaturalHeight(item);
            item.measuredOnly = stretchedRow && recallNaturalHeight(child, context, item.target, percentHeight);
            item.cross = item.measuredOnly ? child.height
                : crossSizeOf(child, context, row, item.target, contentWidth, percentHeight, fixedCross);
            if (stretchedRow && !item.measuredOnly)
                rememberNaturalHeight(child, context, percentHeight);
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
        percentHeight = contentHeight = crossSize = maxUnit(LayoutUnit(), specifiedHeight - borderPaddingHeight(box));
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
            const Keyword position = flex.mainPosition(justify.position);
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
            const Keyword position = flex.crossPosition(item.align.position, child);
            if (item.autoCrossStart || item.autoCrossEnd) {
                if (crossFreeItem > LayoutUnit()) {
                    if (item.autoCrossStart && item.autoCrossEnd)
                        crossOffset = crossFreeItem / 2;
                    else if (item.autoCrossStart)
                        crossOffset = crossFreeItem;
                }
            } else {
                const Length& crossProperty = row ? child.computed().box().height : child.computed().box().width;
                if (position == Keyword::Stretch && fillsAvailableSpace(crossProperty)) {
                    LayoutUnit stretched = row ? clampBorderBoxHeight(child, lineCross - item.crossMargins, percentHeight) : clampBorderBoxWidth(child, context, lineCross - item.crossMargins, contentWidth);
                    if (stretched != item.cross || (row && contentFollowsKnownHeight(child))) {
                        if (row)
                            layoutWithSize(child, context, item.target, stretched, percentHeight);
                        else
                            layoutWithSize(child, context, stretched, item.target, percentHeight);
                        item.cross = stretched;
                    } else if (item.measuredOnly) {
                        layoutWithSize(child, context, item.target, LayoutUnit::indefinite(), percentHeight);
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
            applyRelativeOffset(child, contentWidth, percentHeight);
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
