#pragma once

#include "css/value_parser.h"

namespace mh::css {

struct ColorContext {
    u32 currentColor;
    bool dark;
};

bool namedColor(StringView name, u32& rgba);
StringView writtenColorName(const Value& value);
bool parseColorToSrgb(StringView source, u32& rgba);
bool isSystemColor(Keyword keyword);
u32 systemColor(Keyword keyword, bool dark);
u32 colorDataToRgba(const ColorData& color);
u32 resolveColor(const Value& value, const ColorContext& context, Arena& scratch);
bool consumeInterpolationMethod(ValueStream& stream, ColorSpace& space, HueMethod& method);

}
