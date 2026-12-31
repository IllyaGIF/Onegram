#import "TGFaceScanFrameView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static const NSInteger TGFaceScanStripeCount = 64;
static const NSInteger TGFaceScanStripesPerSegment = 4;
static const CGFloat TGFaceScanLineWidth = 4.0f;
static const CGFloat TGFaceScanStripeInset = 13.0f;
static const CGFloat TGFaceScanCornerRadius = 18.0f;
static const CGFloat TGFaceScanCornerLength = 34.0f;
static const CGFloat TGFaceScanIdleStripeEnd = 0.32f;
static const NSTimeInterval TGFaceScanAnimationDuration = 0.3;

@interface TGFaceScanFrameView ()
{
    CAShapeLayer *_viewFinderLayer;
    CAShapeLayer *_successLayer;
    NSMutableArray *_stripeLayers;
}

@end

@implementation TGFaceScanFrameView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        _viewFinderLayer = [self addLineWithPath:[self viewFinderPath] color:[UIColor whiteColor]];
        _successLayer = [self addLineWithPath:[UIBezierPath bezierPathWithOvalInRect:self.bounds] color:UIColorRGB(0x00ca48)];
        _stripeLayers = [[NSMutableArray alloc] init];
        for (NSInteger index = 0; index < TGFaceScanStripeCount; index++)
            [_stripeLayers addObject:[self addLineWithPath:[self stripePathAtIndex:index] color:UIColorRGB(0xaaaaaa)]];
        [self setState:TGFaceScanFrameStateViewFinder completedSegments:nil];
    }
    return self;
}

- (CAShapeLayer *)addLineWithPath:(UIBezierPath *)path color:(UIColor *)color
{
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.frame = self.bounds;
    layer.path = path.CGPath;
    layer.strokeColor = color.CGColor;
    layer.fillColor = [UIColor clearColor].CGColor;
    layer.lineWidth = TGFaceScanLineWidth;
    layer.lineCap = kCALineCapRound;
    [self.layer addSublayer:layer];
    return layer;
}

- (UIBezierPath *)viewFinderPath
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat side = self.bounds.size.width;
    CGFloat radius = TGFaceScanCornerRadius;
    CGFloat length = TGFaceScanCornerLength;
    for (NSInteger quarter = 0; quarter < 4; quarter++)
    {
        CGFloat rotation = (CGFloat)(M_PI_2 * quarter);
        CGAffineTransform transform = CGAffineTransformMakeTranslation(side / 2.0f, side / 2.0f);
        transform = CGAffineTransformRotate(transform, rotation);
        transform = CGAffineTransformTranslate(transform, -side / 2.0f, -side / 2.0f);
        [path moveToPoint:CGPointApplyAffineTransform(CGPointMake(0.0f, length), transform)];
        [path addLineToPoint:CGPointApplyAffineTransform(CGPointMake(0.0f, radius), transform)];
        [path addArcWithCenter:CGPointApplyAffineTransform(CGPointMake(radius, radius), transform) radius:radius startAngle:(CGFloat)M_PI + rotation endAngle:(CGFloat)(M_PI * 1.5) + rotation clockwise:true];
        [path addLineToPoint:CGPointApplyAffineTransform(CGPointMake(length, 0.0f), transform)];
    }
    return path;
}

- (UIBezierPath *)stripePathAtIndex:(NSInteger)index
{
    CGFloat center = self.bounds.size.width / 2.0f;
    CGFloat angle = (CGFloat)(index * 2.0 * M_PI / TGFaceScanStripeCount - M_PI_2);
    CGFloat horizontal = (CGFloat)cos(angle);
    CGFloat vertical = (CGFloat)sin(angle);
    CGFloat innerRadius = center - TGFaceScanStripeInset;
    CGFloat outerRadius = center + TGFaceScanStripeInset;
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(center + innerRadius * horizontal, center + innerRadius * vertical)];
    [path addLineToPoint:CGPointMake(center + outerRadius * horizontal, center + outerRadius * vertical)];
    return path;
}

- (void)setState:(TGFaceScanFrameState)state completedSegments:(NSSet *)completedSegments
{
    [CATransaction begin];
    [CATransaction setAnimationDuration:TGFaceScanAnimationDuration];
    _viewFinderLayer.opacity = state == TGFaceScanFrameStateViewFinder ? 1.0f : 0.0f;
    _successLayer.opacity = state == TGFaceScanFrameStateSuccess ? 1.0f : 0.0f;
    for (NSInteger index = 0; index < TGFaceScanStripeCount; index++)
    {
        CAShapeLayer *layer = _stripeLayers[index];
        bool completed = [completedSegments containsObject:@(index / TGFaceScanStripesPerSegment)];
        layer.opacity = state == TGFaceScanFrameStateSegments ? 1.0f : 0.0f;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        layer.strokeEnd = completed ? 1.0f : TGFaceScanIdleStripeEnd;
#endif
        layer.strokeColor = (completed ? UIColorRGB(0x00ca48) : UIColorRGB(0xaaaaaa)).CGColor;
    }
    [CATransaction commit];
}

@end
