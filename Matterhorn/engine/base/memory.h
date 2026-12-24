#pragma once

#include "base/compiler.h"

namespace mh {

enum class Pool : u8 {
    Base,
    Dom,
    Style,
    Layout,
    Script,
    Image,
    Raster,
    Font,
    Network,
    Count,
};

inline constexpr usize kPoolCount = static_cast<usize>(Pool::Count);

struct PoolStats {
    usize current;
    usize peak;
    usize limit;
    u32 liveAllocations;
};

enum class PressureLevel : u8 {
    Moderate,
    Critical,
};

using PressureHandler = usize (*)(Pool pool, PressureLevel level, usize bytesNeeded, void* context);

namespace memory {

void* allocate(Pool pool, usize size);
void* tryAllocate(Pool pool, usize size);
void* reallocate(Pool pool, void* pointer, usize oldSize, usize newSize);
void* tryReallocate(Pool pool, void* pointer, usize oldSize, usize newSize);
void deallocate(Pool pool, void* pointer, usize size);

void* tryAllocateSized(Pool pool, usize size);
void* tryAllocateSizedZeroed(Pool pool, usize count, usize size);
void* tryReallocateSized(Pool pool, void* pointer, usize newSize);
void deallocateSized(Pool pool, void* pointer);
usize allocationSize(const void* pointer);
bool reserveExternal(Pool pool, usize size);
void releaseExternal(Pool pool, usize size);

void setLimit(Pool pool, usize limit);
void setTotalLimit(usize limit);
PoolStats stats(Pool pool);
usize totalCurrent();
usize totalPeak();
void resetPeaks();

void setPressureHandler(PressureHandler handler, void* context);

class ThreadCache {
public:
    static constexpr u32 kClassCount = 39;

    ThreadCache();
    ~ThreadCache();

    ThreadCache(const ThreadCache&) = delete;
    ThreadCache& operator=(const ThreadCache&) = delete;

    static ThreadCache* current();
    void* take(usize blockSize);
    bool keep(void* pointer, usize blockSize);
    void trim();

private:
    struct Block {
        Block* next;
    };

    struct Class {
        Block* first { nullptr };
        usize bytes { 0 };
    };

    Class m_classes[kClassCount];
    usize m_bytes { 0 };
};

}

}
