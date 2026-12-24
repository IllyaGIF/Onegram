#import "TGUserAvatarGalleryItem.h"

#import "TGUserAvatarGalleryItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGRemoteImageView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGStringUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaOriginInfo.h"

static void OGCompatResolveAvatarUrls(NSString **thumbnailUrl, NSString **fullUrl)
{
    NSString *full = [*fullUrl length] != 0 ? *fullUrl : *thumbnailUrl;
    NSString *thumbnail = [*thumbnailUrl length] != 0 ? *thumbnailUrl : full;
    *fullUrl = full ?: @"";
    *thumbnailUrl = thumbnail ?: @"";
}

static NSString *OGAvatarQueryField(NSString *name, NSString *value)
{
    return [name stringByAppendingString:[TGStringUtils stringByEscapingForURL:value]];
}

static NSString *OGAvatarGalleryImageUri(int64_t imageId, NSString *thumbnailUrl, NSString *fullUrl, CGSize size, NSString *originValue)
{
    int width = (int)size.width;
    int height = (int)size.height;
    NSString *cachedPath = [[TGRemoteImageView sharedCache] pathForCachedData:fullUrl];

    NSMutableArray *fields = [[NSMutableArray alloc] init];
    [fields addObject:[NSString stringWithFormat:@"id=%lld", imageId]];
    [fields addObject:OGAvatarQueryField(@"legacy-file-path=", cachedPath ?: @"")];
    [fields addObject:OGAvatarQueryField(@"legacy-thumbnail-cache-url=", thumbnailUrl)];
    [fields addObject:[NSString stringWithFormat:@"width=%d&height=%d&renderWidth=%d&renderHeight=%d", width, height, width, height]];
    [fields addObject:@"messageId=0&conversationId=0"];
    if (originValue != nil)
        [fields addObject:[@"origin_info=" stringByAppendingString:originValue]];
    [fields addObject:OGAvatarQueryField(@"legacy-cache-url=", fullUrl)];
    return [@"media-gallery-image://?&" stringByAppendingString:[fields componentsJoinedByString:@"&"]];
}

static NSString *OGAvatarGalleryPeerUri(NSString *thumbnailUrl, NSString *fullUrl, CGSize size, NSString *originValue)
{
    NSMutableArray *fields = [[NSMutableArray alloc] init];
    [fields addObject:OGAvatarQueryField(@"legacy-cache-url=", fullUrl)];
    [fields addObject:OGAvatarQueryField(@"legacy-thumbnail-cache-url=", thumbnailUrl)];
    if (originValue != nil)
        [fields addObject:[@"origin_info=" stringByAppendingString:originValue]];
    [fields addObject:[NSString stringWithFormat:@"width=%d&height=%d", (int)size.width, (int)size.height]];
    return [@"peer-avatar://?" stringByAppendingString:[fields componentsJoinedByString:@"&"]];
}

@implementation TGUserAvatarGalleryItem

- (instancetype)initWithLegacyThumbnailUrl:(NSString *)legacyThumbnailUrl legacyUrl:(NSString *)legacyUrl imageId:(int64_t)imageId imageSize:(CGSize)imageSize isCurrent:(bool)isCurrent
{
    return [self initWithThumbnailCacheUrl:legacyThumbnailUrl fullCacheUrl:legacyUrl imageId:imageId imageSize:imageSize isCurrent:isCurrent origin:nil];
}

- (instancetype)initWithThumbnailCacheUrl:(NSString *)thumbnailCacheUrl fullCacheUrl:(NSString *)fullCacheUrl imageId:(int64_t)imageId imageSize:(CGSize)imageSize isCurrent:(bool)isCurrent origin:(TGMediaOriginInfo *)origin
{
    OGCompatResolveAvatarUrls(&thumbnailCacheUrl, &fullCacheUrl);

    NSString *originValue = origin != nil ? [TGStringUtils stringByEscapingForURL:[origin stringRepresentation]] : nil;
    NSString *imageUri = imageId != 0 ? OGAvatarGalleryImageUri(imageId, thumbnailCacheUrl, fullCacheUrl, imageSize, originValue) : OGAvatarGalleryPeerUri(thumbnailCacheUrl, fullCacheUrl, imageSize, originValue);

    self = [super initWithUri:imageUri imageSize:imageSize];
    if (self != nil)
    {
        self.imageId = imageId;
        _legacyThumbnailUrl = thumbnailCacheUrl;
        _legacyUrl = fullCacheUrl;
        _isCurrent = isCurrent;
    }
    return self;
}

- (Class)viewClass
{
    return [TGUserAvatarGalleryItemView class];
}

- (NSString *)filePath
{
    return [[TGRemoteImageView sharedCache] pathForCachedData:_legacyUrl];
}

- (BOOL)isEqual:(id)object
{
    TGUserAvatarGalleryItem *candidate = [object isKindOfClass:[TGUserAvatarGalleryItem class]] ? object : nil;
    if (candidate == nil)
        return false;
    
    bool hasImageIds = candidate.imageId != 0 || self.imageId != 0;
    if (hasImageIds)
        return candidate.imageId == self.imageId;
    
    bool bothCurrent = candidate->_isCurrent && _isCurrent;
    return bothCurrent || [super isEqual:candidate];
}

@end
