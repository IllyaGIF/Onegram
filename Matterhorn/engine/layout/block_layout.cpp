#include "layout/algorithms.h"
#include "layout/box_model.h"
#include "layout/inline_items.h"
#include "layout/writing_axes.h"
#include "dom/form_control.h"

#include <math.h>

namespace mh::layout {

namespace {

bool isReplacedImage(const Box& box)
{
    return box.node && dom::isElement(box.node) && dom::tagId(dom::asElement(box.node)) == LXB_TAG_IMG;
}

u32 controlDimension(dom::Element* element, StringView name, u32 fallback)
{
    StringView value = dom::attribute(element, name).trimmedAsciiWhitespace();
    u32 number = 0;
    for (char c : value) {
        if (!isAsciiDigit(c))
            return fallback;
        if (number > 100000)
            return 100000;
        number = number * 10 + static_cast<u32>(c - '0');
    }
    return number ? number : fallback;
}

void controlContentSize(ReplacedBox& box, LayoutContext& context, LayoutUnit& width, LayoutUnit& height)
{
    dom::Element* element = dom::asElement(box.node);
    u32 tag = dom::tagId(element);
    StringView type = dom::attribute(element, "type");
    text::Font* font = context.primaryFont(box.computed());
    float em = box.computed().font().fontSize;
    float advance = font ? font->metrics().zeroAdvance : em * 0.5f;
    float line = font ? static_cast<float>(font->metrics().lineSpacing) : em * 1.2f;
    if (!(line > 0))
        line = em * 1.2f;
    if (type.equalsIgnoringAsciiCase("checkbox") || type.equalsIgnoringAsciiCase("radio")) {
        width = height = LayoutUnit(13);
        return;
    }
    if (tag == LXB_TAG_TEXTAREA && box.computed().rare().fieldSizing == css::Keyword::Content) {
        Vector<char> value;
        dom::formControlValue(element, value);
        StringView text(value.data(), value.size());
        if (text.isEmpty())
            text = dom::attribute(element, "placeholder");
        Vector<u16> units;
        decodeUtf8ToUtf16(reinterpret_cast<const u8*>(text.data()), text.length(), units);
        text::FontCascade& fonts = context.fontsFor(box.computed());
        float longest = 0;
        u32 rows = 0;
        u32 start = 0;
        do {
            u32 end = start;
            while (end < units.size() && units[end] != '\n')
                ++end;
            if (end != start) {
                text::ShapeResult shape;
                context.shaper().shape(units.data(), units.size(), start, end, fonts, box.has(kBoxRtl), shape);
                longest = fmaxf(longest, shape.width / 64.0f);
            }
            ++rows;
            start = end + 1;
        } while (start <= units.size());
        width = LayoutUnit::fromFloat(fmaxf(1, longest + 2));
        height = LayoutUnit::fromFloat(lineHeightOf(box.computed(), static_cast<i32>(line)).toFloat() * rows);
        return;
    }
    if (tag == LXB_TAG_TEXTAREA) {
        width = LayoutUnit::fromFloat(advance * controlDimension(element, "cols", 20) + 2);
        height = LayoutUnit::fromFloat(line * controlDimension(element, "rows", 2));
        return;
    }
    bool button = type.equalsIgnoringAsciiCase("submit") || type.equalsIgnoringAsciiCase("reset") || type.equalsIgnoringAsciiCase("button");
    if (tag == LXB_TAG_SELECT || button) {
        Vector<char> value;
        dom::formControlValue(element, value);
        if (value.isEmpty() && button && !dom::hasAttribute(element, "value")) {
            StringView label = type.equalsIgnoringAsciiCase("submit") ? StringView("Submit") : type.equalsIgnoringAsciiCase("reset") ? StringView("Reset") : StringView();
            value.append(label.data(), label.length());
        }
        Vector<u16> text;
        decodeUtf8ToUtf16(reinterpret_cast<const u8*>(value.data()), value.size(), text);
        text::ShapeResult shape;
        context.shaper().shape(text.data(), text.size(), 0, static_cast<u32>(text.size()), context.fontsFor(box.computed()), box.has(kBoxRtl), shape);
        width = LayoutUnit::fromFloat(shape.width / 64.0f + (tag == LXB_TAG_SELECT ? em * 1.5f : 2));
        height = LayoutUnit::fromFloat(line);
        return;
    }
    width = LayoutUnit::fromFloat(advance * controlDimension(element, "size", 20) + 2);
    height = LayoutUnit::fromFloat(line);
}

void replacedContentSize(ReplacedBox& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit containingHeight, LayoutUnit& width, LayoutUnit& height)
{
    LayoutUnit specifiedWidth;
    LayoutUnit specifiedHeight;
    bool hasWidth = resolveBorderBoxWidth(box, containingWidth, specifiedWidth);
    bool hasHeight = resolveBorderBoxHeight(box, containingHeight, specifiedHeight);
    LayoutUnit horizontal = borderPaddingWidth(box);
    LayoutUnit vertical = borderPaddingHeight(box);
    if (hasWidth)
        specifiedWidth -= horizontal;
    if (hasHeight)
        specifiedHeight -= vertical;
    float ratio = aspectRatioOf(box);
    if (ratio <= 0 && box.intrinsicRatio > 0)
        ratio = box.intrinsicRatio;
    LayoutUnit defaultWidth = isReplacedImage(box) ? LayoutUnit() : LayoutUnit(300);
    LayoutUnit defaultHeight = isReplacedImage(box) ? LayoutUnit() : LayoutUnit(150);
    if (box.node && dom::isElement(box.node) && dom::isFormControl(dom::asElement(box.node)))
        controlContentSize(box, context, defaultWidth, defaultHeight);
    if (hasWidth && hasHeight) {
        width = specifiedWidth;
        height = specifiedHeight;
    } else if (hasWidth) {
        width = specifiedWidth;
        height = ratio > 0 ? LayoutUnit::fromFloat(width.toFloat() / ratio) : box.hasIntrinsicHeight ? box.intrinsicHeight : defaultHeight;
    } else if (hasHeight) {
        height = specifiedHeight;
        width = ratio > 0 ? LayoutUnit::fromFloat(height.toFloat() * ratio) : box.hasIntrinsicWidth ? box.intrinsicWidth : defaultWidth;
    } else if (box.hasIntrinsicWidth && box.hasIntrinsicHeight) {
        width = box.intrinsicWidth;
        height = box.intrinsicHeight;
    } else if (box.hasIntrinsicWidth) {
        width = box.intrinsicWidth;
        height = ratio > 0 ? LayoutUnit::fromFloat(width.toFloat() / ratio) : defaultHeight;
    } else if (box.hasIntrinsicHeight) {
        height = box.intrinsicHeight;
        width = ratio > 0 ? LayoutUnit::fromFloat(height.toFloat() * ratio) : defaultWidth;
    } else if (ratio > 0 && !containingWidth.isIndefinite()) {
        width = maxUnit(LayoutUnit(), containingWidth - box.margin.horizontal() - horizontal);
        height = LayoutUnit::fromFloat(width.toFloat() / ratio);
    } else {
        width = defaultWidth;
        height = defaultHeight;
    }
    LayoutUnit clampedWidth = clampBorderBoxWidth(box, width + horizontal, containingWidth) - horizontal;
    LayoutUnit clampedHeight = clampBorderBoxHeight(box, height + vertical, containingHeight) - vertical;
    if (ratio > 0 && !hasWidth && !hasHeight) {
        if (clampedWidth != width && clampedHeight == height)
            clampedHeight = clampBorderBoxHeight(box, LayoutUnit::fromFloat(clampedWidth.toFloat() / ratio) + vertical, containingHeight) - vertical;
        else if (clampedHeight != height && clampedWidth == width)
            clampedWidth = clampBorderBoxWidth(box, LayoutUnit::fromFloat(clampedHeight.toFloat() * ratio) + horizontal, containingWidth) - horizontal;
    }
    width = clampedWidth;
    height = clampedHeight;
}

void layoutReplaced(ReplacedBox& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit containingHeight)
{
    LayoutUnit width;
    LayoutUnit height;
    replacedContentSize(box, context, containingWidth, containingHeight, width, height);
    box.width = width + borderPaddingWidth(box);
    box.height = height + borderPaddingHeight(box);
    box.baseline = LayoutUnit::indefinite();
}

Box* frameParent(Box* box)
{
    Box* parent = box->parent;
    while (parent && parent->kind == BoxKind::Inline)
        parent = parent->parent;
    return parent;
}

Box* containingBlockFor(Box* box)
{
    for (Box* ancestor = box->parent; ancestor; ancestor = ancestor->parent) {
        if (ancestor->kind == BoxKind::Viewport)
            return ancestor;
        if (establishesTransformContext(*ancestor) || (!box->has(kBoxFixed) && ancestor->has(kBoxPositionedContainer)))
            return ancestor;
    }
    return nullptr;
}

bool offsetWithin(Box* frame, Box* ancestor, LayoutUnit& x, LayoutUnit& y)
{
    x = LayoutUnit();
    y = LayoutUnit();
    for (Box* current = frame; current; current = frameParent(current)) {
        if (current == ancestor)
            return true;
        x += current->x;
        y += current->y;
    }
    return false;
}

bool reuseGeometry(FlowBox& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    if (!context.incremental || context.measuredContent == &box || box.has(kBoxNeedsLayout | kBoxChildNeedsLayout)
        || box.width != box.measuredWidth || containingHeight != box.containingHeight || fixedHeight != box.fixedHeight
        || box.padding.left != box.measuredPadding.left || box.padding.right != box.measuredPadding.right
        || box.padding.top != box.measuredPadding.top || box.padding.bottom != box.measuredPadding.bottom)
        return false;
    box.height = box.measuredHeight;
    ++context.reusedSubtrees;
    return true;
}

void recordGeometry(FlowBox& box, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    box.clearPaintRecords();
    box.measuredWidth = box.width;
    box.measuredHeight = box.height;
    box.containingHeight = containingHeight;
    box.fixedHeight = fixedHeight;
    box.measuredPadding = box.padding;
    box.flags &= ~(kBoxNeedsLayout | kBoxChildNeedsLayout | kBoxOverflowValid);
}

void layoutRootContents(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    if (box.kind == BoxKind::Replaced)
        return;
    if (box.kind == BoxKind::Flex || box.kind == BoxKind::Grid) {
        auto& flow = static_cast<FlowBox&>(box);
        if (reuseGeometry(flow, context, containingHeight, fixedHeight))
            return;
        ++context.measuredSubtrees;
        const usize pending = context.outOfFlow.size();
        if (box.kind == BoxKind::Flex)
            layoutFlex(box, context, containingHeight, fixedHeight);
        else
            layoutGrid(box, context, containingHeight, fixedHeight);
        if (pending == context.outOfFlow.size())
            recordGeometry(flow, containingHeight, fixedHeight);
        else
            box.flags |= kBoxNeedsLayout;
        return;
    }
    if (box.kind == BoxKind::Table) {
        layoutTable(box, context, containingHeight, fixedHeight);
        return;
    }
    ExclusionSpace exclusions;
    BlockSpace space { box.contentWidth(), containingHeight, LayoutUnit(), LayoutUnit(), &exclusions, fixedHeight };
    BlockResult result {};
    layoutBlockFlow(box, context, space, result);
}

LayoutUnit autoMarginsWidth(Box& box, LayoutUnit available)
{
    const style::StyleSurroundData& surround = box.computed().surround();
    bool leftAuto = surround.marginLeft.isAuto();
    bool rightAuto = surround.marginRight.isAuto();
    LayoutUnit free = available - box.width - box.margin.horizontal();
    if (free <= LayoutUnit() || (!leftAuto && !rightAuto))
        return box.margin.left;
    if (leftAuto && rightAuto)
        return box.margin.left + free / 2;
    if (leftAuto)
        return box.margin.left + free;
    return box.margin.left;
}

bool clearsLeft(Keyword clear, bool rtl)
{
    return clear == Keyword::Left || clear == Keyword::Both || (clear == Keyword::InlineStart && !rtl) || (clear == Keyword::InlineEnd && rtl);
}

bool clearsRight(Keyword clear, bool rtl)
{
    return clear == Keyword::Right || clear == Keyword::Both || (clear == Keyword::InlineStart && rtl) || (clear == Keyword::InlineEnd && !rtl);
}

LayoutRect inlineContainingBlock(const Box& container, const Box& frame, const Box& child)
{
    if (!hasBlockContainerStorage(frame.kind))
        return { child.staticX, child.staticY, LayoutUnit(), LayoutUnit() };
    const auto* content = asBlock(&frame)->inlineContent;
    const FragmentItem* first = nullptr;
    const FragmentItem* last = nullptr;
    if (content) {
        for (const auto& fragment : content->fragments) {
            if (fragment.type == FragmentType::InlineBox && fragment.box == &container) {
                if (!first)
                    first = &fragment;
                last = &fragment;
            }
        }
    }
    if (!first)
        return { child.staticX, child.staticY, LayoutUnit(), LayoutUnit() };
    const WritingAxes axes(frame.computed());
    const bool rtl = container.computed().rightToLeft();
    const bool xReverse = axes.vertical ? axes.blockReverse : rtl;
    const bool yReverse = axes.vertical && (rtl != (frame.computed().text().writingMode == Keyword::SidewaysLr));
    const auto& border = container.border;
    const auto* left = xReverse ? last : first;
    const auto* right = xReverse ? first : last;
    const auto* top = yReverse ? last : first;
    const auto* bottom = yReverse ? first : last;
    const LayoutUnit x = left->x + border.left, y = top->y + border.top;
    const LayoutUnit endX = right->x + right->width - border.right;
    const LayoutUnit endY = bottom->y + bottom->height - border.bottom;
    return { x, y, maxUnit(LayoutUnit(), endX - x), maxUnit(LayoutUnit(), endY - y) };
}

void layoutOutOfFlow(Box& box, Box& container, LayoutContext& context)
{
    const bool isInline = container.kind == BoxKind::Inline;
    Box& block = isInline ? *frameParent(&container) : container;
    LayoutRect area { block.border.left, block.border.top,
        block.kind == BoxKind::Viewport ? context.viewportWidth() : block.width - block.border.horizontal(),
        block.kind == BoxKind::Viewport ? context.viewportHeight() : block.height - block.border.vertical() };
    if (isInline)
        area = inlineContainingBlock(container, block, box);
    else if (container.kind == BoxKind::Grid && box.parent == &container) {
        if (const auto* gridArea = context.gridContainingBlocks.find(&box))
            area = *gridArea;
    }
    const LayoutUnit cbWidth = area.width, cbHeight = area.height;
    resolveBorderAndPadding(box, cbWidth);
    resolveMargins(box, cbWidth);
    const style::StyleSurroundData& surround = box.computed().surround();
    Box* frame = frameParent(&box);
    LayoutUnit frameX, frameY;
    offsetWithin(frame, &block, frameX, frameY);
    const LayoutUnit originX = area.x, originY = area.y;
    LayoutUnit staticX = frameX + box.staticX - originX;
    LayoutUnit staticY = frameY + box.staticY - originY;
    bool leftAuto = isAutoSize(surround.left);
    bool rightAuto = isAutoSize(surround.right);
    bool topAuto = isAutoSize(surround.top);
    bool bottomAuto = isAutoSize(surround.bottom);
    LayoutUnit left = leftAuto ? LayoutUnit() : resolveLength(surround.left, cbWidth);
    LayoutUnit right = rightAuto ? LayoutUnit() : resolveLength(surround.right, cbWidth);
    LayoutUnit top = topAuto ? LayoutUnit() : resolveLength(surround.top, cbHeight);
    LayoutUnit bottom = bottomAuto ? LayoutUnit() : resolveLength(surround.bottom, cbHeight);
    bool rtl = container.computed().rightToLeft();
    if (leftAuto && rightAuto) {
        if (rtl) {
            rightAuto = false;
            right = cbWidth - staticX;
        } else {
            leftAuto = false;
            left = staticX;
        }
    }
    LayoutUnit width;
    bool hasWidth = resolveUsedWidth(box, context, cbWidth, width);
    if (box.kind == BoxKind::Replaced) {
        layoutReplaced(*asReplaced(&box), context, cbWidth, cbHeight);
        width = box.width;
        hasWidth = true;
    }
    if (!hasWidth && ratioUsedWidth(box, context, cbHeight, width)) {
        width = clampBorderBoxWidth(box, width, cbWidth);
        hasWidth = true;
    }
    bool widthFollowsHeight = false;
    if (!hasWidth && (leftAuto || rightAuto) && !topAuto && !bottomAuto && box.computed().box().width.isAuto() && box.computed().box().height.isAuto()) {
        const LayoutUnit stretched = clampBorderBoxHeight(box, cbHeight - top - bottom - box.margin.vertical(), cbHeight);
        widthFollowsHeight = ratioWidth(box, stretched, width);
        if (widthFollowsHeight) {
            width = clampBorderBoxWidth(box, width, cbWidth);
            hasWidth = true;
        }
    }
    if (!hasWidth) {
        if (!leftAuto && !rightAuto && box.kind != BoxKind::Replaced)
            width = clampBorderBoxWidth(box, cbWidth - left - right - box.margin.horizontal(), cbWidth);
        else
            width = shrinkToFit(box, context, cbWidth - (leftAuto ? LayoutUnit() : left) - (rightAuto ? LayoutUnit() : right));
    }
    if (!leftAuto && !rightAuto && hasWidth) {
        bool marginLeftAuto = surround.marginLeft.isAuto();
        bool marginRightAuto = surround.marginRight.isAuto();
        LayoutUnit free = cbWidth - left - right - width - box.margin.horizontal();
        if (marginLeftAuto && marginRightAuto) {
            if (free >= LayoutUnit()) {
                box.margin.left = free / 2;
                box.margin.right = free - free / 2;
            } else if (rtl) {
                box.margin.left = free;
            } else {
                box.margin.right = free;
            }
        } else if (marginLeftAuto) {
            box.margin.left = free;
        } else if (marginRightAuto) {
            box.margin.right = free;
        }
    }
    if (leftAuto)
        left = cbWidth - right - width - box.margin.horizontal();
    box.width = width;
    LayoutUnit height;
    bool hasHeight = resolveBorderBoxHeight(box, cbHeight, height);
    bool modalIntrinsicHeight = box.has(kBoxTopLayer) && !box.has(kBoxBackdrop) && box.computed().box().height.isKeyword(Keyword::FitContent);
    LayoutUnit proportional;
    const bool heightFollowsWidth = !widthFollowsHeight && ratioHeight(box, width, cbHeight, proportional);
    if (heightFollowsWidth)
        hasHeight = false;
    if (!hasHeight && !heightFollowsWidth && !modalIntrinsicHeight && !topAuto && !bottomAuto && box.kind != BoxKind::Replaced) {
        height = clampBorderBoxHeight(box, cbHeight - top - bottom - box.margin.vertical(), cbHeight);
        hasHeight = true;
    }
    if (box.kind != BoxKind::Replaced)
        layoutRootContents(box, context, cbHeight, hasHeight ? height : LayoutUnit::indefinite());
    if (topAuto && bottomAuto) {
        topAuto = false;
        top = staticY;
    }
    if (!topAuto && !bottomAuto && (hasHeight || heightFollowsWidth || modalIntrinsicHeight)) {
        bool marginTopAuto = surround.marginTop.isAuto();
        bool marginBottomAuto = surround.marginBottom.isAuto();
        LayoutUnit free = cbHeight - top - bottom - box.height - box.margin.vertical();
        if (marginTopAuto && marginBottomAuto) {
            box.margin.top = free / 2;
            box.margin.bottom = free - free / 2;
        } else if (marginTopAuto) {
            box.margin.top = free;
        } else if (marginBottomAuto) {
            box.margin.bottom = free;
        }
    }
    if (topAuto)
        top = cbHeight - bottom - box.height - box.margin.vertical();
    box.x = originX + left + box.margin.left - frameX;
    box.y = originY + top + box.margin.top - frameY;
    if (box.has(kBoxPositionedContainer) || box.childrenInline())
        layoutOutOfFlowDescendants(box, context);
}

}

bool ratioUsedWidth(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit& width)
{
    const style::StyleBoxData& data = box.computed().box();
    LayoutUnit height;
    if (!data.width.isAuto() || !isDefiniteHeight(data.height, containingHeight) || !ratioWidth(box, LayoutUnit(), width)
        || !resolveBorderBoxHeight(box, containingHeight, height) || !ratioWidth(box, height, width))
        return false;
    if (data.minWidth.isAuto() && !box.has(kBoxClipsOverflow))
        width = maxUnit(width, contentIntrinsicSizes(box, context).minimum);
    return true;
}

bool resolveUsedWidth(Box& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit& width)
{
    if (resolveBorderBoxWidth(box, containingWidth, width))
        return true;
    const Length& specified = box.computed().box().width;
    if (ratioUsedWidth(box, context, LayoutUnit::indefinite(), width)) {
        width = clampBorderBoxWidth(box, width, containingWidth);
        return true;
    }
    if (!specified.isKeyword() || specified.isAuto() || box.kind == BoxKind::Replaced)
        return false;
    switch (specified.keywordValue()) {
    case Keyword::MinContent:
    case Keyword::WebkitMinContent:
        width = intrinsicSizes(box, context).minimum;
        break;
    case Keyword::MaxContent:
    case Keyword::WebkitMaxContent:
        width = intrinsicSizes(box, context).maximum;
        break;
    case Keyword::FitContent:
    case Keyword::WebkitFitContent:
        width = shrinkToFit(box, context, containingWidth);
        return true;
    case Keyword::Stretch:
    case Keyword::WebkitFillAvailable:
        if (containingWidth.isIndefinite())
            return false;
        width = containingWidth - box.margin.horizontal();
        break;
    default:
        return false;
    }
    width = clampBorderBoxWidth(box, width, containingWidth);
    return true;
}

void applyRelativeOffset(Box& box, LayoutUnit containingWidth, LayoutUnit containingHeight)
{
    if (!box.has(kBoxRelative))
        return;
    const style::StyleSurroundData& surround = box.computed().surround();
    if (!isAutoSize(surround.left))
        box.x += resolveLength(surround.left, containingWidth);
    else if (!isAutoSize(surround.right))
        box.x -= resolveLength(surround.right, containingWidth);
    if (!isAutoSize(surround.top) && !(surround.top.hasPercent() && containingHeight.isIndefinite()))
        box.y += resolveLength(surround.top, containingHeight);
    else if (!isAutoSize(surround.bottom) && !(surround.bottom.hasPercent() && containingHeight.isIndefinite()))
        box.y -= resolveLength(surround.bottom, containingHeight);
}

LayoutUnit shrinkToFit(Box& box, LayoutContext& context, LayoutUnit available)
{
    IntrinsicSizes sizes = intrinsicSizes(box, context);
    LayoutUnit space = maxUnit(LayoutUnit(), available - box.margin.horizontal());
    LayoutUnit width = minUnit(maxUnit(sizes.minimum, space), sizes.maximum);
    return clampBorderBoxWidth(box, width, available);
}

IntrinsicSizes computeIntrinsic(Box& box, LayoutContext& context, bool useSpecified)
{
    BoxStrut savedBorder = box.border;
    BoxStrut savedPadding = box.padding;
    resolveBorderAndPadding(box, LayoutUnit());
    LayoutUnit edges = borderPaddingWidth(box);
    IntrinsicSizes result {};
    LayoutUnit fixed;
    const Length& width = box.computed().box().width;
    if (useSpecified && !isAutoSize(width) && !width.hasPercent()) {
        fixed = specifiedToBorderBox(box, resolveLength(width, LayoutUnit()), true);
        result = { fixed, fixed };
    } else if (useSpecified && ratioUsedWidth(box, context, LayoutUnit::indefinite(), fixed)) {
        result = { fixed, fixed };
    } else if (containsSize(box, true)) {
        fixed = containedIntrinsicSize(box, true) + edges;
        result = { fixed, fixed };
    } else if (box.kind == BoxKind::Replaced) {
        LayoutUnit contentWidth;
        LayoutUnit contentHeight;
        replacedContentSize(*asReplaced(&box), context, LayoutUnit::indefinite(), LayoutUnit::indefinite(), contentWidth, contentHeight);
        result = { contentWidth + edges, contentWidth + edges };
        const bool control = box.node && dom::isElement(box.node) && dom::isFormControl(dom::asElement(box.node));
        if (width.hasPercent() && (useSpecified || control))
            result.minimum = edges;
    } else if (box.kind == BoxKind::Table) {
        if (context.incremental)
            box.invalidateGeometry();
        result = tableIntrinsicSizes(box, context);
        edges = borderPaddingWidth(box);
        result.minimum += edges;
        result.maximum += edges;
    } else if (box.kind == BoxKind::Flex) {
        result = flexIntrinsicSizes(box, context);
        result.minimum += edges;
        result.maximum += edges;
    } else if (box.kind == BoxKind::Grid) {
        result = gridIntrinsicSizes(box, context);
        result.minimum += edges;
        result.maximum += edges;
    } else if (box.childrenInline() && hasBlockContainerStorage(box.kind)) {
        const bool vertical = WritingAxes(box.computed()).vertical;
        if (context.incremental && (vertical || (box.firstChild && (box.firstChild != box.lastChild || box.firstChild->kind != BoxKind::Text))))
            box.invalidateGeometry();
        if (vertical) {
            const auto oldWidth = box.width, oldHeight = box.height;
            LayoutUnit height;
            if (!resolveBorderBoxHeight(box, context.viewportHeight(), height))
                height = inlineIntrinsicSizes(*asBlock(&box), context).maximum + borderPaddingHeight(box);
            box.height = height;
            box.width = context.viewportWidth();
            ExclusionSpace exclusions;
            BlockSpace space { box.width, height, LayoutUnit(), LayoutUnit(), &exclusions, height };
            const usize pending = context.outOfFlow.size();
            const auto lines = layoutInlineContent(*asBlock(&box), context, space, box.border.left + box.padding.left,
                box.border.top + box.padding.top, box.contentWidth());
            context.outOfFlow.resize(pending);
            box.width = oldWidth;
            box.height = oldHeight;
            result = { lines.height, lines.height };
        } else {
            result = inlineIntrinsicSizes(*asBlock(&box), context);
        }
        result.minimum += edges;
        result.maximum += edges;
    } else {
        LayoutUnit floats;
        for (Box* child = box.firstChild; child; child = child->next) {
            if (child->isOutOfFlow() || child->has(kBoxOutsideMarker))
                continue;
            IntrinsicSizes sizes = intrinsicSizes(*child, context);
            BoxStrut savedMargin = child->margin;
            resolveMargins(*child, LayoutUnit());
            LayoutUnit margins = child->margin.horizontal();
            child->margin = savedMargin;
            result.minimum = maxUnit(result.minimum, sizes.minimum + margins);
            if (child->isFloating()) {
                floats += sizes.maximum + margins;
                result.maximum = maxUnit(result.maximum, floats);
            } else {
                Keyword clear = child->computed().box().clear;
                if (clear != Keyword::None)
                    floats = LayoutUnit();
                result.maximum = maxUnit(result.maximum, floats + sizes.maximum + margins);
                floats = LayoutUnit();
            }
        }
        result.minimum += edges;
        result.maximum += edges;
    }
    if (useSpecified) {
        result.minimum = clampBorderBoxWidth(box, result.minimum, LayoutUnit::indefinite());
        result.maximum = clampBorderBoxWidth(box, result.maximum, LayoutUnit::indefinite());
    }
    if (result.maximum < result.minimum)
        result.maximum = result.minimum;
    if (!box.has(kBoxCollapsedBorder) || box.kind != BoxKind::Table) {
        box.border = savedBorder;
        box.padding = savedPadding;
    }
    return result;
}

IntrinsicSizes intrinsicSizes(Box& box, LayoutContext& context)
{
    if (box.intrinsicPass == context.pass)
        return { box.intrinsicMinimum, box.intrinsicMaximum };
    IntrinsicSizes result = computeIntrinsic(box, context, true);
    box.intrinsicMinimum = result.minimum;
    box.intrinsicMaximum = result.maximum;
    box.intrinsicPass = context.pass;
    return result;
}

IntrinsicSizes contentIntrinsicSizes(Box& box, LayoutContext& context)
{
    return computeIntrinsic(box, context, false);
}

LayoutUnit firstLineBaseline(Box& box)
{
    if (hasBlockContainerStorage(box.kind) && box.childrenInline()) {
        InlineContent* content = asBlock(&box)->inlineContent;
        if (!content || content->vertical)
            return LayoutUnit::indefinite();
        for (const FragmentItem& fragment : content->fragments) {
            if (fragment.type == FragmentType::Line && fragment.height > LayoutUnit())
                return fragment.y + fragment.baseline;
        }
        return LayoutUnit::indefinite();
    }
    if (box.kind == BoxKind::Replaced)
        return LayoutUnit::indefinite();
    if (box.kind == BoxKind::Flex) {
        Box* first = nullptr;
        for (Box* child = box.firstChild; child; child = child->next) {
            if (!child->isOutOfFlow() && (!first || child->computed().layout().order < first->computed().layout().order))
                first = child;
        }
        if (!first)
            return LayoutUnit::indefinite();
        LayoutUnit baseline = firstLineBaseline(*first);
        return first->y + (baseline.isIndefinite() ? first->height : baseline);
    }
    for (Box* child = box.firstChild; child; child = child->next) {
        if (!child->isInFlow() || child->has(kBoxOutsideMarker))
            continue;
        LayoutUnit baseline = firstLineBaseline(*child);
        if (!baseline.isIndefinite())
            return child->y + baseline;
    }
    return LayoutUnit::indefinite();
}

LayoutUnit lastLineBaseline(Box& box)
{
    if (hasBlockContainerStorage(box.kind) && box.childrenInline()) {
        InlineContent* content = asBlock(&box)->inlineContent;
        if (!content || content->vertical)
            return LayoutUnit::indefinite();
        for (usize index = content->fragments.size(); index > 0; --index) {
            const FragmentItem& fragment = content->fragments[index - 1];
            if (fragment.type == FragmentType::Line && fragment.height > LayoutUnit())
                return fragment.y + fragment.baseline;
        }
        return LayoutUnit::indefinite();
    }
    if (box.kind == BoxKind::Replaced)
        return LayoutUnit::indefinite();
    for (Box* child = box.lastChild; child; child = child->previous) {
        if (!child->isInFlow() || child->has(kBoxOutsideMarker))
            continue;
        LayoutUnit baseline = lastLineBaseline(*child);
        if (!baseline.isIndefinite())
            return child->y + baseline;
    }
    return LayoutUnit::indefinite();
}

LayoutUnit verticalLineBaseline(const Box& box, bool last)
{
    const WritingAxes axes(box.computed());
    if (!axes.vertical || box.kind == BoxKind::Replaced)
        return LayoutUnit::indefinite();
    if (hasBlockContainerStorage(box.kind) && box.childrenInline()) {
        const auto* content = asBlock(&box)->inlineContent;
        if (!content)
            return LayoutUnit::indefinite();
        for (usize i = 0; i < content->fragments.size(); ++i) {
            const auto& fragment = content->fragments[last ? content->fragments.size() - 1 - i : i];
            if (fragment.type != FragmentType::Line || fragment.width <= LayoutUnit())
                continue;
            const auto mode = box.computed().text().writingMode;
            if (mode == Keyword::VerticalRl || mode == Keyword::VerticalLr)
                return fragment.x + fragment.width / 2;
            return fragment.x + (axes.blockReverse ? fragment.width - fragment.baseline : fragment.baseline);
        }
        return LayoutUnit::indefinite();
    }
    for (auto* child = last ? box.lastChild : box.firstChild; child; child = last ? child->previous : child->next) {
        if (!child->isInFlow() || child->has(kBoxOutsideMarker))
            continue;
        auto baseline = verticalLineBaseline(*child, last);
        if (!baseline.isIndefinite())
            return child->x + baseline;
    }
    return LayoutUnit::indefinite();
}

void layoutFormattingRoot(Box& box, LayoutContext& context, LayoutUnit availableWidth, LayoutUnit containingHeight, bool shrink)
{
    resolveBorderAndPadding(box, availableWidth);
    resolveMargins(box, availableWidth);
    if (box.kind == BoxKind::Replaced) {
        layoutReplaced(*asReplaced(&box), context, availableWidth, containingHeight);
        return;
    }
    LayoutUnit width;
    if (!resolveUsedWidth(box, context, availableWidth, width)) {
        if (shrink)
            width = shrinkToFit(box, context, availableWidth);
        else
            width = clampBorderBoxWidth(box, availableWidth - box.margin.horizontal(), availableWidth);
    }
    box.width = width;
    layoutRootContents(box, context, containingHeight, LayoutUnit::indefinite());
}

void layoutWithSize(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit fixedHeight, LayoutUnit containingHeight)
{
    box.width = width;
    if (box.kind == BoxKind::Replaced) {
        if (!fixedHeight.isIndefinite()) {
            box.height = fixedHeight;
        } else {
            LayoutUnit intrinsicWidth, intrinsicHeight;
            replacedContentSize(*asReplaced(&box), context, width, containingHeight, intrinsicWidth, intrinsicHeight);
            box.height = intrinsicHeight + borderPaddingHeight(box);
        }
        return;
    }
    layoutRootContents(box, context, containingHeight, fixedHeight);
}

LayoutUnit naturalHeight(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit containingHeight)
{
    const style::StyleBoxData& data = box.computed().box();
    const bool percentages = data.height.hasPercent() || data.minHeight.hasPercent() || data.maxHeight.hasPercent();
    const LayoutUnit containing = percentages ? containingHeight : LayoutUnit::indefinite();
    const LayoutUnit edges = borderPaddingHeight(box);
    if (box.naturalHeightPass == context.pass && box.naturalHeightWidth == width
        && box.naturalHeightContaining == containing && box.naturalHeightEdges == edges)
        return box.naturalHeight;
    const usize pending = context.outOfFlow.size();
    const Box* outer = context.measuredContent;
    context.measuredContent = &box;
    layoutWithSize(box, context, width, LayoutUnit::indefinite(), containingHeight);
    context.measuredContent = outer;
    context.outOfFlow.resize(pending);
    if (!data.height.isAuto() || aspectRatioOf(box) > 0)
        box.flags |= kBoxNeedsLayout;
    box.naturalHeight = box.height;
    box.naturalHeightWidth = width;
    box.naturalHeightContaining = containing;
    box.naturalHeightEdges = edges;
    box.naturalHeightPass = context.pass;
    return box.height;
}

bool resolveOwnHeight(const Box& box, const LayoutContext& context, LayoutUnit containingHeight, LayoutUnit& height)
{
    if (context.measuredContent == &box && !containsSize(box, false))
        return false;
    return ratioHeight(box, box.width, containingHeight, height) || resolveBorderBoxHeight(box, containingHeight, height);
}

void layoutAtomicInline(Box& box, LayoutContext& context, LayoutUnit availableWidth, LayoutUnit containingHeight)
{
    layoutFormattingRoot(box, context, availableWidth, containingHeight, true);
    if (box.kind == BoxKind::Replaced)
        return;
    bool clips = box.has(kBoxClipsOverflow);
    LayoutUnit baseline = clips ? LayoutUnit::indefinite() : lastLineBaseline(box);
    if (box.kind == BoxKind::Flex || box.kind == BoxKind::Grid || box.kind == BoxKind::Table)
        baseline = firstLineBaseline(box);
    box.baseline = baseline;
    if (box.has(kBoxRelative))
        applyRelativeOffset(box, availableWidth, containingHeight);
}

void placeFloat(Box& box, LayoutContext&, const BlockSpace& space, LayoutUnit top, LayoutUnit contentLeft, LayoutUnit contentWidth)
{
    if (!space.exclusions)
        return;
    const ComputedStyle& style = box.computed();
    bool rtl = box.parent && box.parent->computed().rightToLeft();
    Keyword floating = style.box().floating;
    FloatSide side = floating == Keyword::Right || (floating == Keyword::InlineEnd && !rtl) || (floating == Keyword::InlineStart && rtl) ? FloatSide::Right : FloatSide::Left;
    LayoutUnit bfcTop = space.bfcTop + top;
    Keyword clear = style.box().clear;
    if (clear != Keyword::None) {
        LayoutUnit cleared = space.exclusions->clearance(clearsLeft(clear, rtl), clearsRight(clear, rtl));
        if (cleared > bfcTop)
            bfcTop = cleared;
    }
    LayoutRect rect = space.exclusions->place(side, box.marginBoxWidth(), box.marginBoxHeight(), bfcTop, space.bfcLeft + contentLeft, space.bfcLeft + contentLeft + contentWidth);
    box.x = rect.x - space.bfcLeft + box.margin.left;
    box.y = rect.y - space.bfcTop + box.margin.top;
    if (box.has(kBoxRelative))
        applyRelativeOffset(box, contentWidth, space.containingHeight);
}

void positionListMarker(Box& item, LayoutContext& context)
{
    Box* marker = nullptr;
    for (Box* child = item.firstChild; child; child = child->next) {
        if (child->has(kBoxOutsideMarker)) {
            marker = child;
            break;
        }
    }
    if (!marker)
        return;
    layoutAtomicInline(*marker, context, item.contentWidth(), LayoutUnit::indefinite());
    LayoutUnit baseline = firstLineBaseline(item);
    LayoutUnit markerBaseline = marker->baseline.isIndefinite() ? marker->height : marker->baseline;
    LayoutUnit contentLeft = item.border.left + item.padding.left;
    if (item.computed().rightToLeft())
        marker->x = contentLeft + item.contentWidth() + marker->margin.left;
    else
        marker->x = contentLeft - marker->width - marker->margin.right;
    if (baseline.isIndefinite())
        marker->y = item.border.top + item.padding.top + marker->margin.top;
    else
        marker->y = baseline - markerBaseline;
}

void queueOutOfFlow(Box& box, LayoutContext& context)
{
    context.outOfFlow.push({ &box, containingBlockFor(&box) });
}

void layoutOutOfFlowDescendants(Box& container, LayoutContext& context)
{
    Vector<OutOfFlowBox, Pool::Layout>& pending = context.outOfFlow;
    usize index = 0;
    while (index < pending.size()) {
        Box* box = pending[index].box;
        Box* containing = pending[index].containingBlock;
        if (containing != &container && (!containing || containing->kind != BoxKind::Inline || frameParent(containing) != &container)) {
            ++index;
            continue;
        }
        pending.remove(index);
        layoutOutOfFlow(*box, *containing, context);
    }
}

namespace {

void layoutVerticalBlocks(Box& box, LayoutContext& context, const BlockSpace& space, BlockResult& result, bool intrinsicWidth)
{
    const LayoutUnit zero;
    const auto mode = box.computed().text().writingMode;
    const bool fromRight = mode == Keyword::VerticalRl || mode == Keyword::SidewaysRl;
    const bool fromBottom = box.has(kBoxRtl) != (mode == Keyword::SidewaysLr);
    const LayoutUnit contentTop = box.border.top + box.padding.top;
    const LayoutUnit start = fromRight ? box.border.right + box.padding.right : box.border.left + box.padding.left;
    LayoutUnit height;
    if (!space.fixedHeight.isIndefinite())
        height = space.fixedHeight;
    else if (!resolveOwnHeight(box, context, space.containingHeight, height))
        height = LayoutUnit::indefinite();
    const LayoutUnit availableHeight = height.isIndefinite() ? height : maxUnit(zero, height - borderPaddingHeight(box));
    const LayoutUnit contentWidth = maxUnit(zero, box.contentWidth());
    LayoutUnit cursor = start, inlineExtent;
    MarginStrut previous;
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->has(kBoxOutsideMarker))
            continue;
        if (child->isOutOfFlow()) {
            child->staticX = cursor + previous.sum();
            child->staticY = contentTop;
            queueOutOfFlow(*child, context);
            continue;
        }
        Box& item = *child;
        const LayoutUnit percentageBasis = availableHeight.isIndefinite() ? zero : availableHeight;
        resolveBorderAndPadding(item, percentageBasis);
        resolveMargins(item, percentageBasis);
        if (item.kind == BoxKind::Replaced) {
            layoutFormattingRoot(item, context, contentWidth, availableHeight, false);
        } else {
            LayoutUnit requestedWidth, requestedHeight;
            const bool hasWidth = resolveUsedWidth(item, context, contentWidth, requestedWidth);
            bool hasHeight = resolveBorderBoxHeight(item, availableHeight, requestedHeight);
            if (!hasHeight && !availableHeight.isIndefinite()) {
                requestedHeight = clampBorderBoxHeight(item, availableHeight - item.margin.vertical(), availableHeight);
                hasHeight = true;
            }
            const bool verticalBlock = item.kind == BoxKind::Block && !item.childrenInline()
                && item.computed().text().writingMode != Keyword::HorizontalTb;
            item.width = hasWidth ? requestedWidth :
                verticalBlock ? contentWidth : shrinkToFit(item, context, contentWidth);
            if (verticalBlock) {
                ExclusionSpace exclusions;
                BlockResult childResult {};
                BlockSpace childSpace { contentWidth, availableHeight, zero, zero, &exclusions,
                    hasHeight ? requestedHeight : LayoutUnit::indefinite() };
                layoutVerticalBlocks(item, context, childSpace, childResult, !hasWidth);
            } else {
                layoutRootContents(item, context, availableHeight, hasHeight ? requestedHeight : LayoutUnit::indefinite());
            }
        }
        previous.append(fromRight ? item.margin.right : item.margin.left);
        item.x = cursor + previous.sum();
        cursor = item.x + item.width;
        previous = {};
        previous.append(fromRight ? item.margin.left : item.margin.right);
        inlineExtent = maxUnit(inlineExtent, item.marginBoxHeight());
    }
    if (intrinsicWidth) {
        const auto width = containsSize(box, true) ? containedIntrinsicSize(box, true) + borderPaddingWidth(box)
                                                   : cursor + previous.sum() + borderPaddingWidth(box) - start;
        box.width = clampBorderBoxWidth(box, width, space.availableWidth);
    }
    box.height = height.isIndefinite() ? clampBorderBoxHeight(box, inlineExtent + borderPaddingHeight(box), space.containingHeight) : height;
    const LayoutUnit inlineSize = maxUnit(zero, box.contentHeight());
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->has(kBoxOutsideMarker))
            continue;
        if (child->isOutOfFlow()) {
            if (fromRight) child->staticX = box.width - child->staticX;
            if (fromBottom) child->staticY += inlineSize;
            continue;
        }
        if (fromRight) child->x = box.width - child->x - child->width;
        const auto& style = child->computed().surround();
        const LayoutUnit free = maxUnit(zero, inlineSize - child->marginBoxHeight());
        LayoutUnit top = child->margin.top, bottom = child->margin.bottom;
        if (style.marginTop.isAuto())
            top += style.marginBottom.isAuto() ? free / 2 : free;
        if (style.marginBottom.isAuto())
            bottom += style.marginTop.isAuto() ? free - free / 2 : free;
        child->y = contentTop + (fromBottom ? inlineSize - child->height - bottom : top);
        applyRelativeOffset(*child, box.contentWidth(), inlineSize);
    }
    result.before.append(box.margin.top);
    result.after.append(box.margin.bottom);
    if (box.has(kBoxPositionedContainer) || box.childrenInline())
        layoutOutOfFlowDescendants(box, context);
}

}

void layoutBlockFlow(Box& box, LayoutContext& context, const BlockSpace& space, BlockResult& result)
{
    result = {};
    const WritingAxes axes(box.computed());
    if (box.childrenInline() && hasBlockContainerStorage(box.kind) && axes.vertical && box.kind != BoxKind::Viewport) {
        LayoutUnit height = space.fixedHeight;
        if (height.isIndefinite() && !resolveOwnHeight(box, context, space.containingHeight, height)) {
            auto size = inlineIntrinsicSizes(*asBlock(&box), context).maximum;
            height = clampBorderBoxHeight(box, size + borderPaddingHeight(box), space.containingHeight);
        }
        box.height = height;
        layoutInlineContent(*asBlock(&box), context, space, box.border.left + box.padding.left,
            box.border.top + box.padding.top, box.contentWidth());
        result.before.append(box.margin.top);
        result.after.append(box.margin.bottom);
        if (box.has(kBoxPositionedContainer) || box.childrenInline())
            layoutOutOfFlowDescendants(box, context);
        return;
    }
    if (box.kind == BoxKind::Block && !box.childrenInline() && axes.vertical) {
        layoutVerticalBlocks(box, context, space, result, false);
        return;
    }
    BlockBox* block = box.kind == BoxKind::Block ? asBlock(&box) : nullptr;
    const bool isolated = block && (!space.exclusions || space.exclusions->isEmpty());
    if (isolated && block->marginTop == box.margin.top && block->marginBottom == box.margin.bottom
        && reuseGeometry(*block, context, space.containingHeight, space.fixedHeight)) {
        result = block->blockResult;
        return;
    }
    if (block)
        ++context.measuredSubtrees;
    const usize pending = context.outOfFlow.size();
    bool root = box.has(kBoxFormattingRoot) || box.kind == BoxKind::Viewport;
    LayoutUnit contentLeft = box.border.left + box.padding.left;
    LayoutUnit contentTop = box.border.top + box.padding.top;
    LayoutUnit contentWidth = maxUnit(LayoutUnit(), box.contentWidth());
    LayoutUnit specifiedHeight;
    bool definite = box.kind != BoxKind::Viewport && resolveOwnHeight(box, context, space.containingHeight, specifiedHeight);
    if (box.kind == BoxKind::Viewport) {
        definite = true;
        specifiedHeight = context.viewportHeight();
    } else if (!space.fixedHeight.isIndefinite()) {
        definite = true;
        specifiedHeight = space.fixedHeight;
    }
    LayoutUnit childContainingHeight = definite ? specifiedHeight - borderPaddingHeight(box) : LayoutUnit::indefinite();
    const style::StyleBoxData& boxStyle = box.computed().box();
    bool zeroMinHeight = isAutoSize(boxStyle.minHeight) || resolveLength(boxStyle.minHeight, space.containingHeight) <= LayoutUnit();
    bool canCollapseTop = !root && box.border.top == LayoutUnit() && box.padding.top == LayoutUnit();
    bool canCollapseBottom = !root && box.border.bottom == LayoutUnit() && box.padding.bottom == LayoutUnit() && !definite && zeroMinHeight;
    LayoutUnit contentHeight;
    bool atTop = true;
    MarginStrut strut;
    MarginStrut topStrut;
    bool rtl = box.computed().rightToLeft();
    ExclusionSpace* exclusions = space.exclusions;

    if (box.childrenInline() && hasBlockContainerStorage(box.kind)) {
        InlineResult lines = layoutInlineContent(*asBlock(&box), context, space, contentLeft, contentTop, contentWidth);
        contentHeight = lines.height;
        atTop = !lines.hasLines;
    } else {
        LayoutUnit cursor = contentTop;
        for (Box* child = box.firstChild; child; child = child->next) {
            if (child->isOutOfFlow()) {
                child->staticX = contentLeft;
                child->staticY = cursor + (atTop && canCollapseTop ? LayoutUnit() : strut.sum());
                queueOutOfFlow(*child, context);
                continue;
            }
            if (child->has(kBoxOutsideMarker))
                continue;
            if (child->isFloating()) {
                layoutFormattingRoot(*child, context, contentWidth, childContainingHeight, true);
                LayoutUnit top = atTop && canCollapseTop ? contentTop : cursor + strut.sum();
                placeFloat(*child, context, space, top, contentLeft, contentWidth);
                continue;
            }
            Box& item = *child;
            resolveBorderAndPadding(item, contentWidth);
            resolveMargins(item, contentWidth);
            bool childRoot = item.has(kBoxFormattingRoot) || item.kind != BoxKind::Block;
            MarginStrut before = strut;
            before.append(item.margin.top);
            LayoutUnit estimate = atTop && canCollapseTop ? contentTop : cursor + before.sum();
            Keyword clear = item.computed().box().clear;
            bool cleared = false;
            if (clear != Keyword::None && exclusions) {
                LayoutUnit floatBottom = exclusions->clearance(clearsLeft(clear, rtl), clearsRight(clear, rtl));
                if (floatBottom != LayoutUnit::min()) {
                    LayoutUnit local = floatBottom - space.bfcTop;
                    LayoutUnit hypothetical = atTop && canCollapseTop ? contentTop : cursor + before.sum();
                    if (hypothetical < local) {
                        estimate = local;
                        cleared = true;
                    }
                }
            }
            LayoutUnit width;
            bool hasWidth = resolveUsedWidth(item, context, contentWidth, width);
            if (item.kind == BoxKind::Replaced) {
                layoutFormattingRoot(item, context, contentWidth, childContainingHeight, false);
            } else if (childRoot) {
                if (!hasWidth) {
                    bool shrink = item.kind == BoxKind::Table;
                    width = shrink ? shrinkToFit(item, context, contentWidth) : clampBorderBoxWidth(item, contentWidth - item.margin.horizontal(), contentWidth);
                    if (exclusions && !exclusions->isEmpty() && !shrink) {
                        LayoutOpportunity opportunity = exclusions->opportunity(space.bfcTop + estimate, LayoutUnit::fromRaw(1), space.bfcLeft + contentLeft, space.bfcLeft + contentLeft + contentWidth);
                        if (opportunity.width() < contentWidth)
                            width = clampBorderBoxWidth(item, opportunity.width() - item.margin.horizontal(), contentWidth);
                    }
                }
                item.width = width;
                layoutRootContents(item, context, childContainingHeight, LayoutUnit::indefinite());
            } else {
                if (!hasWidth)
                    width = clampBorderBoxWidth(item, contentWidth - item.margin.horizontal(), contentWidth);
                item.width = width;
            }
            LayoutUnit leftOffset = contentLeft;
            LayoutUnit available = contentWidth;
            if (childRoot && exclusions && !exclusions->isEmpty()) {
                LayoutOpportunity opportunity;
                LayoutUnit fitted = exclusions->fitBlock(space.bfcTop + estimate, item.marginBoxWidth(), item.marginBoxHeight(), space.bfcLeft + contentLeft, space.bfcLeft + contentLeft + contentWidth, opportunity);
                if (fitted - space.bfcTop > estimate) {
                    estimate = fitted - space.bfcTop;
                    cleared = true;
                }
                leftOffset = opportunity.left - space.bfcLeft;
                available = opportunity.width();
            }
            item.margin.left = autoMarginsWidth(item, available);
            const style::StyleSurroundData& surround = item.computed().surround();
            if (rtl && !surround.marginLeft.isAuto() && !surround.marginRight.isAuto())
                item.x = leftOffset + available - item.width - item.margin.right;
            else
                item.x = leftOffset + item.margin.left;
            item.y = estimate;
            BlockResult childResult {};
            if (!childRoot) {
                u32 mark = exclusions ? exclusions->mark() : 0;
                BlockSpace childSpace { contentWidth, childContainingHeight, space.bfcLeft + item.x, space.bfcTop + item.y, exclusions, LayoutUnit::indefinite() };
                layoutBlockFlow(item, context, childSpace, childResult);
                if (!cleared) {
                    MarginStrut collapsed = strut;
                    collapsed.append(childResult.before);
                    LayoutUnit final = atTop && canCollapseTop ? contentTop : cursor + collapsed.sum();
                    if (final != item.y) {
                        if (exclusions && exclusions->mark() != mark) {
                            exclusions->rewind(mark);
                            item.y = final;
                            BlockSpace retry { contentWidth, childContainingHeight, space.bfcLeft + item.x, space.bfcTop + item.y, exclusions, LayoutUnit::indefinite() };
                            layoutBlockFlow(item, context, retry, childResult);
                        } else if (exclusions && !exclusions->isEmpty()) {
                            item.y = final;
                            BlockSpace retry { contentWidth, childContainingHeight, space.bfcLeft + item.x, space.bfcTop + item.y, exclusions, LayoutUnit::indefinite() };
                            layoutBlockFlow(item, context, retry, childResult);
                        } else {
                            item.y = final;
                        }
                    }
                }
            } else {
                childResult.before.append(item.margin.top);
                childResult.after.append(item.margin.bottom);
                if (!cleared) {
                    MarginStrut collapsed = strut;
                    collapsed.append(childResult.before);
                    item.y = atTop && canCollapseTop ? contentTop : cursor + collapsed.sum();
                }
                LayoutUnit baseline = firstLineBaseline(item);
                item.baseline = baseline;
            }
            if (cleared) {
                if (atTop && canCollapseTop)
                    topStrut.append(strut);
                atTop = false;
                cursor = childResult.selfCollapsing ? item.y : item.y + item.height;
                strut = childResult.after;
            } else if (childResult.selfCollapsing) {
                strut.append(childResult.before);
                strut.append(childResult.after);
            } else {
                if (atTop && canCollapseTop) {
                    topStrut.append(strut);
                    topStrut.append(childResult.before);
                }
                atTop = false;
                cursor = item.y + item.height;
                strut = childResult.after;
            }
            if (item.has(kBoxListItem))
                positionListMarker(item, context);
            applyRelativeOffset(item, contentWidth, childContainingHeight);
        }
        bool collapsesThrough = atTop && canCollapseTop && canCollapseBottom && box.kind == BoxKind::Block;
        if (atTop && canCollapseTop) {
            if (!collapsesThrough)
                topStrut.append(strut);
        } else if (!canCollapseBottom) {
            cursor += strut.sum();
        }
        contentHeight = cursor - contentTop;
    }
    if (root && exclusions) {
        LayoutUnit floatBottom = exclusions->clearance(true, true);
        if (floatBottom != LayoutUnit::min())
            contentHeight = maxUnit(contentHeight, floatBottom - space.bfcTop - contentTop);
    }
    if (contentHeight < LayoutUnit())
        contentHeight = LayoutUnit();
    if (definite && space.fixedHeight.isIndefinite() && contentHeight + borderPaddingHeight(box) > specifiedHeight && ratioHeightGrows(box, space.containingHeight))
        specifiedHeight = clampBorderBoxHeight(box, contentHeight + borderPaddingHeight(box), space.containingHeight);
    if (definite)
        box.height = specifiedHeight;
    else
        box.height = clampBorderBoxHeight(box, contentHeight + borderPaddingHeight(box), space.containingHeight);
    bool selfCollapsing = atTop && canCollapseTop && canCollapseBottom && box.height == LayoutUnit() && box.kind == BoxKind::Block;
    if (selfCollapsing) {
        result.selfCollapsing = true;
        result.before.append(box.margin.top);
        result.before.append(strut);
        result.before.append(box.margin.bottom);
        result.after = result.before;
    } else {
        result.before.append(box.margin.top);
        if (canCollapseTop)
            result.before.append(topStrut);
        result.after.append(box.margin.bottom);
        if (canCollapseBottom && !atTop)
            result.after.append(strut);
    }
    if (box.kind != BoxKind::Viewport && (box.has(kBoxPositionedContainer) || box.childrenInline()))
        layoutOutOfFlowDescendants(box, context);
    if (isolated && (!space.exclusions || space.exclusions->isEmpty()) && pending == context.outOfFlow.size()) {
        recordGeometry(*block, space.containingHeight, space.fixedHeight);
        block->marginTop = box.margin.top;
        block->marginBottom = box.margin.bottom;
        block->blockResult = result;
    } else if (block) {
        block->flags |= kBoxNeedsLayout;
    }
}

}
