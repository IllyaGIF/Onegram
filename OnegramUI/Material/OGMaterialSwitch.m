#import "OGMaterialSwitch.h"

#import <QuartzCore/QuartzCore.h>

#import "../../OnegramPlatform/OGPlatformMaterial.h"

static const CGFloat OGMaterialSwitchWidth = 42.25f;
static const CGFloat OGMaterialSwitchHeight = 26.0f;
static const CGFloat OGMaterialSwitchBorderWidth = 1.625f;
static const CGFloat OGMaterialSwitchOffThumbSide = 13.0f;
static const CGFloat OGMaterialSwitchOnThumbSide = 19.5f;
static const CGFloat OGMaterialSwitchPressedThumbSide = 22.75f;
static const CGFloat OGMaterialSwitchMorphingThumbSide = 17.875f;
static const CGFloat OGMaterialSwitchMorphingStretch = 8.125f;
static const CGFloat OGMaterialSwitchDragThreshold = 4.0f;
static const CGFloat OGMaterialSwitchTouchInset = 10.0f;
static const CGFloat OGMaterialSwitchSpringDamping = 0.65f;
static const CGFloat OGMaterialSwitchSpringStiffness = 510.0f;
static const NSInteger OGMaterialSwitchMorphFrameCount = 24;
static const NSTimeInterval OGMaterialSwitchColorDuration = 0.2;
static const NSTimeInterval OGMaterialSwitchPressDuration = 0.1;
static NSString *const OGMaterialSwitchMorphKey = @"morph";

@interface OGMaterialSwitch ()
{
    UIView *_trackView;
    UIView *_thumbView;
    UIColor *_onTrackColor;
    UIColor *_onThumbColor;
    UIColor *_offTrackColor;
    UIColor *_outlineColor;
    bool _pressed;
    bool _dragging;
    bool _dragOn;
    CGFloat _touchStartX;
}

@end

@implementation OGMaterialSwitch

@synthesize on = _on;

- (instancetype)init
{
    return [self initWithFrame:CGRectZero];
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, OGMaterialSwitchWidth, OGMaterialSwitchHeight)];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _onTrackColor = [UIColor colorWithRed:0.2f green:0.565f blue:0.925f alpha:1.0f];
        _onThumbColor = [UIColor whiteColor];
        _offTrackColor = [UIColor colorWithRed:0.871f green:0.890f blue:0.910f alpha:1.0f];
        _outlineColor = [UIColor colorWithRed:0.639f green:0.659f blue:0.678f alpha:1.0f];

        _trackView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, OGMaterialSwitchWidth, OGMaterialSwitchHeight)];
        _trackView.userInteractionEnabled = NO;
        _trackView.layer.cornerRadius = OGMaterialSwitchHeight * 0.5f;
        [self addSubview:_trackView];

        _thumbView = [[UIView alloc] init];
        _thumbView.userInteractionEnabled = NO;
        [self addSubview:_thumbView];

        [self updateAppearanceAnimated:NO];
    }
    return self;
}

- (CGSize)sizeThatFits:(CGSize)__unused size
{
    return CGSizeMake(OGMaterialSwitchWidth, OGMaterialSwitchHeight);
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:CGRectMake(frame.origin.x, frame.origin.y, OGMaterialSwitchWidth, OGMaterialSwitchHeight)];
}

- (void)setOn:(BOOL)on
{
    [self setOn:on animated:NO];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated
{
    _on = on;
    [self updateAppearanceAnimated:animated];
}

- (void)setOnTrackColor:(UIColor *)onTrackColor onThumbColor:(UIColor *)onThumbColor offTrackColor:(UIColor *)offTrackColor outlineColor:(UIColor *)outlineColor
{
    if (onTrackColor != nil)
        _onTrackColor = onTrackColor;
    if (onThumbColor != nil)
        _onThumbColor = onThumbColor;
    if (offTrackColor != nil)
        _offTrackColor = offTrackColor;
    if (outlineColor != nil)
        _outlineColor = outlineColor;
    [self updateAppearanceAnimated:NO];
}

- (bool)setSwitchOnColor:(UIColor *)onColor offColor:(UIColor *)__unused offColor
{
    if (onColor != nil)
    {
        _onTrackColor = onColor;
        [self updateAppearanceAnimated:NO];
    }
    return true;
}

- (void)setEnabled:(BOOL)enabled
{
    [super setEnabled:enabled];
    self.alpha = enabled ? 1.0f : 0.38f;
}

- (bool)visualOn
{
    return _dragging ? _dragOn : _on;
}

- (CGFloat)thumbCenterXForState:(bool)on
{
    return on ? OGMaterialSwitchWidth - OGMaterialSwitchHeight * 0.5f : OGMaterialSwitchHeight * 0.5f;
}

- (CGFloat)thumbSideForState:(bool)on
{
    return _pressed ? OGMaterialSwitchPressedThumbSide : (on ? OGMaterialSwitchOnThumbSide : OGMaterialSwitchOffThumbSide);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    return CGRectContainsPoint(CGRectInset(self.bounds, -OGMaterialSwitchTouchInset, -OGMaterialSwitchTouchInset), point);
}

- (void)applyThumbSize:(CGSize)size
{
    _thumbView.bounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
    _thumbView.layer.cornerRadius = size.height * 0.5f;
}

- (void)morphThumbFromSide:(CGFloat)fromSide toSide:(CGFloat)toSide turningOn:(bool)turningOn
{
    NSMutableArray *bounds = [[NSMutableArray alloc] init];
    NSMutableArray *radii = [[NSMutableArray alloc] init];
    CGFloat split = turningOn ? 0.6f : 0.4f;
    for (NSInteger frame = 0; frame <= OGMaterialSwitchMorphFrameCount; frame++)
    {
        CGFloat time = (CGFloat)frame / OGMaterialSwitchMorphFrameCount;
        bool stretching = time < split;
        CGFloat phase = stretching ? time / split : (time - split) / (1.0f - split);
        CGFloat eased = (1.0f - (CGFloat)cos(phase * M_PI)) * 0.5f;
        CGFloat height = stretching ? fromSide + (OGMaterialSwitchMorphingThumbSide - fromSide) * eased : OGMaterialSwitchMorphingThumbSide + (toSide - OGMaterialSwitchMorphingThumbSide) * eased;
        CGFloat stretch = OGMaterialSwitchMorphingStretch * (stretching ? eased : 1.0f - eased);
        [bounds addObject:[NSValue valueWithCGRect:CGRectMake(0.0f, 0.0f, height + stretch, height)]];
        [radii addObject:[NSNumber numberWithFloat:(float)(height * 0.5f)]];
    }
    CAKeyframeAnimation *boundsAnimation = [CAKeyframeAnimation animationWithKeyPath:@"bounds"];
    boundsAnimation.values = bounds;
    CAKeyframeAnimation *radiusAnimation = [CAKeyframeAnimation animationWithKeyPath:@"cornerRadius"];
    radiusAnimation.values = radii;
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[boundsAnimation, radiusAnimation];
    group.duration = OGPlatformSpringDuration(OGMaterialSwitchSpringDamping, OGMaterialSwitchSpringStiffness) * 0.6;
    [_thumbView.layer addAnimation:group forKey:OGMaterialSwitchMorphKey];
}

- (void)updateColorsForState:(bool)on
{
    _trackView.backgroundColor = on ? _onTrackColor : _offTrackColor;
    _thumbView.backgroundColor = on ? _onThumbColor : _outlineColor;
}

- (void)updateAppearanceAnimated:(BOOL)animated
{
    bool on = [self visualOn];
    CGFloat centerX = [self thumbCenterXForState:on];
    CGFloat side = [self thumbSideForState:on];
    CGFloat previousSide = _thumbView.bounds.size.height;
    CGPoint center = CGPointMake(centerX, OGMaterialSwitchHeight * 0.5f);
    bool moves = fabs(_thumbView.center.x - centerX) > 0.5f;

    _trackView.layer.borderWidth = on ? 0.0f : OGMaterialSwitchBorderWidth;
    _trackView.layer.borderColor = _outlineColor.CGColor;
    self.accessibilityValue = _on ? @"1" : @"0";

    if (!animated || self.window == nil)
    {
        [_thumbView.layer removeAllAnimations];
        _thumbView.center = center;
        [self applyThumbSize:CGSizeMake(side, side)];
        [self updateColorsForState:on];
        return;
    }

    if (moves)
    {
        CALayer *presentation = (CALayer *)_thumbView.layer.presentationLayer;
        CGFloat fromX = presentation != nil ? presentation.position.x : _thumbView.center.x;
        [self applyThumbSize:CGSizeMake(side, side)];
        OGPlatformAnimateLayerWithSpring(_thumbView.layer, @"position.x", fromX, centerX, OGMaterialSwitchSpringDamping, OGMaterialSwitchSpringStiffness);
        if (!_pressed)
            [self morphThumbFromSide:previousSide toSide:side turningOn:on];
    }

    [UIView beginAnimations:nil context:NULL];
    [UIView setAnimationDuration:moves ? OGMaterialSwitchColorDuration : OGMaterialSwitchPressDuration];
    [UIView setAnimationBeginsFromCurrentState:YES];
    [UIView setAnimationCurve:UIViewAnimationCurveEaseInOut];
    if (!moves)
    {
        CABasicAnimation *radiusAnimation = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
        radiusAnimation.fromValue = [NSNumber numberWithFloat:(float)(previousSide * 0.5f)];
        radiusAnimation.duration = OGMaterialSwitchPressDuration;
        [self applyThumbSize:CGSizeMake(side, side)];
        [_thumbView.layer addAnimation:radiusAnimation forKey:@"cornerRadius"];
    }
    [self updateColorsForState:on];
    [UIView commitAnimations];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    _pressed = true;
    _dragging = false;
    _dragOn = _on;
    _touchStartX = [touch locationInView:self].x;
    [self updateAppearanceAnimated:YES];
    return [super beginTrackingWithTouch:touch withEvent:event];
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    CGFloat x = [touch locationInView:self].x;
    if (!_dragging && fabs(x - _touchStartX) > OGMaterialSwitchDragThreshold)
        _dragging = true;
    if (_dragging)
    {
        bool dragOn = x > OGMaterialSwitchWidth * 0.5f;
        if (dragOn != _dragOn)
        {
            _dragOn = dragOn;
            [self updateAppearanceAnimated:YES];
        }
    }
    return [super continueTrackingWithTouch:touch withEvent:event];
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    [super endTrackingWithTouch:touch withEvent:event];
    bool inside = touch != nil && CGRectContainsPoint(CGRectInset(self.bounds, -24.0f, -24.0f), [touch locationInView:self]);
    bool newValue = _dragging ? _dragOn : (inside ? !_on : _on);
    _pressed = false;
    _dragging = false;
    bool changed = newValue != _on;
    _on = newValue;
    [self updateAppearanceAnimated:YES];
    if (changed)
        [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event
{
    [super cancelTrackingWithEvent:event];
    _pressed = false;
    _dragging = false;
    [self updateAppearanceAnimated:YES];
}

- (BOOL)accessibilityActivate
{
    _on = !_on;
    [self updateAppearanceAnimated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}

@end
