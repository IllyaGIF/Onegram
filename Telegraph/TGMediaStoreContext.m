#import "TGMediaStoreContext.h"

#import "ATQueue.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMemoryImageCache.h"
#import "../OnegramPlatform/OGMemoryCache.h"

#import "TGAppDelegate.h"

@interface TGMediaStoreContext ()
{
    OGMemoryCache *_mediaImageAverageColorCache;
    TGMemoryImageCache *_mediaImageCache;
    TGMemoryImageCache *_mediaReducedImageCache;
    
    ATQueue *_mediaReducedImageGenerationQueue;
    
    TGModernCache *_temporaryFilesCache;
}

@end

@implementation TGMediaStoreContext

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _mediaImageAverageColorCache = [[OGMemoryCache alloc] initWithCountLimit:512 costLimit:0];
        
        CGFloat factor = [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad ? 3.0f : 1.0f;
        _mediaImageCache = [[TGMemoryImageCache alloc] initWithSoftMemoryLimit:OGMemoryCacheBudget((NSUInteger)(8 * 1024 * 1024 * factor)) hardMemoryLimit:OGMemoryCacheBudget((NSUInteger)(10 * 1024 * 1024 * factor))];
        
        factor = [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad || TGScreenScaling() > 2.0f ? 3.0f : 1.0f;
        _mediaReducedImageCache = [[TGMemoryImageCache alloc] initWithSoftMemoryLimit:OGMemoryCacheBudget((NSUInteger)(1.5 * 1024 * 1024 * factor)) hardMemoryLimit:OGMemoryCacheBudget((NSUInteger)(2.5 * 1024 * 1024 * factor))];
        
        NSString *tempCachePath = [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"tempcache_v1"];
        _temporaryFilesCache = [[TGModernCache alloc] initWithPath:tempCachePath size:100 * 1024 * 1024];
        
        _mediaReducedImageGenerationQueue = [[ATQueue alloc] init];
    }
    return self;
}

- (TGModernCache *)temporaryFilesCache
{
    return _temporaryFilesCache;
}

+ (TGMediaStoreContext *)instance
{
    static TGMediaStoreContext *singleton = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        singleton = [[TGMediaStoreContext alloc] init];
    });
    return singleton;
}

- (NSNumber *)mediaImageAverageColor:(NSString *)key
{
    if (key == nil)
        return nil;
    
    return [_mediaImageAverageColorCache objectForKey:key];
}

- (void)setMediaImageAverageColorForKey:(NSString *)key averageColor:(NSNumber *)averageColor
{
    if (key == nil)
        return;
    
    [_mediaImageAverageColorCache setObject:averageColor forKey:key cost:0];
}

- (UIImage *)mediaReducedImage:(NSString *)key attributes:(__autoreleasing NSDictionary **)attributes
{
    if (key == nil)
        return nil;
    
    UIImage *result = nil;
    NSDictionary *tempAttributes = nil;
    
    result = [_mediaReducedImageCache imageForKey:key attributes:&tempAttributes];
    
    if (attributes != NULL)
       *attributes = tempAttributes;
    
    return result;
}

- (void)setMediaReducedImageForKey:(NSString *)key reducedImage:(UIImage *)reducedImage attributes:(NSDictionary *)attributes
{
    if (key == nil || reducedImage == nil)
        return;
    
    [_mediaReducedImageCache setImage:reducedImage forKey:key attributes:attributes];
}

- (UIImage *)mediaImage:(NSString *)key attributes:(__autoreleasing NSDictionary **)attributes
{
    if (key == nil)
        return nil;
    
    UIImage *result = nil;
    NSDictionary *tempAttributes = nil;
    
    result = [_mediaImageCache imageForKey:key attributes:&tempAttributes];
    
    if (attributes != NULL)
       *attributes = tempAttributes;
    
    return result;
}

- (void)clearMemoryCache
{
    [_mediaImageCache clearCache];
    [_mediaReducedImageCache clearCache];
}

- (void)setMediaImageForKey:(NSString *)key image:(UIImage *)image attributes:(NSDictionary *)attributes
{
    if (key == nil || image == nil)
        return;
    
    [_mediaImageCache setImage:image forKey:key attributes:attributes];
}

- (void)inMediaReducedImageCacheGenerationQueue:(dispatch_block_t)block
{
    [_mediaReducedImageGenerationQueue dispatch:block];
}

@end
