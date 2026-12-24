/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGMemoryImageCache.h"

@interface TGMemoryImageCacheItem : NSObject

@property (nonatomic) id object;
@property (nonatomic, strong) NSDictionary *attributes;
@property (nonatomic) NSUInteger size;
@property (nonatomic) CFAbsoluteTime timestamp;

@end

@implementation TGMemoryImageCacheItem

- (instancetype)initWithObject:(id)object attributes:(NSDictionary *)attributes size:(NSUInteger)size timestamp:(CFAbsoluteTime)timestamp
{
    self = [super init];
    if (self != nil)
    {
        _object = object;
        _attributes = attributes;
        _size = size;
        _timestamp = timestamp;
    }
    return self;
}

@end

@interface TGMemoryImageCache ()
{
    NSUInteger _softMemoryLimit;
    NSUInteger _hardMemoryLimit;
    
    NSMutableDictionary *_cache;
    NSUInteger _cacheSize;
    
    NSMutableDictionary *_averageColors;
}

@end

@implementation TGMemoryImageCache

- (instancetype)initWithSoftMemoryLimit:(NSUInteger)softMemoryLimit hardMemoryLimit:(NSUInteger)hardMemoryLimit
{
    self = [super init];
    if (self != nil)
    {
        _softMemoryLimit = softMemoryLimit;
        _hardMemoryLimit = MAX(hardMemoryLimit, softMemoryLimit);
        _cache = [[NSMutableDictionary alloc] init];
        _averageColors = [[NSMutableDictionary alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)memoryWarning:(NSNotification *)notification
{
    [self clearCache];
}

- (void)_addSize:(NSUInteger)size
{
    if (_cacheSize + size > _hardMemoryLimit)
    {
        __block NSInteger requiredMemory = _cacheSize + size - _softMemoryLimit;
        
#if ONEGRAM_ARMV6
        while (requiredMemory > 0 && [_cache count] != 0)
        {
            id oldestKey = nil;
            CFAbsoluteTime oldestTimestamp = 0.0;
            for (id key in _cache)
            {
                TGMemoryImageCacheItem *item = [_cache objectForKey:key];
                if (oldestKey == nil || item.timestamp < oldestTimestamp)
                {
                    oldestKey = key;
                    oldestTimestamp = item.timestamp;
                }
            }
            TGMemoryImageCacheItem *item = [_cache objectForKey:oldestKey];
            requiredMemory -= item.size;
            [_cache removeObjectForKey:oldestKey];
        }
#else
        [[_cache keysSortedByValueUsingComparator:^NSComparisonResult(TGMemoryImageCacheItem *item1, TGMemoryImageCacheItem *item2)
        {
            return item1.timestamp < item2.timestamp ? NSOrderedAscending : NSOrderedDescending;
        }] enumerateObjectsUsingBlock:^(id key, __unused NSUInteger idx, BOOL *stop)
        {
            TGMemoryImageCacheItem *item = _cache[key];
            requiredMemory -= item.size;
            [_cache removeObjectForKey:key];
            
            if (requiredMemory <= 0 && stop != NULL)
               *stop = true;
        }];
#endif
        
        __block NSUInteger currentCacheSize = 0;
#if ONEGRAM_ARMV6
        for (id key in _cache)
        {
            TGMemoryImageCacheItem *item = [_cache objectForKey:key];
            currentCacheSize += item.size;
        }
#else
        [_cache enumerateKeysAndObjectsUsingBlock:^(__unused id key, TGMemoryImageCacheItem *item, __unused BOOL *stop)
        {
            currentCacheSize += item.size;
        }];
#endif
        
        _cacheSize = currentCacheSize;
    }
    
    _cacheSize += size;
}

- (void)clearCache
{
    @synchronized (_cache)
    {
        [_cache removeAllObjects];
        [_averageColors removeAllObjects];
        _cacheSize = 0;
    }
}

- (UIImage *)imageForKey:(NSString *)key attributes:(__autoreleasing NSDictionary **)attributes
{
    if (key == nil)
        return nil;
    
    id result = nil;
    NSDictionary *resultAttributes = nil;
    @synchronized (_cache)
    {
        TGMemoryImageCacheItem *item = _cache[key];
        if (item != nil)
        {
            result = item.object;
            item.timestamp = CFAbsoluteTimeGetCurrent();
            resultAttributes = item.attributes;
        }
    }
    
    if (attributes != NULL)
        *attributes = resultAttributes;
    
    return result;
}

- (void)setImage:(UIImage *)image forKey:(NSString *)key attributes:(NSDictionary *)attributes
{
    if (key == nil)
        return;
    
    @synchronized (_cache)
    {
        TGMemoryImageCacheItem *item = _cache[key];
        if (item != nil)
        {
            _cacheSize -= MIN(item.size, _cacheSize);
            [_cache removeObjectForKey:key];
        }
        
        if (image != nil && [image isKindOfClass:[UIImage class]])
        {
            CGSize dimensions = image.size;
#if ONEGRAM_ARMV6
            CGFloat scale = 1.0f;
#else
            CGFloat scale = image.scale;
#endif
            NSUInteger size = (NSUInteger)((dimensions.width * scale * dimensions.height * scale) * 4);
            if (size <= _hardMemoryLimit)
            {
                [self _addSize:size];
                _cache[key] = [[TGMemoryImageCacheItem alloc] initWithObject:image attributes:attributes size:size timestamp:CFAbsoluteTimeGetCurrent()];
            }
        }
    }
}

- (void)setAverageColor:(uint32_t)color forKey:(NSString *)key
{
    if (key == nil)
        return;
    
    @synchronized (_cache)
    {
        if (_averageColors.count >= 512 && _averageColors[key] == nil)
            [_averageColors removeAllObjects];
        _averageColors[key] = @(color);
    }
}

- (bool)averageColorForKey:(NSString *)key color:(uint32_t *)color
{
    if (key == nil)
        return false;
    
    NSNumber *cachedColor = nil;
    @synchronized (_cache)
    {
        cachedColor = _averageColors[key];
    }
    
    if (color)
        *color = (uint32_t)[cachedColor unsignedIntValue];
    
    return cachedColor != nil;
}

@end
