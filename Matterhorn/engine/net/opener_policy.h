#pragma once

#include "net/http_headers.h"
#include "net/url.h"

namespace mh::net {

enum class OpenerPolicy : u8 { UnsafeNone, SameOriginAllowPopups, SameOrigin, SameOriginPlusCoep, NoopenerAllowPopups };

OpenerPolicy openerPolicy(const Url&, const HeaderList&);
bool openerPolicyRequiresNewGroup(OpenerPolicy current, const Url& currentOrigin, bool currentOpaque,
    OpenerPolicy response, const Url& responseOrigin, bool responseOpaque, bool initialAboutBlank);

}
