#import "OGMemoryCache.h"
#import "OGStructuralKey.h"
#import <UIKit/UIKit.h>

@interface OGMemoryCacheEntry : NSObject
{
@public
    id<NSCopying> _key;
    id _object;
    NSUInteger _cost;
    __unsafe_unretained OGMemoryCacheEntry *_previous;
    __unsafe_unretained OGMemoryCacheEntry *_next;
}

@end

@implementation OGMemoryCacheEntry
@end

NSUInteger OGMemoryCacheBudget(NSUInteger referenceBytes)
{
    static double scale = 1.0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        unsigned long long physicalMemory = [[NSProcessInfo processInfo] physicalMemory];
        if (physicalMemory != 0)
            scale = MIN(1.0, MAX(0.25, (double)physicalMemory / (512.0 * 1024.0 * 1024.0)));
    });
    return (NSUInteger)((double)referenceBytes * scale);
}

@interface OGMemoryCache ()
{
    NSRecursiveLock *_lock;
    NSMutableDictionary *_entries;
    OGMemoryCacheEntry *_first;
    OGMemoryCacheEntry *_last;
    NSUInteger _countLimit;
    NSUInteger _costLimit;
    uint64_t _totalCost;
    uint64_t _evictionGeneration;
    NSMutableArray *_released;
}
@end

@implementation OGMemoryCache

- (instancetype)init
{
    return [self initWithCountLimit:0 costLimit:0];
}

- (instancetype)initWithCountLimit:(NSUInteger)countLimit costLimit:(NSUInteger)costLimit
{
    self = [super init];
    if (self != nil)
    {
        _lock = [[NSRecursiveLock alloc] init];
        _entries = OGStructuralKeyDictionaryCreate();
        _countLimit = countLimit;
        _costLimit = costLimit;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationEnteredBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)memoryWarning:(NSNotification *)notification
{
    [self removeAllObjects];
}

- (void)applicationEnteredBackground:(NSNotification *)notification
{
    [_lock lock];
    [self trimLockedToCost:_totalCost / 4 count:_entries.count / 4];
    [self unlockAndRelease];
}

- (void)unlinkEntry:(__unsafe_unretained OGMemoryCacheEntry *)entry
{
    __unsafe_unretained OGMemoryCacheEntry *previous = entry->_previous;
    __unsafe_unretained OGMemoryCacheEntry *next = entry->_next;
    if (previous != nil)
        previous->_next = next;
    else
        _first = next;
    if (next != nil)
        next->_previous = previous;
    else
        _last = previous;
    entry->_previous = nil;
    entry->_next = nil;
}

- (void)appendEntry:(__unsafe_unretained OGMemoryCacheEntry *)entry
{
    entry->_previous = _last;
    entry->_next = nil;
    if (_last != nil)
        _last->_next = entry;
    else
        _first = entry;
    _last = entry;
}

- (void)releaseAfterUnlock:(id)object
{
    if (object == nil)
        return;
    if (_released == nil)
        _released = [[NSMutableArray alloc] init];
    [_released addObject:object];
}

- (void)unlockAndRelease
{
    __attribute__((objc_precise_lifetime)) NSMutableArray *released = _released;
    _released = nil;
    [_lock unlock];
}

- (void)removeEntry:(OGMemoryCacheEntry *)entry
{
    if (entry == nil)
        return;
    [self releaseAfterUnlock:entry];
    [self unlinkEntry:entry];
    _totalCost -= entry->_cost;
    _evictionGeneration++;
    [_entries removeObjectForKey:entry->_key];
}

- (void)trimLockedToCost:(uint64_t)cost count:(NSUInteger)count
{
    while (_first != nil && (_totalCost > cost || _entries.count > count))
        [self removeEntry:_first];
}

- (NSUInteger)countLimit
{
    [_lock lock];
    NSUInteger value = _countLimit;
    [_lock unlock];
    return value;
}

- (void)setCountLimit:(NSUInteger)countLimit
{
    [_lock lock];
    _countLimit = countLimit;
    [self trimLockedToCost:_costLimit == 0 ? UINT64_MAX : _costLimit count:_countLimit == 0 ? NSUIntegerMax : _countLimit];
    [self unlockAndRelease];
}

- (NSUInteger)costLimit
{
    [_lock lock];
    NSUInteger value = _costLimit;
    [_lock unlock];
    return value;
}

- (void)setCostLimit:(NSUInteger)costLimit
{
    [_lock lock];
    _costLimit = costLimit;
    [self trimLockedToCost:_costLimit == 0 ? UINT64_MAX : _costLimit count:_countLimit == 0 ? NSUIntegerMax : _countLimit];
    [self unlockAndRelease];
}

- (NSUInteger)count
{
    [_lock lock];
    NSUInteger value = _entries.count;
    [_lock unlock];
    return value;
}

- (uint64_t)totalCost
{
    [_lock lock];
    uint64_t value = _totalCost;
    [_lock unlock];
    return value;
}

- (uint64_t)evictionGeneration
{
    [_lock lock];
    uint64_t value = _evictionGeneration;
    [_lock unlock];
    return value;
}

- (id)objectForKey:(id<NSCopying>)key
{
    if (key == nil)
        return nil;
    [_lock lock];
    __unsafe_unretained OGMemoryCacheEntry *entry = (__bridge OGMemoryCacheEntry *)CFDictionaryGetValue((__bridge CFDictionaryRef)_entries, (__bridge const void *)key);
    id object = nil;
    if (entry != nil)
    {
        object = entry->_object;
        if (entry != _last)
        {
            [self unlinkEntry:entry];
            [self appendEntry:entry];
        }
    }
    [_lock unlock];
    return object;
}

- (void)setObject:(id)object forKey:(id<NSCopying>)key cost:(NSUInteger)cost
{
    if (key == nil)
        return;
    OGMemoryCacheEntry *addedEntry = [[OGMemoryCacheEntry alloc] init];
    addedEntry->_key = [key copyWithZone:nil];
    [_lock lock];
    OGMemoryCacheEntry *entry = [_entries objectForKey:key];
    if (object == nil || (_costLimit != 0 && cost > _costLimit))
    {
        [self removeEntry:entry];
        [self unlockAndRelease];
        return;
    }
    if (entry != nil)
    {
        [self unlinkEntry:entry];
        _totalCost -= entry->_cost;
        if (entry->_object != object)
            [self releaseAfterUnlock:entry->_object];
    }
    else
    {
        entry = addedEntry;
        [_entries setObject:entry forKey:entry->_key];
    }
    entry->_object = object;
    entry->_cost = cost;
    _totalCost += cost;
    [self appendEntry:entry];
    [self trimLockedToCost:_costLimit == 0 ? UINT64_MAX : _costLimit count:_countLimit == 0 ? NSUIntegerMax : _countLimit];
    [self unlockAndRelease];
}

- (void)removeObjectForKey:(id<NSCopying>)key
{
    if (key == nil)
        return;
    [_lock lock];
    [self removeEntry:[_entries objectForKey:key]];
    [self unlockAndRelease];
}

- (void)removeObjectsForKeys:(NSArray *)keys
{
    [_lock lock];
    for (id<NSCopying> key in keys)
        [self removeEntry:[_entries objectForKey:key]];
    [self unlockAndRelease];
}

- (void)removeObjectsMatchingKeyPredicate:(BOOL (^)(id key))predicate
{
    if (predicate == nil)
        return;
    [_lock lock];
    for (id key in [_entries allKeys])
    {
        if (predicate(key))
            [self removeEntry:[_entries objectForKey:key]];
    }
    [self unlockAndRelease];
}

- (void)moveObjectForKey:(id<NSCopying>)key toKey:(id<NSCopying>)newKey
{
    if (key == nil || newKey == nil)
        return;
    [_lock lock];
    OGMemoryCacheEntry *entry = [_entries objectForKey:key];
    OGMemoryCacheEntry *replacement = [_entries objectForKey:newKey];
    if (entry != nil && entry != replacement)
    {
        [self removeEntry:replacement];
        [_entries removeObjectForKey:key];
        entry->_key = [newKey copyWithZone:nil];
        [_entries setObject:entry forKey:entry->_key];
    }
    [self unlockAndRelease];
}

- (NSArray *)allKeys
{
    [_lock lock];
    NSArray *keys = [_entries allKeys];
    [_lock unlock];
    return keys;
}

- (void)trimToCost:(NSUInteger)cost
{
    [_lock lock];
    [self trimLockedToCost:cost count:NSUIntegerMax];
    [self unlockAndRelease];
}

- (void)removeAllObjects
{
    [_lock lock];
    _first = nil;
    _last = nil;
    _totalCost = 0;
    _evictionGeneration++;
    [self releaseAfterUnlock:_entries];
    _entries = OGStructuralKeyDictionaryCreate();
    [self unlockAndRelease];
}

@end
