#import "TGLocationThumbnailDataSource.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/ASQueue.h"

#import "TGWorkerPool.h"
#import "TGWorkerTask.h"
#import "TGMediaPreviewTask.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGMemoryImageCache.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGLocationUtils.h"

#import "TGOpenStreetMapTileStore.h"
#import "TGOnegramSettings.h"
#import "TGSecretChatMaps.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "TGMediaStoreContext.h"

#import "TGPresentation.h"
#import "../OnegramPlatform/OGPlatformText.h"

static const NSInteger TGLocationThumbnailZoom = 15;
static const CGFloat TGLocationThumbnailVerticalMargin = 12.0f;
static const CGFloat TGLocationThumbnailAttributionMaximumFontSize = 9.0f;
static const CGFloat TGLocationThumbnailAttributionInset = 6.0f;

@interface TGLocationThumbnailTask : TGMediaPreviewTask

@property (nonatomic, strong, readonly) SMetaDisposable *mapDisposable;

@end

@implementation TGLocationThumbnailTask

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _mapDisposable = [[SMetaDisposable alloc] init];
    return self;
}

- (void)cancel
{
    [_mapDisposable dispose];
    [super cancel];
}

@end

static TGWorkerPool *workerPool()
{
    static TGWorkerPool *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        instance = [[TGWorkerPool alloc] init];
    });
    
    return instance;
}

static ASQueue *taskManagementQueue()
{
    static ASQueue *queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = [[ASQueue alloc] initWithName:"org.telegram.mapThumbnailTaskManagementQueue"];
    });
    
    return queue;
}

@implementation TGLocationThumbnailDataSource

+ (void)load
{
    @autoreleasepool
    {
        [TGImageDataSource registerDataSource:[[self alloc] init]];
    }
}

- (bool)canHandleUri:(NSString *)uri
{
    return [uri hasPrefix:@"map-thumbnail://"];
}

- (bool)canHandleAttributeUri:(NSString *)uri
{
    return [uri hasPrefix:@"map-thumbnail://"];
}

+ (CGSize)mapSizeForUri:(NSString *)uri
{
    NSDictionary *args = [TGStringUtils argumentDictionaryInUrlString:[uri substringFromIndex:@"map-thumbnail://?".length]];
    return CGSizeMake([args[@"width"] intValue], [args[@"height"] intValue]);
}

+ (CLLocationCoordinate2D)mapCenterForUri:(NSString *)uri
{
    NSDictionary *args = [TGStringUtils argumentDictionaryInUrlString:[uri substringFromIndex:@"map-thumbnail://?".length]];
    CLLocationDegrees latitude = [TGLocationUtils adjustGMapLatitude:[args[@"latitude"] doubleValue] withPixelOffset:[args[@"offset"] integerValue] zoom:TGLocationThumbnailZoom];
    return CLLocationCoordinate2DMake(latitude, [args[@"longitude"] doubleValue]);
}

+ (CGSize)sourceMapSizeForSize:(CGSize)size
{
    return CGSizeMake(size.width + 1.0f, size.height + TGLocationThumbnailVerticalMargin * 2.0f);
}

+ (NSData *)sourceMapKeyForUri:(NSString *)uri
{
    CLLocationCoordinate2D center = [self mapCenterForUri:uri];
    CGSize size = [self mapSizeForUri:uri];
    return [[[NSString alloc] initWithFormat:@"openstreetmap://%.5f,%.5f,%d,%dx%d", center.latitude, center.longitude, (int)TGLocationThumbnailZoom, (int)size.width, (int)size.height] dataUsingEncoding:NSUTF8StringEncoding];
}

+ (bool)isMapLoadingAllowedForArguments:(NSDictionary *)args
{
    if ([TGSecretChatMaps isBlockedThumbnailArguments:args])
        return false;
    return iosMajorVersion() >= 7 || [TGOnegramSettings boolForKey:TGOnegramSettingOpenStreetMap];
}

- (id)loadDataAsyncWithUri:(NSString *)uri progress:(void (^)(float))progress partialCompletion:(void (^)(TGDataResource *resource))__unused partialCompletion completion:(void (^)(TGDataResource *))completion
{
    TGLocationThumbnailTask *previewTask = [[TGLocationThumbnailTask alloc] init];
    
    NSDictionary *args = [TGStringUtils argumentDictionaryInUrlString:[uri substringFromIndex:@"map-thumbnail://?".length]];
    bool isFlat = [args[@"flat"] boolValue];
    int cornerRadius = [args[@"cornerRadius"] intValue];
    
    [taskManagementQueue() dispatchOnQueue:^
    {
        TGWorkerTask *workerTask = [[TGWorkerTask alloc] initWithBlock:^(bool (^isCancelled)())
        {
            TGDataResource *result = [TGLocationThumbnailDataSource _performLoad:uri isCancelled:isCancelled];
            
            if (result != nil && progress != nil)
                progress(1.0f);
            
            if (isCancelled != nil && isCancelled())
                return;
            
            if (completion != nil)
                completion(result != nil ? result : [TGLocationThumbnailDataSource resultForUnavailableImage:isFlat cornerRadius:cornerRadius]);
        }];
        
        if ([TGLocationThumbnailDataSource _isDataLocallyAvailableForUri:uri])
        {
            [previewTask executeWithWorkerTask:workerTask workerPool:workerPool()];
        }
        else if (![TGLocationThumbnailDataSource isMapLoadingAllowedForArguments:args])
        {
            if (completion != nil)
                completion([TGLocationThumbnailDataSource resultForUnavailableImage:isFlat cornerRadius:cornerRadius]);
        }
        else
        {
            CGSize sourceSize = [TGLocationThumbnailDataSource sourceMapSizeForSize:[TGLocationThumbnailDataSource mapSizeForUri:uri]];
            SSignal *imageSignal = [[TGOpenStreetMapTileStore instance] mapImageWithCenter:[TGLocationThumbnailDataSource mapCenterForUri:uri] zoom:TGLocationThumbnailZoom size:sourceSize];
            [previewTask.mapDisposable setDisposable:[imageSignal startWithNext:^(UIImage *image)
            {
                NSData *imageData = UIImagePNGRepresentation(image);
                [taskManagementQueue() dispatchOnQueue:^
                {
                    if ([previewTask isCancelled])
                        return;
                    if (imageData != nil)
                        [[[TGMediaStoreContext instance] temporaryFilesCache] setValue:imageData forKey:[TGLocationThumbnailDataSource sourceMapKeyForUri:uri]];
                    [previewTask executeWithWorkerTask:workerTask workerPool:workerPool()];
                }];
            } error:^(__unused id error)
            {
                if (completion != nil)
                    completion([TGLocationThumbnailDataSource resultForUnavailableImage:isFlat cornerRadius:cornerRadius]);
            } completed:nil]];
        }
    }];
    
    return previewTask;
}

- (void)cancelTaskById:(id)taskId
{
    [taskManagementQueue() dispatchOnQueue:^
    {
        if ([taskId isKindOfClass:[TGMediaPreviewTask class]])
        {
            TGMediaPreviewTask *previewTask = taskId;
            [previewTask cancel];
        }
    }];
}

+ (TGDataResource *)resultForUnavailableImage:(bool)isFlat cornerRadius:(int)cornerRadius
{
    static TGDataResource *normalData = nil;
    static NSMutableDictionary *flatDatas = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        normalData = [[TGDataResource alloc] initWithImage:TGAverageColorAttachmentImage([UIColor whiteColor], true, 0) decoded:true];
        flatDatas = [[NSMutableDictionary alloc] init];
    });
    
    if (isFlat)
    {
        TGDataResource *flatData = flatDatas[@(cornerRadius)];
        if (flatData == nil)
        {
            if (cornerRadius == 0)
            {
                flatData = [[TGDataResource alloc] initWithImage:TGAverageColorAttachmentImage([UIColor whiteColor], false, 0) decoded:true];
            }
            else
            {
                flatData = [[TGDataResource alloc] initWithImage:TGAverageColorAttachmentWithCornerRadiusImage([UIColor whiteColor], false, cornerRadius, 0) decoded:true];
            }
            
            flatDatas[@(cornerRadius)] = flatData;
        }
        return flatData;
    }
    else
    {
        return normalData;
    }
}

- (id)loadAttributeSyncForUri:(NSString *)uri attribute:(NSString *)attribute
{
    if ([attribute isEqualToString:@"placeholder"])
    {
        NSDictionary *args = [TGStringUtils argumentDictionaryInUrlString:[uri substringFromIndex:@"map-thumbnail://?".length]];
        bool isFlat = [args[@"flat"] boolValue];
        int cornerRadius = [args[@"cornerRadius"] intValue];
        bool noPin = [args[@"noPin"] boolValue];
        int position = [args[@"position"] intValue];
        
        static NSMutableDictionary *placeholderBySize = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^
        {
            placeholderBySize = [[NSMutableDictionary alloc] init];
        });
        
        CGSize size = [TGLocationThumbnailDataSource mapSizeForUri:uri];
        NSString *sizeString = [[NSString alloc] initWithFormat:@"%@-%@", NSStringFromCGSize(size), isFlat ? @"flat" : @"normal"];
        UIImage *placeholder = placeholderBySize[sizeString];
        if (placeholder != nil)
            return placeholder;
        
        UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
        UIImage *image = nil;
        if (isFlat && (cornerRadius > 0 || cornerRadius == -1))
            image = TGAverageColorAttachmentWithCornerRadiusImage([UIColor whiteColor], !isFlat, cornerRadius == -1 ? 0 : cornerRadius, 0);
        else
            image = TGAverageColorAttachmentImage([UIColor whiteColor], !isFlat, 0);
        [image drawInRect:CGRectMake(0.0f, 0.0f, size.width, size.height) blendMode:kCGBlendModeCopy alpha:1.0f];
        
        placeholder = UIGraphicsGetImageFromCurrentImageContext();
        if (placeholder != nil)
            placeholderBySize[sizeString] = placeholder;
        UIGraphicsEndImageContext();
        
        return placeholder;
    }
    
    return nil;
}

- (TGDataResource *)loadDataSyncWithUri:(NSString *)uri canWait:(bool)canWait acceptPartialData:(bool)__unused acceptPartialData asyncTaskId:(__autoreleasing id *)__unused asyncTaskId progress:(void (^)(float))__unused progress partialCompletion:(void (^)(TGDataResource *))__unused partialCompletion completion:(void (^)(TGDataResource *))__unused completion
{
    if (uri == nil)
        return nil;
        
    UIImage *cachedImage = [[TGMediaStoreContext instance] mediaImage:uri attributes:nil];
    if (cachedImage != nil)
        return [[TGDataResource alloc] initWithImage:cachedImage decoded:true];
    
    if (!canWait || ![TGLocationThumbnailDataSource _isDataLocallyAvailableForUri:uri])
        return nil;
    
    return [TGLocationThumbnailDataSource _performLoad:uri isCancelled:nil];
}

+ (bool)_isDataLocallyAvailableForUri:(NSString *)uri
{
    return [[[TGMediaStoreContext instance] temporaryFilesCache] containsValueForKey:[self sourceMapKeyForUri:uri]];
}

+ (TGDataResource *)_performLoad:(NSString *)uri isCancelled:(bool (^)())isCancelled
{
    if (isCancelled && isCancelled())
        return nil;
    
    NSData *thumbnailSourceData = [[[TGMediaStoreContext instance] temporaryFilesCache] getValueForKey:[self sourceMapKeyForUri:uri]];
    UIImage *image = [[UIImage alloc] initWithData:thumbnailSourceData];
    if (image == nil)
        return nil;
    
    return [self _performLoad:uri image:image size:[self mapSizeForUri:uri] isCancelled:isCancelled];
}

+ (void)drawAttributionInSize:(CGSize)size dark:(bool)dark
{
    NSString *text = @"© OpenStreetMap";
    const CGFloat averageGlyphWidth = 0.6f;
    CGFloat availableWidth = size.width - TGLocationThumbnailAttributionInset * 2.0f;
    CGFloat fontSize = MIN(TGLocationThumbnailAttributionMaximumFontSize, availableWidth / (averageGlyphWidth * text.length));
    if (fontSize <= 0.0f)
        return;
    
    UIFont *font = TGSystemFontOfSize(fontSize);
    CGSize textSize = OGPlatformTextSize(text, font, size, UILineBreakModeClip);
    CGPoint origin = CGPointMake(TGLocationThumbnailAttributionInset, CGFloor(size.height - textSize.height - TGLocationThumbnailAttributionInset / 2.0f));
    CGContextRef context = UIGraphicsGetCurrentContext();
    [[UIColor colorWithWhite:dark ? 0.0f : 1.0f alpha:0.6f] setFill];
    UIRectFillUsingBlendMode(CGRectMake(origin.x - 2.0f, origin.y, textSize.width + 4.0f, textSize.height), kCGBlendModeNormal);
    CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:dark ? 0.85f : 0.2f alpha:1.0f].CGColor);
    [text drawAtPoint:origin withFont:font];
}

+ (TGDataResource *)_performLoad:(NSString *)uri image:(UIImage *)image size:(CGSize)size isCancelled:(bool (^)())isCancelled
{
    if (isCancelled && isCancelled())
        return nil;
    
    NSDictionary *args = [TGStringUtils argumentDictionaryInUrlString:[uri substringFromIndex:@"map-thumbnail://?".length]];
    
    UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
    
    CGRect imageRect = CGRectMake(0.0f, -TGLocationThumbnailVerticalMargin, size.width + 1.0f, size.height + TGLocationThumbnailVerticalMargin * 2.0f);
    [image drawInRect:imageRect blendMode:kCGBlendModeCopy alpha:1.0f];
    
    TGPresentation *presentation = TGPresentation.current;
    if (presentation.pallete.isDark)
    {
        [[UIColor colorWithWhite:0.0f alpha:0.3f] setFill];
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height));
    }
    [self drawAttributionInSize:size dark:presentation.pallete.isDark];
    
    image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    
    bool isFlat = [args[@"flat"] boolValue];
    int cornerRadius = [args[@"cornerRadius"] intValue];
    int position = [args[@"position"] intValue];
    
    if (image != nil)
    {
        NSNumber *averageColor = [[TGMediaStoreContext instance] mediaImageAverageColor:uri];
        bool needsAverageColor = averageColor == nil;
        uint32_t averageColorValue = [averageColor intValue];
     
        uint32_t *averageColorPtr = needsAverageColor ? &averageColorValue : NULL;
        
        UIImage *thumbnailImage = nil;
        if (isFlat && (cornerRadius > 0 || cornerRadius == -1))
            thumbnailImage = TGLoadedAttachmentWithCornerRadiusImage(image, size, averageColorPtr, !isFlat, cornerRadius == -1 ? 0 : cornerRadius, 0, position);
        else
            thumbnailImage = TGLoadedAttachmentImage(image, size, averageColorPtr, !isFlat, position);
        
        if (thumbnailImage != nil)
        {
            [[TGMediaStoreContext instance] setMediaImageAverageColorForKey:uri averageColor:@(averageColorValue)];
            [[TGMediaStoreContext instance] setMediaImageForKey:uri image:thumbnailImage attributes:nil];
            
            return [[TGDataResource alloc] initWithImage:thumbnailImage decoded:true];
        }
    }
    
    return nil;
}

@end
