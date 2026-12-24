#include "base/memory.h"

#include "base/check.h"
#include "base/utility.h"

#include <pthread.h>
#include <stdlib.h>
#include <string.h>

namespace mh::memory {

namespace {

constexpr usize kUnlimited = ~static_cast<usize>(0);

struct PoolState {
    usize current { 0 };
    usize peak { 0 };
    usize limit { kUnlimited };
    u32 liveAllocations { 0 };
};

constinit PoolState g_pools[kPoolCount];

usize g_totalCurrent = 0;
usize g_totalPeak = 0;
usize g_totalLimit = kUnlimited;
constexpr usize kFineQuantum = 16;
constexpr usize kFineLimit = 512;
constexpr usize kCoarseQuantum = 512;
constexpr usize kCoarseLimit = 4096;
constexpr u32 kFineClasses = kFineLimit / kFineQuantum;
constexpr usize kThreadCacheClassLimit = 256u << 10;
constexpr usize kThreadCacheLimit = 1536u << 10;

static_assert(kFineClasses + (kCoarseLimit - kFineLimit) / kCoarseQuantum == ThreadCache::kClassCount);

pthread_once_t g_threadCacheOnce = PTHREAD_ONCE_INIT;
pthread_key_t g_threadCacheKey;
bool g_threadCacheReady = false;
PressureHandler g_pressureHandler = nullptr;
void* g_pressureContext = nullptr;

MH_ALWAYS_INLINE usize loadRelaxed(const usize& value)
{
    return __atomic_load_n(&value, __ATOMIC_RELAXED);
}

MH_ALWAYS_INLINE void raisePeak(usize& peak, usize candidate)
{
    usize observed = __atomic_load_n(&peak, __ATOMIC_RELAXED);
    while (candidate > observed) {
        if (__atomic_compare_exchange_n(&peak, &observed, candidate, true, __ATOMIC_RELAXED, __ATOMIC_RELAXED))
            return;
    }
}

MH_ALWAYS_INLINE PoolState& state(Pool pool)
{
    usize index = static_cast<usize>(pool);
    MH_DCHECK(index < kPoolCount);
    return g_pools[index];
}

bool withinLimits(PoolState& pool, usize growth)
{
    usize poolCurrent = loadRelaxed(pool.current);
    usize poolLimit = loadRelaxed(pool.limit);
    if (poolCurrent > poolLimit || growth > poolLimit - poolCurrent)
        return false;
    usize totalCurrent = loadRelaxed(g_totalCurrent);
    usize totalLimit = loadRelaxed(g_totalLimit);
    return totalCurrent <= totalLimit && growth <= totalLimit - totalCurrent;
}

void createThreadCacheKey()
{
    MH_CHECK(pthread_key_create(&g_threadCacheKey, nullptr) == 0);
    __atomic_store_n(&g_threadCacheReady, true, __ATOMIC_RELEASE);
}

MH_ALWAYS_INLINE usize blockSizeFor(usize size)
{
    if (size <= kFineLimit)
        return size ? alignUp(size, kFineQuantum) : kFineQuantum;
    return size <= kCoarseLimit ? alignUp(size, kCoarseQuantum) : size;
}

MH_ALWAYS_INLINE u32 classFor(usize blockSize)
{
    return static_cast<u32>(blockSize <= kFineLimit ? blockSize / kFineQuantum - 1
        : kFineClasses + (blockSize - kFineLimit) / kCoarseQuantum - 1);
}

bool relievePressure(Pool pool, usize growth)
{
    if (ThreadCache* cache = ThreadCache::current())
        cache->trim();
    PressureHandler handler = __atomic_load_n(&g_pressureHandler, __ATOMIC_ACQUIRE);
    if (!handler)
        return false;
    void* context = __atomic_load_n(&g_pressureContext, __ATOMIC_ACQUIRE);
    PoolState& poolState = state(pool);
    handler(pool, PressureLevel::Moderate, growth, context);
    if (withinLimits(poolState, growth))
        return true;
    handler(pool, PressureLevel::Critical, growth, context);
    return withinLimits(poolState, growth);
}

bool admit(Pool pool, usize growth)
{
    PoolState& poolState = state(pool);
    if (MH_LIKELY(withinLimits(poolState, growth)))
        return true;
    return relievePressure(pool, growth);
}

void recordGrowth(Pool pool, usize bytes, i32 allocationDelta)
{
    PoolState& poolState = state(pool);
    usize poolNow = __atomic_add_fetch(&poolState.current, bytes, __ATOMIC_RELAXED);
    raisePeak(poolState.peak, poolNow);
    usize totalNow = __atomic_add_fetch(&g_totalCurrent, bytes, __ATOMIC_RELAXED);
    raisePeak(g_totalPeak, totalNow);
    if (allocationDelta)
        __atomic_add_fetch(&poolState.liveAllocations, static_cast<u32>(allocationDelta), __ATOMIC_RELAXED);
}

void recordShrink(Pool pool, usize bytes, u32 allocationsReleased)
{
    PoolState& poolState = state(pool);
    MH_DCHECK(loadRelaxed(poolState.current) >= bytes);
    __atomic_sub_fetch(&poolState.current, bytes, __ATOMIC_RELAXED);
    __atomic_sub_fetch(&g_totalCurrent, bytes, __ATOMIC_RELAXED);
    if (allocationsReleased)
        __atomic_sub_fetch(&poolState.liveAllocations, allocationsReleased, __ATOMIC_RELAXED);
}

void* allocateBlock(usize blockSize)
{
    if (blockSize <= kCoarseLimit) {
        ThreadCache* cache = ThreadCache::current();
        if (void* pointer = cache ? cache->take(blockSize) : nullptr)
            return pointer;
    }
    return malloc(blockSize);
}

void releaseBlock(void* pointer, usize blockSize)
{
    if (blockSize <= kCoarseLimit) {
        ThreadCache* cache = ThreadCache::current();
        if (cache && cache->keep(pointer, blockSize))
            return;
    }
    free(pointer);
}

void* resizeBlock(void* pointer, usize oldBlock, usize newBlock)
{
    if (oldBlock == newBlock)
        return pointer;
    if (oldBlock > kCoarseLimit || newBlock > kCoarseLimit || !ThreadCache::current())
        return realloc(pointer, newBlock);
    void* resized = allocateBlock(newBlock);
    if (!resized)
        return nullptr;
    memcpy(resized, pointer, oldBlock < newBlock ? oldBlock : newBlock);
    releaseBlock(pointer, oldBlock);
    return resized;
}

}

ThreadCache::ThreadCache()
{
    pthread_once(&g_threadCacheOnce, createThreadCacheKey);
    pthread_setspecific(g_threadCacheKey, this);
}

ThreadCache::~ThreadCache()
{
    pthread_setspecific(g_threadCacheKey, nullptr);
    trim();
}

ThreadCache* ThreadCache::current()
{
    return __atomic_load_n(&g_threadCacheReady, __ATOMIC_ACQUIRE) ? static_cast<ThreadCache*>(pthread_getspecific(g_threadCacheKey)) : nullptr;
}

void* ThreadCache::take(usize blockSize)
{
    Class& entry = m_classes[classFor(blockSize)];
    Block* block = entry.first;
    if (!block)
        return nullptr;
    entry.first = block->next;
    entry.bytes -= blockSize;
    m_bytes -= blockSize;
    return block;
}

bool ThreadCache::keep(void* pointer, usize blockSize)
{
    Class& entry = m_classes[classFor(blockSize)];
    if (entry.bytes + blockSize > kThreadCacheClassLimit || m_bytes + blockSize > kThreadCacheLimit)
        return false;
    Block* block = static_cast<Block*>(pointer);
    block->next = entry.first;
    entry.first = block;
    entry.bytes += blockSize;
    m_bytes += blockSize;
    return true;
}

void ThreadCache::trim()
{
    for (Class& entry : m_classes) {
        while (Block* block = entry.first) {
            entry.first = block->next;
            free(block);
        }
        entry.bytes = 0;
    }
    m_bytes = 0;
}

void* tryAllocate(Pool pool, usize size)
{
    if (!admit(pool, size))
        return nullptr;
    const usize blockSize = blockSizeFor(size);
    void* pointer = allocateBlock(blockSize);
    if (MH_UNLIKELY(!pointer)) {
        if (!relievePressure(pool, size))
            return nullptr;
        pointer = allocateBlock(blockSize);
        if (!pointer)
            return nullptr;
    }
    recordGrowth(pool, size, 1);
    return pointer;
}

void* allocate(Pool pool, usize size)
{
    void* pointer = tryAllocate(pool, size);
    if (MH_UNLIKELY(!pointer))
        outOfMemory(size);
    return pointer;
}

void* tryReallocate(Pool pool, void* pointer, usize oldSize, usize newSize)
{
    if (!pointer)
        return tryAllocate(pool, newSize);
    if (newSize > oldSize && !admit(pool, newSize - oldSize))
        return nullptr;
    const usize oldBlock = blockSizeFor(oldSize);
    const usize newBlock = blockSizeFor(newSize);
    void* resized = resizeBlock(pointer, oldBlock, newBlock);
    if (MH_UNLIKELY(!resized)) {
        if (newSize <= oldSize || !relievePressure(pool, newSize - oldSize))
            return nullptr;
        resized = resizeBlock(pointer, oldBlock, newBlock);
        if (!resized)
            return nullptr;
    }
    if (newSize > oldSize)
        recordGrowth(pool, newSize - oldSize, 0);
    else if (oldSize > newSize)
        recordShrink(pool, oldSize - newSize, 0);
    return resized;
}

void* reallocate(Pool pool, void* pointer, usize oldSize, usize newSize)
{
    void* resized = tryReallocate(pool, pointer, oldSize, newSize);
    if (MH_UNLIKELY(!resized))
        outOfMemory(newSize);
    return resized;
}

void deallocate(Pool pool, void* pointer, usize size)
{
    if (!pointer)
        return;
    releaseBlock(pointer, blockSizeFor(size));
    recordShrink(pool, size, 1);
}

namespace {

constexpr usize kSizeHeader = kMaxAlign;

usize storedSize(const void* pointer)
{
    usize size;
    memcpy(&size, static_cast<const u8*>(pointer) - kSizeHeader, sizeof(size));
    return size;
}

void* stampSize(void* block, usize size)
{
    memcpy(block, &size, sizeof(size));
    return static_cast<u8*>(block) + kSizeHeader;
}

}

void* tryAllocateSized(Pool pool, usize size)
{
    if (size > ~static_cast<usize>(0) - kSizeHeader)
        return nullptr;
    void* block = tryAllocate(pool, size + kSizeHeader);
    return block ? stampSize(block, size) : nullptr;
}

void* tryAllocateSizedZeroed(Pool pool, usize count, usize size)
{
    if (size && count > (~static_cast<usize>(0) - kSizeHeader) / size)
        return nullptr;
    usize total = count * size;
    void* pointer = tryAllocateSized(pool, total);
    if (pointer)
        memset(pointer, 0, total);
    return pointer;
}

void* tryReallocateSized(Pool pool, void* pointer, usize newSize)
{
    if (!pointer)
        return tryAllocateSized(pool, newSize);
    if (newSize > ~static_cast<usize>(0) - kSizeHeader)
        return nullptr;
    usize oldSize = storedSize(pointer);
    void* block = tryReallocate(pool, static_cast<u8*>(pointer) - kSizeHeader, oldSize + kSizeHeader, newSize + kSizeHeader);
    return block ? stampSize(block, newSize) : nullptr;
}

void deallocateSized(Pool pool, void* pointer)
{
    if (!pointer)
        return;
    deallocate(pool, static_cast<u8*>(pointer) - kSizeHeader, storedSize(pointer) + kSizeHeader);
}

usize allocationSize(const void* pointer)
{
    return pointer ? storedSize(pointer) : 0;
}

bool reserveExternal(Pool pool, usize size)
{
    if (!admit(pool, size))
        return false;
    recordGrowth(pool, size, 1);
    return true;
}

void releaseExternal(Pool pool, usize size)
{
    recordShrink(pool, size, 1);
}

void setLimit(Pool pool, usize limit)
{
    __atomic_store_n(&state(pool).limit, limit, __ATOMIC_RELAXED);
}

void setTotalLimit(usize limit)
{
    __atomic_store_n(&g_totalLimit, limit, __ATOMIC_RELAXED);
}

PoolStats stats(Pool pool)
{
    PoolState& poolState = state(pool);
    return PoolStats {
        loadRelaxed(poolState.current),
        loadRelaxed(poolState.peak),
        loadRelaxed(poolState.limit),
        __atomic_load_n(&poolState.liveAllocations, __ATOMIC_RELAXED),
    };
}

usize totalCurrent()
{
    return loadRelaxed(g_totalCurrent);
}

usize totalPeak()
{
    return loadRelaxed(g_totalPeak);
}

void resetPeaks()
{
    for (PoolState& poolState : g_pools)
        __atomic_store_n(&poolState.peak, loadRelaxed(poolState.current), __ATOMIC_RELAXED);
    __atomic_store_n(&g_totalPeak, loadRelaxed(g_totalCurrent), __ATOMIC_RELAXED);
}

void setPressureHandler(PressureHandler handler, void* context)
{
    __atomic_store_n(&g_pressureContext, context, __ATOMIC_RELEASE);
    __atomic_store_n(&g_pressureHandler, handler, __ATOMIC_RELEASE);
}

}
