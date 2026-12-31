#include "base/memory.h"

#include "base/check.h"
#include "base/utility.h"
#include "platform/current_thread.h"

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
#if defined(__has_feature)
#if __has_feature(address_sanitizer)
#define MH_ADDRESS_SANITIZER 1
#endif
#endif
#if defined(MH_ADDRESS_SANITIZER)
constexpr usize kThreadCacheClassLimit = 0;
#else
constexpr usize kThreadCacheClassLimit = 256u << 10;
#endif
constexpr usize kThreadCacheLimit = 1536u << 10;
constexpr isize kLedgerBalance = 32u << 10;

static_assert(kFineClasses + (kCoarseLimit - kFineLimit) / kCoarseQuantum == ThreadCache::kClassCount);

pthread_once_t g_threadCacheOnce = PTHREAD_ONCE_INIT;
pthread_key_t g_threadCacheKey;
usize g_threadCacheSlot = 0;
PressureHandler g_pressureHandler = nullptr;
void* g_pressureContext = nullptr;
GrowthHandler g_growthHandler = nullptr;
void* g_growthContext = nullptr;
usize g_growth = 0;
constexpr usize kGrowthStep = 8u << 20;

MH_ALWAYS_INLINE usize loadRelaxed(const usize& value)
{
    return __atomic_load_n(&value, __ATOMIC_RELAXED);
}

MH_ALWAYS_INLINE usize loadBalance(const usize& value)
{
    const usize balance = loadRelaxed(value);
    return static_cast<isize>(balance) > 0 ? balance : 0;
}

MH_ALWAYS_INLINE void raisePeak(usize& peak, usize candidate)
{
    if (static_cast<isize>(candidate) <= 0)
        return;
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

MH_ALWAYS_INLINE bool fits(const usize& current, usize limit, usize growth)
{
    if (MH_LIKELY(limit == kUnlimited))
        return true;
    const usize used = loadBalance(current);
    return used <= limit && growth <= limit - used;
}

MH_ALWAYS_INLINE bool withinLimits(PoolState& pool, usize growth)
{
    return fits(pool.current, loadRelaxed(pool.limit), growth) && fits(g_totalCurrent, loadRelaxed(g_totalLimit), growth);
}

void createThreadCacheKey()
{
    MH_CHECK(pthread_key_create(&g_threadCacheKey, nullptr) == 0);
    __atomic_store_n(&g_threadCacheSlot, static_cast<usize>(g_threadCacheKey) + 1, __ATOMIC_RELAXED);
}

constexpr usize kBindingThread = 1;
ThreadCache* g_boundCache = nullptr;
usize g_boundThread = 0;

MH_ALWAYS_INLINE ThreadCache* currentCache()
{
    if (MH_LIKELY(platform::currentThread() == loadRelaxed(g_boundThread)))
        return g_boundCache;
    const usize slot = __atomic_load_n(&g_threadCacheSlot, __ATOMIC_RELAXED);
    return MH_LIKELY(slot) ? static_cast<ThreadCache*>(pthread_getspecific(static_cast<pthread_key_t>(slot - 1))) : nullptr;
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

enum class Shortage : u8 { Limit, System };

bool relievePressure(Pool pool, usize growth, Shortage shortage)
{
    if (ThreadCache* cache = ThreadCache::current())
        cache->trim();
    PoolState& poolState = state(pool);
    PressureHandler handler = __atomic_load_n(&g_pressureHandler, __ATOMIC_ACQUIRE);
    if (!handler)
        return withinLimits(poolState, growth);
    void* context = __atomic_load_n(&g_pressureContext, __ATOMIC_ACQUIRE);
    handler(pool, PressureLevel::Moderate, growth, context);
    if (shortage == Shortage::Limit && withinLimits(poolState, growth))
        return true;
    handler(pool, PressureLevel::Critical, growth, context);
    return withinLimits(poolState, growth);
}

MH_ALWAYS_INLINE bool admit(Pool pool, usize growth)
{
    PoolState& poolState = state(pool);
    if (MH_LIKELY(withinLimits(poolState, growth)))
        return true;
    return relievePressure(pool, growth, Shortage::Limit);
}

void publish(PoolState& poolState, usize bytes, u32 allocations)
{
    raisePeak(poolState.peak, __atomic_add_fetch(&poolState.current, bytes, __ATOMIC_RELAXED));
    raisePeak(g_totalPeak, __atomic_add_fetch(&g_totalCurrent, bytes, __ATOMIC_RELAXED));
    if (allocations)
        __atomic_add_fetch(&poolState.liveAllocations, allocations, __ATOMIC_RELAXED);
    if (static_cast<isize>(bytes) > 0)
        noteGrowth(bytes);
}

}

MH_ALWAYS_INLINE void ThreadCache::record(ThreadCache* cache, Pool pool, usize bytes, u32 allocations)
{
    PoolState& poolState = state(pool);
    if (MH_UNLIKELY(!cache)) {
        publish(poolState, bytes, allocations);
        return;
    }
    Entry& entry = cache->m_ledger[static_cast<usize>(pool)];
    entry.bytes += bytes;
    entry.allocations += allocations;
    const isize balance = static_cast<isize>(entry.bytes);
    if (MH_UNLIKELY(balance > kLedgerBalance || balance < -kLedgerBalance))
        cache->settle(pool);
}

void ThreadCache::settle(Pool pool)
{
    Entry& entry = m_ledger[static_cast<usize>(pool)];
    publish(state(pool), entry.bytes, entry.allocations);
    entry = {};
}

void ThreadCache::settleAll()
{
    for (usize pool = 0; pool < kPoolCount; ++pool)
        settle(static_cast<Pool>(pool));
}

MH_ALWAYS_INLINE void* ThreadCache::take(usize blockSize)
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

MH_ALWAYS_INLINE bool ThreadCache::keep(void* pointer, usize blockSize)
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

MH_ALWAYS_INLINE void* ThreadCache::allocateBlock(ThreadCache* cache, usize blockSize)
{
    if (cache && blockSize <= kCoarseLimit) {
        if (void* pointer = cache->take(blockSize))
            return pointer;
    }
    return malloc(blockSize);
}

MH_ALWAYS_INLINE void ThreadCache::releaseBlock(ThreadCache* cache, void* pointer, usize blockSize)
{
    if (!(cache && blockSize <= kCoarseLimit && cache->keep(pointer, blockSize)))
        free(pointer);
}

void* ThreadCache::resizeBlock(ThreadCache* cache, void* pointer, usize oldBlock, usize newBlock)
{
    if (oldBlock == newBlock)
        return pointer;
    if (oldBlock > kCoarseLimit || newBlock > kCoarseLimit || !cache)
        return realloc(pointer, newBlock);
    void* resized = allocateBlock(cache, newBlock);
    if (!resized)
        return nullptr;
    memcpy(resized, pointer, oldBlock < newBlock ? oldBlock : newBlock);
    releaseBlock(cache, pointer, oldBlock);
    return resized;
}

ThreadCache::ThreadCache()
{
    pthread_once(&g_threadCacheOnce, createThreadCacheKey);
    pthread_setspecific(g_threadCacheKey, this);
}

void ThreadCache::bindToThread()
{
    usize unbound = 0;
    if (!__atomic_compare_exchange_n(&g_boundThread, &unbound, kBindingThread, false, __ATOMIC_ACQUIRE, __ATOMIC_RELAXED))
        return;
    g_boundCache = this;
    __atomic_store_n(&g_boundThread, platform::currentThread(), __ATOMIC_RELEASE);
}

ThreadCache::~ThreadCache()
{
    if (loadRelaxed(g_boundThread) == platform::currentThread()) {
        g_boundCache = nullptr;
        __atomic_store_n(&g_boundThread, 0, __ATOMIC_RELEASE);
    }
    pthread_setspecific(g_threadCacheKey, nullptr);
    settleAll();
    trim();
}

ThreadCache* ThreadCache::current()
{
    return currentCache();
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
    if (MH_UNLIKELY(!admit(pool, size)))
        return nullptr;
    ThreadCache* cache = currentCache();
    const usize blockSize = blockSizeFor(size);
    void* pointer = ThreadCache::allocateBlock(cache, blockSize);
    if (MH_UNLIKELY(!pointer)) {
        if (!relievePressure(pool, size, Shortage::System))
            return nullptr;
        pointer = ThreadCache::allocateBlock(cache, blockSize);
        if (!pointer)
            return nullptr;
    }
    ThreadCache::record(cache, pool, size, 1);
    return pointer;
}

void* allocate(Pool pool, usize size)
{
    void* pointer = tryAllocate(pool, size);
    if (MH_UNLIKELY(!pointer) && relievePressure(pool, 0, Shortage::System))
        pointer = tryAllocate(pool, size);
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
    ThreadCache* cache = currentCache();
    const usize oldBlock = blockSizeFor(oldSize);
    const usize newBlock = blockSizeFor(newSize);
    void* resized = ThreadCache::resizeBlock(cache, pointer, oldBlock, newBlock);
    if (MH_UNLIKELY(!resized)) {
        if (newSize <= oldSize || !relievePressure(pool, newSize - oldSize, Shortage::System))
            return nullptr;
        resized = ThreadCache::resizeBlock(cache, pointer, oldBlock, newBlock);
        if (!resized)
            return nullptr;
    }
    if (newSize != oldSize)
        ThreadCache::record(cache, pool, newSize - oldSize, 0);
    return resized;
}

void* reallocate(Pool pool, void* pointer, usize oldSize, usize newSize)
{
    void* resized = tryReallocate(pool, pointer, oldSize, newSize);
    if (MH_UNLIKELY(!resized) && relievePressure(pool, 0, Shortage::System))
        resized = tryReallocate(pool, pointer, oldSize, newSize);
    if (MH_UNLIKELY(!resized))
        outOfMemory(newSize);
    return resized;
}

void deallocate(Pool pool, void* pointer, usize size)
{
    if (!pointer)
        return;
    ThreadCache* cache = currentCache();
    ThreadCache::releaseBlock(cache, pointer, blockSizeFor(size));
    ThreadCache::record(cache, pool, ~size + 1, ~0u);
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

void* createForeignObject(usize size)
{
    if (size > ~static_cast<usize>(0) - kSizeHeader)
        return nullptr;
    const usize blockSize = blockSizeFor(size + kSizeHeader);
    void* block = ThreadCache::allocateBlock(currentCache(), blockSize);
    return MH_LIKELY(block) ? stampSize(block, blockSize) : nullptr;
}

void destroyForeignObject(void* object)
{
    if (object)
        ThreadCache::releaseBlock(currentCache(), static_cast<u8*>(object) - kSizeHeader, storedSize(object));
}

bool reserveExternal(Pool pool, usize size)
{
    if (!admit(pool, size))
        return false;
    ThreadCache::record(currentCache(), pool, size, 1);
    return true;
}

void releaseExternal(Pool pool, usize size)
{
    ThreadCache::record(currentCache(), pool, ~size + 1, ~0u);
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
    if (ThreadCache* cache = currentCache())
        cache->settle(pool);
    PoolState& poolState = state(pool);
    return PoolStats {
        loadBalance(poolState.current),
        loadRelaxed(poolState.peak),
        loadRelaxed(poolState.limit),
        __atomic_load_n(&poolState.liveAllocations, __ATOMIC_RELAXED),
    };
}

usize totalCurrent()
{
    if (ThreadCache* cache = currentCache())
        cache->settleAll();
    return loadBalance(g_totalCurrent);
}

usize totalPeak()
{
    return loadRelaxed(g_totalPeak);
}

void resetPeaks()
{
    for (PoolState& poolState : g_pools)
        __atomic_store_n(&poolState.peak, loadBalance(poolState.current), __ATOMIC_RELAXED);
    __atomic_store_n(&g_totalPeak, loadBalance(g_totalCurrent), __ATOMIC_RELAXED);
}

void setGrowthHandler(GrowthHandler handler, void* context)
{
    __atomic_store_n(&g_growthContext, context, __ATOMIC_RELEASE);
    __atomic_store_n(&g_growthHandler, handler, __ATOMIC_RELEASE);
}

void noteGrowth(usize bytes)
{
    if (__atomic_add_fetch(&g_growth, bytes, __ATOMIC_RELAXED) < kGrowthStep)
        return;
    __atomic_store_n(&g_growth, static_cast<usize>(0), __ATOMIC_RELAXED);
    if (GrowthHandler handler = __atomic_load_n(&g_growthHandler, __ATOMIC_ACQUIRE))
        handler(__atomic_load_n(&g_growthContext, __ATOMIC_ACQUIRE));
}

void setPressureHandler(PressureHandler handler, void* context)
{
    __atomic_store_n(&g_pressureContext, context, __ATOMIC_RELEASE);
    __atomic_store_n(&g_pressureHandler, handler, __ATOMIC_RELEASE);
}

}
