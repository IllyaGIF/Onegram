#pragma once

#include "base/vector.h"
#include "style/computed_style.h"

namespace mh::style {

void appendCssNumber(Vector<char>& output, double value);
void serializeCssValue(const css::Value& value, Vector<char>& output);
void serializeWrittenValue(css::PropertyId property, const css::Value& value, Vector<char>& output);
bool serializeComputedValue(const ComputedStyle& style, css::PropertyId property, Vector<char>& output);

}
