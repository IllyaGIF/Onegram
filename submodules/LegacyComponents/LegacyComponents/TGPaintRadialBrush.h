#import "TGPaintBrush.h"

@interface TGPaintRadialBrush : TGPaintBrush

- (CGImageRef)generateRadialStampForSize:(CGSize)size hardness:(CGFloat)hardness;

@end
