#pragma once

#include "css/color.h"
#include "style/style_types.h"

namespace mh::style {

struct ConversionContext {
    Arena& scratch;
    float fontSize { 16 };
    float parentFontSize { 16 };
    float rootFontSize { 16 };
    float lineHeight { 19.2f };
    float rootLineHeight { 19.2f };
    float viewportWidth { 320 };
    float viewportHeight { 480 };
    float containerWidth { -1 };
    float containerHeight { -1 };
    float containerInline { -1 };
    float containerBlock { -1 };
    bool vertical { false };
    float zoom { 1 };
    u32 currentColor { 0x000000ff };
    bool dark { false };
    u32 flags { 0 };
    const StringView* baseUrl { nullptr };
};

bool resolveLength(const Value& value, ConversionContext& context, double& pixels);
Length convertLength(const Value& value, ConversionContext& context);
Length convertBorderWidth(const Value& value, ConversionContext& context);
Length convertLineHeight(const Value& value, ConversionContext& context);
StyleColor convertColor(const Value& value, ConversionContext& context);
float convertNumber(const Value& value, ConversionContext& context);
i32 convertInteger(const Value& value, ConversionContext& context);
float convertFontSize(const Value& value, ConversionContext& context, bool monospace);
float convertFontWeight(const Value& value, float parentWeight);
float convertFontStretch(const Value& value);
Value computeTree(const Value& value, ConversionContext& context);
TreeRef convertTree(const Value& value, ConversionContext& context);

}
