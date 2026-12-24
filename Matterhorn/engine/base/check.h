#pragma once

#include "base/compiler.h"

namespace mh {

MH_NORETURN MH_COLD MH_NOINLINE void checkFailed(const char* file, int line, const char* expression);
MH_NORETURN MH_COLD MH_NOINLINE void outOfMemory(usize requested);

}

#define MH_CHECK(condition)                                     \
    do {                                                        \
        if (MH_UNLIKELY(!(condition)))                          \
            ::mh::checkFailed(__FILE__, __LINE__, #condition);  \
    } while (0)

#if defined(MH_DEBUG)
#define MH_DCHECK(condition) MH_CHECK(condition)
#else
#define MH_DCHECK(condition) \
    do {                     \
    } while (0)
#endif
