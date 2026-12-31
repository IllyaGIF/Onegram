#import "OGMaterialGlyphs.h"

#import "../../OnegramPlatform/OGPlatformGraphics.h"
#import "../../OnegramPlatform/OGPlatformVersion.h"

const CGFloat OGMaterialIconButtonSide = 48.0f;

static const CGFloat OGMaterialGlyphSide = 24.0f;
static const CGFloat OGMaterialBackArrowLineWidth = 2.0f;
static const CGFloat OGMaterialCloseLineWidth = 2.0f;
static const CGFloat OGMaterialCloseInset = 6.0f;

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

UIImage *OGMaterialCloseImage(UIColor *color)
{
    return OGPlatformRenderImage(CGSizeMake(OGMaterialGlyphSide, OGMaterialGlyphSide), OGPlatformScreenScale(), NO, ^(CGContextRef context)
    {
        CGFloat start = OGMaterialCloseInset;
        CGFloat end = OGMaterialGlyphSide - OGMaterialCloseInset;
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, OGMaterialCloseLineWidth);
        CGContextSetLineCap(context, kCGLineCapSquare);
        CGContextMoveToPoint(context, start, start);
        CGContextAddLineToPoint(context, end, end);
        CGContextMoveToPoint(context, end, start);
        CGContextAddLineToPoint(context, start, end);
        CGContextStrokePath(context);
    });
}

UIImage *OGMaterialEditImage(UIColor *color)
{
    return OGPlatformRenderImage(CGSizeMake(OGMaterialGlyphSide, OGMaterialGlyphSide), OGPlatformScreenScale(), NO, ^(CGContextRef context)
    {
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, 1.0f);
        CGContextSetLineJoin(context, kCGLineJoinRound);

        CGContextMoveToPoint(context, 3.5f, 17.5f);
        CGContextAddLineToPoint(context, 3.5f, 20.5f);
        CGContextAddLineToPoint(context, 6.5f, 20.5f);
        CGContextAddLineToPoint(context, 17.1f, 9.9f);
        CGContextAddLineToPoint(context, 14.1f, 6.9f);
        CGContextClosePath(context);
        CGContextDrawPath(context, kCGPathFillStroke);

        CGContextMoveToPoint(context, 15.6f, 5.4f);
        CGContextAddLineToPoint(context, 17.6f, 3.4f);
        CGContextAddLineToPoint(context, 20.6f, 6.4f);
        CGContextAddLineToPoint(context, 18.6f, 8.4f);
        CGContextClosePath(context);
        CGContextDrawPath(context, kCGPathFillStroke);
    });
}

UIImage *OGMaterialSearchImage(UIColor *color)
{
    return OGPlatformRenderImage(CGSizeMake(OGMaterialGlyphSide, OGMaterialGlyphSide), OGPlatformScreenScale(), NO, ^(CGContextRef context)
    {
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, 2.0f);
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextStrokeEllipseInRect(context, CGRectMake(4.0f, 4.0f, 11.5f, 11.5f));
        CGContextMoveToPoint(context, 14.0f, 14.0f);
        CGContextAddLineToPoint(context, 19.5f, 19.5f);
        CGContextStrokePath(context);
    });
}
