#import "TGPaintArrowBrush.h"

@implementation TGPaintArrowBrush

- (bool)arrow
{
    return true;
}

static UIImage *arrowBrushPreviewImage = nil;

- (UIImage *)previewImage
{
    return arrowBrushPreviewImage;
}

- (void)setPreviewImage:(UIImage *)previewImage
{
    arrowBrushPreviewImage = previewImage;
}

@end
