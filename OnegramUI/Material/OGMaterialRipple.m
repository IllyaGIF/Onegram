#import "OGMaterialRipple.h"

#import <QuartzCore/QuartzCore.h>

static const NSInteger OGMaterialRippleTag = 0x4F474D52;
static const CFTimeInterval OGMaterialRippleExpandDuration = 0.32;
static const CFTimeInterval OGMaterialRippleFadeDuration = 0.26;
static const CFTimeInterval OGMaterialRippleMinimumVisibleDuration = 0.16;

UIColor *OGMaterialRippleColor(BOOL dark)
{
    return dark ? [UIColor colorWithWhite:1.0f alpha:0.14f] : [UIColor colorWithWhite:0.0f alpha:0.11f];
}

@interface OGMaterialRippleView ()
{
    CALayer *_activeLayer;
    CFTimeInterval _activeStartTime;
}

@end

@implementation OGMaterialRippleView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.tag = OGMaterialRippleTag;
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _rippleColor = OGMaterialRippleColor(NO);
    }
    return self;
}

+ (OGMaterialRippleView *)rippleViewInControl:(UIControl *)control
{
    for (UIView *child in control.subviews)
    {
        if (child.tag == OGMaterialRippleTag && [child isKindOfClass:[OGMaterialRippleView class]])
            return (OGMaterialRippleView *)child;
    }
    return nil;
}

+ (OGMaterialRippleView *)attachToControl:(UIControl *)control
{
    if (control == nil)
        return nil;
    OGMaterialRippleView *rippleView = [self rippleViewInControl:control];
    if (rippleView != nil)
        return rippleView;
    rippleView = [[OGMaterialRippleView alloc] initWithFrame:control.bounds];
    [control insertSubview:rippleView atIndex:0];
    [rippleView trackControl:control];
    return rippleView;
}

- (void)trackControl:(UIControl *)control
{
    [control addTarget:self action:@selector(controlTouchDown:withEvent:) forControlEvents:UIControlEventTouchDown];
    [control addTarget:self action:@selector(controlTouchEnded) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
}

- (void)setUnbounded:(BOOL)unbounded
{
    _unbounded = unbounded;
    self.clipsToBounds = !unbounded;
}

- (void)controlTouchDown:(UIControl *)control withEvent:(UIEvent *)event
{
    UITouch *touch = [[event touchesForView:control] anyObject];
    CGPoint point = touch != nil ? [touch locationInView:self] : CGPointMake(self.bounds.size.width * 0.5f, self.bounds.size.height * 0.5f);
    if (self.hidden || self.window == nil)
        return;
    [self beginAtPoint:point];
}

- (void)controlTouchEnded
{
    [self end];
}

- (void)beginAtPoint:(CGPoint)point
{
    [self end];

    CGSize size = self.bounds.size;
    if (size.width < 1.0f || size.height < 1.0f)
        return;

    CGFloat radius = 0.0f;
    CGPoint center = point;
    if (_unbounded)
    {
        center = CGPointMake(size.width * 0.5f, size.height * 0.5f);
        radius = MAX(size.width, size.height) * 0.5f;
    }
    else
    {
        CGFloat dx = MAX(point.x, size.width - point.x);
        CGFloat dy = MAX(point.y, size.height - point.y);
        radius = (CGFloat)sqrt(dx * dx + dy * dy);
    }

    CALayer *layer = [[CALayer alloc] init];
    layer.bounds = CGRectMake(0.0f, 0.0f, radius * 2.0f, radius * 2.0f);
    layer.position = center;
    layer.cornerRadius = radius;
    layer.backgroundColor = _rippleColor.CGColor;
    [self.layer addSublayer:layer];

    CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    scale.fromValue = @(_unbounded ? 0.5f : 0.08f);
    scale.toValue = @1.0f;
    scale.duration = OGMaterialRippleExpandDuration;
    scale.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2f :0.0f :0.0f :1.0f];
    [layer addAnimation:scale forKey:@"scale"];

    CABasicAnimation *appear = [CABasicAnimation animationWithKeyPath:@"opacity"];
    appear.fromValue = @0.0f;
    appear.toValue = @1.0f;
    appear.duration = OGMaterialRippleExpandDuration * 0.4;
    [layer addAnimation:appear forKey:@"appear"];

    _activeLayer = layer;
    _activeStartTime = CACurrentMediaTime();
}

- (void)end
{
    CALayer *layer = _activeLayer;
    if (layer == nil)
        return;
    _activeLayer = nil;

    CFTimeInterval elapsed = CACurrentMediaTime() - _activeStartTime;
    CFTimeInterval delay = elapsed < OGMaterialRippleMinimumVisibleDuration ? OGMaterialRippleMinimumVisibleDuration - elapsed : 0.0;

    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1.0f;
    fade.toValue = @0.0f;
    fade.duration = OGMaterialRippleFadeDuration;
    fade.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
    fade.fillMode = kCAFillModeBackwards;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer.opacity = 0.0f;
    [CATransaction commit];
    [layer addAnimation:fade forKey:@"fade"];
    [layer performSelector:@selector(removeFromSuperlayer) withObject:nil afterDelay:delay + OGMaterialRippleFadeDuration + 0.05];
}

@end
