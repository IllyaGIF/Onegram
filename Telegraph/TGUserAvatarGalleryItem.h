#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryImageItem.h"

@class TGMediaOriginInfo;

@interface TGUserAvatarGalleryItem : TGModernGalleryImageItem

@property (nonatomic, strong, readonly) NSString *legacyThumbnailUrl;
@property (nonatomic, strong, readonly) NSString *legacyUrl;

@property (nonatomic, readonly) bool isCurrent;

- (instancetype)initWithLegacyThumbnailUrl:(NSString *)legacyThumbnailUrl legacyUrl:(NSString *)legacyUrl imageId:(int64_t)imageId imageSize:(CGSize)imageSize isCurrent:(bool)isCurrent;
- (instancetype)initWithThumbnailCacheUrl:(NSString *)thumbnailCacheUrl fullCacheUrl:(NSString *)fullCacheUrl imageId:(int64_t)imageId imageSize:(CGSize)imageSize isCurrent:(bool)isCurrent origin:(TGMediaOriginInfo *)origin;

- (NSString *)filePath;

@end
