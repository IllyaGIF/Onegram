#pragma once

#include "base/string_view.h"

#include <quickjs.h>

namespace mh::script {

bool installCacheStorage(JSContext*, const char* profile, StringView origin, JSValueConst platformFunctions);
u64 cacheStorageUsage(const char* profile, StringView origin);
u64 cacheStorageQuota();

}
