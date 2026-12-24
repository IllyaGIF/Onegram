#import "TGModernConversationActionInputPanel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "../submodules/LegacyComponents/LegacyComponents/ASHandle.h"

#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"
#import "TGCurrentStyle.h"

static const CGFloat TGModernConversationActionInputPanelCurrentInset = 8.0f;
static const CGFloat TGModernConversationActionInputPanelCurrentButtonHeight = 40.0f;
static const CGFloat TGModernConversationActionInputPanelCurrentVerticalInset = 6.0f;
static const CGFloat TGModernConversationActionInputPanelCurrentMinimumWidth = 160.0f;

static TGBrandedIOS6ActionIcon TGModernConversationActionInputPanelBrandedIcon(TGModernConversationActionInputPanelIcon icon)
{
    switch (icon)
    {
        case TGModernConversationActionInputPanelIconMute:
            return TGBrandedIOS6ActionIconMute;
        case TGModernConversationActionInputPanelIconUnmute:
            return TGBrandedIOS6ActionIconUnmute;
        case TGModernConversationActionInputPanelIconShare:
            return TGBrandedIOS6ActionIconShare;
        default:
            return TGBrandedIOS6ActionIconJoin;
    }
}

@interface TGModernConversationActionInputPanel ()
{
    UIEdgeInsets _safeAreaInset;
    
    NSString *_action;
    NSString *_secondaryAction;
    
    CALayer *_stripeLayer;
    UIImageView *_brandedBackgroundView;
    CGSize _brandedBackgroundSize;
    CGFloat _brandedBackgroundTopOutset;
    
    TGModernButton *_actionButton;
    UIImageView *_iconView;
    UIEdgeInsets _iconOutsets;
    UIFont *_defaultTitleFont;
    
    TGModernButton *_secondaryButton;
    UIImageView *_secondaryIconView;
    UIEdgeInsets _secondaryIconOutsets;
    
    UIEdgeInsets _brandedButtonOutsets;
    
    TGActivityIndicatorView *_activityIndicator;
    
    TGModernConversationActionInputPanelIcon _icon;
    TGModernConversationActionInputPanelIcon _secondaryIcon;
    UIColor *_actionColor;
    bool _destructive;
    bool _branded;
    bool _current;
    bool _telegramStyle;
    UIImageView *_telegramBackgroundView;
    UIImageView *_telegramShadowView;
    OGCurrentGlassView *_currentActionGlass;
    OGCurrentGlassView *_currentSecondaryGlass;
}

@end

@implementation TGModernConversationActionInputPanel

- (CGFloat)baseHeight
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].actionPanelHeight;
    
    if ([TGPresentation currentStyle])
        return TGModernConversationActionInputPanelCurrentButtonHeight + TGModernConversationActionInputPanelCurrentVerticalInset * 2.0f;
    
    if ([TGPresentation classicTelegramStyle])
        return 43.0f;
    
    return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone ? 45.0f : 56.0f;
}

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, frame.size.width, [self baseHeight])];
    if (self)
    {
        self.backgroundColor = UIColorRGB(0xf7f7f7);
        
        _stripeLayer = [[CALayer alloc] init];
        _stripeLayer.backgroundColor = UIColorRGB(0xb2b2b2).CGColor;
        [self.layer addSublayer:_stripeLayer];
        
        _actionButton = [[TGModernButton alloc] initWithFrame:CGRectZero];
        _actionButton.adjustsImageWhenDisabled = false;
        _actionButton.adjustsImageWhenHighlighted = false;
        [_actionButton addTarget:self action:@selector(actionButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_actionButton];
        _defaultTitleFont = _actionButton.titleLabel.font;
        
        _iconView = [[UIImageView alloc] init];
        _iconView.userInteractionEnabled = false;
        
        _secondaryButton = [[TGModernButton alloc] initWithFrame:CGRectZero];
        _secondaryButton.adjustsImageWhenDisabled = false;
        _secondaryButton.adjustsImageWhenHighlighted = false;
        _secondaryButton.hidden = true;
        [_secondaryButton addTarget:self action:@selector(secondaryButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_secondaryButton];
        
        _secondaryIconView = [[UIImageView alloc] init];
        _secondaryIconView.userInteractionEnabled = false;
        [_secondaryButton addSubview:_secondaryIconView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _branded = [TGPresentation brandedIOS6Style];
    if (_branded)
    {
        if (_brandedBackgroundView == nil)
        {
            _brandedBackgroundView = [[UIImageView alloc] init];
            _brandedBackgroundView.userInteractionEnabled = false;
            [self insertSubview:_brandedBackgroundView atIndex:0];
        }
        _brandedBackgroundView.hidden = false;
        _brandedBackgroundSize = CGSizeZero;
        _stripeLayer.hidden = true;
        self.backgroundColor = [TGPresentation brandedIOS6ConversationAppearance].inputPanelExtensionColor;
    }
    else
    {
        _brandedBackgroundView.hidden = true;
        _stripeLayer.hidden = false;
        _stripeLayer.backgroundColor = presentation.pallete.barSeparatorColor.CGColor;
        self.backgroundColor = presentation.pallete.barBackgroundColor;
    }
    
    _current = !_branded && [TGPresentation currentStyle];
    if (_current)
    {
        _stripeLayer.hidden = true;
        self.backgroundColor = [UIColor clearColor];
        if (_currentActionGlass == nil)
        {
            _currentActionGlass = [[OGCurrentGlassView alloc] init];
            _currentActionGlass.userInteractionEnabled = false;
            [self insertSubview:_currentActionGlass belowSubview:_actionButton];
            _currentSecondaryGlass = [[OGCurrentGlassView alloc] init];
            _currentSecondaryGlass.userInteractionEnabled = false;
            [self insertSubview:_currentSecondaryGlass belowSubview:_secondaryButton];
        }
        [TGCurrentStyle configureGlassView:_currentActionGlass dark:presentation.pallete.isDark];
        [TGCurrentStyle configureGlassView:_currentSecondaryGlass dark:presentation.pallete.isDark];
    }
    _currentActionGlass.hidden = !_current;
    
    _telegramStyle = [TGPresentation classicTelegramStyle];
    if (_telegramStyle)
    {
        if (_telegramBackgroundView == nil)
        {
            _telegramBackgroundView = [[UIImageView alloc] init];
            [self insertSubview:_telegramBackgroundView atIndex:0];
            _telegramShadowView = [[UIImageView alloc] init];
            [self insertSubview:_telegramShadowView atIndex:0];
        }
        _telegramBackgroundView.image = presentation.images.classicInputPanelBackgroundImage;
        _telegramShadowView.image = presentation.images.classicInputPanelShadowImage;
        _stripeLayer.hidden = true;
        if ([TGPresentation classicTelegramArtworkStyle])
            self.backgroundColor = UIColorRGB(0xdfe3e8);
    }
    _telegramBackgroundView.hidden = !_telegramStyle;
    _telegramShadowView.hidden = !_telegramStyle;
    _currentSecondaryGlass.hidden = !_current || _secondaryAction == nil;
    
    if (_destructive)
        _actionColor = presentation.pallete.destructiveColor;
    
    [self updateButtonAppearance];
    [self setNeedsLayout];
}

- (void)setActionWithTitle:(NSString *)title action:(NSString *)action
{
    _destructive = true;
    [self setActionWithTitle:title action:action color:self.presentation.pallete.destructiveColor];
}

- (void)setActionWithTitle:(NSString *)title action:(NSString *)action color:(UIColor *)color
{
    [self setActionWithTitle:title action:action color:color icon:TGModernConversationActionInputPanelIconNone];
}

- (void)setActionWithTitle:(NSString *)title action:(NSString *)action color:(UIColor *)color icon:(TGModernConversationActionInputPanelIcon)icon
{
    _action = action;
    _actionColor = color;
    _icon = icon;
    
    [_actionButton setTitle:title forState:UIControlStateNormal];
    
    [self updateButtonAppearance];
    [self setNeedsLayout];
}

- (void)setSecondaryAction:(NSString *)action icon:(TGModernConversationActionInputPanelIcon)icon
{
    _secondaryAction = action;
    _secondaryIcon = icon;
    _secondaryButton.hidden = action == nil;
    _currentSecondaryGlass.hidden = !_current || action == nil;
    
    [self updateButtonAppearance];
    [self setNeedsLayout];
}

- (UIImage *)modernSecondaryIconImage:(TGModernConversationActionInputPanelIcon)icon
{
    UIColor *accentColor = self.presentation.pallete.accentColor;
    if (accentColor != nil && (icon == TGModernConversationActionInputPanelIconMute || icon == TGModernConversationActionInputPanelIconUnmute))
        return TGTintedImage([TGPresentation brandedIOS6ActionIconTemplate:TGModernConversationActionInputPanelBrandedIcon(icon)], accentColor);
    return [self modernIconImage:icon];
}

- (UIImage *)modernIconImage:(TGModernConversationActionInputPanelIcon)icon
{
    UIColor *accentColor = self.presentation.pallete.accentColor;
    if (accentColor == nil)
        return nil;
    
    switch (icon)
    {
        case TGModernConversationActionInputPanelIconJoin:
            return [TGPresentationAssets actionPanelJoinIcon:accentColor];
        case TGModernConversationActionInputPanelIconShare:
            return TGTintedImage([TGPresentation brandedIOS6ActionIconTemplate:TGBrandedIOS6ActionIconShare], accentColor);
        default:
            return nil;
    }
}

- (void)updateButtonAppearance
{
    if (_branded)
    {
        OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
        UIEdgeInsets buttonOutsets = UIEdgeInsetsZero;
        UIImage *backgroundImage = [TGPresentation brandedIOS6ActionButtonImageHighlighted:false outsets:&buttonOutsets];
        UIImage *highlightedBackgroundImage = [TGPresentation brandedIOS6ActionButtonImageHighlighted:true outsets:NULL];
        _brandedButtonOutsets = buttonOutsets;
        
        for (TGModernButton *button in @[_actionButton, _secondaryButton])
        {
            button.modernHighlight = false;
            [button setBackgroundImage:backgroundImage forState:UIControlStateNormal];
            [button setBackgroundImage:highlightedBackgroundImage forState:UIControlStateHighlighted];
        }
        
        _actionButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        _actionButton.titleLabel.font = appearance.actionButtonFont;
        _actionButton.titleLabel.shadowOffset = appearance.actionButtonTitleShadowOffset;
        [_actionButton setTitleColor:appearance.actionButtonTitleColor];
        [_actionButton setTitleShadowColor:appearance.actionButtonTitleShadowColor forState:UIControlStateNormal];
        
        UIEdgeInsets iconOutsets = UIEdgeInsetsZero;
        _iconView.image = _icon == TGModernConversationActionInputPanelIconNone ? nil : [TGPresentation brandedIOS6ActionIconImage:TGModernConversationActionInputPanelBrandedIcon(_icon) outsets:&iconOutsets];
        _iconOutsets = iconOutsets;
        
        UIEdgeInsets secondaryIconOutsets = UIEdgeInsetsZero;
        _secondaryIconView.image = _secondaryIcon == TGModernConversationActionInputPanelIconNone ? nil : [TGPresentation brandedIOS6ActionIconImage:TGModernConversationActionInputPanelBrandedIcon(_secondaryIcon) outsets:&secondaryIconOutsets];
        _secondaryIconOutsets = secondaryIconOutsets;
    }
    else
    {
        _brandedButtonOutsets = UIEdgeInsetsZero;
        
        for (TGModernButton *button in @[_actionButton, _secondaryButton])
        {
            [button setBackgroundImage:nil forState:UIControlStateNormal];
            [button setBackgroundImage:nil forState:UIControlStateHighlighted];
            button.modernHighlight = true;
        }
        
        _actionButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
        _actionButton.titleLabel.font = _defaultTitleFont;
        _actionButton.titleLabel.shadowOffset = CGSizeZero;
        [_actionButton setTitleShadowColor:nil forState:UIControlStateNormal];
        if (_actionColor != nil)
            [_actionButton setTitleColor:_actionColor];
        
        _iconView.image = [self modernIconImage:_icon];
        _iconOutsets = UIEdgeInsetsZero;
        
        _secondaryIconView.image = [self modernSecondaryIconImage:_secondaryIcon];
        _secondaryIconOutsets = UIEdgeInsetsZero;
        
        if (_telegramStyle)
        {
            bool destructive = _destructive || (_actionColor != nil && [_actionColor isEqual:self.presentation.pallete.destructiveColor]);
            _actionButton.modernHighlight = false;
            [_actionButton setBackgroundImage:[self.presentation.images classicRequestButtonImageDestructive:destructive highlighted:false] forState:UIControlStateNormal];
            [_actionButton setBackgroundImage:[self.presentation.images classicRequestButtonImageDestructive:destructive highlighted:true] forState:UIControlStateHighlighted];
            _actionButton.titleLabel.font = [TGPresentation classicTelegramBoldFontOfSize:14.0f];
            _actionButton.titleLabel.shadowOffset = CGSizeMake(0.0f, -1.0f);
            [_actionButton setTitleColor:[UIColor whiteColor]];
            [_actionButton setTitleShadowColor:[TGPresentation classicTelegramArtworkStyle] ? UIColorRGB(destructive ? 0xcf2f29 : 0x479415) : [UIColor colorWithWhite:0.0f alpha:0.2f] forState:UIControlStateNormal];
            _iconView.image = _iconView.image == nil ? nil : TGTintedImage(_iconView.image, [UIColor whiteColor]);
        }
    }
    
    [_iconView sizeToFit];
    [_secondaryIconView sizeToFit];
    
    if (_iconView.image != nil)
    {
        if (_iconView.superview != _actionButton)
            [_actionButton addSubview:_iconView];
    }
    else
        [_iconView removeFromSuperview];
}

- (void)setActivity:(bool)activity
{
    _actionButton.userInteractionEnabled = !activity;
    
    if (activity)
    {
        if (_activityIndicator == nil)
        {
            _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
            _activityIndicator.color = self.presentation.pallete.secondaryTextColor;
        }
        
        if (_activityIndicator.superview == nil)
        {
            [self addSubview:_activityIndicator];
            [_activityIndicator startAnimating];
            [self setNeedsLayout];
        }
    }
    else
    {
        [_activityIndicator stopAnimating];
        [_activityIndicator removeFromSuperview];
    }
}

- (void)adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    [self _adjustForSize:size keyboardHeight:keyboardHeight duration:duration animationCurve:animationCurve contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset];
}

- (void)_adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)__unused contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    
    dispatch_block_t block = ^
    {
        CGSize messageAreaSize = size;
        
        self.frame = CGRectMake(0, messageAreaSize.height - keyboardHeight - [self baseHeight] - safeAreaInset.bottom, messageAreaSize.width, [self baseHeight] + safeAreaInset.bottom);
        [self layoutSubviews];
    };
    
    if (duration > DBL_EPSILON)
        [UIView animateWithDuration:duration delay:0 options:animationCurve << 16 animations:block completion:nil];
    else
        block();
}

- (void)changeToSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    [self _adjustForSize:size keyboardHeight:keyboardHeight duration:duration animationCurve:0 contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset];
}

- (CGSize)iconGlyphSize:(UIImageView *)iconView outsets:(UIEdgeInsets)outsets
{
    if (iconView.image == nil)
        return CGSizeZero;
    
    CGSize size = iconView.image.size;
    return CGSizeMake(size.width - outsets.left - outsets.right, size.height - outsets.top - outsets.bottom);
}

- (void)layoutBrandedButtonsWithBaseHeight:(CGFloat)baseHeight
{
    OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
    CGSize size = self.frame.size;
    
    if (!CGSizeEqualToSize(_brandedBackgroundSize, CGSizeMake(size.width, baseHeight)))
    {
        CGFloat topOutset = 0.0f;
        _brandedBackgroundView.image = [TGPresentation brandedIOS6InputPanelBackgroundImageForSize:CGSizeMake(size.width, baseHeight) topOutset:&topOutset];
        _brandedBackgroundTopOutset = topOutset;
        _brandedBackgroundSize = CGSizeMake(size.width, baseHeight);
    }
    _brandedBackgroundView.frame = CGRectMake(0.0f, -_brandedBackgroundTopOutset, size.width, baseHeight + _brandedBackgroundTopOutset);
    
    CGFloat buttonHeight = appearance.actionButtonHeight;
    CGFloat buttonTop = CGFloor((baseHeight - buttonHeight) / 2.0f);
    CGFloat spacing = appearance.actionButtonSpacing;
    CGFloat contentInset = appearance.actionButtonContentInset;
    CGFloat contentWidth = size.width - _safeAreaInset.left - _safeAreaInset.right;
    CGFloat secondaryWidth = _secondaryAction != nil ? appearance.actionIconButtonWidth + spacing : 0.0f;
    
    CGSize iconSize = [self iconGlyphSize:_iconView outsets:_iconOutsets];
    CGFloat iconWidth = iconSize.width > FLT_EPSILON ? iconSize.width + appearance.actionButtonIconSpacing : 0.0f;
    CGFloat titleWidth = CGCeil([_actionButton.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, buttonHeight)].width);
    
    CGFloat maximumPrimaryWidth = MAX(0.0f, contentWidth - spacing * 2.0f - secondaryWidth);
    CGFloat primaryWidth = MIN(maximumPrimaryWidth, MAX(appearance.actionButtonMinimumWidth, contentInset * 2.0f + titleWidth + iconWidth));
    titleWidth = MIN(titleWidth, MAX(0.0f, primaryWidth - contentInset * 2.0f - iconWidth));
    
    CGFloat originX = _safeAreaInset.left + CGFloor((contentWidth - primaryWidth - secondaryWidth) / 2.0f);
    UIEdgeInsets outsets = _brandedButtonOutsets;
    
    _actionButton.frame = CGRectMake(originX - outsets.left, buttonTop - outsets.top, primaryWidth + outsets.left + outsets.right, buttonHeight + outsets.top + outsets.bottom);
    CGFloat titleLeft = CGFloor((primaryWidth - titleWidth - iconWidth) / 2.0f);
    _actionButton.contentEdgeInsets = UIEdgeInsetsMake(outsets.top, outsets.left + titleLeft, outsets.bottom, outsets.right + primaryWidth - titleLeft - titleWidth);
    
    if (_iconView.image != nil)
    {
        _iconView.frame = CGRectMake(outsets.left + titleLeft + titleWidth + appearance.actionButtonIconSpacing - _iconOutsets.left, outsets.top + CGFloor((buttonHeight - iconSize.height) / 2.0f) - _iconOutsets.top, _iconView.image.size.width, _iconView.image.size.height);
    }
    
    if (_secondaryAction != nil)
    {
        CGFloat secondaryButtonWidth = appearance.actionIconButtonWidth;
        _secondaryButton.frame = CGRectMake(originX + primaryWidth + spacing - outsets.left, buttonTop - outsets.top, secondaryButtonWidth + outsets.left + outsets.right, buttonHeight + outsets.top + outsets.bottom);
        
        CGSize secondaryIconSize = [self iconGlyphSize:_secondaryIconView outsets:_secondaryIconOutsets];
        _secondaryIconView.frame = CGRectMake(outsets.left + CGFloor((secondaryButtonWidth - secondaryIconSize.width) / 2.0f) - _secondaryIconOutsets.left, outsets.top + CGFloor((buttonHeight - secondaryIconSize.height) / 2.0f) - _secondaryIconOutsets.top, _secondaryIconView.image.size.width, _secondaryIconView.image.size.height);
    }
}

- (void)layoutModernButtonsWithBaseHeight:(CGFloat)baseHeight
{
    CGSize size = self.frame.size;
    CGFloat secondaryWidth = _secondaryAction != nil ? baseHeight : 0.0f;
    
    _actionButton.frame = CGRectMake(secondaryWidth, 0.0f, size.width - secondaryWidth * 2.0f, baseHeight);
    
    if (_iconView.image != nil)
    {
        CGSize titleSize = [_actionButton.titleLabel sizeThatFits:_actionButton.bounds.size];
        [_actionButton setContentEdgeInsets:UIEdgeInsetsMake(0.0f, _iconView.frame.size.width + 9.0f, 0.0f, 0.0f)];
        _iconView.frame = CGRectOffset(_iconView.bounds, CGFloor(_actionButton.frame.size.width - titleSize.width - _iconView.frame.size.width - 9.0f) / 2.0f, CGFloor(_actionButton.frame.size.height - _iconView.frame.size.height) / 2.0f);
    }
    else
    {
        [_actionButton setContentEdgeInsets:UIEdgeInsetsZero];
    }
    
    if (_secondaryAction != nil)
    {
        _secondaryButton.frame = CGRectMake(size.width - _safeAreaInset.right - secondaryWidth, 0.0f, secondaryWidth, baseHeight);
        _secondaryIconView.frame = CGRectOffset(_secondaryIconView.bounds, CGFloor((secondaryWidth - _secondaryIconView.frame.size.width) / 2.0f), CGFloor((baseHeight - _secondaryIconView.frame.size.height) / 2.0f));
    }
}

- (void)layoutTelegramButtonsWithBaseHeight:(CGFloat)baseHeight
{
    CGSize size = self.frame.size;
    _telegramBackgroundView.frame = CGRectMake(0.0f, 0.0f, size.width, baseHeight);
    CGFloat shadowHeight = _telegramShadowView.image.size.height;
    _telegramShadowView.frame = CGRectMake(0.0f, -shadowHeight, size.width, shadowHeight);
    
    CGFloat buttonHeight = 35.0f;
    CGFloat secondaryWidth = _secondaryAction != nil ? baseHeight : 7.0f;
    CGFloat availableWidth = MAX(0.0f, size.width - _safeAreaInset.left - _safeAreaInset.right - secondaryWidth * 2.0f);
    CGFloat iconWidth = _iconView.image != nil ? _iconView.frame.size.width + 9.0f : 0.0f;
    CGFloat titleWidth = CGCeil([_actionButton.titleLabel sizeThatFits:CGSizeMake(availableWidth, buttonHeight)].width);
    CGFloat buttonWidth = MIN(availableWidth, MAX(160.0f, titleWidth + iconWidth + 32.0f));
    _actionButton.frame = CGRectMake(CGFloor((size.width - buttonWidth) / 2.0f), 5.0f, buttonWidth, buttonHeight);
    [_actionButton setContentEdgeInsets:UIEdgeInsetsMake(0.0f, iconWidth, 0.0f, 0.0f)];
    if (_iconView.image != nil)
        _iconView.frame = CGRectOffset(_iconView.bounds, CGFloor((buttonWidth - titleWidth - iconWidth) / 2.0f), CGFloor((buttonHeight - _iconView.frame.size.height) / 2.0f));
    
    if (_secondaryAction != nil)
    {
        _secondaryButton.frame = CGRectMake(size.width - _safeAreaInset.right - secondaryWidth, 0.0f, secondaryWidth, baseHeight);
        _secondaryIconView.frame = CGRectOffset(_secondaryIconView.bounds, CGFloor((secondaryWidth - _secondaryIconView.frame.size.width) / 2.0f), CGFloor((baseHeight - _secondaryIconView.frame.size.height) / 2.0f));
    }
}

- (void)layoutCurrentButtonsWithBaseHeight:(CGFloat)baseHeight
{
    CGSize size = self.frame.size;
    CGFloat side = TGModernConversationActionInputPanelCurrentButtonHeight;
    CGFloat inset = TGModernConversationActionInputPanelCurrentInset;
    CGFloat top = CGFloor((baseHeight - side) / 2.0f);
    CGFloat left = _safeAreaInset.left + inset;
    CGFloat right = size.width - _safeAreaInset.right - inset;
    CGFloat secondaryWidth = _secondaryAction != nil ? side + inset : 0.0f;
    CGFloat available = MAX(0.0f, right - left - secondaryWidth * 2.0f);
    
    CGFloat iconWidth = _iconView.image != nil ? _iconView.frame.size.width + 9.0f : 0.0f;
    CGFloat titleWidth = CGCeil([_actionButton.titleLabel sizeThatFits:CGSizeMake(available, side)].width);
    CGFloat width = MIN(available, MAX(TGModernConversationActionInputPanelCurrentMinimumWidth, titleWidth + iconWidth + 48.0f));
    CGRect actionFrame = CGRectMake(CGFloor(left + (right - left - width) / 2.0f), top, width, side);
    _actionButton.frame = actionFrame;
    _currentActionGlass.frame = actionFrame;
    _currentActionGlass.cornerRadius = side / 2.0f;
    
    if (_iconView.image != nil)
    {
        [_actionButton setContentEdgeInsets:UIEdgeInsetsMake(0.0f, iconWidth, 0.0f, 0.0f)];
        _iconView.frame = CGRectOffset(_iconView.bounds, CGFloor((width - MIN(titleWidth, width - iconWidth) - iconWidth) / 2.0f), CGFloor((side - _iconView.frame.size.height) / 2.0f));
    }
    else
        [_actionButton setContentEdgeInsets:UIEdgeInsetsZero];
    
    if (_secondaryAction != nil)
    {
        CGRect secondaryFrame = CGRectMake(right - side, top, side, side);
        _secondaryButton.frame = secondaryFrame;
        _currentSecondaryGlass.frame = secondaryFrame;
        _currentSecondaryGlass.cornerRadius = side / 2.0f;
        _secondaryIconView.frame = CGRectOffset(_secondaryIconView.bounds, CGFloor((side - _secondaryIconView.frame.size.width) / 2.0f), CGFloor((side - _secondaryIconView.frame.size.height) / 2.0f));
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGFloat baseHeight = [self baseHeight];
    
    _stripeLayer.frame = CGRectMake(0.0f, -TGScreenPixel, self.frame.size.width, TGScreenPixel);
    
    if (_branded)
        [self layoutBrandedButtonsWithBaseHeight:baseHeight];
    else if (_current)
        [self layoutCurrentButtonsWithBaseHeight:baseHeight];
    else if (_telegramStyle)
        [self layoutTelegramButtonsWithBaseHeight:baseHeight];
    else
        [self layoutModernButtonsWithBaseHeight:baseHeight];
    
    CGFloat activityRight = _current ? CGRectGetMaxX(_actionButton.frame) - 12.0f : self.frame.size.width - 12.0f - _safeAreaInset.right;
    _activityIndicator.frame = CGRectMake(activityRight - _activityIndicator.frame.size.width, CGFloor((baseHeight - _activityIndicator.frame.size.height) / 2.0f), _activityIndicator.frame.size.width, _activityIndicator.frame.size.height);
}

- (void)actionButtonPressed
{
    if (_action != nil)
        [_companionHandle requestAction:@"actionPanelAction" options:@{@"action": _action}];
}

- (void)secondaryButtonPressed
{
    if (_secondaryAction != nil)
        [_companionHandle requestAction:@"actionPanelAction" options:@{@"action": _secondaryAction}];
}

@end
