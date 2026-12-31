#import "TGPaintSwatch.h"

@implementation TGPaintSwatch

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return true;
    
    if (!object || ![object isKindOfClass:[self class]])
        return false;
    
    TGPaintSwatch *swatch = (TGPaintSwatch *)object;
    return [swatch.color isEqual:self.color] && fabs(swatch.colorLocaton - self.colorLocaton) < FLT_EPSILON && fabs(swatch.brushWeight - self.brushWeight) < FLT_EPSILON;
}

- (instancetype)swatchWithCustomColor:(UIColor *)color colorLocation:(CGFloat)colorLocation
{
    TGPaintSwatch *swatch = [TGPaintSwatch swatchWithColor:color colorLocation:colorLocation brushWeight:_brushWeight];
    swatch->_custom = true;
    return swatch;
}

- (instancetype)swatchWithBrushWeight:(CGFloat)brushWeight
{
    TGPaintSwatch *swatch = [TGPaintSwatch swatchWithColor:_color colorLocation:_colorLocaton brushWeight:brushWeight];
    swatch->_custom = _custom;
    return swatch;
}

+ (instancetype)swatchWithColor:(UIColor *)color colorLocation:(CGFloat)colorLocation brushWeight:(CGFloat)brushWeight
{
    TGPaintSwatch *swatch = [[TGPaintSwatch alloc] init];
    swatch->_color = color;
    swatch->_colorLocaton = colorLocation;
    swatch->_brushWeight = brushWeight;
    
    return swatch;
}

@end
