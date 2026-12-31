#pragma once

#include "base/vector.h"
#include "net/url.h"

namespace mh::net {

enum class RequestDestination : u8 {
    Empty,
    Document,
    Iframe,
    Image,
    Script,
    Style,
    Font,
    Media,
    Track,
    Manifest,
    Worker,
};

enum class RequestMode : u8 {
    NoCors,
    Cors,
    SameOrigin,
    Navigate,
};

enum class ReferrerPolicy : u8 {
    NoReferrer,
    NoReferrerWhenDowngrade,
    SameOrigin,
    Origin,
    StrictOrigin,
    OriginWhenCrossOrigin,
    StrictOriginWhenCrossOrigin,
    UnsafeUrl,
};

enum class FetchSite : u8 {
    None,
    SameOrigin,
    SameSite,
    CrossSite,
};

bool isSameOrigin(const Url& a, const Url& b);
bool isSameSite(const Url& a, const Url& b);
FetchSite classifySite(const Url& initiator, const Url& target);
bool computeReferrer(const Url& referrer, const Url& target, ReferrerPolicy policy, Vector<char, Pool::Network>& out);
bool hidesOrigin(const Url& origin, const Url& target, ReferrerPolicy policy);
ReferrerPolicy parseReferrerPolicy(StringView value, ReferrerPolicy fallback);
StringView destinationName(RequestDestination destination);
StringView modeName(RequestMode mode);
StringView siteName(FetchSite site);
StringView acceptFor(RequestDestination destination);

}
