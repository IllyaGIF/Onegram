#import "TGMaterialImageSource.h"
#import "TGSpoilerThumbnail.h"

#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGSharedPhotoSignals.h"
#import "TGSharedVideoSignals.h"
#import "TGSharedFileSignals.h"
#import "TGSharedMediaUtils.h"
#import "TGSharedMediaSignals.h"

static NSString *const TGMaterialMediaUriPrefix = @"media:";
static NSString *const TGMaterialCoveredUriSuffix = @":covered";
static NSString *const TGMaterialNativeUriPrefix = @"native:";
static NSString *const TGMaterialStickerUriPrefix = @"sticker-preview://";
static NSString *const TGMaterialMapUriPrefix = @"map-thumbnail://";
static NSString *const TGMaterialPeerPhotoUriPrefix = @"peerphoto:";
static const NSUInteger TGMaterialPeerPhotoMaximumRetries = 3;
static const NSTimeInterval TGMaterialPeerPhotoRetryDelay = 4.0;
static char TGMaterialNativeImagesKey;

static NSString *TGMaterialSmallPeerPhotoUri(NSString *uri)
{
    if (![uri hasPrefix:TGMaterialPeerPhotoUriPrefix] || ![uri hasSuffix:@":1"])
        return nil;
    return [[uri substringToIndex:uri.length - 1] stringByAppendingString:@"0"];
}

@interface TGMaterialImageRequest : NSObject

@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *filter;
@property (nonatomic, copy) NSString *path;
@property (nonatomic, copy) OGMaterialImageCompletion completion;
@property (nonatomic) NSUInteger retryCount;
@property (nonatomic) bool cancelled;

@end

@implementation TGMaterialImageRequest

@end

@interface TGMaterialMediaImageRequest : NSObject

@property (nonatomic, strong) SMetaDisposable *disposable;

@end

@implementation TGMaterialMediaImageRequest

@end

@interface TGMaterialStickerImageRequest : NSObject

@property (nonatomic, strong) id taskId;

@end

@implementation TGMaterialStickerImageRequest

@end

@interface TGMaterialNativeImageReference : NSObject

@property (nonatomic, weak) UIImage *image;

@end

@implementation TGMaterialNativeImageReference

@end

@interface TGMaterialNativeImage : NSObject

@property (nonatomic, copy) NSString *uri;
@property (nonatomic, strong) UIImage *image;

@end

@implementation TGMaterialNativeImage

@end

@interface TGMaterialImageSource () <ASWatcher>
{
    NSMutableDictionary *_nativeImages;
    NSUInteger _nativeImageIndex;
    NSMutableDictionary *_requestsByPath;
    NSCache *_mediaByUri;
}

@end

@implementation TGMaterialImageSource

@synthesize actionHandle = _actionHandle;

+ (TGMaterialImageSource *)sharedSource
{
    static TGMaterialImageSource *source = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        source = [[TGMaterialImageSource alloc] init];
    });
    return source;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        _requestsByPath = [[NSMutableDictionary alloc] init];
        _mediaByUri = [[NSCache alloc] init];
        _mediaByUri.countLimit = 400;
        _nativeImages = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
}

- (NSString *)filterForPixelSize:(CGSize)size
{
    if (size.width <= 0.0f || size.height <= 0.0f)
        return nil;
    CGFloat scale = MAX(1.0f, [UIScreen mainScreen].scale);
    int width = (int)ceil(size.width / scale);
    int height = (int)ceil(size.height / scale);
    return [[NSString alloc] initWithFormat:@"circle:%dx%d", width, height];
}

- (NSString *)uriForMediaAttachment:(id)attachment
{
    return [self uriForMediaAttachment:attachment covered:false];
}

- (NSString *)uriForMediaAttachment:(id)attachment covered:(bool)covered
{
    NSString *uri = nil;
    if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
    {
        TGImageMediaAttachment *image = attachment;
        uri = [[NSString alloc] initWithFormat:@"%@image:%lld:%lld", TGMaterialMediaUriPrefix, image.imageId, image.localImageId];
    }
    else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
    {
        TGVideoMediaAttachment *video = attachment;
        uri = [[NSString alloc] initWithFormat:@"%@video:%lld:%lld", TGMaterialMediaUriPrefix, video.videoId, video.localVideoId];
    }
    else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
    {
        TGDocumentMediaAttachment *document = attachment;
        uri = [[NSString alloc] initWithFormat:@"%@document:%lld:%lld", TGMaterialMediaUriPrefix, document.documentId, document.localDocumentId];
    }
    if (uri != nil && covered)
        uri = [uri stringByAppendingString:TGMaterialCoveredUriSuffix];
    if (uri != nil)
        [_mediaByUri setObject:attachment forKey:uri];
    return uri ?: @"";
}

- (NSString *)uriForImage:(UIImage *)image side:(CGFloat)side
{
    return [self uriForImage:image side:side circular:false];
}

- (NSString *)uriForAvatarImage:(UIImage *)image side:(CGFloat)side
{
    return [self uriForImage:image side:side circular:true];
}

- (NSString *)uriForImage:(UIImage *)image side:(CGFloat)side circular:(bool)circular
{
    if (image == nil)
        return @"";
    NSMutableDictionary *variants = objc_getAssociatedObject(image, &TGMaterialNativeImagesKey);
    if (variants == nil)
    {
        variants = [[NSMutableDictionary alloc] init];
        objc_setAssociatedObject(image, &TGMaterialNativeImagesKey, variants, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSNumber *variantKey = @(circular ? -side : side);
    TGMaterialNativeImage *nativeImage = variants[variantKey];
    if (nativeImage == nil)
    {
        nativeImage = [[TGMaterialNativeImage alloc] init];
        nativeImage.uri = [[NSString alloc] initWithFormat:@"%@%lu", TGMaterialNativeUriPrefix, (unsigned long)++_nativeImageIndex];
        CGSize size = image.size;
        CGFloat fit = circular ? side / MAX(1.0f, MIN(size.width, size.height)) : MIN(1.0f, side / MAX(1.0f, MAX(size.width, size.height)));
        CGSize fittedSize = CGSizeMake(size.width * fit, size.height * fit);
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
        if (circular)
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0.0f, 0.0f, side, side)] addClip];
        [image drawInRect:CGRectMake((side - fittedSize.width) / 2.0f, (side - fittedSize.height) / 2.0f, fittedSize.width, fittedSize.height)];
        nativeImage.image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        variants[variantKey] = nativeImage;
        TGMaterialNativeImageReference *reference = [[TGMaterialNativeImageReference alloc] init];
        reference.image = nativeImage.image;
        _nativeImages[nativeImage.uri] = reference;
        [self removeReleasedNativeImages];
    }
    return nativeImage.uri;
}

- (void)removeReleasedNativeImages
{
    if (_nativeImages.count % 256 != 0)
        return;
    for (NSString *uri in [_nativeImages allKeys])
    {
        if (((TGMaterialNativeImageReference *)_nativeImages[uri]).image == nil)
            [_nativeImages removeObjectForKey:uri];
    }
}

- (id)stickerImageForUri:(NSString *)uri completion:(OGMaterialImageCompletion)completion
{
    TGMaterialStickerImageRequest *request = [[TGMaterialStickerImageRequest alloc] init];
    request.taskId = [[TGImageManager instance] beginLoadingImageAsyncWithUri:uri decode:true progress:nil partialCompletion:nil completion:^(UIImage *image)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            completion(image);
        });
    }];
    return request;
}

- (id)mediaImageForUri:(NSString *)uri size:(CGSize)size completion:(OGMaterialImageCompletion)completion
{
    id attachment = [_mediaByUri objectForKey:uri];
    CGFloat scale = MAX(1.0f, [UIScreen mainScreen].scale);
    CGSize pointSize = CGSizeMake(MAX(1.0f, (CGFloat)ceil(size.width / scale)), MAX(1.0f, (CGFloat)ceil(size.height / scale)));
    SSignal *signal = nil;
    void (^squareCorners)(void *, int, int, int) = [TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:0.0f];
    if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
    {
        NSString *cacheKey = [[NSString alloc] initWithFormat:@"material-%@-%dx%d", uri, (int)pointSize.width, (int)pointSize.height];
        signal = [TGSharedPhotoSignals sharedPhotoImage:attachment size:pointSize threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:squareCorners cacheKey:cacheKey];
    }
    else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
        signal = [TGSharedVideoSignals squareVideoThumbnail:attachment ofSize:pointSize threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:squareCorners];
    else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
        signal = [TGSharedFileSignals squareFileThumbnail:attachment ofSize:pointSize threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:squareCorners];

    if ([uri hasSuffix:TGMaterialCoveredUriSuffix])
        signal = [TGSpoilerThumbnail coveredThumbnailSignal:signal size:pointSize cornerRadius:0.0f];

    if (signal == nil)
    {
        completion(nil);
        return nil;
    }

    TGMaterialMediaImageRequest *request = [[TGMaterialMediaImageRequest alloc] init];
    request.disposable = [[SMetaDisposable alloc] init];
    __block UIImage *bestImage = nil;
    __block bool delivered = false;
    void (^deliver)(void) = ^
    {
        if (delivered)
            return;
        delivered = true;
        completion(bestImage);
    };
    [request.disposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(id next)
    {
        if ([next isKindOfClass:[UIImage class]])
            bestImage = next;
        else if ([next isKindOfClass:[NSNumber class]] && [next floatValue] >= 2.0f - FLT_EPSILON && bestImage != nil)
            deliver();
    } error:^(__unused id error)
    {
        deliver();
    } completed:^
    {
        deliver();
    }]];
    return request;
}

- (id)materialImageForUri:(NSString *)uri size:(CGSize)size completion:(OGMaterialImageCompletion)completion
{
    if (uri.length == 0 || completion == nil)
    {
        if (completion != nil)
            completion(nil);
        return nil;
    }

    if ([uri hasPrefix:TGMaterialMediaUriPrefix])
        return [self mediaImageForUri:uri size:size completion:completion];

    if ([uri hasPrefix:TGMaterialNativeUriPrefix])
    {
        completion(((TGMaterialNativeImageReference *)_nativeImages[uri]).image);
        return nil;
    }

    if ([uri hasPrefix:TGMaterialStickerUriPrefix] || [uri hasPrefix:TGMaterialMapUriPrefix])
        return [self stickerImageForUri:uri completion:completion];

    NSString *filter = [self filterForPixelSize:size];
    UIImage *cachedImage = [TGRemoteImageView imageFromCache:uri filter:filter cache:nil];
    if (cachedImage != nil)
    {
        completion(cachedImage);
        return nil;
    }

    TGMaterialImageRequest *request = [[TGMaterialImageRequest alloc] init];
    request.uri = uri;
    request.filter = filter;
    request.completion = completion;
    [self startRequest:request uri:uri];
    return request;
}

- (void)startRequest:(TGMaterialImageRequest *)request uri:(NSString *)uri
{
    NSString *path = [TGRemoteImageView preloadImage:uri filter:request.filter blurIfRemote:false cache:nil allowThumbnailCache:false watcher:self];
    request.path = path;
    if (path == nil)
    {
        request.completion([TGRemoteImageView imageFromCache:uri filter:request.filter cache:nil]);
        return;
    }
    NSMutableArray *requests = _requestsByPath[path];
    if (requests == nil)
    {
        requests = [[NSMutableArray alloc] init];
        _requestsByPath[path] = requests;
    }
    [requests addObject:request];
}

- (void)failRequest:(TGMaterialImageRequest *)request path:(NSString *)path
{
    NSString *smallUri = TGMaterialSmallPeerPhotoUri(request.uri);
    if (smallUri != nil && [path rangeOfString:smallUri].location == NSNotFound)
    {
        [self startRequest:request uri:smallUri];
        return;
    }
    if (![request.uri hasPrefix:TGMaterialPeerPhotoUriPrefix] || request.retryCount >= TGMaterialPeerPhotoMaximumRetries)
    {
        request.completion(nil);
        return;
    }
    NSTimeInterval delay = TGMaterialPeerPhotoRetryDelay * (NSTimeInterval)(1 << request.retryCount);
    request.retryCount++;
    request.path = nil;
    TGDispatchAfter(delay, dispatch_get_main_queue(), ^
    {
        if (!request.cancelled)
            [self startRequest:request uri:request.uri];
    });
}

- (void)materialCancelImageRequest:(id)request
{
    if ([request isKindOfClass:[TGMaterialMediaImageRequest class]])
    {
        [((TGMaterialMediaImageRequest *)request).disposable dispose];
        return;
    }
    if ([request isKindOfClass:[TGMaterialStickerImageRequest class]])
    {
        [[TGImageManager instance] cancelTaskWithId:((TGMaterialStickerImageRequest *)request).taskId];
        return;
    }
    if (![request isKindOfClass:[TGMaterialImageRequest class]])
        return;
    ((TGMaterialImageRequest *)request).cancelled = true;
    NSString *path = ((TGMaterialImageRequest *)request).path;
    if (path == nil)
        return;
    NSMutableArray *requests = _requestsByPath[path];
    [requests removeObjectIdenticalTo:request];
    if (requests != nil && requests.count == 0)
    {
        [_requestsByPath removeObjectForKey:path];
        [ActionStageInstance() removeWatcher:self fromPath:path];
    }
}

- (void)actorCompleted:(int)status path:(NSString *)path result:(id)result
{
    UIImage *image = nil;
    if (status == ASStatusSuccess && [result isKindOfClass:[SGraphObjectNode class]] && [((SGraphObjectNode *)result).object isKindOfClass:[UIImage class]])
        image = ((SGraphObjectNode *)result).object;

    dispatch_async(dispatch_get_main_queue(), ^
    {
        NSArray *requests = [_requestsByPath[path] copy];
        [_requestsByPath removeObjectForKey:path];
        for (TGMaterialImageRequest *request in requests)
        {
            if (image != nil)
                request.completion(image);
            else
                [self failRequest:request path:path];
        }
    });
}

@end
