#import "OGCurrentNavigationGlyphs.h"

#import "../../OnegramPlatform/OGPlatformGraphics.h"
#import "../../OnegramPlatform/OGPlatformVersion.h"

const CGFloat OGCurrentNavigationButtonSide = 44.0f;

static const CGFloat OGCurrentBackArrowTipX = 17.0f;
static const CGFloat OGCurrentBackArrowArmX = 24.6f;
static const CGFloat OGCurrentBackArrowArmY = 14.0f;
static const CGFloat OGCurrentBackArrowLineWidth = 2.0f;

UIImage *OGCurrentBackArrowImage(UIColor *color)
{
    CGFloat side = OGCurrentNavigationButtonSide;
    return OGPlatformRenderImage(CGSizeMake(side, side), OGPlatformScreenScale(), NO, ^(CGContextRef context)
    {
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, OGCurrentBackArrowLineWidth);
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextMoveToPoint(context, OGCurrentBackArrowArmX, OGCurrentBackArrowArmY);
        CGContextAddLineToPoint(context, OGCurrentBackArrowTipX, side * 0.5f);
        CGContextAddLineToPoint(context, OGCurrentBackArrowArmX, side - OGCurrentBackArrowArmY);
        CGContextStrokePath(context);
    });
}
