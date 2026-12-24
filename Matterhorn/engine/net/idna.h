#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::net {

bool domainToAscii(StringView domain, Vector<char>& output);

bool punycodeEncode(const u32* points, usize count, Vector<char>& output);
bool punycodeDecode(StringView input, Vector<u32>& output);

}
