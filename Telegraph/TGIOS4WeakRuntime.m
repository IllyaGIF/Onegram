#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <pthread.h>
#import <stdlib.h>
#include <libkern/OSAtomic.h>
#import "../OnegramPlatform/OGPlatformDispatch.h"

typedef id (*TGWeakLoadRetainedFunction)(id *);
typedef id (*TGWeakLoadFunction)(id *);
typedef id (*TGWeakStoreFunction)(id *, id);
typedef id (*TGWeakInitFunction)(id *, id);
typedef void (*TGWeakDestroyFunction)(id *);
typedef void (*TGWeakCopyFunction)(id *, id *);
typedef void (*TGWeakMoveFunction)(id *, id *);

typedef struct
{
    const void *target;
    Class implementationClass;
} TGWeakDispatchFrame;

typedef struct
{
    TGWeakDispatchFrame *frames;
    CFIndex count;
    CFIndex capacity;
} TGWeakDispatchStack;

typedef struct
{
    TGWeakDispatchStack releaseFrames;
    TGWeakDispatchStack deallocFrames;
} TGWeakThreadState;

enum
{
    TGWeakStripeCount = 64,
    TGWeakReleaseSlotCount = 8,
    TGWeakClassTableInitialCapacity = 256,
    TGWeakSwizzledClassCacheCapacity = 1024
};

typedef struct
{
    Class cls;
    IMP originalRelease;
    IMP originalDealloc;
    bool releaseHooked;
    bool deallocHooked;
} TGWeakClassRecord;

typedef struct
{
    uint32_t capacity;
    uint32_t count;
    TGWeakClassRecord *volatile slots[];
} TGWeakClassTable;

typedef struct
{
    TGWeakClassTable *table;
    uint32_t index;
    TGWeakClassRecord *record;
} TGWeakClassRecordSlot;

typedef struct
{
    pthread_mutex_t mutex;
    pthread_cond_t condition;
    CFMutableDictionaryRef references;
    void *volatile releaseOwners[TGWeakReleaseSlotCount];
    const void *volatile releaseTargets[TGWeakReleaseSlotCount];
    volatile int32_t releaseOverflowCount;
    volatile int32_t loadingCount;
    volatile int32_t waitingCount;
} TGWeakStripe;

static pthread_once_t TGWeakRuntimeOnce = PTHREAD_ONCE_INIT;
static pthread_mutex_t TGWeakClassMutex;
static TGWeakStripe TGWeakStripes[TGWeakStripeCount];
static pthread_key_t TGWeakRuntimeThreadKey;
static CFMutableSetRef TGWeakRuntimeSwizzledClasses;
static TGWeakLoadRetainedFunction TGNativeLoadWeakRetained;
static TGWeakLoadFunction TGNativeLoadWeak;
static TGWeakStoreFunction TGNativeStoreWeak;
static TGWeakInitFunction TGNativeInitWeak;
static TGWeakDestroyFunction TGNativeDestroyWeak;
static TGWeakCopyFunction TGNativeCopyWeak;
static TGWeakMoveFunction TGNativeMoveWeak;
static SEL TGWeakReleaseSelector;
static SEL TGWeakDeallocSelector;

static void TGWeakReleaseHook(id target, SEL selector);
static void TGWeakDeallocHook(id target, SEL selector);

static TGWeakClassTable *volatile TGWeakClassRecords = NULL;
static Class volatile TGWeakSwizzledClassCache[TGWeakSwizzledClassCacheCapacity];

static void TGWeakThreadStateDestroy(void *pointer)
{
    TGWeakThreadState *state = (TGWeakThreadState *)pointer;
    if (state == NULL)
        return;
    free(state->releaseFrames.frames);
    free(state->deallocFrames.frames);
    free(state);
}

static Class TGWeakDispatchStackLookup(const TGWeakDispatchStack *stack, const void *target)
{
    for (CFIndex index = stack->count; index > 0; index--)
    {
        if (stack->frames[index - 1].target == target)
            return stack->frames[index - 1].implementationClass;
    }
    return Nil;
}

static void TGWeakDispatchStackPush(TGWeakDispatchStack *stack, const void *target, Class implementationClass)
{
    if (stack->count == stack->capacity)
    {
        CFIndex capacity = stack->capacity == 0 ? 16 : stack->capacity * 2;
        TGWeakDispatchFrame *frames = (TGWeakDispatchFrame *)realloc(stack->frames, (size_t)capacity * sizeof(TGWeakDispatchFrame));
        if (frames == NULL)
            abort();
        stack->frames = frames;
        stack->capacity = capacity;
    }
    stack->frames[stack->count].target = target;
    stack->frames[stack->count].implementationClass = implementationClass;
    stack->count++;
}

static TGWeakThreadState *TGWeakGetThreadState(void)
{
    TGWeakThreadState *state = (TGWeakThreadState *)pthread_getspecific(TGWeakRuntimeThreadKey);
    if (state == NULL)
    {
        state = (TGWeakThreadState *)calloc(1, sizeof(TGWeakThreadState));
        if (state == NULL)
            abort();
        if (pthread_setspecific(TGWeakRuntimeThreadKey, state) != 0)
            abort();
    }
    return state;
}

static TGWeakStripe *TGWeakStripeForObject(const void *object)
{
    uintptr_t value = (uintptr_t)object;
    return &TGWeakStripes[((value >> 4) ^ (value >> 10)) & (TGWeakStripeCount - 1)];
}

static uint32_t TGWeakClassHash(Class cls)
{
    return (uint32_t)(((uintptr_t)cls >> 3) * 2654435761u);
}

static bool TGWeakSwizzledClassCacheContains(Class cls)
{
    uint32_t mask = TGWeakSwizzledClassCacheCapacity - 1;
    uint32_t start = TGWeakClassHash(cls);
    for (uint32_t probe = 0; probe < TGWeakSwizzledClassCacheCapacity; probe++)
    {
        Class current = TGWeakSwizzledClassCache[(start + probe) & mask];
        if (current == Nil)
            return false;
        if (current == cls)
            return true;
    }
    return false;
}

static void TGWeakSwizzledClassCacheInsertLocked(Class cls)
{
    uint32_t mask = TGWeakSwizzledClassCacheCapacity - 1;
    uint32_t start = TGWeakClassHash(cls);
    for (uint32_t probe = 0; probe < TGWeakSwizzledClassCacheCapacity; probe++)
    {
        uint32_t index = (start + probe) & mask;
        if (TGWeakSwizzledClassCache[index] == Nil)
        {
            OSMemoryBarrier();
            TGWeakSwizzledClassCache[index] = cls;
            return;
        }
    }
}

static const TGWeakClassRecord *TGWeakClassRecordLookup(Class cls)
{
    TGWeakClassTable *table = TGWeakClassRecords;
    if (table == NULL)
        return NULL;
    uint32_t mask = table->capacity - 1;
    uint32_t start = TGWeakClassHash(cls);
    for (uint32_t probe = 0; probe < table->capacity; probe++)
    {
        TGWeakClassRecord *record = table->slots[(start + probe) & mask];
        if (record == NULL)
            return NULL;
        if (record->cls == cls)
            return record;
    }
    return NULL;
}

static uint32_t TGWeakClassTableSlotIndex(TGWeakClassTable *table, Class cls)
{
    uint32_t mask = table->capacity - 1;
    uint32_t start = TGWeakClassHash(cls);
    for (uint32_t probe = 0; probe < table->capacity; probe++)
    {
        uint32_t index = (start + probe) & mask;
        TGWeakClassRecord *record = table->slots[index];
        if (record == NULL || record->cls == cls)
            return index;
    }
    abort();
}

static TGWeakClassTable *TGWeakClassTableWithCapacityLocked(void)
{
    TGWeakClassTable *table = TGWeakClassRecords;
    if (table != NULL && (table->count + 1) * 2 <= table->capacity)
        return table;
    uint32_t capacity = table == NULL ? TGWeakClassTableInitialCapacity : table->capacity * 2;
    TGWeakClassTable *grown = (TGWeakClassTable *)calloc(1, sizeof(TGWeakClassTable) + (size_t)capacity * sizeof(TGWeakClassRecord *));
    if (grown == NULL)
        abort();
    grown->capacity = capacity;
    if (table != NULL)
    {
        for (uint32_t index = 0; index < table->capacity; index++)
        {
            TGWeakClassRecord *record = table->slots[index];
            if (record == NULL)
                continue;
            grown->slots[TGWeakClassTableSlotIndex(grown, record->cls)] = record;
            grown->count++;
        }
    }
    OSMemoryBarrier();
    TGWeakClassRecords = grown;
    return grown;
}

static TGWeakClassRecordSlot TGWeakClassRecordPrepareLocked(Class cls)
{
    TGWeakClassRecordSlot slot;
    slot.table = TGWeakClassTableWithCapacityLocked();
    slot.index = TGWeakClassTableSlotIndex(slot.table, cls);
    slot.record = (TGWeakClassRecord *)calloc(1, sizeof(TGWeakClassRecord));
    if (slot.record == NULL)
        abort();
    TGWeakClassRecord *existing = slot.table->slots[slot.index];
    if (existing != NULL)
        *slot.record = *existing;
    slot.record->cls = cls;
    return slot;
}

static void TGWeakClassRecordCommitLocked(TGWeakClassRecordSlot slot)
{
    bool inserted = slot.table->slots[slot.index] == NULL;
    OSMemoryBarrier();
    slot.table->slots[slot.index] = slot.record;
    if (inserted)
        slot.table->count++;
}

static Class TGWeakMethodOwner(Class cls, SEL selector, Method method)
{
    Class owner = cls;
    Class superclass = class_getSuperclass(owner);
    while (superclass != Nil && class_getInstanceMethod(superclass, selector) == method)
    {
        owner = superclass;
        superclass = class_getSuperclass(owner);
    }
    return owner;
}

static bool TGWeakInstallReleaseHookLocked(Class cls)
{
    Method method = class_getInstanceMethod(cls, TGWeakReleaseSelector);
    if (method == NULL)
        abort();
    IMP current = method_getImplementation(method);
    if (current == (IMP)TGWeakReleaseHook)
        return false;

    bool owned = TGWeakMethodOwner(cls, TGWeakReleaseSelector, method) == cls;
    TGWeakClassRecordSlot slot = TGWeakClassRecordPrepareLocked(cls);
    slot.record->releaseHooked = true;
    slot.record->originalRelease = owned ? current : NULL;
    if (owned)
        class_replaceMethod(cls, TGWeakReleaseSelector, (IMP)TGWeakReleaseHook, method_getTypeEncoding(method));
    else if (!class_addMethod(cls, TGWeakReleaseSelector, (IMP)TGWeakReleaseHook, method_getTypeEncoding(method)))
        abort();
    TGWeakClassRecordCommitLocked(slot);
    return !owned;
}

static void TGWeakInstallDeallocHookLocked(Class cls)
{
    Method method = class_getInstanceMethod(cls, TGWeakDeallocSelector);
    if (method == NULL)
        abort();
    IMP current = method_getImplementation(method);
    if (current == (IMP)TGWeakDeallocHook)
        return;

    Class owner = TGWeakMethodOwner(cls, TGWeakDeallocSelector, method);
    TGWeakClassRecordSlot slot = TGWeakClassRecordPrepareLocked(owner);
    slot.record->deallocHooked = true;
    slot.record->originalDealloc = current;
    class_replaceMethod(owner, TGWeakDeallocSelector, (IMP)TGWeakDeallocHook, method_getTypeEncoding(method));
    TGWeakClassRecordCommitLocked(slot);
}

static Class TGWeakHookedClassFrom(Class startClass, bool release, const TGWeakClassRecord **outRecord)
{
    for (Class current = startClass; current != Nil; current = class_getSuperclass(current))
    {
        const TGWeakClassRecord *record = TGWeakClassRecordLookup(current);
        if (record != NULL && (release ? record->releaseHooked : record->deallocHooked))
        {
            *outRecord = record;
            return current;
        }
    }
    return Nil;
}

static Class TGWeakHookedClassForCall(id target, Class lastClass, bool release, const TGWeakClassRecord **outRecord)
{
    for (int attempt = 0; attempt < 2; attempt++)
    {
        OSMemoryBarrier();
        Class level = Nil;
        if (lastClass != Nil)
            level = TGWeakHookedClassFrom(class_getSuperclass(lastClass), release, outRecord);
        if (level == Nil && (release || lastClass == Nil))
            level = TGWeakHookedClassFrom(object_getClass(target), release, outRecord);
        if (level != Nil)
            return level;
        pthread_mutex_lock(&TGWeakClassMutex);
        pthread_mutex_unlock(&TGWeakClassMutex);
    }
    abort();
}

static IMP TGWeakOriginalImplementation(Class level, const TGWeakClassRecord *record, SEL selector, bool release)
{
    IMP implementation = release ? record->originalRelease : record->originalDealloc;
    if (implementation == NULL)
    {
        Class superclass = class_getSuperclass(level);
        if (superclass != Nil)
            implementation = class_getMethodImplementation(superclass, selector);
    }
    if (implementation == NULL)
        abort();
    return implementation;
}

static void TGWeakEnsureHooks(id object)
{
    Class cls = object_getClass(object);
    if (cls == Nil)
        abort();
    OSMemoryBarrier();
    if (TGWeakSwizzledClassCacheContains(cls))
        return;
    bool releaseAdded = false;
    pthread_mutex_lock(&TGWeakClassMutex);
    if (!CFSetContainsValue(TGWeakRuntimeSwizzledClasses, cls))
    {
        releaseAdded = TGWeakInstallReleaseHookLocked(cls);
        TGWeakInstallDeallocHookLocked(cls);
        CFSetAddValue(TGWeakRuntimeSwizzledClasses, cls);
        TGWeakSwizzledClassCacheInsertLocked(cls);
    }
    pthread_mutex_unlock(&TGWeakClassMutex);
    if (releaseAdded)
        OGPlatformDiagnosticLog(@"OBJCMUTATE weak_release_added class=%s main=%d", class_getName(cls), pthread_main_np() != 0 ? 1 : 0);
}

static void TGWeakClearLocation(const void *value, void *context)
{
    (void)context;
    id *location = (id *)value;
    *location = nil;
}

static int TGWeakStripeBeginRelease(TGWeakStripe *stripe, const void *target)
{
    void *owner = (void *)pthread_self();
    int slot = -1;
    for (int index = 0; index < TGWeakReleaseSlotCount && slot < 0; index++)
    {
        if (stripe->releaseOwners[index] == NULL && OSAtomicCompareAndSwapPtrBarrier(NULL, owner, &stripe->releaseOwners[index]))
            slot = index;
    }
    if (slot >= 0)
    {
        stripe->releaseTargets[slot] = target;
        OSMemoryBarrier();
    }
    else
        OSAtomicIncrement32Barrier(&stripe->releaseOverflowCount);

    if (stripe->loadingCount != 0)
    {
        pthread_mutex_lock(&stripe->mutex);
        pthread_mutex_unlock(&stripe->mutex);
    }
    return slot;
}

static void TGWeakStripeEndRelease(TGWeakStripe *stripe, int slot)
{
    if (slot >= 0)
    {
        stripe->releaseTargets[slot] = NULL;
        OSMemoryBarrier();
        stripe->releaseOwners[slot] = NULL;
        OSMemoryBarrier();
    }
    else
        OSAtomicDecrement32Barrier(&stripe->releaseOverflowCount);

    if (stripe->waitingCount != 0)
    {
        pthread_mutex_lock(&stripe->mutex);
        pthread_cond_broadcast(&stripe->condition);
        pthread_mutex_unlock(&stripe->mutex);
    }
}

static bool TGWeakStripeReleaseBlocksLoad(TGWeakStripe *stripe, const void *value, const TGWeakDispatchStack *ownFrames)
{
    void *owner = (void *)pthread_self();
    int32_t ownSlots = 0;
    for (int index = 0; index < TGWeakReleaseSlotCount; index++)
    {
        const void *target = stripe->releaseTargets[index];
        if (stripe->releaseOwners[index] == owner)
            ownSlots++;
        else if (target == value)
            return true;
    }
    int32_t overflow = stripe->releaseOverflowCount;
    if (overflow == 0)
        return false;
    int32_t ownReleases = 0;
    for (CFIndex index = 0; index < ownFrames->count; index++)
    {
        if (TGWeakStripeForObject(ownFrames->frames[index].target) == stripe)
            ownReleases++;
    }
    return overflow > ownReleases - ownSlots;
}

static void TGWeakReleaseHook(id target, SEL selector)
{
    TGWeakThreadState *state = TGWeakGetThreadState();
    Class lastClass = TGWeakDispatchStackLookup(&state->releaseFrames, target);
    TGWeakStripe *stripe = TGWeakStripeForObject(target);
    int slot = TGWeakStripeBeginRelease(stripe, target);

    const TGWeakClassRecord *record = NULL;
    Class level = TGWeakHookedClassForCall(target, lastClass, true, &record);
    IMP implementation = TGWeakOriginalImplementation(level, record, selector, true);

    CFIndex depth = state->releaseFrames.count;
    TGWeakDispatchStackPush(&state->releaseFrames, target, level);
    ((void (*)(id, SEL))implementation)(target, selector);
    state->releaseFrames.count = depth;

    TGWeakStripeEndRelease(stripe, slot);
}

static void TGWeakDeallocHook(id target, SEL selector)
{
    TGWeakThreadState *state = TGWeakGetThreadState();
    Class lastClass = TGWeakDispatchStackLookup(&state->deallocFrames, target);
    TGWeakStripe *stripe = TGWeakStripeForObject(target);

    pthread_mutex_lock(&stripe->mutex);
    CFSetRef locations = (CFSetRef)CFDictionaryGetValue(stripe->references, target);
    if (locations != NULL)
    {
        CFSetApplyFunction(locations, TGWeakClearLocation, NULL);
        CFDictionaryRemoveValue(stripe->references, target);
        pthread_cond_broadcast(&stripe->condition);
    }
    pthread_mutex_unlock(&stripe->mutex);

    const TGWeakClassRecord *record = NULL;
    Class level = TGWeakHookedClassForCall(target, lastClass, false, &record);
    IMP implementation = TGWeakOriginalImplementation(level, record, selector, false);

    CFIndex depth = state->deallocFrames.count;
    TGWeakDispatchStackPush(&state->deallocFrames, target, level);
    ((void (*)(id, SEL))implementation)(target, selector);
    state->deallocFrames.count = depth;
}

static void TGWeakRuntimeInitialize(void)
{
    TGNativeLoadWeakRetained = (TGWeakLoadRetainedFunction)dlsym(RTLD_NEXT, "objc_loadWeakRetained");
    TGNativeLoadWeak = (TGWeakLoadFunction)dlsym(RTLD_NEXT, "objc_loadWeak");
    TGNativeStoreWeak = (TGWeakStoreFunction)dlsym(RTLD_NEXT, "objc_storeWeak");
    TGNativeInitWeak = (TGWeakInitFunction)dlsym(RTLD_NEXT, "objc_initWeak");
    TGNativeDestroyWeak = (TGWeakDestroyFunction)dlsym(RTLD_NEXT, "objc_destroyWeak");
    TGNativeCopyWeak = (TGWeakCopyFunction)dlsym(RTLD_NEXT, "objc_copyWeak");
    TGNativeMoveWeak = (TGWeakMoveFunction)dlsym(RTLD_NEXT, "objc_moveWeak");

    if (TGNativeLoadWeakRetained != NULL && TGNativeStoreWeak != NULL)
        return;

    TGNativeLoadWeakRetained = NULL;
    TGNativeLoadWeak = NULL;
    TGNativeStoreWeak = NULL;
    TGNativeInitWeak = NULL;
    TGNativeDestroyWeak = NULL;
    TGNativeCopyWeak = NULL;
    TGNativeMoveWeak = NULL;

    pthread_mutexattr_t attributes;
    if (pthread_mutexattr_init(&attributes) != 0)
        abort();
    if (pthread_mutexattr_settype(&attributes, PTHREAD_MUTEX_RECURSIVE) != 0)
        abort();
    if (pthread_mutex_init(&TGWeakClassMutex, &attributes) != 0)
        abort();
    for (int index = 0; index < TGWeakStripeCount; index++)
    {
        TGWeakStripe *stripe = &TGWeakStripes[index];
        if (pthread_mutex_init(&stripe->mutex, &attributes) != 0 || pthread_cond_init(&stripe->condition, NULL) != 0)
            abort();
        stripe->references = CFDictionaryCreateMutable(NULL, 0, NULL, &kCFTypeDictionaryValueCallBacks);
        if (stripe->references == NULL)
            abort();
    }
    pthread_mutexattr_destroy(&attributes);
    if (pthread_key_create(&TGWeakRuntimeThreadKey, TGWeakThreadStateDestroy) != 0)
        abort();

    TGWeakRuntimeSwizzledClasses = CFSetCreateMutable(NULL, 0, NULL);
    if (TGWeakRuntimeSwizzledClasses == NULL)
        abort();

    TGWeakReleaseSelector = sel_registerName("release");
    TGWeakDeallocSelector = sel_registerName("dealloc");
}

static void TGWeakRuntimeEnsureInitialized(void)
{
    pthread_once(&TGWeakRuntimeOnce, TGWeakRuntimeInitialize);
}

static bool TGWeakObjectIsDeallocatingOnCurrentThread(id object)
{
    return TGWeakDispatchStackLookup(&TGWeakGetThreadState()->deallocFrames, object) != Nil;
}

static void TGWeakLockStripes(TGWeakStripe *first, TGWeakStripe *second)
{
    if (first == NULL || first == second)
    {
        if (second != NULL)
            pthread_mutex_lock(&second->mutex);
        return;
    }
    if (second == NULL)
    {
        pthread_mutex_lock(&first->mutex);
        return;
    }
    if (first > second)
    {
        TGWeakStripe *lower = second;
        second = first;
        first = lower;
    }
    pthread_mutex_lock(&first->mutex);
    pthread_mutex_lock(&second->mutex);
}

static void TGWeakUnlockStripes(TGWeakStripe *first, TGWeakStripe *second)
{
    if (first != NULL)
        pthread_mutex_unlock(&first->mutex);
    if (second != NULL && second != first)
        pthread_mutex_unlock(&second->mutex);
}

id objc_storeWeak(id *location, id value)
{
    TGWeakRuntimeEnsureInitialized();
    if (TGNativeStoreWeak != NULL)
        return TGNativeStoreWeak(location, value);

    if (value != nil && TGWeakObjectIsDeallocatingOnCurrentThread(value))
        value = nil;
    if (value != nil)
        TGWeakEnsureHooks(value);

    TGWeakStripe *valueStripe = value == nil ? NULL : TGWeakStripeForObject(value);
    for (;;)
    {
        id previous = *(id volatile *)location;
        TGWeakStripe *previousStripe = previous == nil ? NULL : TGWeakStripeForObject(previous);
        TGWeakLockStripes(previousStripe, valueStripe);
        if (*(id volatile *)location != previous)
        {
            TGWeakUnlockStripes(previousStripe, valueStripe);
            continue;
        }

        if (previous != nil)
        {
            CFMutableSetRef previousLocations = (CFMutableSetRef)CFDictionaryGetValue(previousStripe->references, previous);
            if (previousLocations != NULL)
                CFSetRemoveValue(previousLocations, location);
        }
        if (value != nil)
        {
            CFMutableSetRef locations = (CFMutableSetRef)CFDictionaryGetValue(valueStripe->references, value);
            if (locations == NULL)
            {
                locations = CFSetCreateMutable(NULL, 0, NULL);
                if (locations == NULL)
                    abort();
                CFDictionarySetValue(valueStripe->references, value, locations);
                CFRelease(locations);
            }
            CFSetAddValue(locations, location);
        }
        *location = value;
        TGWeakUnlockStripes(previousStripe, valueStripe);
        return value;
    }
}

id objc_initWeak(id *location, id value)
{
    TGWeakRuntimeEnsureInitialized();
    if (TGNativeInitWeak != NULL)
        return TGNativeInitWeak(location, value);

    *location = nil;
    return objc_storeWeak(location, value);
}

void objc_destroyWeak(id *location)
{
    TGWeakRuntimeEnsureInitialized();
    if (TGNativeDestroyWeak != NULL)
    {
        TGNativeDestroyWeak(location);
        return;
    }

    objc_storeWeak(location, nil);
}

id objc_loadWeakRetained(id *location)
{
    TGWeakRuntimeEnsureInitialized();
    if (TGNativeLoadWeakRetained != NULL)
        return TGNativeLoadWeakRetained(location);

    TGWeakThreadState *state = TGWeakGetThreadState();
    for (;;)
    {
        id value = *(id volatile *)location;
        if (value == nil)
            return nil;
        TGWeakStripe *stripe = TGWeakStripeForObject(value);
        pthread_mutex_lock(&stripe->mutex);
        if (*(id volatile *)location != value)
        {
            pthread_mutex_unlock(&stripe->mutex);
            continue;
        }
        if (TGWeakObjectIsDeallocatingOnCurrentThread(value))
        {
            pthread_mutex_unlock(&stripe->mutex);
            return nil;
        }

        OSAtomicIncrement32Barrier(&stripe->loadingCount);
        bool blocked = TGWeakStripeReleaseBlocksLoad(stripe, value, &state->releaseFrames);
        if (!blocked)
            [value retain];
        OSAtomicDecrement32Barrier(&stripe->loadingCount);
        if (!blocked)
        {
            pthread_mutex_unlock(&stripe->mutex);
            return value;
        }

        OSAtomicIncrement32Barrier(&stripe->waitingCount);
        if (TGWeakStripeReleaseBlocksLoad(stripe, value, &state->releaseFrames))
            pthread_cond_wait(&stripe->condition, &stripe->mutex);
        OSAtomicDecrement32Barrier(&stripe->waitingCount);
        pthread_mutex_unlock(&stripe->mutex);
    }
}

id objc_loadWeak(id *location)
{
    TGWeakRuntimeEnsureInitialized();
    if (TGNativeLoadWeak != NULL)
        return TGNativeLoadWeak(location);

    return [objc_loadWeakRetained(location) autorelease];
}

void objc_copyWeak(id *destination, id *source)
{
    TGWeakRuntimeEnsureInitialized();
    if (TGNativeCopyWeak != NULL)
    {
        TGNativeCopyWeak(destination, source);
        return;
    }

    id value = objc_loadWeakRetained(source);
    objc_initWeak(destination, value);
    [value release];
}

void objc_moveWeak(id *destination, id *source)
{
    TGWeakRuntimeEnsureInitialized();
    if (TGNativeMoveWeak != NULL)
    {
        TGNativeMoveWeak(destination, source);
        return;
    }

    objc_copyWeak(destination, source);
    objc_destroyWeak(source);
}
