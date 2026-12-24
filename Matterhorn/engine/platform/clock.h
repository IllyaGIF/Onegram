#pragma once

#include "base/compiler.h"

namespace mh::platform {

u64 monotonicMicroseconds();

inline u64 monotonicMilliseconds()
{
    return monotonicMicroseconds() / 1000;
}

i64 wallClockSeconds();
double wallClockMilliseconds();
bool systemTimeZone(char* output, usize capacity);

}
