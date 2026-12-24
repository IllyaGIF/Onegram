#pragma once

#include "base/string_view.h"

namespace mh::net {

bool parseHttpDate(StringView text, i64& secondsSinceEpoch);
i64 daysFromCivil(i64 year, u32 month, u32 day);

}
