#pragma once

#include "base/vector.h"
#include "css/property_data.h"

namespace mh::css {

bool serializeShorthand(PropertyId shorthand, const StringView* longhands, StringView currentColor, Vector<char>& output);
bool serializeWrittenShorthand(PropertyId shorthand, const StringView* longhands, Vector<char>& output);

}
