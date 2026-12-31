#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "TGCallAlertView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "TGLegacyComponentsGlobalsProvider.h"

#import "TGAppDelegate.h"
#import "TGDefaultPresentationPallete.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGObserverProxy.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGLegacyComponentsContext.h"
#import "TGPresentation.h"
#import "TGCurrentStyle.h"

#import "../OnegramUI/Material/OGMaterialRipple.h"

const CGFloat TGCallAlertViewWidth = 270.0f;
const CGFloat TGCallAlertViewButtonHeight = 44.0f;
static const CGFloat TGCallAlertViewContentInset = 20.0f;
static const CGFloat TGCallAlertViewMaterialWidth = 304.0f;
static const CGFloat TGCallAlertViewMaterialInset = 24.0f;
static const CGFloat TGCallAlertViewMaterialCornerRadius = 28.0f;
static const CGFloat TGCallAlertViewMaterialButtonHeight = 40.0f;
static const CGFloat TGCallAlertViewMaterialButtonPadding = 12.0f;
static const CGFloat TGCallAlertViewMaterialButtonSpacing = 8.0f;
static const CGFloat TGCallAlertViewMaterialScreenMargin = 24.0f;

@interface TGCallAlertView ()
{
    bool _wide;
    bool _material;
    UIButton *_dimView;
    UIView *_backgroundView;
    UILabel *_titleLabel;
    UIView *_customView;
    UIView *_horizontalSeparator;
    UIView *_verticalSeparator;
    TGModernButton *_cancelButton;
    TGModernButton *_doneButton;
    TGModernButton *_middleButton;
    UIView *_middleSeparator;
    void (^_middleAction)(void);
    
    bool _dismissed;
    
    void (^_completionBlock)(bool);
    
    CGFloat _keyboardOffset;
    id _keyboardWillChangeFrameProxy;
}

@property (nonatomic, copy) void (^onDismiss)(void);

- (void)fitRotatedKeyboardWindow;

@end

static UIViewController *OGCompatPrimaryRootController(void)
{
    UIWindow *primaryWindow = [[LegacyComponentsGlobals provider] applicationWindows][0];
    return primaryWindow.rootViewController;
}

@implementation TGCallAlertView

- (instancetype)initWithTitle:(NSString *)title message:(id)message customView:(UIView *)customView cancelButtonTitle:(NSString *)cancelButtonTitle doneButtonTitle:(NSString *)doneButtonTitle completionBlock:(void (^)(bool))completionBlock
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.alpha = 0.0f;
        self.tag = 0xbeef;
        _material = [TGPresentation materialStyle];
        _completionBlock = [completionBlock copy];
        
        _dimView = [[UIButton alloc] init];
        _dimView.exclusiveTouch = true;
        _dimView.backgroundColor = UIColorRGBA(0x000000, 0.4f);
        [_dimView addTarget:self action:@selector(dimPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_dimView];
        
        _backgroundView = [[UIView alloc] init];
        _backgroundView.backgroundColor = [UIColor whiteColor];
        OGCompatLayerSetRasterizationScale(_backgroundView.layer, TGScreenScaling());
        OGCompatLayerSetShouldRasterize(_backgroundView.layer, !_material);
        _backgroundView.layer.cornerRadius = _material ? TGCallAlertViewMaterialCornerRadius : 12.0f;
        _backgroundView.layer.masksToBounds = true;
        [self addSubview:_backgroundView];
        
        NSUInteger messageLength = 0;
        if ([message isKindOfClass:[NSString class]]) {
            messageLength = [message length];
        }
        else if ([message isKindOfClass:[NSAttributedString class]]) {
            messageLength = [message length];
            _wide = true;
        }
        
        CGFloat inset = [self contentInset];
        
        if (title.length > 0)
        {
            _titleLabel = [[UILabel alloc] init];
            _titleLabel.backgroundColor = [UIColor whiteColor];
            _titleLabel.font = _material ? TGMediumSystemFontOfSize(20.0f) : TGMediumSystemFontOfSize(17.0f);
            _titleLabel.numberOfLines = 0;
            _titleLabel.text = title;
            _titleLabel.textAlignment = _material ? NSTextAlignmentLeft : NSTextAlignmentCenter;
            _titleLabel.textColor = [UIColor blackColor];
            [_titleLabel sizeToFit];
            [_backgroundView addSubview:_titleLabel];
            
            CGSize size = [_titleLabel sizeThatFits:CGSizeMake([self alertWidth] - inset * 2, FLT_MAX)];
            _titleLabel.frame = CGRectMake(0.0f, 0.0f, ceil(size.width), ceil(size.height));
        }
        
        if (customView != nil)
        {
            _customView = customView;
            [_backgroundView addSubview:_customView];
        }
        
        TGPresentation *presentation = TGPresentation.current;
        
        if (messageLength > 0)
        {
            _messageLabel = [[UILabel alloc] init];
            _messageLabel.backgroundColor = [UIColor whiteColor];
            _messageLabel.font = _material ? TGSystemFontOfSize(15.0f) : TGSystemFontOfSize(13.0f);
            _messageLabel.numberOfLines = 0;
            
            if ([message isKindOfClass:[NSString class]])
            {
                _messageLabel.text = message;
                _messageLabel.textAlignment = _material ? NSTextAlignmentLeft : NSTextAlignmentCenter;
                _messageLabel.textColor = _material && title.length > 0 ? (presentation.pallete.menuSecondaryTextColor ?: presentation.pallete.menuTextColor) : presentation.pallete.menuTextColor;
            }
            else if ([message isKindOfClass:[NSAttributedString class]])
            {
                _messageLabel.attributedText = message;
            }
            
            [_messageLabel sizeToFit];
            [_backgroundView addSubview:_messageLabel];
            
            CGSize size = [_messageLabel sizeThatFits:CGSizeMake([self alertWidth] - inset * 2, FLT_MAX)];
            _messageLabel.frame = CGRectMake(0.0f, 0.0f, ceil(size.width), ceil(size.height));
        }
        
        _cancelButton = [[TGModernButton alloc] init];
        _cancelButton.exclusiveTouch = true;
        _cancelButton.titleLabel.font = self.cancelIsBold ? TGBoldSystemFontOfSize(17.0f) : TGSystemFontOfSize(17.0f);
        _cancelButton.highlightBackgroundColor = UIColorRGB(0xebebeb);
        [_cancelButton setTitle:cancelButtonTitle forState:UIControlStateNormal];
        [_cancelButton setTitleColor:TGAccentColor()];
        [_cancelButton addTarget:self action:@selector(cancelButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_backgroundView addSubview:_cancelButton];
        
        _horizontalSeparator = [[UIView alloc] init];
        _horizontalSeparator.backgroundColor = UIColorRGB(0xc3c3c8);
        _horizontalSeparator.userInteractionEnabled = false;
        [_backgroundView addSubview:_horizontalSeparator];
     
        if (doneButtonTitle.length > 0)
        {
            _doneButton = [[TGModernButton alloc] init];
            _doneButton.exclusiveTouch = true;
            _doneButton.titleLabel.font = !self.cancelIsBold ? TGBoldSystemFontOfSize(17.0f) : TGSystemFontOfSize(17.0f);
            _doneButton.highlightBackgroundColor = UIColorRGB(0xebebeb);
            [_doneButton setTitle:doneButtonTitle forState:UIControlStateNormal];
            [_doneButton setTitleColor:TGAccentColor()];
            [_doneButton addTarget:self action:@selector(doneButtonPressed) forControlEvents:UIControlEventTouchUpInside];
            [_backgroundView addSubview:_doneButton];
            
            _verticalSeparator = [[UIView alloc] init];
            _verticalSeparator.backgroundColor = UIColorRGB(0xc3c3c8);
            _verticalSeparator.userInteractionEnabled = false;
            [_backgroundView addSubview:_verticalSeparator];
        }
        
        _backgroundView.backgroundColor = presentation.pallete.menuBackgroundColor;
        _titleLabel.textColor = presentation.pallete.menuTextColor;
        _titleLabel.backgroundColor = _backgroundView.backgroundColor;
        
        _messageLabel.backgroundColor = _backgroundView.backgroundColor;
        
        [_cancelButton setTitleColor:presentation.pallete.menuAccentColor];
        _cancelButton.highlightBackgroundColor = presentation.pallete.menuSelectionColor;
        [_doneButton setTitleColor:presentation.pallete.menuAccentColor];
        _doneButton.highlightBackgroundColor = presentation.pallete.menuSelectionColor;
        
        _horizontalSeparator.backgroundColor = presentation.pallete.menuSeparatorColor;
        _verticalSeparator.backgroundColor = presentation.pallete.menuSeparatorColor;

        if (_material)
            [self applyMaterialStyleWithPresentation:presentation];
        else if ([TGPresentation currentStyle])
            [self applyCurrentStyleWithPresentation:presentation];
    }
    return self;
}

- (void)applyCurrentStyleWithPresentation:(TGPresentation *)presentation
{
    const CGFloat cornerRadius = 28.0f;
    OGCompatLayerSetShouldRasterize(_backgroundView.layer, false);
    _backgroundView.layer.cornerRadius = cornerRadius;
    _backgroundView.backgroundColor = [UIColor clearColor];
    _titleLabel.backgroundColor = [UIColor clearColor];
    _messageLabel.backgroundColor = [UIColor clearColor];
    
    OGCurrentGlassView *glassView = [[OGCurrentGlassView alloc] initWithFrame:_backgroundView.bounds];
    glassView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    glassView.userInteractionEnabled = false;
    [TGCurrentStyle configureGlassView:glassView dark:presentation.pallete.isDark];
    glassView.cornerRadius = cornerRadius;
    [_backgroundView insertSubview:glassView atIndex:0];
}

- (void)applyMaterialStyleWithPresentation:(TGPresentation *)presentation
{
    _dimView.backgroundColor = UIColorRGBA(0x000000, 0.32f);
    _horizontalSeparator.hidden = true;
    _verticalSeparator.hidden = true;
    UIColor *rippleColor = [presentation.pallete.menuAccentColor colorWithAlphaComponent:0.14f];
    for (TGModernButton *button in @[_cancelButton, _doneButton ?: _cancelButton])
    {
        button.titleLabel.font = TGMediumSystemFontOfSize(15.0f);
        button.highlightBackgroundColor = nil;
        button.modernHighlight = false;
        button.layer.cornerRadius = TGCallAlertViewMaterialButtonHeight * 0.5f;
        button.clipsToBounds = true;
        [OGMaterialRippleView attachToControl:button].rippleColor = rippleColor;
    }
    if ([_customView isKindOfClass:[UITextField class]])
    {
        CGRect frame = _customView.frame;
        frame.size.width = [self alertWidth] - [self contentInset] * 2.0f;
        _customView.frame = frame;
    }
}

- (bool)hasButtons
{
    return _doneButton != nil || [_cancelButton titleForState:UIControlStateNormal].length != 0;
}

- (CGFloat)contentInset
{
    return _material ? TGCallAlertViewMaterialInset : TGCallAlertViewContentInset;
}

- (CGFloat)alertWidth
{
    CGFloat width = TGCallAlertViewWidth;
    if (_material)
    {
        CGSize screenSize = TGScreenSize();
        width = MIN(TGCallAlertViewMaterialWidth, MIN(screenSize.width, screenSize.height) - TGCallAlertViewMaterialScreenMargin * 2.0f);
    }
    return width;
}

- (void)setFollowsKeyboard:(bool)followsKeyboard
{
    _followsKeyboard = followsKeyboard;

    if (followsKeyboard)
    {
        _keyboardWillChangeFrameProxy = [[TGObserverProxy alloc] initWithKeyboardFrameTarget:self targetSelector:@selector(keyboardWillChangeFrame:)];
    }
    else
    {
        _keyboardWillChangeFrameProxy = nil;
    }
}

- (void)keyboardWillChangeFrame:(NSNotification *)notification
{
    NSTimeInterval duration = notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] == nil ? 0.3 : [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    int curve = [notification.userInfo[UIKeyboardAnimationCurveUserInfoKey] intValue];
    CGRect keyboardFrame = OGPlatformKeyboardFrameInView(notification, self.superview);
    
    CGFloat keyboardHeight = (keyboardFrame.size.height <= FLT_EPSILON || keyboardFrame.size.width <= FLT_EPSILON) ? 0.0f : (self.superview.bounds.size.height - keyboardFrame.origin.y);
    keyboardHeight = MAX(keyboardHeight, 0.0f);
    _keyboardOffset = keyboardHeight;

    if (self.followsKeyboard)
    {
        if (duration >= FLT_EPSILON)
        {
            [UIView animateWithDuration:duration delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | curve animations:^
            {
                [self layoutSubviews];
            } completion:nil];
        }
        else
        {
            [self layoutSubviews];
        }
    }
}

- (void)setMessage:(NSString *)message
{
    if (_messageLabel == nil || [_messageLabel.text isEqualToString:message])
        return;
    _messageLabel.text = message;
    CGSize size = [_messageLabel sizeThatFits:CGSizeMake([self alertWidth] - [self contentInset] * 2, FLT_MAX)];
    _messageLabel.frame = CGRectMake(_messageLabel.frame.origin.x, _messageLabel.frame.origin.y, ceil(size.width), ceil(size.height));
    [UIView animateWithDuration:0.2 animations:^
    {
        [self layoutSubviews];
    }];
}

- (void)setMiddleButtonTitle:(NSString *)title destructive:(bool)destructive action:(void (^)(void))action
{
    if (_doneButton == nil || _middleButton != nil)
        return;
    TGPresentation *presentation = TGPresentation.current;
    _middleAction = [action copy];
    _middleButton = [[TGModernButton alloc] init];
    _middleButton.exclusiveTouch = true;
    _middleButton.titleLabel.font = _material ? TGMediumSystemFontOfSize(15.0f) : TGSystemFontOfSize(17.0f);
    [_middleButton setTitle:title forState:UIControlStateNormal];
    [_middleButton setTitleColor:destructive ? presentation.pallete.menuDestructiveColor : presentation.pallete.menuAccentColor];
    [_middleButton addTarget:self action:@selector(middleButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    [_backgroundView addSubview:_middleButton];
    if (_material)
    {
        _middleButton.modernHighlight = false;
        _middleButton.layer.cornerRadius = TGCallAlertViewMaterialButtonHeight * 0.5f;
        _middleButton.clipsToBounds = true;
        [OGMaterialRippleView attachToControl:_middleButton].rippleColor = [presentation.pallete.menuAccentColor colorWithAlphaComponent:0.14f];
    }
    else
    {
        _middleButton.highlightBackgroundColor = presentation.pallete.menuSelectionColor;
        _middleSeparator = [[UIView alloc] init];
        _middleSeparator.backgroundColor = _horizontalSeparator.backgroundColor;
        _middleSeparator.userInteractionEnabled = false;
        [_backgroundView addSubview:_middleSeparator];
    }
    [self setNeedsLayout];
}

- (void)middleButtonPressed
{
    if (_dismissed)
        return;
    void (^action)(void) = _middleAction;
    _completionBlock = nil;
    [self dismiss:false];
    if (action != nil)
        action();
}

- (void)updateCustomViewHeight:(CGFloat)height
{
    _customView.frame = CGRectMake(_customView.frame.origin.x, _customView.frame.origin.y, _customView.frame.size.width, height);
    [self layoutSubviews];
}

- (void)cancelButtonPressed
{
    [self dismiss:false];
}

- (void)doneButtonPressed
{
    [self dismiss:true];
}

- (void)dimPressed
{
    if (self.shouldDismissOnDimTap != nil)
    {
        if (self.shouldDismissOnDimTap())
            [self dismiss:false fromDim:true animated:true];
    }
    else
    {
        [self dismiss:false fromDim:true animated:true];
    }
}

- (void)present
{
    [UIView animateWithDuration:0.2 animations:^
    {
        self.alpha = 1.0f;
    }];
    
    if (_material)
    {
        _backgroundView.transform = CGAffineTransformMakeScale(0.88f, 0.88f);
        [UIView animateWithDuration:0.28 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^
        {
            _backgroundView.transform = CGAffineTransformIdentity;
        } completion:nil];
        return;
    }
    
    _backgroundView.transform = CGAffineTransformMakeScale(1.2f, 1.2f);
    [UIView animateWithDuration:0.3 delay:0.0 options:7 << 16 animations:^
    {
        _backgroundView.transform = CGAffineTransformIdentity;
    } completion:^(__unused BOOL finished)
    {
        
    }];
}

- (void)dismiss:(bool)done
{
    [self dismiss:done fromDim:false animated:true];
}

- (void)dismiss:(bool)done fromDim:(bool)fromDim animated:(bool)animated
{
    if (_dismissed)
        return;
    
    _dismissed = true;
    self.userInteractionEnabled = false;
    
    if (animated)
    {
        [UIView animateWithDuration:0.2 animations:^
        {
            self.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            if (_onDismiss != nil)
                _onDismiss();
        }];
    }
    else
    {
        self.alpha = 0.0f;
        if (_onDismiss != nil)
            _onDismiss();
    }
    
    if (!fromDim || !self.noActionOnDimTap)
    {
        if (_completionBlock != nil)
            _completionBlock(done);
    }
}

- (void)moveToKeyboardWindow:(UIWindow *)keyboardWindow
{
    _alertWindow.userInteractionEnabled = false;
    [keyboardWindow addSubview:self];
    [self fitRotatedKeyboardWindow];
}

- (void)fitRotatedKeyboardWindow
{
    UIView *superview = self.superview;
    if (iosMajorVersion() >= 8 || superview == nil || superview == _alertWindow)
        return;
    self.transform = CGAffineTransformIdentity;
    self.frame = superview.bounds;
}

- (void)layoutSubviews
{
    _dimView.frame = self.bounds;
    if (_material)
    {
        [self layoutMaterialSubviews];
        return;
    }
    bool isLandscape = self.bounds.size.width > self.bounds.size.height;
    
    CGFloat width = [self alertWidth];
    CGFloat height = 20.0f;
    
    if (_titleLabel != nil)
    {
        _titleLabel.frame = CGRectMake((width - _titleLabel.frame.size.width) / 2.0f, height, _titleLabel.frame.size.width, _titleLabel.frame.size.height);
    
        height = CGRectGetMaxY(_titleLabel.frame);
        
        if (_customView != nil || _messageLabel != nil)
            height += 13.0f;
    }
    
    if (_customView != nil)
    {
        _customView.frame = CGRectMake((width - _customView.frame.size.width) / 2.0f, height, _customView.frame.size.width, _customView.frame.size.height);
        
        height = CGRectGetMaxY(_customView.frame);
        
        if (_messageLabel != nil)
            height += 15.0f;
    }
    
    if (_messageLabel != nil)
    {
        if (_customView == nil && _titleLabel != nil)
            height -= 9.0f;
        
        _messageLabel.frame = CGRectMake((width - _messageLabel.frame.size.width) / 2.0f, height, _messageLabel.frame.size.width, _messageLabel.frame.size.height);
        
        height = CGRectGetMaxY(_messageLabel.frame);
    }
    
    height += 20.0f;
    
    CGFloat separatorThickness = TGSeparatorHeight();
    _horizontalSeparator.frame = CGRectMake(0, height, width, separatorThickness);
    _verticalSeparator.frame = CGRectMake(width / 2.0f, height, separatorThickness, TGCallAlertViewButtonHeight);
    
    CGFloat halfWidth = width / 2.0f;
    CGFloat cancelTextWidth = [[_cancelButton titleForState:UIControlStateNormal] sizeWithFont:_cancelButton.titleLabel.font].width;
    CGFloat doneTextWidth = [[_doneButton titleForState:UIControlStateNormal] sizeWithFont:_doneButton.titleLabel.font].width;
    
    CGFloat cancelWidth = _doneButton != nil ? halfWidth : width;
    CGFloat doneWidth = halfWidth;
    
    CGFloat cancelOrigin = CGRectGetMaxY(_horizontalSeparator.frame);
    CGFloat doneOriginY = cancelOrigin;
    
    if (_doneButton != nil && (_middleButton != nil || cancelTextWidth > halfWidth - 10.0f || doneTextWidth > halfWidth - 10.0f))
    {
        cancelWidth = width;
        doneWidth = width;
        
        cancelOrigin += TGCallAlertViewButtonHeight;
        _verticalSeparator.frame = CGRectMake(0.0f, cancelOrigin, width, separatorThickness);
        if (_middleButton != nil)
        {
            _middleButton.frame = CGRectMake(0.0f, cancelOrigin, width, TGCallAlertViewButtonHeight);
            cancelOrigin += TGCallAlertViewButtonHeight;
            _middleSeparator.frame = CGRectMake(0.0f, cancelOrigin, width, separatorThickness);
        }
    }
    
    CGFloat doneOriginX = width - cancelWidth;
    
    _cancelButton.frame = CGRectMake(0, cancelOrigin, cancelWidth, TGCallAlertViewButtonHeight);
    _doneButton.frame = CGRectMake(doneOriginX, doneOriginY, doneWidth, TGCallAlertViewButtonHeight);
    
    height = [self hasButtons] ? CGRectGetMaxY(_cancelButton.frame) : _horizontalSeparator.frame.origin.y;
    _cancelButton.hidden = ![self hasButtons];
    _horizontalSeparator.hidden = _cancelButton.hidden;
    
    CGFloat keyboardOffset = self.followsKeyboard ? _keyboardOffset : 0;
    CGFloat y = ceil((self.bounds.size.height - keyboardOffset - height) / 2.0f);
    if (self.followsKeyboard && isLandscape)
    {
        CGFloat minY = self.bounds.size.height - keyboardOffset - height - 16.0f;
        if (y > minY)
        {
            y = minY;
            _titleLabel.alpha = 0.4f;
        }
        else
        {
            _titleLabel.alpha = 1.0f;
        }
    }
    else
    {
        _titleLabel.alpha = 1.0f;
    }
    _backgroundView.frame = CGRectMake((self.bounds.size.width - width) / 2.0f, y, width, height);
}

- (void)layoutMaterialSubviews
{
    CGFloat width = [self alertWidth];
    CGFloat inset = [self contentInset];
    CGFloat contentWidth = width - inset * 2.0f;
    CGFloat height = inset;

    if (_titleLabel != nil)
    {
        _titleLabel.frame = CGRectMake(inset, height, contentWidth, _titleLabel.frame.size.height);
        height = CGRectGetMaxY(_titleLabel.frame);
        if (_customView != nil || _messageLabel != nil)
            height += 16.0f;
    }

    if (_messageLabel != nil)
    {
        CGFloat messageX = _messageLabel.textAlignment == NSTextAlignmentCenter ? CGFloor((width - _messageLabel.frame.size.width) / 2.0f) : inset;
        _messageLabel.frame = CGRectMake(messageX, height, _messageLabel.textAlignment == NSTextAlignmentCenter ? _messageLabel.frame.size.width : contentWidth, _messageLabel.frame.size.height);
        height = CGRectGetMaxY(_messageLabel.frame);
        if (_customView != nil)
            height += 16.0f;
    }

    if (_customView != nil)
    {
        _customView.frame = CGRectMake(CGFloor((width - _customView.frame.size.width) / 2.0f), height, _customView.frame.size.width, _customView.frame.size.height);
        height = CGRectGetMaxY(_customView.frame);
    }

    height += 24.0f;

    CGFloat cancelWidth = CGCeil([_cancelButton sizeThatFits:CGSizeMake(CGFLOAT_MAX, TGCallAlertViewMaterialButtonHeight)].width) + TGCallAlertViewMaterialButtonPadding * 2.0f;
    CGFloat doneWidth = _doneButton != nil ? CGCeil([_doneButton sizeThatFits:CGSizeMake(CGFLOAT_MAX, TGCallAlertViewMaterialButtonHeight)].width) + TGCallAlertViewMaterialButtonPadding * 2.0f : 0.0f;
    CGFloat maxButtonWidth = width - (inset - TGCallAlertViewMaterialButtonPadding * 0.5f) * 2.0f;
    cancelWidth = MIN(cancelWidth, maxButtonWidth);
    doneWidth = MIN(doneWidth, maxButtonWidth);
    CGFloat right = width - inset + TGCallAlertViewMaterialButtonPadding * 0.5f;

    if (_doneButton != nil && (_middleButton != nil || cancelWidth + doneWidth + TGCallAlertViewMaterialButtonSpacing > maxButtonWidth))
    {
        _doneButton.frame = CGRectMake(right - doneWidth, height, doneWidth, TGCallAlertViewMaterialButtonHeight);
        height = CGRectGetMaxY(_doneButton.frame) + TGCallAlertViewMaterialButtonSpacing;
        if (_middleButton != nil)
        {
            CGFloat middleWidth = MIN(maxButtonWidth, CGCeil([_middleButton sizeThatFits:CGSizeMake(CGFLOAT_MAX, TGCallAlertViewMaterialButtonHeight)].width) + TGCallAlertViewMaterialButtonPadding * 2.0f);
            _middleButton.frame = CGRectMake(right - middleWidth, height, middleWidth, TGCallAlertViewMaterialButtonHeight);
            height = CGRectGetMaxY(_middleButton.frame) + TGCallAlertViewMaterialButtonSpacing;
        }
        _cancelButton.frame = CGRectMake(right - cancelWidth, height, cancelWidth, TGCallAlertViewMaterialButtonHeight);
    }
    else
    {
        CGFloat x = right;
        if (_doneButton != nil)
        {
            _doneButton.frame = CGRectMake(x - doneWidth, height, doneWidth, TGCallAlertViewMaterialButtonHeight);
            x = _doneButton.frame.origin.x - TGCallAlertViewMaterialButtonSpacing;
        }
        _cancelButton.frame = CGRectMake(x - cancelWidth, height, cancelWidth, TGCallAlertViewMaterialButtonHeight);
    }
    height = [self hasButtons] ? CGRectGetMaxY(_cancelButton.frame) + inset - 4.0f : _cancelButton.frame.origin.y;
    _cancelButton.hidden = ![self hasButtons];

    CGFloat keyboardOffset = self.followsKeyboard ? _keyboardOffset : 0.0f;
    CGFloat y = CGFloor((self.bounds.size.height - keyboardOffset - height) / 2.0f);
    if (self.followsKeyboard && keyboardOffset > FLT_EPSILON)
        y = MIN(y, self.bounds.size.height - keyboardOffset - height - 16.0f);
    y = MAX(y, 20.0f);
    _titleLabel.alpha = 1.0f;
    _backgroundView.frame = CGRectMake(CGFloor((self.bounds.size.width - width) / 2.0f), y, width, height);
}

+ (TGCallAlertView *)presentAlertWithTitle:(NSString *)title message:(id)message customView:(UIView *)customView cancelButtonTitle:(NSString *)cancelButtonTitle doneButtonTitle:(NSString *)doneButtonTitle completionBlock:(void (^)(bool))completionBlock
{
    return [self _presentAlert:[TGCallAlertView class] withTitle:title message:message customView:customView cancelButtonTitle:cancelButtonTitle doneButtonTitle:doneButtonTitle completionBlock:completionBlock];
}

+ (TGCallAlertView *)_presentAlert:(Class)alertClass withTitle:(NSString *)title message:(id)message customView:(UIView *)customView cancelButtonTitle:(NSString *)cancelButtonTitle doneButtonTitle:(NSString *)doneButtonTitle completionBlock:(void (^)(bool))completionBlock
{
    return [self _presentAlert:alertClass withTitle:title message:message customView:customView cancelButtonTitle:cancelButtonTitle doneButtonTitle:doneButtonTitle keepKeyboard:false completionBlock:completionBlock];
}

+ (TGCallAlertView *)_presentAlert:(Class)alertClass withTitle:(NSString *)title message:(id)message customView:(UIView *)customView cancelButtonTitle:(NSString *)cancelButtonTitle doneButtonTitle:(NSString *)doneButtonTitle keepKeyboard:(bool)keepKeyboard completionBlock:(void (^)(bool))completionBlock
{
    TGCallAlertView *alertView = [[alertClass alloc] initWithTitle:title message:message customView:customView cancelButtonTitle:cancelButtonTitle doneButtonTitle:doneButtonTitle completionBlock:completionBlock];
    TGCallAlertViewController *controller = [[TGCallAlertViewController alloc] initWithView:alertView];
    TGOverlayControllerWindow *window = [[TGOverlayControllerWindow alloc] initWithManager:[[TGLegacyComponentsContext shared] makeOverlayWindowManager] parentController:TGAppDelegateInstance.rootController contentController:controller keepKeyboard:keepKeyboard];
    window.hidden = false;
    alertView->_alertWindow = window;
    
    return alertView;
}

@end


@implementation TGCallAlertViewController

@dynamic view;

- (instancetype)initWithView:(TGCallAlertView *)view
{
    self = [super init];
    if (self != nil)
    {
        __weak TGCallAlertViewController *weakSelf = self;
        _alertView = view;
        _alertView.onDismiss = ^
        {
            __strong TGCallAlertViewController *strongSelf = weakSelf;
            [strongSelf dismiss];
        };
    }
    return self;
}

- (void)loadView
{
    self.view = _alertView;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [_alertView present];
}

- (void)dismiss
{
    [super dismiss];
    [self.view removeFromSuperview];
}

- (UIViewController *)statusBarAppearanceSourceController
{
    UIViewController *rootController = OGCompatPrimaryRootController();
    UIViewController *topViewController = nil;
    if ([rootController respondsToSelector:@selector(viewControllers)]) {
        topViewController = [(UINavigationController *)rootController viewControllers].lastObject;
    }
    
    if ([topViewController isKindOfClass:[UITabBarController class]])
        topViewController = [(UITabBarController *)topViewController selectedViewController];
    if ([topViewController isKindOfClass:[TGViewController class]])
    {
        TGViewController *concreteTopViewController = (TGViewController *)topViewController;
        if (concreteTopViewController.presentedViewController != nil)
        {
            topViewController = concreteTopViewController.presentedViewController;
        }
        else if (concreteTopViewController.associatedWindowStack.count != 0)
        {
            for (UIWindow *window in concreteTopViewController.associatedWindowStack.reverseObjectEnumerator)
            {
                if (window.rootViewController != nil && window.rootViewController != self)
                {
                    topViewController = window.rootViewController;
                    break;
                }
            }
        }
    }
    
    return topViewController;
}

- (UIViewController *)autorotationSourceController
{
    UIViewController *rootController = OGCompatPrimaryRootController();
    UIViewController *topViewController = nil;
    if ([rootController respondsToSelector:@selector(viewControllers)]) {
        topViewController = [(UINavigationController *)rootController viewControllers].lastObject;
    }
    
    if ([topViewController isKindOfClass:[UITabBarController class]])
        topViewController = [(UITabBarController *)topViewController selectedViewController];
    
    return topViewController;
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    UIStatusBarStyle style = [[self statusBarAppearanceSourceController] preferredStatusBarStyle];
    return style;
}

- (BOOL)prefersStatusBarHidden
{
    bool value = [[self statusBarAppearanceSourceController] prefersStatusBarHidden];
    return value;
}

- (BOOL)shouldAutorotate
{
    static NSArray *nonRotateableWindowClasses = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
                  {
                      NSMutableArray *array = [[NSMutableArray alloc] init];
                      Class alertClass = NSClassFromString(TGEncodeText(@"`VJBmfsuPwfsmbzXjoepx", -1));
                      if (alertClass != nil)
                          [array addObject:alertClass];
                      
                      nonRotateableWindowClasses = array;
                  });
    
    for (UIWindow *window in [[LegacyComponentsGlobals provider] applicationWindows].reverseObjectEnumerator)
    {
        for (Class classInfo in nonRotateableWindowClasses)
        {
            if ([window isKindOfClass:classInfo])
                return false;
        }
    }
    
    UIViewController *rootController = OGCompatPrimaryRootController();
    
    if (rootController.presentedViewController != nil)
        return [rootController.presentedViewController shouldAutorotate];
    
    if ([self autorotationSourceController] != nil)
        return [[self autorotationSourceController] shouldAutorotate];
    
    return true;
}

- (void)willAnimateRotationToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation duration:(NSTimeInterval)duration
{
    [super willAnimateRotationToInterfaceOrientation:toInterfaceOrientation duration:duration];
    
    if (self.view.window != _alertView.alertWindow)
    {
        [_alertView fitRotatedKeyboardWindow];
        return;
    }
    
    [self.view.window.layer removeAnimationForKey:@"backgroundColor"];
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    self.view.window.layer.backgroundColor = [UIColor clearColor].CGColor;
    [CATransaction commit];
    
    for (UIView *view in self.view.window.subviews)
    {
        if (view != self.view)
        {
            [view removeFromSuperview];
            break;
        }
    }
}

- (void)didRotateFromInterfaceOrientation:(UIInterfaceOrientation)fromInterfaceOrientation
{
    [super didRotateFromInterfaceOrientation:fromInterfaceOrientation];
    [_alertView fitRotatedKeyboardWindow];
}

@end
