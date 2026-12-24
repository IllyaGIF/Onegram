#import "OGMaterialGlyphs.h"

#import "../../OnegramPlatform/OGPlatformGraphics.h"
#import "../../OnegramPlatform/OGPlatformVersion.h"

const CGFloat OGMaterialIconButtonSide = 48.0f;

static const CGFloat OGMaterialGlyphSide = 24.0f;
static const CGFloat OGMaterialBackArrowLineWidth = 2.0f;

UIImage *OGMaterialBackArrowImage(UIColor *color)
{
    CGFloat side = OGMaterialIconButtonSide;
    return OGPlatformRenderImage(CGSizeMake(side, side), OGPlatformScreenScale(), NO, ^(CGContextRef context)
    {
        CGFloat origin = (side - OGMaterialGlyphSide) * 0.5f;
        CGFloat unit = OGMaterialGlyphSide / 24.0f;
        CGContextTranslateCTM(context, origin, origin);
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, OGMaterialBackArrowLineWidth);
        CGContextSetLineCap(context, kCGLineCapSquare);
        CGContextSetLineJoin(context, kCGLineJoinMiter);
        CGContextMoveToPoint(context, 5.0f * unit, 12.0f * unit);
        CGContextAddLineToPoint(context, 19.0f * unit, 12.0f * unit);
        CGContextStrokePath(context);
        CGContextMoveToPoint(context, 11.5f * unit, 5.5f * unit);
        CGContextAddLineToPoint(context, 5.0f * unit, 12.0f * unit);
        CGContextAddLineToPoint(context, 11.5f * unit, 18.5f * unit);
        CGContextStrokePath(context);
    });
}
