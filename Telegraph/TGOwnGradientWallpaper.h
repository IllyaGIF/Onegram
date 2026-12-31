#import <UIKit/UIKit.h>
#import "../submodules/LegacyComponents/LegacyComponents/TGWallpaperInfo.h"

FOUNDATION_EXPORT const NSUInteger TGOwnGradientMaximumColorCount;

@interface TGOwnGradientWallpaperInfo : TGWallpaperInfo

@property (nonatomic, strong, readonly) NSArray *colors;
@property (nonatomic, readonly) int32_t angle;
@property (nonatomic, readonly) int32_t blur;
@property (nonatomic, readonly) int32_t dimming;

- (instancetype)initWithColors:(NSArray *)colors angle:(int32_t)angle blur:(int32_t)blur dimming:(int32_t)dimming;
- (UIImage *)imageWithSize:(CGSize)size;

+ (instancetype)defaultWallpaper;
+ (NSArray *)recentWallpapers;
+ (void)addRecentWallpaper:(TGOwnGradientWallpaperInfo *)wallpaper;

@end
