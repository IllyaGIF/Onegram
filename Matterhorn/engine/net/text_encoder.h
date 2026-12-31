#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::net {

enum class Unmappable : u8 { Markup, EscapedMarkup };

bool encodeText(StringView text, StringView label, Unmappable unmappable, Vector<char>& output);
StringView outputEncodingName(StringView label);

}
