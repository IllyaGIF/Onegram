#include "layout/box_model.h"
#include "layout/algorithms.h"
#include "dom/form_control.h"
#include "style/transform_animation.h"
#include "text/bidi.h"
#include "text/shaper.h"
#include "style/computed_value.h"

#include <math.h>

namespace mh::layout {

using style::LengthType;
using style::Value;

LayoutUnit resolveLength(const Length& length, LayoutUnit basis)
{
    switch (length.type()) {
    case LengthType::Fixed:
        return LayoutUnit::fromFloatTruncated(length.value());
    case LengthType::Percent:
    case LengthType::Calc:
    case LengthType::Expression:
        return LayoutUnit::fromFloatTruncated(length.resolve(basis.isIndefinite() ? 0 : basis.toFloat()));
    default:
        return LayoutUnit();
    }
}

LayoutUnit resolveMargin(const Length& length, LayoutUnit containingWidth)
{
    if (length.isKeyword())
        return LayoutUnit();
    return resolveLength(length, containingWidth);
}

bool isAutoSize(const Length& length)
{
    return length.isKeyword() || length.isNumber();
}

bool fillsAvailableSpace(const Length& length)
{
    return length.isAuto() || length.isKeyword(Keyword::Stretch) || length.isKeyword(Keyword::WebkitFillAvailable);
}

bool isDefiniteHeight(const Length& length, LayoutUnit containingHeight)
{
    if (length.isKeyword() || length.isNumber())
        return false;
    if (length.hasPercent())
        return !containingHeight.isIndefinite();
    return true;
}

void resolveBorderAndPadding(Box& box, LayoutUnit containingWidth)
{
    const ComputedStyle& style = box.computed();
    const style::StyleBorderData& border = style.border();
    if (!box.has(kBoxCollapsedBorder))
        box.border = { LayoutUnit::fromFloat(border.borderTopWidth.value()), LayoutUnit::fromFloat(border.borderRightWidth.value()), LayoutUnit::fromFloat(border.borderBottomWidth.value()), LayoutUnit::fromFloat(border.borderLeftWidth.value()) };
    const style::StyleSurroundData& surround = style.surround();
    box.padding = { maxUnit(LayoutUnit(), resolveLength(surround.paddingTop, containingWidth)), maxUnit(LayoutUnit(), resolveLength(surround.paddingRight, containingWidth)), maxUnit(LayoutUnit(), resolveLength(surround.paddingBottom, containingWidth)), maxUnit(LayoutUnit(), resolveLength(surround.paddingLeft, containingWidth)) };
    if (box.kind == BoxKind::TableRow || box.kind == BoxKind::TableSection || box.kind == BoxKind::TableColumn
        || (box.kind == BoxKind::Table && box.has(kBoxCollapsedBorder)))
        box.padding = {};
}

constexpr float kOutsideBulletGap = 8;
constexpr float kMarkerImageGap = 7;
constexpr float kInsideBulletGap = 0.68f;

bool isBulletStyle(Keyword style)
{
    return style == Keyword::Disc || style == Keyword::Circle || style == Keyword::Square;
}

static float markerGap(const Box& marker)
{
    const ComputedStyle& style = marker.computed();
    const css::Value* content = style.rare().content.get();
    if (content && !content->isKeyword(Keyword::Normal))
        return 0;
    if (marker.firstChild && marker.firstChild->kind == BoxKind::Replaced)
        return kMarkerImageGap * style.effectiveZoom;
    const css::Value* type = style.text().listStyleType.get();
    if (!type || !type->isKeyword() || !isBulletStyle(type->keywordValue()))
        return 0;
    return marker.has(kBoxOutsideMarker) ? kOutsideBulletGap * style.effectiveZoom : kInsideBulletGap * style.font().fontSize;
}

void resolveMargins(Box& box, LayoutUnit containingWidth)
{
    const style::StyleSurroundData& surround = box.computed().surround();
    box.margin = { resolveMargin(surround.marginTop, containingWidth), resolveMargin(surround.marginRight, containingWidth), resolveMargin(surround.marginBottom, containingWidth), resolveMargin(surround.marginLeft, containingWidth) };
    if (box.kind == BoxKind::TableCell || box.kind == BoxKind::TableRow || box.kind == BoxKind::TableSection || box.kind == BoxKind::TableColumn)
        box.margin = {};
    if (box.kind == BoxKind::ListMarker) {
        if (const float gap = markerGap(box); gap > 0)
            (box.has(kBoxRtl) ? box.margin.left : box.margin.right) = LayoutUnit::fromFloat(gap);
    }
}

LayoutUnit borderPaddingWidth(const Box& box)
{
    return box.border.horizontal() + box.padding.horizontal();
}

LayoutUnit borderPaddingHeight(const Box& box)
{
    return box.border.vertical() + box.padding.vertical();
}

LayoutUnit specifiedToBorderBox(const Box& box, LayoutUnit specified, bool horizontal)
{
    LayoutUnit edges = horizontal ? borderPaddingWidth(box) : borderPaddingHeight(box);
    if (box.computed().box().boxSizing == Keyword::BorderBox)
        return maxUnit(specified, edges);
    return specified + edges;
}

static IntrinsicSizes limitSizes(Box& box, LayoutContext& context)
{
    LayoutUnit height, width;
    if (box.kind == BoxKind::Replaced) {
        width = static_cast<const ReplacedBox&>(box).intrinsicWidth;
        const float ratio = replacedRatio(box);
        if (ratio > 0) {
            const LayoutUnit edges = borderPaddingHeight(box);
            const LayoutUnit natural = static_cast<const ReplacedBox&>(box).intrinsicHeight + edges;
            if (!resolveBorderBoxHeight(box, LayoutUnit::indefinite(), height))
                height = clampBorderBoxHeight(box, natural, LayoutUnit::indefinite());
            if (height != natural)
                width = LayoutUnit::fromFloat((height - edges).toFloat() * ratio);
        }
        return { width + borderPaddingWidth(box), width + borderPaddingWidth(box) };
    }
    if (ratioWidth(box, LayoutUnit(), width) && resolveBorderBoxHeight(box, LayoutUnit::indefinite(), height) && ratioWidth(box, height, width))
        return { width, width };
    return contentIntrinsicSizes(box, context);
}

static LayoutUnit withoutMargins(const Box& box, LayoutUnit width)
{
    return width.isIndefinite() ? width : maxUnit(LayoutUnit(), width - box.margin.horizontal());
}

static bool resolveWidthLimit(Box& box, LayoutContext& context, const Length& limit, LayoutUnit containingWidth, LayoutUnit fitWidth, LayoutUnit& width)
{
    if (!isAutoSize(limit)) {
        if (limit.hasPercent() && containingWidth.isIndefinite())
            return false;
        width = specifiedToBorderBox(box, resolveLength(limit, containingWidth), true);
        return true;
    }
    if (!limit.isKeyword() || limit.isAuto())
        return false;
    if (box.kind == BoxKind::Replaced && !static_cast<const ReplacedBox&>(box).hasIntrinsicWidth && !fillsAvailableSpace(limit))
        return false;
    switch (limit.keywordValue()) {
    case Keyword::MinContent:
    case Keyword::WebkitMinContent:
        width = limitSizes(box, context).minimum;
        return true;
    case Keyword::MaxContent:
    case Keyword::WebkitMaxContent:
        width = limitSizes(box, context).maximum;
        return true;
    case Keyword::FitContent:
    case Keyword::WebkitFitContent: {
        const IntrinsicSizes sizes = limitSizes(box, context);
        const LayoutUnit available = withoutMargins(box, fitWidth);
        width = available.isIndefinite() ? sizes.maximum : minUnit(sizes.maximum, maxUnit(sizes.minimum, available));
        return true;
    }
    case Keyword::Stretch:
    case Keyword::WebkitFillAvailable:
        if (containingWidth.isIndefinite())
            return false;
        width = maxUnit(borderPaddingWidth(box), withoutMargins(box, containingWidth));
        return true;
    default:
        return false;
    }
}

bool resolveWidthLimit(Box& box, LayoutContext& context, const Length& limit, LayoutUnit containingWidth, LayoutUnit& width)
{
    return resolveWidthLimit(box, context, limit, containingWidth, containingWidth, width);
}

LayoutUnit clampBorderBoxWidth(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit containingWidth, LayoutUnit fitWidth)
{
    const style::StyleBoxData& data = box.computed().box();
    LayoutUnit limit;
    if (resolveWidthLimit(box, context, data.maxWidth, containingWidth, fitWidth, limit))
        width = minUnit(width, limit);
    LayoutUnit minimum = borderPaddingWidth(box);
    if (resolveWidthLimit(box, context, data.minWidth, containingWidth, fitWidth, limit))
        minimum = maxUnit(minimum, limit);
    return maxUnit(width, minimum);
}

LayoutUnit clampBorderBoxWidth(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit containingWidth)
{
    return clampBorderBoxWidth(box, context, width, containingWidth, containingWidth);
}

LayoutUnit limitByContentHeight(const Box& box, LayoutUnit height, LayoutUnit contentHeight)
{
    const style::StyleBoxData& data = box.computed().box();
    if (!fillsAvailableSpace(data.maxHeight) && data.maxHeight.isKeyword() && !data.maxHeight.isKeyword(Keyword::None))
        height = minUnit(height, contentHeight);
    if (!fillsAvailableSpace(data.minHeight) && data.minHeight.isKeyword())
        height = maxUnit(height, contentHeight);
    return height;
}

LayoutUnit clampBorderBoxHeight(const Box& box, LayoutUnit height, LayoutUnit containingHeight)
{
    const style::StyleBoxData& data = box.computed().box();
    if (box.kind == BoxKind::TableCell)
        return maxUnit(height, borderPaddingHeight(box));
    if (isDefiniteHeight(data.maxHeight, containingHeight))
        height = minUnit(height, specifiedToBorderBox(box, resolveLength(data.maxHeight, containingHeight), false));
    LayoutUnit minimum = borderPaddingHeight(box);
    if (isDefiniteHeight(data.minHeight, containingHeight))
        minimum = maxUnit(minimum, specifiedToBorderBox(box, resolveLength(data.minHeight, containingHeight), false));
    return maxUnit(height, minimum);
}

bool supportsSizeContainment(const Box& box)
{
    return box.kind == BoxKind::Block || box.kind == BoxKind::Flex || box.kind == BoxKind::Grid
        || box.kind == BoxKind::Replaced;
}

static bool hasContainment(const style::StyleBoxData& data, Keyword first, Keyword second = Keyword::Invalid, Keyword third = Keyword::Invalid, Keyword fourth = Keyword::Invalid)
{
    const Value* value = data.contain.get();
    if (!value)
        return false;
    const bool list = value->kind == css::ValueKind::List;
    const Value* parts = list ? value->items() : value;
    const u32 count = list ? value->count : 1;
    for (u32 index = 0; index < count; ++index) {
        const Keyword keyword = parts[index].keywordValue();
        if (keyword != Keyword::Invalid && (keyword == first || keyword == second || keyword == third || keyword == fourth))
            return true;
    }
    return false;
}

static bool specifiedIntrinsicSize(const Box& box, bool horizontal, LayoutUnit& size)
{
    const auto& style = box.computed().box();
    const auto* value = (horizontal ? style.containIntrinsicWidth : style.containIntrinsicHeight).get();
    if (value && value->kind == css::ValueKind::List && value->count)
        value = &value->items()[value->count - 1];
    if (!value || value->kind != css::ValueKind::Dimension || value->unit != css::Unit::Px)
        return false;
    size = LayoutUnit::fromFloat(value->number);
    return true;
}

bool containsSizeExplicitly(const Box& box, bool horizontal)
{
    const auto& data = box.computed().box();
    const auto type = data.containerType;
    const bool both = type == Keyword::Size || data.contentVisibility == Keyword::Hidden || hasContainment(data, Keyword::Size, Keyword::Strict);
    if (!both && type != Keyword::InlineSize && !hasContainment(data, Keyword::InlineSize))
        return false;
    if (!supportsSizeContainment(box))
        return false;
    if (box.kind == BoxKind::Replaced && box.node && dom::isElement(box.node)) {
        dom::Element* element = dom::asElement(box.node);
        const u32 tag = dom::tagId(element);
        if (tag == LXB_TAG_TEXTAREA || (tag == LXB_TAG_INPUT && dom::isTextControl(element)))
            return false;
        LayoutUnit size;
        if (tag == LXB_TAG_SELECT && !horizontal && !specifiedIntrinsicSize(box, false, size))
            return false;
    }
    return both || horizontal == (box.computed().text().writingMode == Keyword::HorizontalTb);
}

bool containsLayout(const style::StyleBoxData& data)
{
    return data.contentVisibility == Keyword::Auto || data.contentVisibility == Keyword::Hidden
        || (hasContainValue(data) && hasContainment(data, Keyword::Paint, Keyword::Layout, Keyword::Strict, Keyword::Content));
}

LayoutUnit containedIntrinsicSize(const Box& box, bool horizontal)
{
    LayoutUnit size;
    specifiedIntrinsicSize(box, horizontal, size);
    return size;
}

bool sizesFromTracks(const Box& box, bool horizontal)
{
    LayoutUnit size;
    return box.kind == BoxKind::Grid && containsSize(box, horizontal) && !specifiedIntrinsicSize(box, horizontal, size);
}

bool resolveBorderBoxWidth(Box& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit& width)
{
    const Length& specified = box.computed().box().width;
    if (isAutoSize(specified) || (specified.hasPercent() && containingWidth.isIndefinite()))
        return false;
    width = clampBorderBoxWidth(box, context, specifiedToBorderBox(box, maxUnit(LayoutUnit(), resolveLength(specified, containingWidth)), true), containingWidth);
    return true;
}

bool resolveBorderBoxHeight(const Box& box, LayoutUnit containingHeight, LayoutUnit& height)
{
    const Length& specified = box.computed().box().height;
    if (!isDefiniteHeight(specified, containingHeight)) {
        if (!containsSize(box, false) || sizesFromTracks(box, false))
            return false;
        height = clampBorderBoxHeight(box, containedIntrinsicSize(box, false) + borderPaddingHeight(box), containingHeight);
        return true;
    }
    height = clampBorderBoxHeight(box, specifiedToBorderBox(box, maxUnit(LayoutUnit(), resolveLength(specified, containingHeight)), false), containingHeight);
    return true;
}

namespace {

bool activeTransform(const Value* value)
{
    return value && !value->isKeyword(style::Keyword::None);
}

bool hasEffect(const Value* value)
{
    if (!value || value->isKeyword(Keyword::None) || value->isKeyword(Keyword::Auto) || value->isKeyword(Keyword::Invalid))
        return false;
    if (value->kind != css::ValueKind::List)
        return true;
    for (u32 index = 0; index < value->count; ++index) {
        if (hasEffect(&value->items()[index]))
            return true;
    }
    return false;
}

float transformArgument(const Value& value, float basis = 0)
{
    if (value.kind == css::ValueKind::Calc)
        return style::evaluateCalcNode(static_cast<const css::CalcValue*>(value.pointer)->root, basis);
    return value.unit == css::Unit::Percent ? value.number * basis / 100 : value.number;
}


constexpr float degreesToRadians = 0.017453292519943295f;

SpatialTransform transformFunction(const Value& function, float width, float height)
{
    using style::Keyword;
    const Value* values = function.items();
    auto arg = [&](u32 index, float basis = 0) { return transformArgument(values[index], basis); };
    auto angle = [&](u32 index) { return arg(index) * degreesToRadians; };
    switch (function.functionName()) {
    case Keyword::Invalid: {
        auto matrix = [&](const Value& list) {
            SpatialTransform result;
            if (list.kind == css::ValueKind::List) {
                for (u32 i = 0; i < list.count; ++i)
                    result = result * transformFunction(list.items()[i], width, height);
            }
            return result;
        };
        return style::resolveInterpolatedTransform(matrix(values[0]), matrix(values[1]), values[2].number);
    }
    case Keyword::Matrix:
        return { { arg(0), arg(1), 0, 0, arg(2), arg(3), 0, 0, 0, 0, 1, 0, arg(4), arg(5), 0, 1 } };
    case Keyword::Matrix3d: {
        SpatialTransform result;
        for (u32 index = 0; index < 16; ++index)
            result.values[index] = arg(index);
        return result;
    }
    case Keyword::Translate:
    case Keyword::Translate3d:
        return SpatialTransform::translation(arg(0, width), function.count > 1 ? arg(1, height) : 0, function.count == 3 ? arg(2) : 0);
    case Keyword::Translatex:
        return SpatialTransform::translation(arg(0, width), 0);
    case Keyword::Translatey:
        return SpatialTransform::translation(0, arg(0, height));
    case Keyword::Translatez:
        return SpatialTransform::translation(0, 0, arg(0));
    case Keyword::Scale:
    case Keyword::Scale3d:
        return SpatialTransform::scale(arg(0, 1), function.count > 1 ? arg(1, 1) : arg(0, 1), function.count == 3 ? arg(2, 1) : 1);
    case Keyword::Scalex:
        return SpatialTransform::scale(arg(0, 1), 1);
    case Keyword::Scaley:
        return SpatialTransform::scale(1, arg(0, 1));
    case Keyword::Scalez:
        return SpatialTransform::scale(1, 1, arg(0, 1));
    case Keyword::Rotate:
    case Keyword::Rotatez:
        return SpatialTransform::rotation(0, 0, 1, angle(0));
    case Keyword::Rotatex:
        return SpatialTransform::rotation(1, 0, 0, angle(0));
    case Keyword::Rotatey:
        return SpatialTransform::rotation(0, 1, 0, angle(0));
    case Keyword::Rotate3d:
        return SpatialTransform::rotation(arg(0), arg(1), arg(2), angle(3));
    case Keyword::Skew:
    case Keyword::Skewx:
    case Keyword::Skewy: {
        SpatialTransform result;
        const auto kind = function.functionName();
        if (kind != Keyword::Skewy)
            result.values[4] = tanf(angle(0));
        if (kind == Keyword::Skewy || function.count == 2)
            result.values[1] = tanf(angle(kind == Keyword::Skewy ? 0 : 1));
        return result;
    }
    case Keyword::Perspective: {
        SpatialTransform result;
        if (!values[0].isKeyword(Keyword::None))
            result.values[11] = -1 / fmaxf(1, arg(0));
        return result;
    }
    default:
        return {};
    }
}

}


namespace {

bool transformed(const style::StyleVisualData& visual)
{
    return activeTransform(visual.transform.get()) || activeTransform(visual.translate.get())
        || activeTransform(visual.rotate.get()) || activeTransform(visual.scale.get());
}

bool filters(const style::StyleVisualData& visual)
{
    return hasEffect(visual.filter.get()) || hasEffect(visual.backdropFilter.get());
}

bool sameTextGeometry(const style::StyleTextData& previous, const style::StyleTextData& next)
{
    if (&previous == &next)
        return true;
    if (previous.borderCollapse == Keyword::Collapse || next.borderCollapse == Keyword::Collapse)
        return false;
    auto text = previous;
    text.color = next.color;
    text.webkitTextFillColor = next.webkitTextFillColor;
    text.webkitTextStrokeColor = next.webkitTextStrokeColor;
    text.caretColor = next.caretColor;
    text.accentColor = next.accentColor;
    text.webkitTapHighlightColor = next.webkitTapHighlightColor;
    return text.equals(next);
}

bool sameBoxGeometry(const style::StyleBoxData& previous, const style::StyleBoxData& next)
{
    if (&previous == &next)
        return true;
    auto box = previous;
    box.textDecorationLine = next.textDecorationLine;
    box.textDecorationStyle = next.textDecorationStyle;
    box.textDecorationColor = next.textDecorationColor;
    box.textDecorationThickness = next.textDecorationThickness;
    return box.equals(next);
}

bool sameVisualGeometry(const style::StyleVisualData& previous, const style::StyleVisualData& next)
{
    return transformed(previous) == transformed(next)
        && filters(previous) == filters(next)
        && previous.perspective.isKeyword() == next.perspective.isKeyword()
        && previous.transformStyle == next.transformStyle
        && previous.offsetPath == next.offsetPath
        && previous.offsetDistance == next.offsetDistance
        && previous.offsetRotate == next.offsetRotate
        && previous.offsetAnchor == next.offsetAnchor
        && previous.offsetPosition == next.offsetPosition
        && previous.maskImage == next.maskImage
        && previous.shapeOutside == next.shapeOutside
        && previous.shapeMargin == next.shapeMargin
        && previous.shapeImageThreshold == next.shapeImageThreshold
        && previous.willChange == next.willChange;
}

bool sameBorderGeometry(const style::StyleBorderData& previous, const style::StyleBorderData& next)
{
    return previous.borderTopWidth == next.borderTopWidth
        && previous.borderRightWidth == next.borderRightWidth
        && previous.borderBottomWidth == next.borderBottomWidth
        && previous.borderLeftWidth == next.borderLeftWidth
        && previous.borderTopStyle == next.borderTopStyle
        && previous.borderRightStyle == next.borderRightStyle
        && previous.borderBottomStyle == next.borderBottomStyle
        && previous.borderLeftStyle == next.borderLeftStyle
        && previous.borderImageSource == next.borderImageSource
        && previous.borderImageSlice == next.borderImageSlice
        && previous.borderImageWidth == next.borderImageWidth
        && previous.borderImageOutset == next.borderImageOutset
        && previous.borderImageRepeat == next.borderImageRepeat;
}

}

bool affectsLayout(const ComputedStyle& previous, const ComputedStyle& next)
{
    constexpr u32 generatedContent = style::kStyleHasBefore | style::kStyleHasAfter | style::kStyleHasMarker
        | style::kStyleHasFirstLine | style::kStyleHasFirstLetter;
    if (previous.flags != next.flags || (next.flags & generatedContent) || previous.effectiveZoom != next.effectiveZoom)
        return true;
    if (&previous.font() != &next.font() || !sameTextGeometry(previous.text(), next.text()) || !sameBoxGeometry(previous.box(), next.box())
        || &previous.surround() != &next.surround() || &previous.layout() != &next.layout() || &previous.rare() != &next.rare())
        return true;
    return !sameBorderGeometry(previous.border(), next.border())
        || !sameVisualGeometry(previous.visual(), next.visual());
}

bool affectsDecoratedText(const ComputedStyle& previous, const ComputedStyle& next)
{
    const auto decorates = [](const ComputedStyle& style) {
        const auto* line = style.box().textDecorationLine.get();
        return line && !line->isKeyword(Keyword::None);
    };
    return (decorates(previous) || decorates(next)) && (&previous.box() != &next.box() || &previous.text() != &next.text());
}

bool hasBoxTransform(const Box& box)
{
    if (box.has(kBoxAnonymous) || box.kind == BoxKind::Text || box.kind == BoxKind::Inline || box.kind == BoxKind::LineBreak)
        return false;
    const auto& visual = box.computed().visual();
    return activeTransform(visual.transform.get()) || activeTransform(visual.translate.get())
        || activeTransform(visual.rotate.get()) || activeTransform(visual.scale.get());
}

bool hasPerspective(const Box& box)
{
    return !box.has(kBoxAnonymous) && box.kind != BoxKind::Inline && box.kind != BoxKind::Text &&
        box.kind != BoxKind::LineBreak && !box.computed().visual().perspective.isKeyword();
}

bool preserves3D(const Box& box)
{
    if (box.kind == BoxKind::Inline || box.kind == BoxKind::Text || box.kind == BoxKind::LineBreak)
        return false;
    const auto& style = box.computed();
    const auto& visual = style.visual();
    if (visual.transformStyle != Keyword::Preserve3d)
        return false;
    if (hasContainment(style.box(), Keyword::Paint, Keyword::Strict, Keyword::Content))
        return false;
    const auto allowedOverflow = [](style::Keyword value) { return value == Keyword::Visible || value == Keyword::Clip || value == Keyword::Invalid; };
    return visual.opacity == 1 && style.box().contentVisibility != Keyword::Hidden
        && allowedOverflow(style.box().overflowX) && allowedOverflow(style.box().overflowY)
        && visual.isolation != Keyword::Isolate && (visual.mixBlendMode == Keyword::Normal || visual.mixBlendMode == Keyword::Invalid)
        && !hasEffect(visual.filter.get()) && !hasEffect(visual.clipPath.get())
        && !hasEffect(visual.maskImage.get()) && !hasEffect(visual.clip.get());
}

static bool announcesTransform(const Value* value)
{
    if (!value || value->kind != css::ValueKind::List)
        return false;
    for (u32 index = 0; index < value->count; ++index) {
        const Value& item = value->items()[index];
        if (item.kind != css::ValueKind::Integer)
            continue;
        switch (static_cast<css::PropertyId>(item.integer)) {
        case css::PropertyId::Transform:
        case css::PropertyId::Translate:
        case css::PropertyId::Rotate:
        case css::PropertyId::Scale:
        case css::PropertyId::TransformStyle:
        case css::PropertyId::Perspective:
        case css::PropertyId::Filter:
        case css::PropertyId::BackdropFilter:
            return true;
        default:
            break;
        }
    }
    return false;
}

bool establishesTransformContext(const Box& box)
{
    if (hasBoxTransform(box) || hasPerspective(box))
        return true;
    if (box.has(kBoxAnonymous) || box.kind == BoxKind::Inline || box.kind == BoxKind::Text || box.kind == BoxKind::LineBreak)
        return false;
    const auto& style = box.computed();
    const auto& visual = style.visual();
    if (visual.transformStyle == Keyword::Preserve3d || announcesTransform(visual.willChange.get()) || containsLayout(style.box()))
        return true;
    const bool documentElement = box.parent && box.parent->kind == BoxKind::Viewport;
    return !documentElement && filters(visual);
}

bool announcesZIndex(const ComputedStyle& style)
{
    const Value* value = style.visual().willChange.get();
    if (!value || value->kind != css::ValueKind::List)
        return false;
    for (u32 index = 0; index < value->count; ++index) {
        const Value& item = value->items()[index];
        if (item.kind == css::ValueKind::Integer && static_cast<css::PropertyId>(item.integer) == css::PropertyId::ZIndex)
            return true;
    }
    return false;
}

static bool announcesStacking(const Value* value)
{
    if (!value || value->kind != css::ValueKind::List)
        return false;
    for (u32 index = 0; index < value->count; ++index) {
        const Value& item = value->items()[index];
        if (item.kind != css::ValueKind::Integer)
            continue;
        switch (static_cast<css::PropertyId>(item.integer)) {
        case css::PropertyId::Opacity:
        case css::PropertyId::Transform:
        case css::PropertyId::Translate:
        case css::PropertyId::Rotate:
        case css::PropertyId::Scale:
        case css::PropertyId::TransformStyle:
        case css::PropertyId::Perspective:
        case css::PropertyId::Filter:
        case css::PropertyId::BackdropFilter:
        case css::PropertyId::ClipPath:
        case css::PropertyId::MaskImage:
        case css::PropertyId::MixBlendMode:
        case css::PropertyId::Isolation:
        case css::PropertyId::Position:
            return true;
        default:
            break;
        }
    }
    return false;
}

bool hasStackingEffect(const ComputedStyle& style)
{
    const auto& visual = style.visual();
    return visual.opacity < 1 || visual.backfaceVisibility == Keyword::Hidden || visual.isolation == Keyword::Isolate
        || (visual.mixBlendMode != Keyword::Normal && visual.mixBlendMode != Keyword::Invalid)
        || hasEffect(visual.filter.get()) || hasEffect(visual.backdropFilter.get())
        || announcesStacking(visual.willChange.get()) || containsLayout(style.box());
}

Box* containingBlockFor(const Box& box)
{
    for (Box* ancestor = box.parent; ancestor; ancestor = ancestor->parent) {
        if (ancestor->kind == BoxKind::Viewport)
            return ancestor;
        if (establishesTransformContext(*ancestor) || (!box.has(kBoxFixed) && ancestor->has(kBoxPositionedContainer)))
            return ancestor;
    }
    return nullptr;
}

bool isViewportFixed(const Box& box)
{
    if (!box.has(kBoxFixed))
        return false;
    for (auto* parent = box.parent; parent; parent = parent->parent) {
        if (establishesTransformContext(*parent))
            return false;
    }
    return true;
}

SpatialTransform styleSpatialTransform(const style::StyleVisualData& visual, const PlaneRect& reference, bool includeOrigin, bool individual)
{
    const float width = reference.width, height = reference.height;
    float x = reference.x, y = reference.y;
    SpatialTransform result;
    if (individual) {
        if (const Value* translate = visual.translate.get(); activeTransform(translate)) {
            const bool list = translate->kind == css::ValueKind::List;
            const Value* values = list ? translate->items() : translate;
            result = SpatialTransform::translation(transformArgument(values[0], width),
                list && translate->count > 1 ? transformArgument(values[1], height) : 0,
                list && translate->count > 2 ? transformArgument(values[2]) : 0);
        }
        if (const Value* rotate = visual.rotate.get(); activeTransform(rotate)) {
            if (rotate->kind == css::ValueKind::List) {
                const auto* axis = rotate->items();
                result = result * SpatialTransform::rotation(transformArgument(axis[0]), transformArgument(axis[1]),
                    transformArgument(axis[2]), transformArgument(axis[3]) * degreesToRadians);
            } else {
                result = result * SpatialTransform::rotation(0, 0, 1, transformArgument(*rotate) * degreesToRadians);
            }
        }
        if (const Value* scale = visual.scale.get(); activeTransform(scale)) {
            const bool list = scale->kind == css::ValueKind::List;
            const Value* values = list ? scale->items() : scale;
            const float first = transformArgument(values[0], 1);
            result = result * SpatialTransform::scale(first,
                list && scale->count > 1 ? transformArgument(values[1], 1) : first,
                list && scale->count > 2 ? transformArgument(values[2], 1) : 1);
        }
    }
    if (const Value* transform = visual.transform.get(); activeTransform(transform)) {
        const bool list = transform->kind == css::ValueKind::List;
        const Value* functions = list ? transform->items() : transform;
        const u32 count = list ? transform->count : 1;
        for (u32 index = 0; index < count; ++index)
            result = result * transformFunction(functions[index], width, height);
    }
    if (!includeOrigin)
        return result;
    const auto* origin = visual.transformOrigin.get();
    const bool explicitOrigin = origin && origin->kind == css::ValueKind::List;
    x += explicitOrigin ? transformArgument(origin->items()[0], width) : width / 2;
    y += explicitOrigin ? transformArgument(origin->items()[1], height) : height / 2;
    const float z = explicitOrigin ? transformArgument(origin->items()[2]) : 0;
    return SpatialTransform::translation(x, y, z) * result * SpatialTransform::translation(-x, -y, -z);
}

namespace {

PlaneRect boxTransformReference(const Box& box, float x, float y)
{
    if (box.kind == BoxKind::Inline)
        return { x, y, 0, 0 };
    const auto type = box.computed().visual().transformBox;
    if (type == Keyword::ContentBox || type == Keyword::FillBox) {
        return { x + (box.border.left + box.padding.left).toFloat(), y + (box.border.top + box.padding.top).toFloat(),
            box.contentWidth().toFloat(), box.contentHeight().toFloat() };
    }
    return { x, y, box.width.toFloat(), box.height.toFloat() };
}

}

PlaneTransform boxTransform(const Box& box, float x, float y)
{
    return boxSpatialTransform(box, x, y).project();
}

SpatialTransform boxSpatialTransform(const Box& box, float x, float y)
{
    return hasBoxTransform(box) ? styleSpatialTransform(box.computed().visual(), boxTransformReference(box, x, y)) : SpatialTransform {};
}

SpatialTransform childPerspective(const Box& box)
{
    if (!hasPerspective(box))
        return {};
    const auto& visual = box.computed().visual();
    const float width = box.width.toFloat(), height = box.height.toFloat();
    const auto* origin = visual.perspectiveOrigin.get();
    const float x = origin && origin->kind == css::ValueKind::List ? transformArgument(origin->items()[0], width) : width / 2;
    const float y = origin && origin->kind == css::ValueKind::List ? transformArgument(origin->items()[1], height) : height / 2;
    SpatialTransform perspective;
    perspective.values[11] = -1 / fmaxf(1, visual.perspective.resolve(0));
    return SpatialTransform::translation(x, y) * perspective * SpatialTransform::translation(-x, -y);
}

bool serializeStyleTransform(const style::StyleVisualData& visual, const PlaneRect& reference, Vector<char>& output)
{
    if (!activeTransform(visual.transform.get()))
        return false;
    const auto matrix = styleSpatialTransform(visual, reference, false, false);
    const float* m = matrix.values;
    const bool twoDimensional = !m[2] && !m[3] && !m[6] && !m[7] && !m[8] && !m[9] && m[10] == 1
        && !m[11] && !m[14] && m[15] == 1;
    if (twoDimensional)
        output.append("matrix(", 7);
    else
        output.append("matrix3d(", 9);
    const unsigned dense[] { 0, 1, 4, 5, 12, 13 };
    const unsigned count = twoDimensional ? 6 : 16;
    for (unsigned index = 0; index < count; ++index) {
        if (index)
            output.append(", ", 2);
        style::appendCssNumber(output, m[twoDimensional ? dense[index] : index]);
    }
    output.push(')');
    return true;
}

bool serializeBoxStyleTransform(const Box& box, const style::StyleVisualData& visual, Vector<char>& output)
{
    return serializeStyleTransform(visual, boxTransformReference(box, 0, 0), output);
}

bool serializeBoxTransform(const Box& box, Vector<char>& output)
{
    return serializeBoxStyleTransform(box, box.computed().visual(), output);
}

i32 parseInteger(StringView text, bool& ok)
{
    usize index = 0;
    while (index < text.length() && isAsciiWhitespace(text[index]))
        ++index;
    bool negative = false;
    if (index < text.length() && (text[index] == '-' || text[index] == '+')) {
        negative = text[index] == '-';
        ++index;
    }
    i64 result = 0;
    usize digits = 0;
    while (index < text.length() && text[index] >= '0' && text[index] <= '9') {
        result = result * 10 + (text[index] - '0');
        if (result > 0x7fffffff)
            result = 0x7fffffff;
        ++index;
        ++digits;
    }
    ok = digits > 0;
    return static_cast<i32>(negative ? -result : result);
}

static float naturalRatio(const Box& box)
{
    if (!containsSize(box, true) && !containsSize(box, false))
        return static_cast<const ReplacedBox&>(box).intrinsicRatio;
    if (!box.node || !dom::isElement(box.node))
        return 0;
    dom::Element* element = dom::asElement(box.node);
    const u32 tag = dom::tagId(element);
    if (tag != LXB_TAG_IMG && tag != LXB_TAG_CANVAS && tag != LXB_TAG_VIDEO)
        return 0;
    bool hasWidth = false, hasHeight = false;
    const i32 width = parseInteger(dom::attribute(element, "width"), hasWidth);
    const i32 height = parseInteger(dom::attribute(element, "height"), hasHeight);
    return hasWidth && hasHeight && width > 0 && height > 0 ? static_cast<float>(width) / static_cast<float>(height) : 0;
}

float aspectRatioOf(const Box& box)
{
    const Value* value = box.computed().box().aspectRatio.get();
    if (!value)
        return 0;
    const Value* ratio = value;
    bool automatic = false;
    if (value->kind == css::ValueKind::List && value->separator() == css::ListSeparator::Space) {
        automatic = true;
        ratio = &value->items()[1];
    } else if (value->isKeyword(Keyword::Auto)) {
        automatic = true;
        ratio = nullptr;
    }
    if (automatic && box.kind == BoxKind::Replaced) {
        if (const float natural = naturalRatio(box); natural > 0)
            return natural;
    }
    if (!ratio || ratio->kind != css::ValueKind::List || ratio->count != 2)
        return 0;
    float width = ratio->items()[0].number;
    float height = ratio->items()[1].number;
    if (width <= 0 || height <= 0)
        return 0;
    return width / height;
}

static bool isLegacyBox(const ComputedStyle& style)
{
    return style.display() == Keyword::WebkitBox || style.display() == Keyword::WebkitInlineBox;
}

u32 lineClampOf(const ComputedStyle& style)
{
    if (!isLegacyBox(style))
        return 0;
    const auto& layout = style.layout();
    return layout.webkitBoxOrient == Keyword::Vertical && layout.webkitLineClamp > 0 ? static_cast<u32>(layout.webkitLineClamp) : 0;
}

Keyword flexDirectionOf(const ComputedStyle& style)
{
    if (!isLegacyBox(style))
        return style.layout().flexDirection;
    const auto& layout = style.layout();
    const bool reverse = layout.webkitBoxDirection == Keyword::Reverse;
    if (layout.webkitBoxOrient == Keyword::Vertical)
        return reverse ? Keyword::ColumnReverse : Keyword::Column;
    return reverse ? Keyword::RowReverse : Keyword::Row;
}

static u32 documentMode(const Box& box)
{
    const Box* current = &box;
    while (current && !current->node)
        current = current->parent;
    return current ? current->node->owner_document->compat_mode : LXB_DOM_DOCUMENT_CMODE_NO_QUIRKS;
}

bool inQuirksMode(const Box& box)
{
    return documentMode(box) == LXB_DOM_DOCUMENT_CMODE_QUIRKS;
}

bool inStandardsMode(const Box& box)
{
    return documentMode(box) == LXB_DOM_DOCUMENT_CMODE_NO_QUIRKS;
}

ScrollDirections scrollDirections(const Box& box)
{
    const auto writingMode = box.computed().text().writingMode;
    const bool horizontal = writingMode == Keyword::HorizontalTb;
    return { horizontal ? box.has(kBoxRtl) : writingMode == Keyword::VerticalRl || writingMode == Keyword::SidewaysRl,
        !horizontal && (box.has(kBoxRtl) != (writingMode == Keyword::SidewaysLr)) };
}

float replacedRatio(const Box& box)
{
    if (box.kind != BoxKind::Replaced)
        return 0;
    const float ratio = aspectRatioOf(box);
    return ratio > 0 ? ratio : naturalRatio(box);
}

namespace {

float preferredRatio(const Box& box)
{
    return box.kind == BoxKind::Block || box.kind == BoxKind::Flex || box.kind == BoxKind::Grid ? aspectRatioOf(box) : 0;
}

bool ratioSizesContent(const Box& box)
{
    const Value* value = box.computed().box().aspectRatio.get();
    return box.computed().box().boxSizing != Keyword::BorderBox
        || (value->kind == css::ValueKind::List && value->separator() == css::ListSeparator::Space);
}

}

bool ratioHeight(const Box& box, LayoutUnit width, LayoutUnit containingHeight, LayoutUnit& height)
{
    const float ratio = preferredRatio(box);
    if (!(ratio > 0))
        return false;
    const Length& specified = box.computed().box().height;
    if (!specified.isAuto() && !(specified.hasPercent() && containingHeight.isIndefinite()))
        return false;
    const bool content = ratioSizesContent(box);
    const LayoutUnit inner = content ? maxUnit(LayoutUnit(), width - borderPaddingWidth(box)) : width;
    const LayoutUnit used = LayoutUnit::fromFloat(inner.toFloat() / ratio) + (content ? borderPaddingHeight(box) : LayoutUnit());
    height = clampBorderBoxHeight(box, used, containingHeight);
    return true;
}

bool ratioWidth(const Box& box, LayoutUnit height, LayoutUnit& width)
{
    const float ratio = preferredRatio(box);
    if (!(ratio > 0))
        return false;
    const bool content = ratioSizesContent(box);
    const LayoutUnit inner = content ? maxUnit(LayoutUnit(), height - borderPaddingHeight(box)) : height;
    width = maxUnit(LayoutUnit::fromFloat(inner.toFloat() * ratio) + (content ? borderPaddingWidth(box) : LayoutUnit()), borderPaddingWidth(box));
    return true;
}

bool holdsFieldText(const Box& box)
{
    return box.kind == BoxKind::Replaced && box.firstChild && box.node && dom::isElement(box.node)
        && dom::isHtml(dom::asElement(box.node)) && dom::tagId(dom::asElement(box.node)) == LXB_TAG_TEXTAREA;
}

bool isTextField(const Box& box)
{
    return box.kind == BoxKind::Replaced && box.node && dom::isElement(box.node) && dom::tagId(dom::asElement(box.node)) == LXB_TAG_INPUT
        && dom::isTextControl(dom::asElement(box.node));
}

void fieldText(dom::Element* element, Vector<u16>& text)
{
    Vector<char> value;
    dom::formControlValue(element, value);
    decodeUtf8ToUtf16(reinterpret_cast<const u8*>(value.data()), value.size(), text);
    if (dom::tagId(element) != LXB_TAG_INPUT || !dom::attribute(element, "type").equalsIgnoringAsciiCase("password"))
        return;
    usize length = 0;
    for (usize index = 0; index < text.size(); ++index) {
        if (text[index] >= 0xd800 && text[index] <= 0xdbff && index + 1 < text.size() && text[index + 1] >= 0xdc00 && text[index + 1] <= 0xdfff)
            ++index;
        text[length++] = 0x2022;
    }
    text.resize(length);
}

bool readsRightToLeft(const Box& box, const Vector<u16>& text, LayoutContext& context)
{
    if (box.computed().box().unicodeBidi != Keyword::Plaintext || text.isEmpty())
        return box.has(kBoxRtl);
    if (!text::hasRightToLeft(text.data(), text.size()))
        return false;
    Arena& scratch = context.scratch();
    const Arena::Marker marker = scratch.mark();
    u8* levels = static_cast<u8*>(scratch.allocate(text.size(), 1));
    const u8 level = text::resolveBidiLevels(text.data(), text.size(), text::BidiDirection::Auto, scratch, levels);
    scratch.rewind(marker);
    return level & 1;
}

float shapeFieldLine(const Vector<u16>& text, u32 start, u32 end, bool rtl, text::FontCascade& fonts, LayoutContext& context, Vector<text::ShapeResult>& runs)
{
    const auto shape = [&](u32 from, u32 to, bool reversed) {
        text::ShapeResult& run = runs.emplace();
        context.shaper().shape(text.data(), text.size(), from, to, fonts, reversed, run);
        return run.width / 64.0f;
    };
    const usize length = end - start;
    if (!length)
        return 0;
    if (!rtl && !text::hasRightToLeft(text.data() + start, length))
        return shape(start, end, false);
    Arena& scratch = context.scratch();
    const Arena::Marker marker = scratch.mark();
    u8* levels = static_cast<u8*>(scratch.allocate(length, 1));
    text::resolveBidiLevels(text.data() + start, length, rtl ? text::BidiDirection::Rtl : text::BidiDirection::Ltr, scratch, levels);
    Vector<u32> starts;
    Vector<u8> runLevels;
    for (u32 index = 0; index < length; ++index) {
        if (index && levels[index] == levels[index - 1])
            continue;
        starts.push(start + index);
        runLevels.push(levels[index]);
    }
    scratch.rewind(marker);
    const usize count = starts.size();
    starts.push(end);
    Vector<u32> order;
    order.resize(count);
    text::reorderBidiLine(runLevels.data(), count, order.data());
    float width = 0;
    for (const u32 run : order)
        width += shape(starts[run], starts[run + 1], runLevels[run] & 1);
    return width;
}

LayoutUnit fieldOverflow(const Box& box, LayoutContext& context)
{
    Vector<u16> text;
    fieldText(dom::asElement(box.node), text);
    if (text.isEmpty())
        return LayoutUnit();
    const bool rtl = box.has(kBoxRtl);
    if (readsRightToLeft(box, text, context) != rtl)
        return LayoutUnit();
    Vector<text::ShapeResult> runs;
    const float width = shapeFieldLine(text, 0, static_cast<u32>(text.size()), rtl, context.fontsFor(box.computed()), context, runs);
    const LayoutUnit overflow = maxUnit(LayoutUnit(), LayoutUnit::fromFloat(width) - box.contentWidth());
    return rtl ? -overflow : overflow;
}

float fieldLineStart(const Box& box, Keyword align, float available, float width, bool rtl)
{
    if (isTextField(box) && width > available)
        return rtl ? available - width : 0;
    if (align == Keyword::Center)
        return (available - width) * 0.5f;
    const bool right = align == Keyword::Right || (align == Keyword::Start && rtl) || (align == Keyword::End && !rtl);
    return right ? available - width : 0;
}

u32 fieldOffsetAt(const Box& box, float x, LayoutContext& context)
{
    Vector<u16> text;
    fieldText(dom::asElement(box.node), text);
    const bool rtl = readsRightToLeft(box, text, context);
    Vector<text::ShapeResult> runs;
    const float width = shapeFieldLine(text, 0, static_cast<u32>(text.size()), rtl, context.fontsFor(box.computed()), context, runs);
    const float available = box.contentWidth().toFloat();
    float pen = fieldLineStart(box, box.computed().text().textAlign, available, width, rtl);
    if (width > available && rtl == box.has(kBoxRtl))
        pen -= fieldScroll(box, rtl ? available - width : width - available);
    u32 nearest = 0;
    float distance = INFINITY;
    const auto consider = [&](u32 offset, float position) {
        if (fabsf(position - x) < distance) {
            distance = fabsf(position - x);
            nearest = offset;
        }
    };
    for (const text::ShapeResult& shape : runs) {
        for (const text::ShapedRun& run : shape.runs) {
            for (u32 index = 0; index < run.glyphCount; ++index) {
                const text::ShapedGlyph& glyph = shape.glyphs[run.glyphStart + index];
                const float next = pen + glyph.advance / 64.0f;
                consider(glyph.cluster, run.rightToLeft ? next : pen);
                const bool last = run.rightToLeft ? index == 0 : index + 1 == run.glyphCount;
                if (last)
                    consider(run.end, run.rightToLeft ? pen : next);
                pen = next;
            }
        }
    }
    return nearest;
}

float fieldScroll(const Box& box, float overflow)
{
    const auto* data = dom::data(dom::asElement(box.node));
    const float offset = data ? data->scrollX : 0;
    return overflow < 0 ? fmaxf(overflow, fminf(0, offset)) : fminf(overflow, fmaxf(0, offset));
}

bool isScrollContainer(const Box& box)
{
    const style::StyleBoxData& data = box.computed().box();
    return box.has(kBoxClipsOverflow) && data.overflowX != Keyword::Visible && data.overflowX != Keyword::Clip;
}

bool ratioHeightGrows(const Box& box, LayoutUnit containingHeight)
{
    LayoutUnit height;
    return box.computed().box().minHeight.isAuto() && !isScrollContainer(box) && !containsSize(box, false)
        && ratioHeight(box, box.width, containingHeight, height);
}

LayoutUnit lineHeightOf(const ComputedStyle& style, i32 normalLineSpacing)
{
    const Length& lineHeight = style.text().lineHeight;
    if (lineHeight.isNumber())
        return LayoutUnit::fromFloat(lineHeight.value() * style.fontSize());
    if (lineHeight.isKeyword())
        return LayoutUnit(normalLineSpacing);
    return LayoutUnit::fromFloat(lineHeight.resolve(style.fontSize()));
}

}
