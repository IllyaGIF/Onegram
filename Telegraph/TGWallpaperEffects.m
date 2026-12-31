#import "TGWallpaperEffects.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageBlur.h"

static const CGFloat TGWallpaperBlurredImageSide = 320.0f;
static const NSInteger TGWallpaperBlurPasses = 3;

UIImage *TGWallpaperBlurredImage(UIImage *image)
{
    if (image.size.width < 1.0f || image.size.height < 1.0f)
        return image;
    
    CGFloat factor = TGWallpaperBlurredImageSide / MAX(image.size.width, image.size.height);
    CGSize size = CGSizeMake(MAX(1.0f, CGFloor(image.size.width * factor)), MAX(1.0f, CGFloor(image.size.height * factor)));
    UIGraphicsBeginImageContextWithOptions(size, true, 1.0f);
    [image drawInRect:CGRectMake(0.0f, 0.0f, size.width, size.height)];
    CGContextRef context = UIGraphicsGetCurrentContext();
    void *pixels = CGBitmapContextGetData(context);
    if (pixels != NULL)
    {
        for (NSInteger pass = 0; pass < TGWallpaperBlurPasses; pass++)
            telegramFastBlur((int)CGBitmapContextGetWidth(context), (int)CGBitmapContextGetHeight(context), (int)CGBitmapContextGetBytesPerRow(context), pixels);
    }
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

UIImage *TGWallpaperDimmedImage(UIImage *image, CGFloat dimming)
{
    if (image == nil || dimming <= 0.0f)
        return image;
    
    CGRect bounds = CGRectMake(0.0f, 0.0f, image.size.width, image.size.height);
    UIGraphicsBeginImageContextWithOptions(bounds.size, true, image.scale);
    [image drawInRect:bounds];
    [[UIColor colorWithWhite:0.0f alpha:dimming] setFill];
    UIRectFillUsingBlendMode(bounds, kCGBlendModeNormal);
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}
