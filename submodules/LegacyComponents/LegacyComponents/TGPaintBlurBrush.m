#import "TGPaintBlurBrush.h"

const CGFloat TGPaintBlurBrushPreviewHardness = 0.0f;

@implementation TGPaintBlurBrush

- (bool)blur
{
    return true;
}

- (CGFloat)alpha
{
    return 1.0f;
}

- (CGFloat)scale
{
    return 1.6f;
}

- (CGImageRef)previewStampRef
{
    if (_previewStampRef == NULL)
        _previewStampRef = [self generateRadialStampForSize:TGPaintBrushPreviewTextureSize hardness:TGPaintBlurBrushPreviewHardness];
    
    return _previewStampRef;
}

static UIImage *blurBrushPreviewImage = nil;

- (UIImage *)previewImage
{
    return blurBrushPreviewImage;
}

- (void)setPreviewImage:(UIImage *)previewImage
{
    blurBrushPreviewImage = previewImage;
}

@end
