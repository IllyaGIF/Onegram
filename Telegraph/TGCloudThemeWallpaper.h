#import <UIKit/UIKit.h>
#import "../submodules/LegacyComponents/LegacyComponents/TGWallpaperInfo.h"

@class SSignal;
@class TGDocumentMediaAttachment;

FOUNDATION_EXPORT NSString *const TGPatternWallpaperFilterBaseName;

FOUNDATION_EXPORT CGSize TGCloudThemeWallpaperSize(void);
FOUNDATION_EXPORT SSignal *TGCloudThemeDocumentData(TGDocumentMediaAttachment *document);
FOUNDATION_EXPORT UIImage *TGPatternWallpaperFilteredImage(NSString *filter, UIImage *pattern);
FOUNDATION_EXPORT UIImage *TGCloudThemeWallpaperImage(NSArray *colors, int32_t rotation, NSData *patternData, int32_t intensity, CGSize size);

@interface TGGradientWallpaperInfo : TGWallpaperInfo

- (instancetype)initWithWallpaperId:(int64_t)wallpaperId colors:(NSArray *)colors rotation:(int32_t)rotation;

@end

@interface TGPatternWallpaperInfo : TGWallpaperInfo

@property (nonatomic, readonly) bool isDark;

- (instancetype)initWithWallpaperId:(int64_t)wallpaperId colors:(NSArray *)colors rotation:(int32_t)rotation intensity:(int32_t)intensity document:(TGDocumentMediaAttachment *)document thumbnailUri:(NSString *)thumbnailUri;

- (NSString *)thumbnailFilter;
- (UIImage *)placeholderImage;
- (SSignal *)renderedImageSignal;

@end
