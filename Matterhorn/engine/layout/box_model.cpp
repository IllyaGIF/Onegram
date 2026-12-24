#include "layout/box_model.h"
#include "style/transform_animation.h"
#include "style/computed_value.h"

#include <math.h>

namespace mh::layout {

using style::LengthType;
using style::Value;

LayoutUnit resolveLength(const Length& length, LayoutUnit basis)
{
    switch (length.type()) {
    case LengthType::Fixed:
        return LayoutUnit::fromFloat(length.value());
    case LengthType::Percent:
    case LengthType::Calc:
    case LengthType::Expression:
        return LayoutUnit::fromFloat(length.resolve(basis.isIndefinite() ? 0 : basis.toFloat()));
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

void resolveMargins(Box& box, LayoutUnit containingWidth)
{
    const style::StyleSurroundData& surround = box.computed().surround();
    box.margin = { resolveMargin(surround.marginTop, containingWidth), resolveMargin(surround.marginRight, containingWidth), resolveMargin(surround.marginBottom, containingWidth), resolveMargin(surround.marginLeft, containingWidth) };
    if (box.kind == BoxKind::TableCell || box.kind == BoxKind::TableRow || box.kind == BoxKind::TableSection || box.kind == BoxKind::TableColumn)
        box.margin = {};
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

LayoutUnit clampBorderBoxWidth(const Box& box, LayoutUnit width, LayoutUnit containingWidth)
{
    const style::StyleBoxData& data = box.computed().box();
    if (!isAutoSize(data.maxWidth) && !(data.maxWidth.hasPercent() && containingWidth.isIndefinite()))
        width = minUnit(width, specifiedToBorderBox(box, resolveLength(data.maxWidth, containingWidth), true));
    LayoutUnit minimum = borderPaddingWidth(box);
    if (!isAutoSize(data.minWidth) && !(data.minWidth.hasPercent() && containingWidth.isIndefinite()))
        minimum = maxUnit(minimum, specifiedToBorderBox(box, resolveLength(data.minWidth, containingWidth), true));
    return maxUnit(width, minimum);
}

LayoutUnit clampBorderBoxHeight(const Box& box, LayoutUnit height, LayoutUnit containingHeight)
{
    const style::StyleBoxData& data = box.computed().box();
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

bool containsSize(const Box& box, bool horizontal)
{
    const auto type = box.computed().box().containerType;
    if (type != Keyword::Size && type != Keyword::InlineSize)
        return false;
    if (!supportsSizeContainment(box))
        return false;
    return type == Keyword::Size || horizontal == (box.computed().text().writingMode == Keyword::HorizontalTb);
}

LayoutUnit containedIntrinsicSize(const Box& box, bool horizontal)
{
    const auto& style = box.computed().box();
    const auto* value = (horizontal ? style.containIntrinsicWidth : style.containIntrinsicHeight).get();
    if (value && value->kind == css::ValueKind::List && value->count)
        value = &value->items()[value->count - 1];
    return value && value->kind == css::ValueKind::Dimension && value->unit == css::Unit::Px
        ? LayoutUnit::fromFloat(value->number) : LayoutUnit();
}

bool resolveBorderBoxWidth(const Box& box, LayoutUnit containingWidth, LayoutUnit& width)
{
    const Length& specified = box.computed().box().width;
    if (isAutoSize(specified) || (specified.hasPercent() && containingWidth.isIndefinite()))
        return false;
    width = clampBorderBoxWidth(box, specifiedToBorderBox(box, maxUnit(LayoutUnit(), resolveLength(specified, containingWidth)), true), containingWidth);
    return true;
}

bool resolveBorderBoxHeight(const Box& box, LayoutUnit containingHeight, LayoutUnit& height)
{
    const Length& specified = box.computed().box().height;
    if (!isDefiniteHeight(specified, containingHeight)) {
        if (!containsSize(box, false))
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

bool sameVisualGeometry(const style::StyleVisualData& previous, const style::StyleVisualData& next)
{
    return transformed(previous) == transformed(next)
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
    if (&previous.font() != &next.font() || !sameTextGeometry(previous.text(), next.text()) || &previous.box() != &next.box()
        || &previous.surround() != &next.surround() || &previous.layout() != &next.layout() || &previous.rare() != &next.rare())
        return true;
    return !(previous.background().backgroundImage == next.background().backgroundImage)
        || !sameBorderGeometry(previous.border(), next.border())
        || !sameVisualGeometry(previous.visual(), next.visual());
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
    if (const auto* contain = style.box().contain.get()) {
        const auto* parts = contain->kind == css::ValueKind::List ? contain->items() : contain;
        const u32 count = contain->kind == css::ValueKind::List ? contain->count : 1;
        for (u32 i = 0; i < count; ++i) {
            const auto keyword = parts[i].keywordValue();
            if (keyword == Keyword::Paint || keyword == Keyword::Strict || keyword == Keyword::Content)
                return false;
        }
    }
    const auto allowedOverflow = [](style::Keyword value) { return value == Keyword::Visible || value == Keyword::Clip || value == Keyword::Invalid; };
    return visual.opacity == 1 && style.box().contentVisibility != Keyword::Hidden
        && allowedOverflow(style.box().overflowX) && allowedOverflow(style.box().overflowY)
        && visual.isolation != Keyword::Isolate && (visual.mixBlendMode == Keyword::Normal || visual.mixBlendMode == Keyword::Invalid)
        && !hasEffect(visual.filter.get()) && !hasEffect(visual.clipPath.get())
        && !hasEffect(visual.maskImage.get()) && !hasEffect(visual.clip.get());
}

bool establishesTransformContext(const Box& box)
{
    return hasBoxTransform(box) || hasPerspective(box) || (!box.has(kBoxAnonymous) &&
        box.kind != BoxKind::Inline && box.kind != BoxKind::Text && box.kind != BoxKind::LineBreak &&
        box.computed().visual().transformStyle == Keyword::Preserve3d);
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
        const ReplacedBox& replaced = static_cast<const ReplacedBox&>(box);
        if (replaced.intrinsicRatio > 0)
            return replaced.intrinsicRatio;
    }
    if (!ratio || ratio->kind != css::ValueKind::List || ratio->count != 2)
        return 0;
    float width = ratio->items()[0].number;
    float height = ratio->items()[1].number;
    if (width <= 0 || height <= 0)
        return 0;
    return width / height;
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

bool ratioHeightGrows(const Box& box, LayoutUnit containingHeight)
{
    LayoutUnit height;
    return box.computed().box().minHeight.isAuto() && !box.has(kBoxClipsOverflow) && !containsSize(box, false)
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
