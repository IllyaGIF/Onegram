#include "platform/clock.h"

#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

#if defined(__APPLE__)
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach_time.h>
#elif defined(__ANDROID__)
#include <sys/system_properties.h>
#endif

namespace mh::platform {

#if defined(__APPLE__)

namespace {

u32 g_timebaseNumerator = 0;
u32 g_timebaseDenominator = 0;

void loadTimebase(u32& numerator, u32& denominator)
{
    denominator = __atomic_load_n(&g_timebaseDenominator, __ATOMIC_ACQUIRE);
    if (MH_LIKELY(denominator)) {
        numerator = __atomic_load_n(&g_timebaseNumerator, __ATOMIC_RELAXED);
        return;
    }
    mach_timebase_info_data_t info;
    mach_timebase_info(&info);
    numerator = info.denom ? info.numer : 1;
    denominator = info.denom ? info.denom * 1000 : 1000;
    __atomic_store_n(&g_timebaseNumerator, numerator, __ATOMIC_RELAXED);
    __atomic_store_n(&g_timebaseDenominator, denominator, __ATOMIC_RELEASE);
}

}

u64 monotonicMicroseconds()
{
    u32 numerator;
    u32 denominator;
    loadTimebase(numerator, denominator);
    u64 ticks = mach_absolute_time();
    if (numerator == 1)
        return ticks / denominator;
    u64 whole = ticks / denominator;
    u64 remainder = ticks % denominator;
    return whole * numerator + remainder * numerator / denominator;
}

#else

u64 monotonicMicroseconds()
{
    timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return static_cast<u64>(now.tv_sec) * 1000000u + static_cast<u64>(now.tv_nsec) / 1000u;
}

#endif

i64 wallClockSeconds()
{
    timeval now;
    gettimeofday(&now, nullptr);
    return static_cast<i64>(now.tv_sec);
}

double wallClockMilliseconds()
{
    timeval now;
    gettimeofday(&now, nullptr);
    return static_cast<double>(now.tv_sec) * 1000 + static_cast<double>(now.tv_usec) / 1000;
}

namespace {

bool copyTimeZone(const char* name, char* output, usize capacity)
{
    if (!name)
        return false;
    if (*name == ':')
        ++name;
    if (const char* zone = strstr(name, "zoneinfo/"))
        name = zone + 9;
    if (!*name || *name == '/' || strstr(name, ".."))
        return false;
    usize length = strlen(name);
    if (length >= capacity)
        return false;
    memcpy(output, name, length + 1);
    return true;
}

}

bool systemTimeZone(char* output, usize capacity)
{
    if (!capacity)
        return false;
    if (copyTimeZone(getenv("TZ"), output, capacity))
        return true;
#if defined(__APPLE__)
    CFTimeZoneRef zone = CFTimeZoneCopySystem();
    if (!zone)
        return false;
    CFStringRef name = CFTimeZoneGetName(zone);
    bool copied = name && CFStringGetCString(name, output, static_cast<CFIndex>(capacity), kCFStringEncodingUTF8);
    CFRelease(zone);
    return copied && *output;
#elif defined(__ANDROID__)
    char value[PROP_VALUE_MAX];
    return __system_property_get("persist.sys.timezone", value) > 0 && copyTimeZone(value, output, capacity);
#else
    char target[256];
    ssize_t length = readlink("/etc/localtime", target, sizeof(target) - 1);
    if (length <= 0)
        return false;
    target[length] = 0;
    return strstr(target, "zoneinfo/") && copyTimeZone(target, output, capacity);
#endif
}

}
