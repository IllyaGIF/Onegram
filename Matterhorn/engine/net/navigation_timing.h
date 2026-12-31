#pragma once

#include "net/http_transaction.h"
#include "platform/clock.h"

namespace mh::net {

struct NavigationTiming {
    u64 start { platform::monotonicMicroseconds() };
    double timeOrigin { platform::wallClockMilliseconds() };
    u64 fetchStart { 0 };
    u64 requestStart { 0 };
    u64 encodedSize { 0 };
    u64 decodedSize { 0 };
    HttpProtocol protocol { HttpProtocol::None };
    u64 responseStart { 0 };
    u64 responseEnd { 0 };
    u64 interactive { 0 };
    u64 contentLoadedStart { 0 };
    u64 contentLoadedEnd { 0 };
    u64 complete { 0 };
    u64 loadStart { 0 };
    u64 loadEnd { 0 };
    u32 type { 0 };
    u32 redirects { 0 };

    double relative(u64 point) const { return point ? static_cast<double>(point - start) / 1000 : -1; }
};

}
