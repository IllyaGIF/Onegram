#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <memory>
#include <optional>
#include <Availability.h>
#include <errno.h>
#include <mach/mach_time.h>
#include <sys/time.h>
#include <time.h>
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 100000
typedef int clockid_t;
#define CLOCK_REALTIME 0
#define CLOCK_MONOTONIC 6
#endif
inline int ClockTime(clockid_t clock, struct timespec* now) {
  if (clock == CLOCK_REALTIME) {
    struct timeval value;
    if (gettimeofday(&value, nullptr) != 0) return -1;
    now->tv_sec = value.tv_sec;
    now->tv_nsec = value.tv_usec * 1000;
    return 0;
  }
  if (clock != CLOCK_MONOTONIC) {
    errno = EINVAL;
    return -1;
  }
  static const mach_timebase_info_data_t scale = [] {
    mach_timebase_info_data_t value;
    mach_timebase_info(&value);
    return value;
  }();
  const uint64_t ticks = mach_absolute_time();
  const uint64_t nanoseconds = ticks / scale.denom * scale.numer + ticks % scale.denom * scale.numer / scale.denom;
  now->tv_sec = static_cast<time_t>(nanoseconds / 1000000000);
  now->tv_nsec = static_cast<long>(nanoseconds % 1000000000);
  return 0;
}
#define clock_gettime ClockTime
