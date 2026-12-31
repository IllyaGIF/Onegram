#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::media {

bool matchesMediaType(Span<const StringView> types, Span<const StringView> codecFamilies, StringView type, StringView codecs);

}
