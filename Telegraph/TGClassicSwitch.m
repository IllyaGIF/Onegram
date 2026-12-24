#import "TGClassicSwitch.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const CGFloat TGClassicSwitchWidth = 77.0f;
static const CGFloat TGClassicSwitchHeight = 27.0f;
static const CGFloat TGClassicSwitchOffHandlePosition = -1.0f;
static const NSTimeInterval TGClassicSwitchAnimationDuration = 0.25;

@interface TGClassicSwitch ()
{
    UIView *_trackView;
    UIView *_foregroundContainer;
    UIImageView *_foregroundView;
    UIImageView *_transitionView;
    UIImageView *_onTextView;
    UIImageView *_offTextView;
    UIImageView *_handleView;
    
    bool _dragging;
    CGFloat _touchStartX;
    CGFloat _handleStartPosition;
}

@end

@implementation TGClassicSwitch

@synthesize on = _on;

- (instancetype)init
{
    return [self initWithFrame:CGRectZero];
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, TGClassicSwitchWidth, TGClassicSwitchHeight)];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.exclusiveTouch = true;
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        
        _trackView = [[UIView alloc] initWithFrame:self.bounds];
        _trackView.userInteractionEnabled = false;
        _trackView.clipsToBounds = true;
        _trackView.layer.cornerRadius = TGClassicSwitchHeight / 2.0f;
        [self addSubview:_trackView];
        
        [_trackView addSubview:[[UIImageView alloc] initWithImage:[TGPresentation classicIOS6ResourceImage:@"SwitchBackground"]]];
        
        _foregroundContainer = [[UIView alloc] init];
        _foregroundContainer.clipsToBounds = true;
        [_trackView addSubview:_foregroundContainer];
        
        _foregroundView = [[UIImageView alloc] initWithImage:[TGPresentation classicIOS6ResourceImage:@"SwitchBlue"]];
        [_foregroundContainer addSubview:_foregroundView];
        
        _onTextView = [[UIImageView alloc] initWithImage:[TGPresentation classicIOS6ResourceImage:@"SwitchOnText"]];
        [_trackView addSubview:_onTextView];
        
        _offTextView = [[UIImageView alloc] initWithImage:[TGPresentation classicIOS6ResourceImage:@"SwitchOffText"]];
        [_trackView addSubview:_offTextView];
        
        _transitionView = [[UIImageView alloc] initWithImage:[TGPresentation classicIOS6ResourceImage:@"SwitchBlueTransition"]];
        [_trackView addSubview:_transitionView];
        
        [_trackView addSubview:[[UIImageView alloc] initWithImage:[TGPresentation classicIOS6ResourceImage:@"SwitchShadow"]]];
        
        _handleView = [[UIImageView alloc] initWithImage:[TGPresentation classicIOS6ResourceImage:@"SwitchBulb"] highlightedImage:[TGPresentation classicIOS6ResourceImage:@"SwitchBulb_Highlighted"]];
        [self addSubview:_handleView];
        
        [self setHandlePosition:TGClassicSwitchOffHandlePosition];
        [self setFilled:false];
    }
    return self;
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:CGRectMake(frame.origin.x, frame.origin.y, TGClassicSwitchWidth, TGClassicSwitchHeight)];
}

- (CGSize)sizeThatFits:(CGSize)__unused size
{
    return CGSizeMake(TGClassicSwitchWidth, TGClassicSwitchHeight);
}

- (NSString *)accessibilityValue
{
    return _on ? @"1" : @"0";
}

- (bool)setSwitchOnColor:(UIColor *)onColor offColor:(UIColor *)__unused offColor
{
    _foregroundView.image = [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:@"SwitchBlue"] tintColor:onColor];
    _transitionView.image = [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:@"SwitchBlueTransition"] tintColor:onColor];
    return true;
}

- (CGFloat)onHandlePosition
{
    return TGClassicSwitchWidth - _handleView.image.size.width + 2.0f;
}

- (void)setHandlePosition:(CGFloat)position
{
    CGSize handleSize = _handleView.image.size;
    CGSize onTextSize = _onTextView.image.size;
    CGSize offTextSize = _offTextView.image.size;
    _handleView.frame = CGRectMake(position, -1.0f, handleSize.width, handleSize.height);
    _transitionView.frame = _handleView.frame;
    _foregroundContainer.frame = CGRectMake(0.0f, 0.0f, position + 14.0f, TGClassicSwitchHeight);
    _onTextView.frame = CGRectMake(position - onTextSize.width - 9.0f, 7.0f, onTextSize.width, onTextSize.height);
    _offTextView.frame = CGRectMake(position + handleSize.width + 6.0f, 7.0f, offTextSize.width, offTextSize.height);
}

- (void)setFilled:(bool)filled
{
    _foregroundView.alpha = filled ? 1.0f : 0.0f;
    _transitionView.alpha = _foregroundView.alpha;
}

- (void)setOn:(BOOL)on
{
    [self setOn:on animated:false];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated
{
    _on = on;
    CGFloat position = on ? [self onHandlePosition] : TGClassicSwitchOffHandlePosition;
    if (!animated)
    {
        [self setHandlePosition:position];
        [self setFilled:on];
        return;
    }
    
    if (on)
        [self setFilled:true];
    [UIView animateWithDuration:TGClassicSwitchAnimationDuration delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^
    {
        [self setHandlePosition:position];
    } completion:^(BOOL finished)
    {
        if (finished)
            [self setFilled:_on];
    }];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)__unused event
{
    _dragging = false;
    _touchStartX = [touch locationInView:self].x;
    _handleStartPosition = _handleView.frame.origin.x;
    _handleView.highlighted = true;
    return true;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)__unused event
{
    CGFloat translation = [touch locationInView:self].x - _touchStartX;
    if (ABS(translation) > 6.0f)
        _dragging = true;
    if (_dragging)
    {
        CGFloat position = MAX(TGClassicSwitchOffHandlePosition, MIN([self onHandlePosition], _handleStartPosition + translation));
        [self setHandlePosition:position];
        [self setFilled:position > 0.0f];
    }
    return true;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)__unused event
{
    bool inside = CGRectContainsPoint(CGRectInset(self.bounds, -24.0f, -24.0f), [touch locationInView:self]);
    bool on = _dragging ? _handleView.frame.origin.x > ([self onHandlePosition] - 1.0f) / 2.0f : (inside ? !_on : _on);
    bool changed = on != (bool)_on;
    _dragging = false;
    _handleView.highlighted = false;
    [self setOn:on animated:true];
    if (changed)
        [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)cancelTrackingWithEvent:(UIEvent *)__unused event
{
    _dragging = false;
    _handleView.highlighted = false;
    [self setOn:_on animated:true];
}

@end
