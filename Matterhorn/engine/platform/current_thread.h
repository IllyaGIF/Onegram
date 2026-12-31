#pragma once

#include "base/compiler.h"

#include <pthread.h>

namespace mh::platform {

MH_ALWAYS_INLINE usize currentThread()
{
#if defined(__APPLE__) && defined(__arm__)
    usize pointer;
    asm("mrc p15, 0, %0, c13, c0, 3" : "=r"(pointer));
#if __IPHONE_OS_VERSION_MIN_REQUIRED < 30000
    if (MH_UNLIKELY(!pointer))
        asm("mov %0, r9" : "=r"(pointer));
#endif
    return pointer & ~static_cast<usize>(3);
#elif defined(__APPLE__) && defined(__aarch64__)
    usize pointer;
    asm("mrs %0, tpidrro_el0" : "=r"(pointer));
    return pointer & ~static_cast<usize>(7);
#else
    return reinterpret_cast<usize>(pthread_self());
#endif
}

}
