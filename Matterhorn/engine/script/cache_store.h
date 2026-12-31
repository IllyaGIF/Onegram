#pragma once

#include "base/string_view.h"

#include "js/js.h"

namespace mh::script {

bool installCacheStorage(js::Context*, const char* profile, StringView origin, js::Value platformFunctions);
u64 cacheStorageUsage(const char* profile, StringView origin);
u64 cacheStorageQuota();

}
