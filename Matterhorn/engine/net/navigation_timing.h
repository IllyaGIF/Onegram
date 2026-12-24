#pragma once

#include "platform/clock.h"

namespace mh::net {

struct NavigationTiming {
    u64 start { platform::monotonicMicroseconds() };
    double timeOrigin { platform::wallClockMilliseconds() };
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
