#import "TGCollectionMenuController.h"

@class TGOwnGradientWallpaperInfo;

@interface TGGradientWallpaperController : TGCollectionMenuController

- (instancetype)initWithWallpaper:(TGOwnGradientWallpaperInfo *)wallpaper completion:(void (^)(TGOwnGradientWallpaperInfo *wallpaper))completion;

+ (void)presentFromController:(UIViewController *)controller completion:(void (^)(TGOwnGradientWallpaperInfo *wallpaper))completion;

@end
