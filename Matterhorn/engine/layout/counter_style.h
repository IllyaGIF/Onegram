#pragma once

#include "base/string_view.h"
#include "css/property_data.h"

namespace mh::layout {

usize formatCounter(i32 value, css::Keyword style, char* output, usize capacity);
usize counterSuffix(css::Keyword style, char* output, usize capacity);
bool isSymbolicCounterStyle(css::Keyword style);

}
