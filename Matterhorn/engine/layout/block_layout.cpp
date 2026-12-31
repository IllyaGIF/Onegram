#include "layout/algorithms.h"
#include "layout/box_model.h"
#include "layout/inline_items.h"
#include "layout/writing_axes.h"
#include "dom/form_control.h"
#include "platform/system_memory.h"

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
    float advance = font ? font->metrics().averageAdvance : em * 0.5f;
    float line = font ? static_cast<float>(font->metrics().lineSpacing) : em * 1.2f;
    if (!(line > 0))
        line = em * 1.2f;
    const LayoutUnit lineHeight = lineHeightOf(box.computed(), static_cast<i32>(line));
    const bool menu = tag == LXB_TAG_SELECT && box.computed().rare().appearance != Keyword::None;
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
        height = lineHeight * static_cast<i32>(rows);
        return;
    }
    if (tag == LXB_TAG_TEXTAREA) {
        width = LayoutUnit::fromFloat(ceilf(advance * controlDimension(element, "cols", 20)));
        height = lineHeight * static_cast<i32>(controlDimension(element, "rows", 2));
        return;
    }
    bool button = type.equalsIgnoringAsciiCase("submit") || type.equalsIgnoringAsciiCase("reset") || type.equalsIgnoringAsciiCase("button");
    if (tag == LXB_TAG_SELECT || button) {
        Vector<char> value;
        dom::formControlValue(element, value);
        if (value.isEmpty() && button && !dom::hasAttribute(element, "value")) {
            const StringView label = dom::buttonLabel(element);
            value.append(label.data(), label.length());
        }
        Vector<u16> text;
        decodeUtf8ToUtf16(reinterpret_cast<const u8*>(value.data()), value.size(), text);
        text::ShapeResult shape;
        context.shaper().shape(text.data(), text.size(), 0, static_cast<u32>(text.size()), context.fontsFor(box.computed()), box.has(kBoxRtl), shape);
        width = LayoutUnit::fromFloat(shape.width / 64.0f + (menu ? em * 1.5f : 0));
        height = menu ? LayoutUnit::fromFloat(line) : lineHeight;
        return;
    }
    const float widest = font ? font->metrics().maximumAdvance : 0;
    width = LayoutUnit::fromFloat(ceilf(ceilf(advance * controlDimension(element, "size", 20)) + (widest > advance ? widest - advance : 0)));
    height = maxUnit(LayoutUnit::fromFloat(line), lineHeight);
}

constexpr i32 kColorSwatchPadding = 4;

LayoutUnit controlBaseline(const ReplacedBox& box, LayoutContext& context)
{
    if (!box.node || !dom::isElement(box.node) || !dom::isFormControl(dom::asElement(box.node)))
        return LayoutUnit::indefinite();
    dom::Element* element = dom::asElement(box.node);
    const u32 tag = dom::tagId(element);
    const StringView type = dom::attribute(element, "type");
    const auto is = [&](StringView name) { return type.equalsIgnoringAsciiCase(name); };
    if (tag == LXB_TAG_INPUT && (is("checkbox") || is("radio") || is("range")))
        return box.height;
    if (tag == LXB_TAG_INPUT && is("color"))
        return box.height - box.border.bottom - box.padding.bottom - LayoutUnit(kColorSwatchPadding);
    if ((tag != LXB_TAG_INPUT && tag != LXB_TAG_SELECT) || is("image"))
        return LayoutUnit::indefinite();
    const text::Font* font = context.primaryFont(box.computed());
    if (!font)
        return LayoutUnit::indefinite();
    const LayoutUnit ascent(font->metrics().roundedAscent), descent(font->metrics().roundedDescent);
    return box.border.top + box.padding.top + LayoutUnit(((box.contentHeight() - ascent - descent) / 2).floor()) + ascent;
}

}

bool fillsWidthByRatio(const Box& box)
{
    if (box.kind != BoxKind::Replaced || !(replacedRatio(box) > 0))
        return false;
    const ReplacedBox& replaced = static_cast<const ReplacedBox&>(box);
    return !replaced.hasIntrinsicWidth && !replaced.hasIntrinsicHeight && !isReplacedImage(replaced)
        && !(box.node && dom::isElement(box.node) && dom::isFormControl(dom::asElement(box.node)));
}

namespace {

void replacedContentSize(ReplacedBox& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit containingHeight, LayoutUnit& width, LayoutUnit& height)
{
    LayoutUnit specifiedWidth;
    LayoutUnit specifiedHeight;
    bool hasWidth = resolveBorderBoxWidth(box, context, containingWidth, specifiedWidth);
    bool hasHeight = resolveBorderBoxHeight(box, containingHeight, specifiedHeight);
    const Length& ownWidth = box.computed().box().width;
    if (!hasWidth && !ownWidth.isAuto() && fillsAvailableSpace(ownWidth))
        hasWidth = resolveUsedWidth(box, context, containingWidth, specifiedWidth);
    LayoutUnit horizontal = borderPaddingWidth(box);
    LayoutUnit vertical = borderPaddingHeight(box);
    if (hasWidth)
        specifiedWidth -= horizontal;
    if (hasHeight)
        specifiedHeight -= vertical;
    const float ratio = replacedRatio(box);
    const bool containsWidth = containsSize(box, true), containsHeight = containsSize(box, false);
    const bool hasNaturalWidth = containsWidth || box.hasIntrinsicWidth;
    const bool hasNaturalHeight = containsHeight || box.hasIntrinsicHeight;
    const LayoutUnit naturalWidth = containsWidth ? containedIntrinsicSize(box, true) : box.intrinsicWidth;
    const LayoutUnit naturalHeight = containsHeight ? containedIntrinsicSize(box, false) : box.intrinsicHeight;
    LayoutUnit defaultWidth = isReplacedImage(box) ? LayoutUnit() : LayoutUnit(300);
    LayoutUnit defaultHeight = isReplacedImage(box) ? LayoutUnit() : LayoutUnit(150);
    if (box.node && dom::isElement(box.node) && dom::isFormControl(dom::asElement(box.node)))
        controlContentSize(box, context, defaultWidth, defaultHeight);
    if (hasWidth && hasHeight) {
        width = specifiedWidth;
        height = specifiedHeight;
    } else if (hasWidth) {
        width = specifiedWidth;
        height = ratio > 0 ? LayoutUnit::fromFloat(width.toFloat() / ratio) : hasNaturalHeight ? naturalHeight : defaultHeight;
    } else if (hasHeight) {
        height = specifiedHeight;
        width = ratio > 0 ? LayoutUnit::fromFloat(height.toFloat() * ratio) : hasNaturalWidth ? naturalWidth : defaultWidth;
    } else if (hasNaturalWidth && hasNaturalHeight) {
        width = naturalWidth;
        height = naturalHeight;
    } else if (hasNaturalWidth) {
        width = naturalWidth;
        height = ratio > 0 ? LayoutUnit::fromFloat(width.toFloat() / ratio) : defaultHeight;
    } else if (hasNaturalHeight) {
        height = naturalHeight;
        width = ratio > 0 ? LayoutUnit::fromFloat(height.toFloat() * ratio) : defaultWidth;
    } else if (ratio > 0 && (!containingWidth.isIndefinite() || (fillsWidthByRatio(box) && !ownWidth.hasPercent()))) {
        width = containingWidth.isIndefinite() ? LayoutUnit() : maxUnit(LayoutUnit(), containingWidth - box.margin.horizontal() - horizontal);
        height = LayoutUnit::fromFloat(width.toFloat() / ratio);
    } else {
        width = defaultWidth;
        height = defaultHeight;
    }
    LayoutUnit clampedWidth = clampBorderBoxWidth(box, context, width + horizontal, containingWidth) - horizontal;
    if (!hasHeight && holdsFieldText(box) && box.computed().rare().fieldSizing == css::Keyword::Content) {
        layoutFieldText(box, context, clampedWidth);
        height = maxUnit(height, box.firstChild->height);
    }
    LayoutUnit clampedHeight = clampBorderBoxHeight(box, height + vertical, containingHeight) - vertical;
    if (ratio > 0 && !hasWidth && !hasHeight) {
        if (clampedWidth != width && clampedHeight == height)
            clampedHeight = clampBorderBoxHeight(box, LayoutUnit::fromFloat(clampedWidth.toFloat() / ratio) + vertical, containingHeight) - vertical;
        else if (clampedHeight != height && clampedWidth == width)
            clampedWidth = clampBorderBoxWidth(box, context, LayoutUnit::fromFloat(clampedHeight.toFloat() * ratio) + horizontal, containingWidth) - horizontal;
        else if ((clampedWidth < width) == (clampedHeight < height) && clampedWidth != width) {
            const float widthForHeight = clampedHeight.toFloat() * ratio;
            const bool followWidth = clampedWidth < width ? clampedWidth.toFloat() <= widthForHeight : clampedWidth.toFloat() >= widthForHeight;
            if (followWidth)
                clampedHeight = clampBorderBoxHeight(box, LayoutUnit::fromFloat(clampedWidth.toFloat() / ratio) + vertical, containingHeight) - vertical;
            else
                clampedWidth = clampBorderBoxWidth(box, context, LayoutUnit::fromFloat(widthForHeight) + horizontal, containingWidth) - horizontal;
        }
    }
    width = clampedWidth;
    height = clampedHeight;
}

void recordReplacedGeometry(ReplacedBox& box, LayoutContext& context)
{
    box.clearPaintRecords();
    box.flags &= ~kBoxNeedsLayout;
    if (!box.firstChild)
        return;
    box.flags &= ~kBoxChildNeedsLayout;
    if (holdsFieldText(box)) {
        layoutFieldText(box, context, box.contentWidth());
        return;
    }
    for (Box* child = box.firstChild; child; child = child->next)
        queueOutOfFlow(*child, context);
    layoutOutOfFlowDescendants(box, context);
}

void layoutReplaced(ReplacedBox& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit containingHeight)
{
    LayoutUnit width;
    LayoutUnit height;
    replacedContentSize(box, context, containingWidth, containingHeight, width, height);
    box.width = width + borderPaddingWidth(box);
    box.height = height + borderPaddingHeight(box);
    box.baseline = controlBaseline(box, context);
    recordReplacedGeometry(box, context);
}

Box* frameParent(Box* box)
{
    Box* parent = box->parent;
    while (parent && parent->kind == BoxKind::Inline)
        parent = parent->parent;
    return parent;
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

bool childDependsOnParentHeight(const Box& child)
{
    if (child.isOutOfFlow() || child.kind == BoxKind::Text || child.kind == BoxKind::LineBreak)
        return false;
    if (child.kind == BoxKind::Inline || child.kind == BoxKind::Replaced || aspectRatioOf(child) > 0)
        return true;
    const ComputedStyle& style = child.computed();
    const style::StyleSurroundData& surround = style.surround();
    return surround.top.hasPercent() || surround.bottom.hasPercent() || style.layout().flexBasis.hasPercent()
        || (!style.box().height.isAuto() && style.box().height.isKeyword()) || dependsOnContainingHeight(child);
}

}

bool contentFollowsKnownHeight(const Box& box)
{
    const style::StyleLayoutData& layout = box.computed().layout();
    if (box.kind == BoxKind::Grid)
        return layout.rowGap.hasPercent() || layout.gridTemplateRows.get() || layout.gridAutoRows.get();
    if (box.kind != BoxKind::Flex && box.kind != BoxKind::Block && box.kind != BoxKind::Inline)
        return false;
    const bool flex = box.kind == BoxKind::Flex;
    if (flex && layout.rowGap.hasPercent())
        return true;
    for (const Box* child = box.firstChild; child; child = child->next) {
        if (child->isOutOfFlow() || child->kind == BoxKind::Text || child->kind == BoxKind::LineBreak)
            continue;
        const style::StyleBoxData& sizes = child->computed().box();
        const style::StyleSurroundData& surround = child->computed().surround();
        if (sizes.height.hasPercent() || sizes.minHeight.hasPercent() || sizes.maxHeight.hasPercent() || surround.top.hasPercent()
            || surround.bottom.hasPercent() || (flex && childDependsOnParentHeight(*child)))
            return true;
        const bool passesHeight = child->kind == BoxKind::Inline || passesPercentageHeight(*child)
            || percentageBasisHeight(*child, LayoutUnit::indefinite(), LayoutUnit()).isIndefinite();
        if (passesHeight && contentFollowsKnownHeight(*child))
            return true;
    }
    return false;
}

namespace {

bool keepsLayoutAtNaturalHeight(const FlowBox& box)
{
    const ComputedStyle& style = box.computed();
    if ((box.kind != BoxKind::Flex && box.kind != BoxKind::Grid && !(box.kind == BoxKind::Block && box.has(kBoxFormattingRoot)))
        || style.text().writingMode != Keyword::HorizontalTb || style.layout().rowGap.hasPercent() || aspectRatioOf(box) > 0)
        return false;
    if (box.kind == BoxKind::Grid)
        return gridKeepsNaturalRows(style.layout());
    for (const Box* child = box.firstChild; child; child = child->next) {
        if (childDependsOnParentHeight(*child))
            return false;
        if (!child->isOutOfFlow() && child->kind != BoxKind::Text && child->kind != BoxKind::LineBreak
            && percentageBasisHeight(*child, LayoutUnit::indefinite(), LayoutUnit()).isIndefinite() && contentFollowsKnownHeight(*child))
            return false;
    }
    return true;
}

bool reuseGeometry(FlowBox& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    const bool fixesNaturalHeight = box.fixedHeight.isIndefinite() && fixedHeight == box.measuredHeight;
    if (context.measuredContent == &box || box.has(kBoxNeedsLayout | kBoxChildNeedsLayout)
        || box.width != box.measuredWidth || (fixedHeight != box.fixedHeight && !(fixesNaturalHeight && keepsLayoutAtNaturalHeight(box)))
        || box.padding.left != box.measuredPadding.left || box.padding.right != box.measuredPadding.right
        || box.padding.top != box.measuredPadding.top || box.padding.bottom != box.measuredPadding.bottom
        || (containingHeight != box.containingHeight && (dependsOnContainingHeight(box)
            || (!fixedHeight.isIndefinite() && percentageBasisHeight(box, containingHeight, fixedHeight) != percentageBasisHeight(box, box.containingHeight, fixedHeight)))))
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

}

static Alignment selfAlignmentInFlow(const Box& box)
{
    Alignment result = alignmentOf(box.computed().layout().justifySelf, Keyword::Auto);
    if (result.position == Keyword::Auto && box.parent)
        result = alignmentOf(box.parent->computed().layout().justifyItems, Keyword::Normal);
    if (result.position == Keyword::Auto || result.position == Keyword::Legacy)
        result.position = Keyword::Normal;
    return result;
}

bool shrinksInFlow(const Box& box)
{
    if (box.kind == BoxKind::Table || box.has(kBoxButton))
        return true;
    const Keyword position = selfAlignmentInFlow(box).position;
    return position != Keyword::Normal && position != Keyword::Stretch && !box.has(kBoxAnonymous);
}

void alignInFlow(Box& box, const Box& container, LayoutUnit left, LayoutUnit available)
{
    box.margin.left = autoMarginsWidth(box, available);
    box.x = left + box.margin.left;
    const style::StyleSurroundData& surround = box.computed().surround();
    if (surround.marginLeft.isAuto() || surround.marginRight.isAuto())
        return;
    LayoutUnit free = available - box.marginBoxWidth();
    const Alignment self = box.has(kBoxAnonymous) ? Alignment { Keyword::Normal, false, false } : selfAlignmentInFlow(box);
    if (self.position != Keyword::Normal) {
        const bool rtl = container.computed().rightToLeft();
        if (self.safe && free < LayoutUnit()) {
            box.x += rtl ? free : LayoutUnit();
            return;
        }
        bool atRight = rtl;
        if (self.position == Keyword::Center) {
            box.x += free / 2;
            return;
        }
        if (self.position == Keyword::Left || self.position == Keyword::Right)
            atRight = self.position == Keyword::Right;
        else if (self.position == Keyword::SelfStart || self.position == Keyword::SelfEnd)
            atRight = box.computed().rightToLeft() != (self.position == Keyword::SelfEnd);
        else if (self.position == Keyword::End || self.position == Keyword::FlexEnd)
            atRight = !rtl;
        if (atRight)
            box.x += free;
        return;
    }
    const Keyword align = container.computed().text().textAlign;
    if (align == Keyword::WebkitCenter)
        box.x += maxUnit(LayoutUnit(), free) / 2;
    else if (align == Keyword::WebkitRight)
        box.x += maxUnit(LayoutUnit(), free);
    else if (align != Keyword::WebkitLeft && container.computed().rightToLeft())
        box.x += free;
}

bool clearsLeft(Keyword clear, bool rtl)
{
    return clear == Keyword::Left || clear == Keyword::Both || (clear == Keyword::InlineStart && !rtl) || (clear == Keyword::InlineEnd && rtl);
}

bool clearsRight(Keyword clear, bool rtl)
{
    return clear == Keyword::Right || clear == Keyword::Both || (clear == Keyword::InlineStart && rtl) || (clear == Keyword::InlineEnd && !rtl);
}

namespace {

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

struct StaticAxis {
    LayoutUnit start;
    LayoutUnit size;
    StaticEdge edge;
    bool safe;
    bool reverse;

    LayoutUnit point() const { return edge == StaticEdge::Start ? start : edge == StaticEdge::Center ? start + size / 2 : start + size; }
    LayoutUnit offset(LayoutUnit outerSize, LayoutUnit origin, LayoutUnit containingSize) const
    {
        const auto place = [&](StaticEdge used) {
            return origin + (used == StaticEdge::Start ? start : used == StaticEdge::Center ? start + (size - outerSize) / 2 : start + size - outerSize);
        };
        const LayoutUnit result = place(edge);
        const bool overflows = outerSize > size && (result < LayoutUnit() || result + outerSize > containingSize);
        return safe && overflows ? place(reverse ? StaticEdge::End : StaticEdge::Start) : result;
    }
};

struct StaticPosition {
    StaticAxis x;
    StaticAxis y;
};

StaticPosition staticPosition(const Box& box, const LayoutContext& context)
{
    const Box& parent = *box.parent;
    const WritingAxes axes(parent.computed());
    const bool reverseX = axes.xReverse(), reverseY = axes.yReverse();
    if (parent.kind != BoxKind::Flex && parent.kind != BoxKind::Grid) {
        return { { box.staticX, LayoutUnit(), reverseX ? StaticEdge::End : StaticEdge::Start, false, reverseX },
            { box.staticY, LayoutUnit(), reverseY ? StaticEdge::End : StaticEdge::Start, false, reverseY } };
    }
    LayoutRect area { parent.border.left + parent.padding.left, parent.border.top + parent.padding.top, parent.contentWidth(), parent.contentHeight() };
    if (const auto* gridArea = context.gridContainingBlocks.find(const_cast<Box*>(&box)))
        area = *gridArea;
    const StaticAlignment align = parent.kind == BoxKind::Flex ? flexStaticAlignment(parent, box) : gridStaticAlignment(parent, box);
    return { { area.x, area.width, align.x, align.safeX, reverseX }, { area.y, area.height, align.y, align.safeY, reverseY } };
}

LayoutUnit staticSpace(StaticEdge edge, LayoutUnit point, LayoutUnit size)
{
    if (edge == StaticEdge::Center)
        return minUnit(point, size - point) * 2;
    return edge == StaticEdge::Start ? size - point : point;
}

bool alignsWithinInsets(const style::TreeRef& self)
{
    const Keyword position = alignmentOf(self, Keyword::Auto).position;
    return position != Keyword::Auto && position != Keyword::Normal && position != Keyword::Stretch;
}

LayoutUnit insetOffset(StaticEdge edge, bool safe, bool scrollable, bool reversed, LayoutUnit outerSize, LayoutUnit start, LayoutUnit end, LayoutUnit containingSize)
{
    const LayoutUnit zero;
    const LayoutUnit free = containingSize - start - end - outerSize;
    const LayoutUnit offset = edge == StaticEdge::Start ? zero : edge == StaticEdge::Center ? free / 2 : free;
    if (free >= zero)
        return offset;
    if (safe)
        return zero;
    const LayoutUnit latest = containingSize - start - outerSize;
    if (scrollable)
        return reversed ? minUnit(offset, maxUnit(latest, free)) : maxUnit(offset, minUnit(-start, zero));
    return maxUnit(minUnit(offset, latest), minUnit(-start, zero));
}

void layoutOutOfFlow(Box& box, Box& container, LayoutContext& context)
{
    const bool isInline = container.kind == BoxKind::Inline;
    Box& block = isInline ? *frameParent(&container) : container;
    LayoutRect area { block.border.left, block.border.top,
        block.kind == BoxKind::Viewport ? context.viewportWidth() : block.width - block.border.horizontal(),
        block.kind == BoxKind::Viewport ? context.viewportHeight() + (box.has(kBoxFixed) ? context.revealedHeight() : LayoutUnit()) : block.height - block.border.vertical() };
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
    const StaticPosition natural = staticPosition(box, context);
    bool leftAuto = isAutoSize(surround.left);
    bool rightAuto = isAutoSize(surround.right);
    bool topAuto = isAutoSize(surround.top);
    bool bottomAuto = isAutoSize(surround.bottom);
    LayoutUnit left = leftAuto ? LayoutUnit() : resolveLength(surround.left, cbWidth);
    LayoutUnit right = rightAuto ? LayoutUnit() : resolveLength(surround.right, cbWidth);
    LayoutUnit top = topAuto ? LayoutUnit() : resolveLength(surround.top, cbHeight);
    LayoutUnit bottom = bottomAuto ? LayoutUnit() : resolveLength(surround.bottom, cbHeight);
    bool rtl = container.computed().rightToLeft();
    const bool staticHorizontally = leftAuto && rightAuto;
    const auto& sizes = box.computed().box();
    const auto& ownLayout = box.computed().layout();
    const bool verticalContainer = WritingAxes(container.computed()).vertical;
    const bool alignsHorizontally = !leftAuto && !rightAuto && alignsWithinInsets(verticalContainer ? ownLayout.alignSelf : ownLayout.justifySelf);
    const bool alignsVertically = !topAuto && !bottomAuto && alignsWithinInsets(verticalContainer ? ownLayout.justifySelf : ownLayout.alignSelf);
    const bool scrollable = isScrollContainer(container);
    const ScrollDirections directions = scrollDirections(container);
    const StaticAlignment alignment = alignsHorizontally || alignsVertically ? gridStaticAlignment(container, box) : StaticAlignment {};
    LayoutUnit width;
    bool hasWidth = resolveUsedWidth(box, context, cbWidth, width);
    if (box.kind == BoxKind::Replaced) {
        layoutReplaced(*asReplaced(&box), context, cbWidth, cbHeight);
        width = box.width;
        hasWidth = true;
    }
    if (!hasWidth && ratioUsedWidth(box, context, cbHeight, width)) {
        width = clampBorderBoxWidth(box, context, width, cbWidth);
        hasWidth = true;
    }
    bool widthFollowsHeight = false;
    if (!hasWidth && (leftAuto || rightAuto) && !topAuto && !bottomAuto && box.computed().box().width.isAuto() && box.computed().box().height.isAuto()) {
        const LayoutUnit stretched = clampBorderBoxHeight(box, cbHeight - top - bottom - box.margin.vertical(), cbHeight);
        widthFollowsHeight = ratioWidth(box, stretched, width);
        if (widthFollowsHeight) {
            width = clampBorderBoxWidth(box, context, width, cbWidth);
            hasWidth = true;
        }
    }
    if (!hasWidth) {
        if (!leftAuto && !rightAuto && box.kind != BoxKind::Table && !alignsHorizontally)
            width = clampBorderBoxWidth(box, context, cbWidth - left - right - box.margin.horizontal(), cbWidth);
        else
            width = shrinkToFit(box, context, staticHorizontally ? staticSpace(natural.x.edge, frameX + natural.x.point() - originX, cbWidth) : cbWidth - (leftAuto ? LayoutUnit() : left) - (rightAuto ? LayoutUnit() : right));
    }
    const bool marginLeftAuto = surround.marginLeft.isAuto();
    const bool marginRightAuto = surround.marginRight.isAuto();
    if (alignsHorizontally && !marginLeftAuto && !marginRightAuto) {
        left += insetOffset(alignment.x, alignment.safeX, scrollable, directions.fromRight, width + box.margin.horizontal(), left, right, cbWidth);
    } else if (!leftAuto && !rightAuto) {
        const LayoutUnit room = maxUnit(LayoutUnit(), cbWidth - left - right);
        if (rtl)
            left = cbWidth - right - room;
        LayoutUnit free = room - width - box.margin.horizontal();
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
        } else if (rtl) {
            left += free;
        }
    }
    if (staticHorizontally) {
        left = natural.x.offset(width + box.margin.horizontal(), frameX - originX, cbWidth);
    } else if (leftAuto)
        left = cbWidth - right - width - box.margin.horizontal();
    box.width = width;
    LayoutUnit height;
    bool hasHeight = resolveBorderBoxHeight(box, cbHeight, height);
    const bool contentHeight = box.kind != BoxKind::Replaced
        && (box.kind == BoxKind::Table || alignsVertically || !fillsAvailableSpace(sizes.height));
    LayoutUnit proportional;
    const bool heightFollowsWidth = !widthFollowsHeight && ratioHeight(box, width, cbHeight, proportional);
    if (heightFollowsWidth)
        hasHeight = false;
    if (!hasHeight && !heightFollowsWidth && !contentHeight && !topAuto && !bottomAuto && box.kind != BoxKind::Replaced) {
        height = clampBorderBoxHeight(box, cbHeight - top - bottom - box.margin.vertical(), cbHeight);
        hasHeight = true;
    }
    if (box.kind != BoxKind::Replaced)
        layoutRootContents(box, context, cbHeight, hasHeight ? height : LayoutUnit::indefinite());
    if (topAuto && bottomAuto) {
        topAuto = false;
        top = natural.y.offset(box.height + box.margin.vertical(), frameY - originY, cbHeight);
    }
    const bool marginTopAuto = surround.marginTop.isAuto();
    const bool marginBottomAuto = surround.marginBottom.isAuto();
    if (alignsVertically && !marginTopAuto && !marginBottomAuto) {
        top += insetOffset(alignment.y, alignment.safeY, scrollable, directions.fromBottom, box.height + box.margin.vertical(), top, bottom, cbHeight);
    } else if (!topAuto && !bottomAuto) {
        LayoutUnit free = maxUnit(LayoutUnit(), cbHeight - top - bottom) - box.height - box.margin.vertical();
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
    if (data.minWidth.isAuto() && !isScrollContainer(box))
        width = maxUnit(width, contentIntrinsicSizes(box, context).minimum);
    return true;
}

bool resolveUsedWidth(Box& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit& width)
{
    if (resolveBorderBoxWidth(box, context, containingWidth, width))
        return true;
    const Length& specified = box.computed().box().width;
    if (ratioUsedWidth(box, context, LayoutUnit::indefinite(), width)) {
        width = clampBorderBoxWidth(box, context, width, containingWidth);
        return true;
    }
    if (!specified.isKeyword() || specified.isAuto() || (box.kind == BoxKind::Replaced && !fillsAvailableSpace(specified)))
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
    width = clampBorderBoxWidth(box, context, width, containingWidth);
    return true;
}

void relativeOffset(const Box& box, LayoutUnit containingWidth, LayoutUnit containingHeight, LayoutUnit& x, LayoutUnit& y)
{
    x = y = LayoutUnit();
    if (!box.has(kBoxRelative))
        return;
    const style::StyleSurroundData& surround = box.computed().surround();
    const Box* container = box.parent;
    while (container && container->kind == BoxKind::Inline)
        container = container->parent;
    const bool rightWins = container && container->has(kBoxRtl) && !isAutoSize(surround.right);
    if (!isAutoSize(surround.left) && !rightWins)
        x = resolveLength(surround.left, containingWidth);
    else if (!isAutoSize(surround.right))
        x = -resolveLength(surround.right, containingWidth);
    if (!isAutoSize(surround.top) && !(surround.top.hasPercent() && containingHeight.isIndefinite()))
        y = resolveLength(surround.top, containingHeight);
    else if (!isAutoSize(surround.bottom) && !(surround.bottom.hasPercent() && containingHeight.isIndefinite()))
        y = -resolveLength(surround.bottom, containingHeight);
}

bool inlineRelativeOffset(const Box& box, const Box& block, LayoutUnit containingWidth, LayoutUnit containingHeight, LayoutUnit& x, LayoutUnit& y)
{
    x = y = LayoutUnit();
    bool relative = false;
    for (const Box* current = &box; current && current != &block; current = current->parent) {
        if (!current->has(kBoxRelative) || current->isFloating())
            continue;
        LayoutUnit offsetX, offsetY;
        relativeOffset(*current, containingWidth, containingHeight, offsetX, offsetY);
        x += offsetX;
        y += offsetY;
        relative = true;
    }
    return relative;
}

void shiftContents(Box& box, LayoutUnit offset)
{
    if (box.childrenInline()) {
        if (InlineContent* content = asBlock(&box)->inlineContent) {
            for (FragmentItem& fragment : content->fragments)
                fragment.y += offset;
            for (FragmentItem& ellipsis : content->ellipses)
                ellipsis.y += offset;
            for (InlineItem& item : content->items) {
                if ((item.type == InlineItemType::Atomic || item.type == InlineItemType::Floating || item.type == InlineItemType::OutOfFlow
                    || item.type == InlineItemType::BlockInInline) && item.box->parent != &box) {
                    item.box->y += offset;
                    item.box->staticY += offset;
                }
            }
        }
    }
    for (Box* child = box.firstChild; child; child = child->next) {
        child->y += offset;
        child->staticY += offset;
    }
}

bool fillsQuirksViewport(const Box& box)
{
    if (!box.parent || (box.parent->kind != BoxKind::Viewport && (!box.parent->parent || box.parent->parent->kind != BoxKind::Viewport)))
        return false;
    if (!box.node || !box.isInFlow() || !box.computed().box().height.isAuto() || !dom::isElement(box.node)
        || !dom::isHtml(dom::asElement(box.node)) || !inQuirksMode(box))
        return false;
    const u32 tag = dom::tagId(dom::asElement(box.node));
    if (box.parent->kind == BoxKind::Viewport)
        return tag == LXB_TAG_HTML;
    return tag == LXB_TAG_BODY && box.parent->node;
}

LayoutUnit viewportFill(const Box& box, const LayoutContext& context)
{
    if (!fillsQuirksViewport(box))
        return LayoutUnit();
    const LayoutUnit outer = box.parent->kind != BoxKind::Viewport ? box.parent->margin.vertical() + borderPaddingHeight(*box.parent) : LayoutUnit();
    return maxUnit(LayoutUnit(), context.viewportHeight() - outer - box.margin.vertical());
}

static bool isHtmlBox(const Box& box, u32 tag)
{
    return box.node && dom::isElement(box.node) && !box.has(kBoxGenerated | kBoxAnonymous) && dom::isHtml(dom::asElement(box.node))
        && dom::tagId(dom::asElement(box.node)) == tag;
}

Box* renderedLegend(const Box& box)
{
    if (!box.has(kBoxFieldset))
        return nullptr;
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->isInFlow() && isHtmlBox(*child, LXB_TAG_LEGEND))
            return child;
    }
    return nullptr;
}

static LayoutUnit layoutLegend(Box& legend, const Box& fieldset, LayoutContext& context, LayoutUnit left, LayoutUnit available)
{
    resolveBorderAndPadding(legend, available);
    resolveMargins(legend, available);
    LayoutUnit width;
    if (legend.kind == BoxKind::Replaced)
        layoutFormattingRoot(legend, context, available, LayoutUnit::indefinite(), true);
    else {
        if (!resolveUsedWidth(legend, context, available, width))
            width = shrinkToFit(legend, context, available);
        legend.width = width;
        layoutRootContents(legend, context, LayoutUnit::indefinite(), LayoutUnit::indefinite());
    }
    const auto& surround = legend.computed().surround();
    legend.margin.left = autoMarginsWidth(legend, available);
    legend.x = left + legend.margin.left;
    if (!surround.marginLeft.isAuto() && !surround.marginRight.isAuto()) {
        const LayoutUnit free = available - legend.marginBoxWidth();
        const Keyword align = legend.computed().text().textAlign;
        const bool rtl = fieldset.computed().rightToLeft();
        if (align == Keyword::Center || align == Keyword::WebkitCenter)
            legend.x += free / 2;
        else if (align == Keyword::Right || align == Keyword::WebkitRight || (align == Keyword::End && !rtl)
            || (rtl && align != Keyword::Left && align != Keyword::WebkitLeft && align != Keyword::End))
            legend.x += free;
    }
    legend.y = maxUnit(LayoutUnit(), (fieldset.border.top - legend.height) / 2);
    legend.baseline = firstLineBaseline(legend);
    return maxUnit(LayoutUnit(), legend.height + legend.margin.bottom - fieldset.border.top);
}

void applyRelativeOffset(Box& box, LayoutUnit containingWidth, LayoutUnit containingHeight)
{
    LayoutUnit x, y;
    relativeOffset(box, containingWidth, containingHeight, x, y);
    box.x += x;
    box.y += y;
}

static LayoutUnit definiteContainingHeight(const Box& box, const LayoutContext& context)
{
    const Box* container = box.parent;
    while (container && (container->kind == BoxKind::Inline || (container->has(kBoxAnonymous) && container->kind == BoxKind::Block)))
        container = container->parent;
    if (!container || box.isOutOfFlow())
        return LayoutUnit::indefinite();
    if (container->kind == BoxKind::Viewport)
        return context.viewportHeight();
    const Length& specified = container->computed().box().height;
    LayoutUnit height;
    const LayoutUnit outer = specified.hasPercent() ? definiteContainingHeight(*container, context) : LayoutUnit::indefinite();
    if (!isDefiniteHeight(specified, outer) || !resolveBorderBoxHeight(*container, outer, height))
        return LayoutUnit::indefinite();
    return maxUnit(LayoutUnit(), height - borderPaddingHeight(*container));
}

static bool heightFollowsContainer(const Box& box)
{
    const auto& sizes = box.computed().box();
    return sizes.height.hasPercent() || sizes.minHeight.hasPercent() || sizes.maxHeight.hasPercent();
}

static LayoutUnit percentageContainingHeight(const Box& box, const LayoutContext& context)
{
    return heightFollowsContainer(box) ? definiteContainingHeight(box, context) : LayoutUnit::indefinite();
}

LayoutUnit shrinkToFit(Box& box, LayoutContext& context, LayoutUnit available)
{
    if (fillsWidthByRatio(box) && !available.isIndefinite()) {
        LayoutUnit width, height;
        replacedContentSize(*asReplaced(&box), context, available, percentageContainingHeight(box, context), width, height);
        return width + borderPaddingWidth(box);
    }
    IntrinsicSizes sizes = intrinsicSizes(box, context);
    LayoutUnit space = maxUnit(LayoutUnit(), available - box.margin.horizontal());
    LayoutUnit width = minUnit(maxUnit(sizes.minimum, space), sizes.maximum);
    return clampBorderBoxWidth(box, context, width, available);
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
    const bool compressible = useSpecified && box.kind == BoxKind::Replaced && box.computed().box().maxWidth.hasPercent() && !WritingAxes(box.computed()).vertical;
    if (useSpecified && !isAutoSize(width) && !width.hasPercent()) {
        fixed = specifiedToBorderBox(box, resolveLength(width, LayoutUnit()), true);
        result = { compressible ? edges : fixed, fixed };
    } else if (useSpecified && ratioUsedWidth(box, context, LayoutUnit::indefinite(), fixed)) {
        result = { fixed, fixed };
    } else if (containsSize(box, true) && !sizesFromTracks(box, true)) {
        fixed = containedIntrinsicSize(box, true) + edges;
        result = { fixed, fixed };
    } else if (box.kind == BoxKind::Replaced) {
        LayoutUnit contentWidth;
        LayoutUnit contentHeight;
        replacedContentSize(*asReplaced(&box), context, LayoutUnit::indefinite(), percentageContainingHeight(box, context), contentWidth, contentHeight);
        result = { contentWidth + edges, contentWidth + edges };
        const bool control = box.node && dom::isElement(box.node) && dom::isFormControl(dom::asElement(box.node));
        if (compressible || (width.hasPercent() && (useSpecified || control)))
            result.minimum = edges;
    } else if (useSpecified) {
        result = contentIntrinsicSizes(box, context);
        if (width.isKeyword(Keyword::MinContent) || width.isKeyword(Keyword::WebkitMinContent))
            result.maximum = result.minimum;
        else if (width.isKeyword(Keyword::MaxContent) || width.isKeyword(Keyword::WebkitMaxContent))
            result.minimum = result.maximum;
    } else if (box.kind == BoxKind::Table) {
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
        bool changedEdges = false;
        if (vertical)
            box.invalidateGeometry();
        if (vertical) {
            const auto oldWidth = box.width, oldHeight = box.height;
            LayoutUnit height;
            if (!resolveBorderBoxHeight(box, context.viewportHeight(), height))
                height = inlineIntrinsicSizes(*asBlock(&box), context, changedEdges).maximum + borderPaddingHeight(box);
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
            result = inlineIntrinsicSizes(*asBlock(&box), context, changedEdges);
            if (changedEdges)
                box.invalidateGeometry();
        }
        result.minimum += edges;
        result.maximum += edges;
    } else {
        LayoutUnit floats;
        for (Box* child = box.firstChild; child; child = child->next) {
            if (child->isOutOfFlow() || child->has(kBoxOutsideMarker) || (child->has(kBoxColumnSpan) && spannedColumns(*child)))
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
                const bool besideFloats = child->has(kBoxFormattingRoot) || child->kind != BoxKind::Block;
                result.maximum = maxUnit(result.maximum, (besideFloats ? floats : LayoutUnit()) + sizes.maximum + margins);
                floats = LayoutUnit();
            }
        }
        result.minimum += edges;
        result.maximum += edges;
    }
    if (!useSpecified && box.has(kBoxMultiColumn) && !containsSize(box, true)) {
        IntrinsicSizes spanning {};
        includeSpanningSizes(box, context, spanning);
        const auto& layout = box.computed().layout();
        const i32 count = layout.columnCount > 0 ? layout.columnCount : 1;
        const LayoutUnit gaps = columnGapOf(box.computed(), LayoutUnit()) * (count - 1);
        IntrinsicSizes column { result.minimum - edges, result.maximum - edges };
        if (!layout.columnWidth.isAuto()) {
            const LayoutUnit wanted = resolveLength(layout.columnWidth, LayoutUnit());
            column = { maxUnit(column.minimum, wanted), maxUnit(column.maximum, wanted) };
            result.minimum = column.minimum + edges;
        } else {
            result.minimum = column.minimum * count + gaps + edges;
        }
        result.maximum = maxUnit(column.maximum * count + gaps, spanning.maximum) + edges;
        result.minimum = maxUnit(result.minimum, spanning.minimum + edges);
    }
    if (useSpecified) {
        result.minimum = clampBorderBoxWidth(box, context, result.minimum, LayoutUnit::indefinite(), LayoutUnit());
        result.maximum = clampBorderBoxWidth(box, context, result.maximum, LayoutUnit::indefinite());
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
    if (box.contentIntrinsicPass == context.pass)
        return { box.contentMinimum, box.contentMaximum };
    IntrinsicSizes result = computeIntrinsic(box, context, false);
    box.contentMinimum = result.minimum;
    box.contentMaximum = result.maximum;
    box.contentIntrinsicPass = context.pass;
    return result;
}

LayoutUnit positionInFlow(const Box& child)
{
    LayoutUnit x, y;
    relativeOffset(child, LayoutUnit(), LayoutUnit::indefinite(), x, y);
    return child.y - y;
}

LayoutUnit firstLineBaseline(Box& box)
{
    if (hasBlockContainerStorage(box.kind) && box.childrenInline()) {
        InlineContent* content = asBlock(&box)->inlineContent;
        if (!content || content->vertical)
            return LayoutUnit::indefinite();
        for (const FragmentItem& fragment : content->fragments) {
            if (fragment.type != FragmentType::Line || fragment.height <= LayoutUnit())
                continue;
            if (!fragment.box)
                return fragment.y + fragment.baseline;
            const LayoutUnit baseline = firstLineBaseline(*fragment.box);
            if (!baseline.isIndefinite())
                return fragment.y + baseline;
        }
        return LayoutUnit::indefinite();
    }
    if (box.kind == BoxKind::Replaced)
        return box.baseline;
    if (box.kind == BoxKind::Flex || box.kind == BoxKind::Grid) {
        Box* first = nullptr;
        for (Box* child = box.firstChild; child; child = child->next) {
            if (!child->isOutOfFlow() && (!first || child->computed().layout().order < first->computed().layout().order))
                first = child;
        }
        if (!first)
            return LayoutUnit::indefinite();
        LayoutUnit baseline = firstLineBaseline(*first);
        return positionInFlow(*first) + (baseline.isIndefinite() ? first->height : baseline);
    }
    const Box* legend = renderedLegend(box);
    for (Box* child = box.firstChild; child; child = child->next) {
        if (!child->isInFlow() || child->has(kBoxOutsideMarker) || child == legend)
            continue;
        LayoutUnit baseline = firstLineBaseline(*child);
        if (!baseline.isIndefinite())
            return positionInFlow(*child) + baseline;
    }
    return LayoutUnit::indefinite();
}

static LayoutUnit clampedLineBaseline(const Box& box, u32& remaining)
{
    LayoutUnit baseline = LayoutUnit::indefinite();
    const auto visit = [&](const Box& child) {
        const LayoutUnit inner = clampedLineBaseline(child, remaining);
        if (!inner.isIndefinite())
            baseline = child.y + inner;
    };
    if (!hasBlockContainerStorage(box.kind) || !box.childrenInline()) {
        for (const Box* child = box.firstChild; child && remaining && box.kind == BoxKind::Block; child = child->next) {
            if (child->isInFlow() && !child->has(kBoxOutsideMarker | kBoxFormattingRoot))
                visit(*child);
        }
        return baseline;
    }
    const InlineContent* content = asBlock(&box)->inlineContent;
    if (!content || content->vertical)
        return baseline;
    usize next = 0;
    const auto visitBlocksAbove = [&](LayoutUnit limit) {
        for (; next < content->items.size() && remaining; ++next) {
            const InlineItem& item = content->items[next];
            if (item.type != InlineItemType::BlockInInline)
                continue;
            if (item.box->y >= limit)
                return;
            if (!item.box->has(kBoxFormattingRoot))
                visit(*item.box);
        }
    };
    for (const FragmentItem& fragment : content->fragments) {
        if (fragment.type != FragmentType::Line || fragment.height <= LayoutUnit())
            continue;
        visitBlocksAbove(fragment.y + fragment.height);
        if (!remaining)
            return baseline;
        baseline = fragment.y + fragment.baseline;
        --remaining;
    }
    visitBlocksAbove(LayoutUnit::max());
    return baseline;
}

LayoutUnit lastLineBaseline(Box& box)
{
    if (u32 lines = box.kind == BoxKind::Block && !box.has(kBoxAnonymous) ? lineClampOf(box.computed()) : 0)
        return clampedLineBaseline(box, lines);
    if (hasBlockContainerStorage(box.kind) && box.childrenInline()) {
        InlineContent* content = asBlock(&box)->inlineContent;
        if (!content || content->vertical)
            return LayoutUnit::indefinite();
        for (usize index = content->fragments.size(); index > 0; --index) {
            const FragmentItem& fragment = content->fragments[index - 1];
            if (fragment.type != FragmentType::Line || fragment.height <= LayoutUnit())
                continue;
            if (!fragment.box)
                return fragment.y + fragment.baseline;
            const LayoutUnit baseline = lastLineBaseline(*fragment.box);
            if (!baseline.isIndefinite())
                return fragment.y + baseline;
        }
        return LayoutUnit::indefinite();
    }
    if (box.kind == BoxKind::Replaced)
        return box.baseline;
    const Box* legend = renderedLegend(box);
    for (Box* child = box.lastChild; child; child = child->previous) {
        if (!child->isInFlow() || child->has(kBoxOutsideMarker) || child == legend)
            continue;
        if (child->kind == BoxKind::Block && isScrollContainer(*child))
            return positionInFlow(*child) + child->height + child->margin.bottom;
        LayoutUnit baseline = lastLineBaseline(*child);
        if (!baseline.isIndefinite())
            return positionInFlow(*child) + baseline;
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

void layoutFieldText(ReplacedBox& box, LayoutContext& context, LayoutUnit width)
{
    Box& lines = *box.firstChild;
    lines.width = maxUnit(LayoutUnit(), width);
    lines.x = box.border.left + box.padding.left;
    lines.y = box.border.top + box.padding.top;
    layoutRootContents(lines, context, LayoutUnit::indefinite(), LayoutUnit::indefinite());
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
            width = clampBorderBoxWidth(box, context, availableWidth - box.margin.horizontal(), availableWidth);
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
            const float ratio = replacedRatio(box);
            if (ratio > 0 && box.computed().box().height.isAuto()) {
                box.height = clampBorderBoxHeight(box, LayoutUnit::fromFloat(maxUnit(LayoutUnit(), width - borderPaddingWidth(box)).toFloat() / ratio) + borderPaddingHeight(box), containingHeight);
            } else {
                replacedContentSize(*asReplaced(&box), context, width, containingHeight, intrinsicWidth, intrinsicHeight);
                box.height = intrinsicHeight + borderPaddingHeight(box);
            }
        }
        box.baseline = controlBaseline(*asReplaced(&box), context);
        recordReplacedGeometry(*asReplaced(&box), context);
        return;
    }
    layoutRootContents(box, context, containingHeight, fixedHeight);
}

bool passesPercentageHeight(const Box& box)
{
    return box.has(kBoxAnonymous) || (box.kind == BoxKind::Block && !box.isOutOfFlow() && box.computed().box().height.isAuto() && inQuirksMode(box));
}

static LayoutUnit percentageHeightThrough(const Box& box, LayoutUnit height)
{
    if (!fillsQuirksViewport(box))
        return height;
    return maxUnit(LayoutUnit(), height - box.margin.vertical() - borderPaddingHeight(box));
}

bool dependsOnContainingHeight(const Box& box)
{
    if (!box.has(kBoxAnonymous) && passesPercentageHeight(box))
        return true;
    const style::StyleBoxData& data = box.computed().box();
    if (data.height.hasPercent() || data.minHeight.hasPercent() || data.maxHeight.hasPercent() || !box.supportsPaintRecords())
        return true;
    if (box.kind != BoxKind::Block || !box.childrenInline())
        return false;
    const InlineContent* content = static_cast<const BlockBox&>(box).inlineContent;
    if (!content || !content->itemsValid || content->vertical)
        return true;
    for (const InlineItem& item : content->items) {
        if (item.type != InlineItemType::Atomic && item.type != InlineItemType::Floating && item.type != InlineItemType::BlockInInline)
            continue;
        const style::StyleSurroundData& surround = item.box->computed().surround();
        if (surround.top.hasPercent() || surround.bottom.hasPercent() || dependsOnContainingHeight(*item.box))
            return true;
    }
    return false;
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
    const bool button = box.has(kBoxButton);
    LayoutUnit baseline = isScrollContainer(box) && !button ? LayoutUnit::indefinite() : lastLineBaseline(box);
    if (box.kind == BoxKind::Flex || box.kind == BoxKind::Grid || box.kind == BoxKind::Table)
        baseline = firstLineBaseline(box);
    if (button && baseline.isIndefinite())
        baseline = box.height - box.border.bottom - box.padding.bottom;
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
    context.outOfFlow.push({ &box, containingBlockFor(box) });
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
        box.width = clampBorderBoxWidth(box, context, width, space.availableWidth);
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

static bool passesTopMargin(const Box& box, LayoutUnit containingWidth)
{
    const ComputedStyle& style = box.computed();
    return box.kind == BoxKind::Block && !box.has(kBoxFormattingRoot) && style.border().borderTopWidth.value() == 0
        && resolveLength(style.surround().paddingTop, containingWidth) == LayoutUnit();
}

static bool collapsesThroughEmpty(const Box& box, LayoutUnit containingWidth)
{
    const ComputedStyle& style = box.computed();
    return !box.firstChild && passesTopMargin(box, containingWidth) && style.border().borderBottomWidth.value() == 0
        && resolveLength(style.surround().paddingBottom, containingWidth) == LayoutUnit()
        && isAutoSize(style.box().height) && isAutoSize(style.box().minHeight);
}

MarginStrut expectedTopMargins(const Box& box, LayoutUnit containingWidth)
{
    MarginStrut margins;
    margins.append(box.margin.top);
    if (!passesTopMargin(box, containingWidth))
        return margins;
    for (const Box* child = box.firstChild; child;) {
        if (child->isOutOfFlow() || child->isFloating() || child->has(kBoxOutsideMarker)) {
            child = child->next;
            continue;
        }
        if (child->kind == BoxKind::Inline) {
            child = child->firstChild;
            continue;
        }
        const ComputedStyle& style = child->computed();
        if (child->isInlineLevel() || child->kind == BoxKind::Text || child->kind == BoxKind::LineBreak || style.box().clear != Keyword::None)
            break;
        margins.append(resolveLength(style.surround().marginTop, containingWidth));
        if (collapsesThroughEmpty(*child, containingWidth)) {
            margins.append(resolveLength(style.surround().marginBottom, containingWidth));
            child = child->next;
            continue;
        }
        if (!passesTopMargin(*child, containingWidth))
            break;
        child = child->firstChild;
    }
    return margins;
}

void layoutBlockFlow(Box& box, LayoutContext& context, const BlockSpace& space, BlockResult& result)
{
    result = {};
    if (platform::awaitsRelease())
        return;
    const WritingAxes axes(box.computed());
    if (box.childrenInline() && hasBlockContainerStorage(box.kind) && axes.vertical && box.kind != BoxKind::Viewport) {
        LayoutUnit height = space.fixedHeight;
        if (height.isIndefinite() && !resolveOwnHeight(box, context, space.containingHeight, height)) {
            bool changedEdges = false;
            auto size = inlineIntrinsicSizes(*asBlock(&box), context, changedEdges).maximum;
            height = clampBorderBoxHeight(box, size + borderPaddingHeight(box), space.containingHeight);
        }
        box.height = height;
        BlockSpace lineSpace = space;
        lineSpace.containingHeight = box.contentHeight();
        layoutInlineContent(*asBlock(&box), context, lineSpace, box.border.left + box.padding.left,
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
    if (isolated && !space.clamp && block->marginTop == box.margin.top && block->marginBottom == box.margin.bottom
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
    const LayoutUnit percentageBasis = space.fixedHeight.isIndefinite() ? specifiedHeight : percentageBasisHeight(box, space.containingHeight, specifiedHeight);
    LayoutUnit childContainingHeight = definite ? percentageBasis.isIndefinite() ? percentageBasis : percentageBasis - borderPaddingHeight(box) : !space.containingHeight.isIndefinite() && passesPercentageHeight(box) ? percentageHeightThrough(box, space.containingHeight) : LayoutUnit::indefinite();
    const style::StyleBoxData& boxStyle = box.computed().box();
    bool zeroMinHeight = isAutoSize(boxStyle.minHeight) || resolveLength(boxStyle.minHeight, space.containingHeight) <= LayoutUnit();
    bool canCollapseTop = !root && box.border.top == LayoutUnit() && box.padding.top == LayoutUnit();
    bool canCollapseBottom = !root && box.border.bottom == LayoutUnit() && box.padding.bottom == LayoutUnit() && !definite && zeroMinHeight;
    const bool onlyMinHeightHoldsMargin = !canCollapseBottom && !root && box.border.bottom == LayoutUnit() && box.padding.bottom == LayoutUnit() && !definite;
    const auto reachesMinHeight = [&](LayoutUnit height) {
        const LayoutUnit natural = height + borderPaddingHeight(box);
        return clampBorderBoxHeight(box, natural, space.containingHeight) <= natural;
    };
    LayoutUnit contentHeight;
    bool atTop = true;
    MarginStrut strut;
    MarginStrut topStrut;
    bool rtl = box.computed().rightToLeft();
    ExclusionSpace* exclusions = space.exclusions;
    LineClamp ownClamp { box.kind == BoxKind::Block && !box.has(kBoxAnonymous) ? lineClampOf(box.computed()) : 0, false };
    LineClamp* clamp = ownClamp.remaining ? &ownClamp : root ? nullptr : space.clamp;
    LayoutUnit clampedBottom = LayoutUnit::indefinite();
    LayoutUnit columnTop = contentTop;
    const bool columns = box.has(kBoxMultiColumn);
    ColumnGeometry geometry {};
    if (columns) {
        geometry = columnGeometry(box, contentWidth);
        contentWidth = geometry.width;
    }

    if (box.childrenInline() && hasBlockContainerStorage(box.kind)) {
        BlockSpace lineSpace = space;
        lineSpace.containingHeight = childContainingHeight;
        lineSpace.clamp = clamp;
        lineSpace.passesMargins = true;
        lineSpace.collapsesTop = canCollapseTop;
        InlineResult lines = layoutInlineContent(*asBlock(&box), context, lineSpace, contentLeft, contentTop, contentWidth);
        contentHeight = lines.height;
        atTop = !lines.hasLines;
        topStrut = lines.before;
        strut = lines.after;
        if (onlyMinHeightHoldsMargin && !(atTop && canCollapseTop)) {
            canCollapseBottom = true;
            if (!reachesMinHeight(contentHeight))
                strut = {};
        }
        if (clamp && clamp->reached) {
            strut = {};
        } else if (!canCollapseBottom && !(atTop && canCollapseTop)) {
            contentHeight += strut.sum();
            auto& fragments = asBlock(&box)->inlineContent->fragments;
            for (usize index = fragments.size(); index; --index) {
                if (fragments[index - 1].type == FragmentType::Line) {
                    fragments[index - 1].height += strut.sum();
                    break;
                }
            }
            strut = {};
        } else if (atTop && canCollapseTop && !canCollapseBottom) {
            topStrut.append(strut);
            strut = {};
        }
    } else {
        LayoutUnit cursor = contentTop;
        Box* legend = renderedLegend(box);
        if (legend) {
            const LayoutUnit extra = layoutLegend(*legend, box, context, contentLeft, columns ? box.contentWidth() : contentWidth);
            cursor += extra;
            columnTop = cursor;
            if (!childContainingHeight.isIndefinite())
                childContainingHeight = maxUnit(LayoutUnit(), childContainingHeight - extra);
        }
        const LayoutUnit flowWidth = contentWidth;
        bool spanned = false;
        for (Box* child = box.firstChild; child; child = child->next) {
            if (child == legend)
                continue;
            if (child->isOutOfFlow()) {
                child->staticX = rtl ? contentLeft + contentWidth : contentLeft;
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
            const Box* spannedBox = item.has(kBoxColumnSpan) ? spannedColumns(item) : nullptr;
            if (spannedBox || spanned) {
                if (atTop && canCollapseTop)
                    topStrut.append(strut);
                else if (!spannedBox || !spanned)
                    cursor += strut.sum();
                if (!spannedBox || !spanned)
                    strut = {};
                atTop = false;
                if (exclusions) {
                    const LayoutUnit floatBottom = exclusions->clearance(true, true);
                    if (floatBottom != LayoutUnit::min())
                        cursor = maxUnit(cursor, floatBottom - space.bfcTop);
                    exclusions->clear();
                }
                spanned = spannedBox;
                contentWidth = spannedBox ? spannedBox->contentWidth() : flowWidth;
            }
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
            if (!hasWidth && item.computed().box().height.hasPercent() && item.kind != BoxKind::Replaced && ratioUsedWidth(item, context, childContainingHeight, width)) {
                width = clampBorderBoxWidth(item, context, width, contentWidth);
                hasWidth = true;
            }
            if (item.kind == BoxKind::Replaced) {
                layoutFormattingRoot(item, context, contentWidth, childContainingHeight, false);
            } else if (childRoot) {
                if (!hasWidth) {
                    bool shrink = shrinksInFlow(item);
                    width = shrink ? shrinkToFit(item, context, contentWidth) : clampBorderBoxWidth(item, context, contentWidth - item.margin.horizontal(), contentWidth);
                    if (exclusions && !exclusions->isEmpty()) {
                        LayoutOpportunity opportunity = exclusions->opportunity(space.bfcTop + estimate, LayoutUnit::fromRaw(1), space.bfcLeft + contentLeft, space.bfcLeft + contentLeft + contentWidth);
                        if (shrink && opportunity.width() < width) {
                            const LayoutUnit fitted = shrinkToFit(item, context, opportunity.width());
                            if (fitted <= opportunity.width())
                                width = fitted;
                        } else if (!shrink && opportunity.width() < contentWidth)
                            width = clampBorderBoxWidth(item, context, opportunity.width() - item.margin.horizontal(), contentWidth);
                    }
                }
                item.width = width;
                layoutRootContents(item, context, childContainingHeight, LayoutUnit::indefinite());
            } else {
                if (!hasWidth)
                    width = shrinksInFlow(item) ? shrinkToFit(item, context, contentWidth) : clampBorderBoxWidth(item, context, contentWidth - item.margin.horizontal(), contentWidth);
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
            alignInFlow(item, box, leftOffset, available);
            const bool mayPassMargin = !childRoot && item.firstChild && item.firstChild->kind != BoxKind::Text
                && item.border.top == LayoutUnit() && item.padding.top == LayoutUnit();
            if (mayPassMargin && !cleared && exclusions && !(atTop && canCollapseTop)) {
                MarginStrut expected = strut;
                expected.append(expectedTopMargins(item, contentWidth));
                estimate = cursor + expected.sum();
            }
            item.y = estimate;
            BlockResult childResult {};
            if (!childRoot) {
                u32 mark = exclusions ? exclusions->mark() : 0;
                BlockSpace childSpace { contentWidth, childContainingHeight, space.bfcLeft + item.x, space.bfcTop + item.y, exclusions, LayoutUnit::indefinite(), clamp };
                const LineClamp clampBefore = clamp ? *clamp : LineClamp {};
                layoutBlockFlow(item, context, childSpace, childResult);
                if (!cleared) {
                    MarginStrut collapsed = strut;
                    collapsed.append(childResult.before);
                    LayoutUnit final = atTop && canCollapseTop ? contentTop : cursor + collapsed.sum();
                    if (final != item.y) {
                        if (exclusions && exclusions->mark() != mark) {
                            exclusions->rewind(mark);
                            item.y = final;
                            BlockSpace retry { contentWidth, childContainingHeight, space.bfcLeft + item.x, space.bfcTop + item.y, exclusions, LayoutUnit::indefinite(), clamp };
                            if (clamp)
                                *clamp = clampBefore;
                            layoutBlockFlow(item, context, retry, childResult);
                        } else if (exclusions && !exclusions->isEmpty()) {
                            item.y = final;
                            BlockSpace retry { contentWidth, childContainingHeight, space.bfcLeft + item.x, space.bfcTop + item.y, exclusions, LayoutUnit::indefinite(), clamp };
                            if (clamp)
                                *clamp = clampBefore;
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
            if (clamp && clamp->reached && clampedBottom.isIndefinite())
                clampedBottom = item.y + item.height;
            applyRelativeOffset(item, contentWidth, childContainingHeight);
        }
        contentWidth = flowWidth;
        if (spanned) {
            cursor += strut.sum();
            strut = {};
        }
        if (onlyMinHeightHoldsMargin && !(atTop && canCollapseTop)) {
            canCollapseBottom = true;
            if (!reachesMinHeight(cursor - contentTop))
                strut = {};
        }
        bool collapsesThrough = atTop && canCollapseTop && canCollapseBottom && box.kind == BoxKind::Block;
        if (atTop && canCollapseTop) {
            if (!collapsesThrough)
                topStrut.append(strut);
        } else if (!canCollapseBottom) {
            cursor += strut.sum();
        }
        contentHeight = (clampedBottom.isIndefinite() ? cursor : clampedBottom) - contentTop;
        if (!clampedBottom.isIndefinite())
            strut = {};
    }
    if (root && exclusions) {
        LayoutUnit floatBottom = exclusions->clearance(true, true);
        if (floatBottom != LayoutUnit::min())
            contentHeight = maxUnit(contentHeight, floatBottom - space.bfcTop - contentTop);
    }
    if (columns) {
        if (exclusions)
            exclusions->clear();
        LayoutUnit available = childContainingHeight;
        if (available.isIndefinite()) {
            const LayoutUnit unlimited = LayoutUnit::fromRaw(LayoutUnit::kMaxRaw / 2);
            const LayoutUnit limit = clampBorderBoxHeight(box, unlimited, space.containingHeight);
            if (limit < unlimited)
                available = maxUnit(LayoutUnit(), limit - borderPaddingHeight(box));
        }
        contentHeight = columnTop - contentTop + distributeColumns(box, geometry, columnTop, contentTop + contentHeight, available);
    }
    if (contentHeight < LayoutUnit())
        contentHeight = LayoutUnit();
    if (atTop && contentHeight == LayoutUnit() && box.has(kBoxListItem) && box.kind == BoxKind::Block) {
        for (Box* child = box.firstChild; child; child = child->next) {
            if (!child->has(kBoxOutsideMarker))
                continue;
            layoutAtomicInline(*child, context, box.contentWidth(), LayoutUnit::indefinite());
            contentHeight = child->height;
            atTop = contentHeight == LayoutUnit();
            break;
        }
    }
    if (definite && space.fixedHeight.isIndefinite() && contentHeight + borderPaddingHeight(box) > specifiedHeight
        && (box.kind == BoxKind::TableCell || ratioHeightGrows(box, space.containingHeight)))
        specifiedHeight = clampBorderBoxHeight(box, contentHeight + borderPaddingHeight(box), space.containingHeight);
    if (definite)
        box.height = space.fixedHeight.isIndefinite() ? limitByContentHeight(box, specifiedHeight, contentHeight + borderPaddingHeight(box)) : specifiedHeight;
    else
        box.height = clampBorderBoxHeight(box, maxUnit(contentHeight + borderPaddingHeight(box), viewportFill(box, context)), space.containingHeight);
    if (box.has(kBoxButton) && box.kind == BoxKind::Block)
        shiftContents(box, maxUnit(LayoutUnit(), box.contentHeight() - contentHeight) / 2);
    bool selfCollapsing = atTop && canCollapseTop && canCollapseBottom && box.height == LayoutUnit() && box.kind == BoxKind::Block;
    if (selfCollapsing) {
        result.selfCollapsing = true;
        result.before.append(box.margin.top);
        result.before.append(strut);
        result.after = result.before;
        result.after.append(box.margin.bottom);
    } else {
        result.before.append(box.margin.top);
        if (canCollapseTop)
            result.before.append(topStrut);
        result.after.append(box.margin.bottom);
        if (canCollapseBottom && !atTop && box.height >= contentHeight + borderPaddingHeight(box))
            result.after.append(strut);
    }
    if (box.kind != BoxKind::Viewport && (box.has(kBoxPositionedContainer) || box.childrenInline()))
        layoutOutOfFlowDescendants(box, context);
    if (isolated && !space.clamp && (!space.exclusions || space.exclusions->isEmpty()) && pending == context.outOfFlow.size()) {
        recordGeometry(*block, space.containingHeight, space.fixedHeight);
        block->marginTop = box.margin.top;
        block->marginBottom = box.margin.bottom;
        block->blockResult = result;
    } else if (block) {
        block->flags |= kBoxNeedsLayout;
    }
}

}
