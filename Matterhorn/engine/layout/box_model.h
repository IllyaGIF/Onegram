#pragma once

#include "layout/box.h"
#include "base/spatial_transform.h"

namespace mh::text {
class FontCascade;
class ShapeResult;
}

namespace mh::layout {

using style::Length;

LayoutUnit resolveLength(const Length& length, LayoutUnit basis);
LayoutUnit resolveMargin(const Length& length, LayoutUnit containingWidth);
class LayoutContext;

bool isAutoSize(const Length& length);
bool isBulletStyle(Keyword style);
bool fillsAvailableSpace(const Length& length);
bool isDefiniteHeight(const Length& length, LayoutUnit containingHeight);
void resolveBorderAndPadding(Box& box, LayoutUnit containingWidth);
void resolveMargins(Box& box, LayoutUnit containingWidth);
LayoutUnit borderPaddingWidth(const Box& box);
LayoutUnit borderPaddingHeight(const Box& box);
LayoutUnit specifiedToBorderBox(const Box& box, LayoutUnit specified, bool horizontal);
bool resolveWidthLimit(Box& box, LayoutContext& context, const Length& limit, LayoutUnit containingWidth, LayoutUnit& width);
LayoutUnit clampBorderBoxWidth(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit containingWidth);
LayoutUnit clampBorderBoxWidth(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit containingWidth, LayoutUnit fitWidth);
LayoutUnit limitByContentHeight(const Box& box, LayoutUnit height, LayoutUnit contentHeight);
LayoutUnit clampBorderBoxHeight(const Box& box, LayoutUnit height, LayoutUnit containingHeight);
bool supportsSizeContainment(const Box& box);
inline bool hasContainValue(const style::StyleBoxData& data)
{
    const css::Value* value = data.contain.get();
    return value && !value->isKeyword(Keyword::None);
}
bool containsSizeExplicitly(const Box& box, bool horizontal);
inline bool containsSize(const Box& box, bool horizontal)
{
    const auto& data = box.computed().box();
    return (hasContainValue(data) || (data.containerType != Keyword::Invalid && data.containerType != Keyword::Normal) || data.contentVisibility == Keyword::Hidden) && containsSizeExplicitly(box, horizontal);
}
bool containsLayout(const style::StyleBoxData& data);
LayoutUnit containedIntrinsicSize(const Box& box, bool horizontal);

bool resolveBorderBoxWidth(Box& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit& width);
bool resolveBorderBoxHeight(const Box& box, LayoutUnit containingHeight, LayoutUnit& height);
bool affectsLayout(const ComputedStyle& previous, const ComputedStyle& next);
bool affectsDecoratedText(const ComputedStyle& previous, const ComputedStyle& next);
bool hasBoxTransform(const Box& box);
bool hasPerspective(const Box& box);
bool preserves3D(const Box& box);
bool establishesTransformContext(const Box& box);
bool announcesZIndex(const ComputedStyle& style);
bool hasStackingEffect(const ComputedStyle& style);
Box* containingBlockFor(const Box& box);
SpatialTransform styleSpatialTransform(const style::StyleVisualData& visual, const PlaneRect& reference,
    bool includeOrigin = true, bool individual = true);
bool serializeStyleTransform(const style::StyleVisualData& visual, const PlaneRect& reference, Vector<char>& output);
SpatialTransform boxSpatialTransform(const Box& box, float x = 0, float y = 0);
SpatialTransform childPerspective(const Box& box);
PlaneTransform boxTransform(const Box& box, float x = 0, float y = 0);
bool serializeBoxTransform(const Box& box, Vector<char>& output);
bool serializeGridTracks(const Box& box, bool columns, Vector<char>& output);
bool serializeBoxStyleTransform(const Box&, const style::StyleVisualData&, Vector<char>&);
bool isViewportFixed(const Box& box);
float aspectRatioOf(const Box& box);
struct ScrollDirections {
    bool fromRight;
    bool fromBottom;
};

ScrollDirections scrollDirections(const Box& box);
bool sizesFromTracks(const Box& box, bool horizontal);
i32 parseInteger(StringView text, bool& ok);
u32 lineClampOf(const ComputedStyle& style);
Keyword flexDirectionOf(const ComputedStyle& style);
float replacedRatio(const Box& box);
bool inQuirksMode(const Box& box);
bool inStandardsMode(const Box& box);
bool ratioHeight(const Box& box, LayoutUnit width, LayoutUnit containingHeight, LayoutUnit& height);
bool ratioWidth(const Box& box, LayoutUnit height, LayoutUnit& width);
bool isScrollContainer(const Box& box);
bool isTextField(const Box& box);
bool holdsFieldText(const Box& box);
void fieldText(dom::Element* element, Vector<u16>& text);
bool readsRightToLeft(const Box& box, const Vector<u16>& text, LayoutContext& context);
float shapeFieldLine(const Vector<u16>& text, u32 start, u32 end, bool rtl, text::FontCascade& fonts, LayoutContext& context, Vector<text::ShapeResult>& runs);
float fieldLineStart(const Box& box, Keyword align, float available, float width, bool rtl);
u32 fieldOffsetAt(const Box& box, float x, LayoutContext& context);
LayoutUnit fieldOverflow(const Box& box, LayoutContext& context);
float fieldScroll(const Box& box, float overflow);
bool ratioHeightGrows(const Box& box, LayoutUnit containingHeight);
LayoutUnit lineHeightOf(const ComputedStyle& style, i32 normalLineSpacing);

}
