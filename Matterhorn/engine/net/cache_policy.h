#pragma once

#include "net/http_headers.h"

namespace mh::net {

struct CacheControl {
    i64 maxAge { -1 };
    i64 staleWhileRevalidate { 0 };
    bool noStore { false };
    bool noCache { false };
    bool mustRevalidate { false };
    bool immutable { false };
};

CacheControl parseCacheControl(const HeaderList& headers);

bool isHeuristicallyCacheable(u16 status);
bool isStorableResponse(u16 status, const HeaderList& headers, const CacheControl& control);
i64 freshnessLifetime(u16 status, const HeaderList& headers, const CacheControl& control);
i64 currentAge(const HeaderList& headers, i64 requestTime, i64 responseTime, i64 now);
bool hasValidators(const HeaderList& headers);
bool isUnstorableHeader(StringView name);

}
