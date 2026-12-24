#pragma once

#include "base/compiler.h"

namespace mh::net {

enum class IdnaStatus : u8 {
    Valid,
    Ignored,
    Mapped,
    Deviation,
    Disallowed,
};

struct IdnaRange {
    u32 start;
    u8 status;
    u8 length;
    u16 offset;
};

extern const IdnaRange kIdnaRanges[];
extern const usize kIdnaRangeCount;
extern const u32 kIdnaMappingData[];

}
