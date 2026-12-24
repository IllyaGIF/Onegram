#import "OGMaterialSwitch.h"

#import <QuartzCore/QuartzCore.h>

static const CGFloat OGMaterialSwitchWidth = 52.0f;
static const CGFloat OGMaterialSwitchHeight = 32.0f;
static const CGFloat OGMaterialSwitchBorderWidth = 2.0f;
static const CGFloat OGMaterialSwitchOffThumbSide = 16.0f;
static const CGFloat OGMaterialSwitchOnThumbSide = 24.0f;
static const CGFloat OGMaterialSwitchPressedThumbSide = 28.0f;
static const CGFloat OGMaterialSwitchDragThreshold = 4.0f;
static const NSTimeInterval OGMaterialSwitchAnimationDuration = 0.22;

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
        _offTrackColor = [UIColor colorWithRed:0.902f green:0.878f blue:0.914f alpha:1.0f];
        _outlineColor = [UIColor colorWithRed:0.475f green:0.455f blue:0.494f alpha:1.0f];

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

- (CGRect)thumbFrame
{
    bool on = [self visualOn];
    CGFloat side = _pressed ? OGMaterialSwitchPressedThumbSide : (on ? OGMaterialSwitchOnThumbSide : OGMaterialSwitchOffThumbSide);
    CGFloat centerX = on ? OGMaterialSwitchWidth - OGMaterialSwitchHeight * 0.5f : OGMaterialSwitchHeight * 0.5f;
    return CGRectMake(centerX - side * 0.5f, (OGMaterialSwitchHeight - side) * 0.5f, side, side);
}

- (void)updateAppearanceAnimated:(BOOL)animated
{
    bool on = [self visualOn];
    CGRect thumbFrame = [self thumbFrame];
    void (^changes)(void) = ^
    {
        _trackView.backgroundColor = on ? _onTrackColor : _offTrackColor;
        _thumbView.frame = thumbFrame;
        _thumbView.backgroundColor = on ? _onThumbColor : _outlineColor;
    };

    _thumbView.layer.cornerRadius = thumbFrame.size.width * 0.5f;
    _trackView.layer.borderWidth = on ? 0.0f : OGMaterialSwitchBorderWidth;
    _trackView.layer.borderColor = _outlineColor.CGColor;

    if (animated)
    {
        [UIView beginAnimations:nil context:NULL];
        [UIView setAnimationDuration:OGMaterialSwitchAnimationDuration];
        [UIView setAnimationBeginsFromCurrentState:YES];
        [UIView setAnimationCurve:UIViewAnimationCurveEaseOut];
        changes();
        [UIView commitAnimations];
    }
    else
        changes();

    self.accessibilityValue = _on ? @"1" : @"0";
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
