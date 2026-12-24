#pragma once

#include "layout/box.h"
#include "base/spatial_transform.h"

namespace mh::layout {

using style::Length;

LayoutUnit resolveLength(const Length& length, LayoutUnit basis);
LayoutUnit resolveMargin(const Length& length, LayoutUnit containingWidth);
bool isAutoSize(const Length& length);
bool isDefiniteHeight(const Length& length, LayoutUnit containingHeight);
void resolveBorderAndPadding(Box& box, LayoutUnit containingWidth);
void resolveMargins(Box& box, LayoutUnit containingWidth);
LayoutUnit borderPaddingWidth(const Box& box);
LayoutUnit borderPaddingHeight(const Box& box);
LayoutUnit specifiedToBorderBox(const Box& box, LayoutUnit specified, bool horizontal);
LayoutUnit clampBorderBoxWidth(const Box& box, LayoutUnit width, LayoutUnit containingWidth);
LayoutUnit clampBorderBoxHeight(const Box& box, LayoutUnit height, LayoutUnit containingHeight);
bool supportsSizeContainment(const Box& box);
bool containsSize(const Box& box, bool horizontal);
LayoutUnit containedIntrinsicSize(const Box& box, bool horizontal);

bool resolveBorderBoxWidth(const Box& box, LayoutUnit containingWidth, LayoutUnit& width);
bool resolveBorderBoxHeight(const Box& box, LayoutUnit containingHeight, LayoutUnit& height);
bool affectsLayout(const ComputedStyle& previous, const ComputedStyle& next);
bool hasBoxTransform(const Box& box);
bool hasPerspective(const Box& box);
bool preserves3D(const Box& box);
bool establishesTransformContext(const Box& box);
SpatialTransform styleSpatialTransform(const style::StyleVisualData& visual, const PlaneRect& reference,
    bool includeOrigin = true, bool individual = true);
bool serializeStyleTransform(const style::StyleVisualData& visual, const PlaneRect& reference, Vector<char>& output);
SpatialTransform boxSpatialTransform(const Box& box, float x = 0, float y = 0);
SpatialTransform childPerspective(const Box& box);
PlaneTransform boxTransform(const Box& box, float x = 0, float y = 0);
bool serializeBoxTransform(const Box& box, Vector<char>& output);
bool serializeBoxStyleTransform(const Box&, const style::StyleVisualData&, Vector<char>&);
bool isViewportFixed(const Box& box);
float aspectRatioOf(const Box& box);
bool ratioHeight(const Box& box, LayoutUnit width, LayoutUnit containingHeight, LayoutUnit& height);
bool ratioWidth(const Box& box, LayoutUnit height, LayoutUnit& width);
bool ratioHeightGrows(const Box& box, LayoutUnit containingHeight);
LayoutUnit lineHeightOf(const ComputedStyle& style, i32 normalLineSpacing);

}
