#pragma once

#include "base/string_view.h"

namespace mh::net {

bool matchesIntegrity(StringView metadata, const u8* data, usize length);

}
