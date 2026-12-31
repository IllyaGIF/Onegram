#import "TGModernConversationTitleView.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"

#import "TGModernConversationTitleIcon.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernConversationTitleActivityIndicator.h"

#import "TGAppDelegate.h"
#import "TGMainTabBarView.h"

#import "TGPresentation.h"
#import "TGCurrentStyle.h"
#import "TGMaterialDesign.h"
#import "TGMaterialNavigationBarDecorator.h"
#import "TGPresentationPallete.h"
#import "TGGlossyMessagesStyle.h"
#import "TGMessagesNavigationButton.h"
#import "../OnegramUI/Current/OGCurrentGlassView.h"
#import "TGReusableLabel.h"
#import <QuartzCore/QuartzCore.h>
#import "../OnegramUI/Core/OGConversationAppearance.h"

const NSTimeInterval typingIntervalFirst = 0.16;
const NSTimeInterval typingIntervalSecond = 0.14;

static const CGFloat TGModernConversationTitleBackButtonInsets = 27.0f + 9.0f;
static const CGFloat TGModernConversationTitleTypingIndicatorWidth = 24.0f;
static const CGFloat TGModernConversationTitleCurrentCapsuleHeight = 44.0f;
static const CGFloat TGModernConversationTitleCurrentCapsuleInset = 12.0f;
static const CGFloat TGModernConversationTitleCurrentButtonArea = 16.0f + 44.0f + 8.0f;

static const CGFloat TGModernConversationTitleMaterialButtonArea = 57.0f;
static const CGFloat TGModernConversationTitleMaterialAvatarSide = 38.0f;
static const CGFloat TGModernConversationTitleMaterialAvatarMargin = 3.0f;
static const CGFloat TGModernConversationTitleMaterialTextSpacing = 10.0f;
static const CGFloat TGModernConversationTitleMaterialBadgeOffset = 27.0f;

static const CGFloat TGModernConversationTitlePillButtonArea = 12.0f + 44.0f + 8.0f;
static const CGFloat TGModernConversationTitlePillHeight = 44.0f;
static const CGFloat TGModernConversationTitlePillAvatarInset = 4.0f;
static const CGFloat TGModernConversationTitlePillTextSpacing = 8.0f;
static const CGFloat TGModernConversationTitlePillTextInset = 14.0f;

static const CGFloat TGModernConversationTitlePersonalCompactScreenHeight = 568.0f;
static const CGFloat TGModernConversationTitlePersonalAvatarTop = 1.0f;
static const CGFloat TGModernConversationTitlePersonalSideInset = 24.0f;
static const CGFloat TGModernConversationTitlePersonalTextSpacing = 2.0f;
static const CGFloat TGModernConversationTitlePersonalBottomInset = 4.0f;
static const CGFloat TGModernConversationTitleBarHeight = 44.0f;

static bool TGModernConversationTitlePersonalCompact(void)
{
    CGSize screenSize = TGScreenSize();
    return MAX(screenSize.width, screenSize.height) <= TGModernConversationTitlePersonalCompactScreenHeight;
}

static CGFloat TGModernConversationTitlePersonalAvatarSide(void)
{
    return TGModernConversationTitlePersonalCompact() ? 42.0f : 64.0f;
}

static CGFloat TGModernConversationTitlePersonalTextHeight(void)
{
    return TGModernConversationTitlePersonalCompact() ? 34.0f : 38.0f;
}

static bool TGModernConversationTitleCurrentStyle(void)
{
    return [TGPresentation floatingStyle];
}

static UIFont *TGModernConversationTitleFont(bool withStatus)
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6NavigationTitleFont];
    if ([TGPresentation glossyMessagesStyle])
        return withStatus ? TGBoldSystemFontOfSize(17.0f) : [TGGlossyMessagesStyle navigationTitleFont];
    if ([TGPresentation classicTelegramStyle])
        return withStatus ? [TGPresentation classicTelegramBoldFontOfSize:16.0f] : [TGPresentation classicTelegramNavigationTitleFont];
    if (TGModernConversationTitleCurrentStyle() || [TGPresentation messagesStyle])
        return TGSemiboldSystemFontOfSize(17.0f);
    return withStatus ? TGMediumSystemFontOfSize(17.0f) : TGBoldSystemFontOfSize(17.0f);
}

static UIFont *TGModernConversationTitleStatusFont(void)
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].subtitleFont;
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation classicTelegramBoldFontOfSize:12.0f];
    return TGSystemFontOfSize([TGPresentation classicThemeStyle] ? 12.0f : 13.0f);
}

static CGFloat TGModernConversationTitleBaselineCorrection(UIFont *font)
{
    if (iosMajorVersion() >= 7 || !([TGPresentation glossyMessagesStyle] || [TGPresentation classicTelegramStyle]))
        return 0.0f;
    CTFontRef coreTextFont = TGCoreTextFontForUIFont(font);
    if (coreTextFont == NULL)
        return 0.0f;
    CGFloat correction = font.ascender - CTFontGetAscent(coreTextFont);
    CFRelease(coreTextFont);
    return TGScreenPixelFloor(MAX(0.0f, correction));
}

static inline CGSize OGCompatTitleShadowOffset()
{
    return CGSizeMake(0.0f, -1.0f);
}

static UIColor *OGCompatNavTitleColor(TGPresentation *presentation)
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].titleColor;
    if ([TGPresentation classicThemeStyle])
        return [UIColor whiteColor];
    return presentation.pallete.navigationTitleColor;
}

static UIColor *OGCompatNavActiveSubtitleColor(TGPresentation *presentation)
{
    if ([TGPresentation classicTelegramArtworkStyle])
        return UIColorRGB(0xe0eefd);
    if ([TGPresentation classicThemeStyle])
        return [UIColor whiteColor];
    return presentation.pallete.navigationActiveSubtitleColor;
}

static UIColor *TGClassicAwareNavigationShadowColor(TGPresentation *presentation, CGFloat alpha)
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationShadowColor];
    if (![TGPresentation classicThemeStyle])
        return [UIColor clearColor];
    if ([TGPresentation classicTelegramArtworkStyle])
        return UIColorRGB(0x3d5c81);
    return presentation.pallete.isDark ? UIColorRGBA(0x000000, alpha) : UIColorRGBA(0x1f3446, alpha);
}

static UIColor *TGConversationTitleShadowColor(TGPresentation *presentation)
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6NavigationTitleShadowColor];
    return TGClassicAwareNavigationShadowColor(presentation, 0.9f);
}

static UIColor *TGConversationStatusShadowColor(TGPresentation *presentation)
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].subtitleShadowColor;
    return TGClassicAwareNavigationShadowColor(presentation, 0.72f);
}

static CGSize TGConversationStatusShadowOffset(void)
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].subtitleShadowOffset;
    return CGSizeMake(0.0f, -1.0f);
}

@interface TGModernConversationTitleView () <UIGestureRecognizerDelegate, TGMaterialNavigationPalleteSource>
{
    CGRect _leadingPillFrame;
    TGReusableLabel *_titleLabel;
    UILabel *_statusLabel;
    OGCurrentGlassView *_currentGlassView;
    
    UILabel *_titleModalProgressLabel;
    TGActivityIndicatorView *_titleModalProgressIndicator;
    NSString *_modalProgressStatus;
    
    bool _animationsAreSuspended;
    
    TGModernConversationTitleActivityIndicator *_activityIndicator;
    TGModernConversationTitleViewActivity _typingActivity;
    
    id _status;
    
    UIInterfaceOrientation _orientation;
    bool _editingMode;
    
    NSArray *_icons;
    NSArray *_iconViews;
    
    UIView *_unreadContainer;
    UIImageView *_unreadBackground;
    UILabel *_unreadLabel;
    int _unreadCount;
    
    NSString *_backButtonTitle;
    
    UIImageView *_toggleIcon;
    UILabel *_toggleLabel;
    
    bool _showUnreadCount;
    bool _disableUnreadCount;
    
    bool _showStatus;
    bool _allowsStatus;
    
    UIImageView *_arrowView;
    bool _leadingLayoutActive;
    CGRect _leadingCapsuleFrame;
    CGRect _leadingAvatarFrame;
    OGCurrentGlassView *_leadingAvatarGlassView;
#if OG_PLUGINS_AVAILABLE
    UIColor *_pluginNameColor;
    NSArray *_pluginNameGradient;
    CAGradientLayer *_pluginNameLayer;
    CATextLayer *_pluginNameMask;
    UIView *_pluginNameEmoji;
    NSString *_pluginStatusOverride;
#endif
}

@end

@implementation TGModernConversationTitleView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {
        UITapGestureRecognizer *tapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapGesture:)];
        tapRecognizer.delegate = self;
        [self addGestureRecognizer:tapRecognizer];
        _showUnreadCount = true;
        _allowsStatus = true;
        _showStatus = ![TGPresentation messagesStyle];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    _titleLabel.textColor = OGCompatNavTitleColor(presentation);
#if OG_PLUGINS_AVAILABLE
    if (_pluginNameColor != nil || _pluginNameGradient.count != 0)
        _titleLabel.textColor = _pluginNameGradient.count != 0 ? [UIColor clearColor] : _pluginNameColor;
#endif
    _titleLabel.shadowColor = TGConversationTitleShadowColor(presentation);
    _titleLabel.shadowOffset = OGCompatTitleShadowOffset();
    _statusLabel.shadowColor = TGConversationStatusShadowColor(presentation);
    _statusLabel.shadowOffset = TGConversationStatusShadowOffset();
    _activityIndicator.color = OGCompatNavActiveSubtitleColor(presentation);
    _titleModalProgressIndicator.color = presentation.navigationBarSpinnerColor;
    _titleModalProgressLabel.textColor = OGCompatNavTitleColor(presentation);
    
    if (_typingStatus == nil)
        _statusLabel.textColor = _statusHasAccentColor ? OGCompatNavActiveSubtitleColor(presentation) : presentation.navigationBarSubtitleColor;
    else
        _statusLabel.textColor = OGCompatNavActiveSubtitleColor(presentation);
    
    _toggleLabel.textColor = presentation.navigationBarSubtitleColor;
    
    if (_unreadBackground != nil)
    {
        if ([TGPresentation brandedIOS6Style])
        {
            CGFloat badgeWidth = MAX(18.0f, _unreadBackground.frame.size.width);
            _unreadBackground.image = [TGPresentation brandedIOS6BadgeImageForWidth:badgeWidth];
            OGPlatformApplyViewShadow(_unreadBackground, [UIColor blackColor], 0.80f, 1.5f, CGSizeMake(0.0f, 2.0f));
            _unreadLabel.font = [self _unreadBadgeFont];
            _unreadLabel.textColor = [UIColor whiteColor];
            _unreadLabel.textAlignment = NSTextAlignmentCenter;
            _unreadLabel.shadowColor = [UIColor clearColor];
            _unreadLabel.shadowOffset = CGSizeZero;
        }
        else
        {
            _unreadBackground.image = presentation.images.chatNavBadgeImage;
            OGPlatformApplyViewShadow(_unreadBackground, nil, 0.0f, 0.0f, CGSizeZero);
            _unreadLabel.font = [self _unreadBadgeFont];
            _unreadLabel.textColor = presentation.pallete.navigationBadgeTextColor;
            _unreadLabel.textAlignment = NSTextAlignmentLeft;
            _unreadLabel.shadowColor = [UIColor clearColor];
            _unreadLabel.shadowOffset = CGSizeZero;
        }
        _unreadLabel.text = [self _unreadBadgeText];
        [self _layoutUnreadBadge];
    }
    
    if (_arrowView != nil)
        _arrowView.image = TGTintedImage(TGImageNamed(@"TooltipArrow.png"), OGCompatNavTitleColor(self.presentation));
    
    [self updateStatusVisibility];
}

- (void)_updateLabelsForCurrentOrientation
{
}

- (bool)translatesAutoresizingMaskIntoConstraints
{
    if (iosMajorVersion() >= 11)
        return false;
    
    return OGPlatformSuperclassViewTranslatesAutoresizingMaskIntoConstraints(self, [TGModernConversationTitleView class]);
}

- (CGSize)intrinsicContentSize
{
    return CGSizeMake(1, 1);
}

- (TGReusableLabel *)titleLabel
{
    if (_titleLabel == nil)
    {
        _titleLabel = [[TGReusableLabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = OGCompatNavTitleColor(_presentation);
        _titleLabel.shadowColor = TGConversationTitleShadowColor(_presentation);
        _titleLabel.shadowOffset = OGCompatTitleShadowOffset();
        _titleLabel.font = TGModernConversationTitleFont(false);
        _titleLabel.numberOfLines = 1;
        [self addSubview:_titleLabel];
    }
    
    return _titleLabel;
}

- (UILabel *)statusLabel
{
    if (_statusLabel == nil)
    {
        _titleLabel.font = TGModernConversationTitleFont(true);
        
        _statusLabel = [[UILabel alloc] init];
        _statusLabel.backgroundColor = [UIColor clearColor];
        _statusLabel.textColor = _presentation.navigationBarSubtitleColor;
        _statusLabel.shadowColor = TGConversationStatusShadowColor(_presentation);
        _statusLabel.shadowOffset = TGConversationStatusShadowOffset();
        _statusLabel.font = TGModernConversationTitleStatusFont();
        [self addSubview:_statusLabel];
    }
    
    return _statusLabel;
}

- (UILabel *)toggleLabel {
    if (_toggleLabel == nil) {
        _toggleLabel = [[UILabel alloc] init];
        _toggleLabel.backgroundColor = [UIColor clearColor];
        _toggleLabel.textColor = _presentation.navigationBarSubtitleColor;
        _toggleLabel.font = TGSystemFontOfSize(13.0f);
        [self addSubview:_toggleLabel];
    }
    return _toggleLabel;
}

- (UIImageView *)toggleIcon {
    if (_toggleIcon == nil) {
        _toggleIcon = [[UIImageView alloc] init];
        [self addSubview:_toggleIcon];
    }
    
    return _toggleIcon;
}

- (void)suspendAnimations
{
    _animationsAreSuspended = true;
}

- (void)resumeAnimations
{
    _animationsAreSuspended = false;
}

- (void)setTitle:(NSString *)title
{
    if (!TGStringCompare(title, _title))
    {
        _title = title;
        [self titleLabel].text = title;
#if OG_PLUGINS_AVAILABLE
        _pluginNameMask.string = title;
#endif
        [self setNeedsLayout];
    }
}

#if OG_PLUGINS_AVAILABLE
- (void)setPluginNameDecorationColor:(UIColor *)color gradient:(NSArray *)gradient emojiView:(UIView *)emojiView
{
    [_pluginNameEmoji removeFromSuperview];
    _pluginNameEmoji = emojiView;
    if (_pluginNameEmoji != nil)
    {
        _pluginNameEmoji.userInteractionEnabled = NO;
        [self addSubview:_pluginNameEmoji];
    }
    _pluginNameColor = color;
    _pluginNameGradient = [gradient copy];
    if (_pluginNameGradient.count >= 2)
    {
        if (_pluginNameLayer == nil)
        {
            _pluginNameLayer = [CAGradientLayer layer];
            _pluginNameMask = [CATextLayer layer];
            _pluginNameLayer.mask = _pluginNameMask;
            [self.layer addSublayer:_pluginNameLayer];
        }
        NSMutableArray *colors = [[NSMutableArray alloc] initWithCapacity:_pluginNameGradient.count];
        for (UIColor *entry in _pluginNameGradient)
            [colors addObject:(id)entry.CGColor];
        _pluginNameLayer.colors = colors;
        _pluginNameLayer.startPoint = CGPointMake(0.0f, 0.5f);
        _pluginNameLayer.endPoint = CGPointMake(1.0f, 0.5f);
    }
    else
    {
        [_pluginNameLayer removeFromSuperlayer];
        _pluginNameLayer = nil;
        _pluginNameMask = nil;
    }
    [self titleLabel].textColor = _pluginNameLayer != nil ? [UIColor clearColor] : (_pluginNameColor ?: OGCompatNavTitleColor(_presentation));
    [self setNeedsLayout];
}

- (void)setPluginStatusOverride:(NSString *)status
{
    if (TGStringCompare(status, _pluginStatusOverride))
        return;
    _pluginStatusOverride = status;
    [self _updateStatusLabelAnimated:false];
}
#endif

- (void)setStatus:(NSString *)status
{
    [self setStatus:status animated:false];
}

- (void)setStatus:(NSString *)status animated:(bool)animated
{
    [self _setStatus:status animated:animated];
}

- (void)setAttributedStatus:(NSAttributedString *)attributedStatus animated:(bool)animated
{
    [self _setStatus:attributedStatus animated:animated];
}

- (void)setShowStatus:(bool)showStatus showArrow:(bool)showArrow {
    _allowsStatus = showStatus;
    if (!showStatus && showArrow) {
        if (_arrowView == nil) {
            _arrowView = [[UIImageView alloc] initWithImage:TGTintedImage(TGImageNamed(@"TooltipArrow.png"), OGCompatNavTitleColor(self.presentation))];
            [self addSubview:_arrowView];
        }
    }
    [self updateStatusVisibility];
}

- (void)updateStatusVisibility
{
    bool showStatus = _allowsStatus && (![TGPresentation messagesStyle] || _typingStatus != nil);
    bool changed = _showStatus != showStatus;
    _showStatus = showStatus;
    _statusLabel.hidden = !showStatus || [self normalStatusHidden];
    if (changed)
        [self setNeedsLayout];
}

- (void)_setStatus:(id)status animated:(bool)animated
{
    if (!TGObjectCompare(status, _status))
    {
        _status = status;
        
        if (_typingStatus == nil)
            [self _updateStatusLabelAnimated:animated];
    }
}

- (void)_updateStatusLabelAnimated:(bool)animated
{
    NSString *text = _typingStatus ?: ([_status isKindOfClass:[NSAttributedString class]] ? ((NSAttributedString *)_status).string : _status);
#if OG_PLUGINS_AVAILABLE
    text = _pluginStatusOverride ?: text;
#endif
    UILabel *label = [self statusLabel];
    bool changed = !TGStringCompare(label.text, text);
    label.text = text;
    label.textColor = _typingStatus != nil || _statusHasAccentColor ? OGCompatNavActiveSubtitleColor(_presentation) : _presentation.navigationBarSubtitleColor;
    [self updateStatusVisibility];
    [self setNeedsLayout];
    if (changed && animated && !_animationsAreSuspended && self.window != nil && iosMajorVersion() >= 7 && [UIView areAnimationsEnabled])
        [self _animateStatus];
    else if (!animated || _animationsAreSuspended)
        [label.layer removeAnimationForKey:@"statusOpacity"];
}

- (void)setStatusHasAccentColor:(bool)statusHasAccentColor
{
    if (_statusHasAccentColor != statusHasAccentColor)
    {
        _statusHasAccentColor = statusHasAccentColor;
        
        if (_typingStatus == nil)
            _statusLabel.textColor = _statusHasAccentColor ? OGCompatNavActiveSubtitleColor(_presentation) : _presentation.navigationBarSubtitleColor;
    }
}

- (void)setToggleMode:(TGModernConversationControllerTitleToggle)toggleMode {
    if (_toggleMode != toggleMode) {
        _toggleMode = toggleMode;
        
        switch (toggleMode) {
            case TGModernConversationControllerTitleToggleNone: {
                break;
            }
            case TGModernConversationControllerTitleToggleShowDiscussion: {
                break;
            }
            case TGModernConversationControllerTitleToggleHideDiscussion: {
                break;
            }
        }
        
        [self updateHiddenStatuses];
        
        [self.toggleIcon sizeToFit];
        [self.toggleLabel sizeToFit];
        
        [self setNeedsLayout];
    }
}

- (void)updateHiddenStatuses {
    _titleLabel.hidden = [self normalTitleHidden];
    _statusLabel.hidden = !_showStatus || [self normalStatusHidden];
    for (UIView *view in _iconViews) {
        view.hidden = [self normalStatusHidden];
    }
    _activityIndicator.hidden = [self normalStatusHidden];
    
    _toggleIcon.hidden = [self toggleHidden];
    _toggleLabel.hidden = [self toggleHidden];
}

- (void)setTypingStatus:(NSString *)typingStatus
{
    [self setTypingStatus:typingStatus activity:TGModernConversationTitleViewActivityTyping animated:false];
}

- (void)setTypingStatus:(NSString *)typingStatus activity:(TGModernConversationTitleViewActivity)activity animated:(bool)animated
{
    if (!TGStringCompare(typingStatus, _typingStatus) || (typingStatus != nil && activity != _typingActivity))
    {
        bool reallyAnimated = animated && !_animationsAreSuspended && self.window != nil && iosMajorVersion() >= 7 && [UIView areAnimationsEnabled];
        _typingStatus = typingStatus;
        _typingActivity = activity;

        if (typingStatus == nil)
        {
            if (reallyAnimated)
            {
                [UIView animateWithDuration:0.12 animations:^
                {
                    _activityIndicator.alpha = 0.0f;
                } completion:^(BOOL finished)
                {
                    if (finished && _typingStatus == nil)
                    {
                        [_activityIndicator setNone];
                        [_activityIndicator removeFromSuperview];
                    }
                }];
            }
            else
            {
                [_activityIndicator setNone];
                [_activityIndicator removeFromSuperview];
            }
        }
        else
        {
            if (_activityIndicator == nil)
            {
                _activityIndicator = [[TGModernConversationTitleActivityIndicator alloc] init];
                _activityIndicator.alpha = 0.0f;
            }
            _activityIndicator.color = OGCompatNavActiveSubtitleColor(self.presentation);
            if (_activityIndicator.superview != self)
                [self addSubview:_activityIndicator];
            
            switch (activity)
            {
                case TGModernConversationTitleViewActivityAudioRecording:
                    [_activityIndicator setAudioRecording];
                    break;
                case TGModernConversationTitleViewActivityVideoMessageRecording:
                    [_activityIndicator setVideoRecording];
                    break;
                case TGModernConversationTitleViewActivityUploading:
                    [_activityIndicator setUploading];
                    break;
                case TGModernConversationTitleViewActivityPlaying:
                    [_activityIndicator setPlaying];
                    break;
                default:
                    [_activityIndicator setTyping];
                    break;
            }
            
            if (reallyAnimated)
            {
                [UIView animateWithDuration:0.12 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
                {
                    _activityIndicator.alpha = 1.0f;
                } completion:nil];
            }
            else
                _activityIndicator.alpha = 1.0f;
        }
        
        [self _updateStatusLabelAnimated:reallyAnimated];
    }
}

- (void)setIcons:(NSArray *)icons
{
    NSMutableArray *previousIconViews = [[NSMutableArray alloc] initWithArray:_iconViews];
    NSMutableArray *currentIconViews = [[NSMutableArray alloc] init];
    
    for (TGModernConversationTitleIcon *icon in icons)
    {
        UIImageView *iconView = nil;
        if (previousIconViews.count != 0)
        {
            iconView = [previousIconViews lastObject];
            [previousIconViews removeLastObject];
            iconView.image = icon.image;
        }
        else
        {
            iconView = [[UIImageView alloc] initWithImage:icon.image];
            [self addSubview:iconView];
            
            iconView.hidden = [self normalStatusHidden];
        }
        [currentIconViews addObject:iconView];
    }
    
    for (UIView *view in previousIconViews)
    {
        [view removeFromSuperview];
    }
    
    _icons = icons;
    _iconViews = currentIconViews;
    
    [self setNeedsLayout];
}

- (void)setModalProgressStatus:(NSString *)modalProgressStatus
{
    if (!TGStringCompare(_modalProgressStatus, modalProgressStatus))
    {
        _modalProgressStatus = modalProgressStatus;
        
        if (_titleModalProgressLabel == nil)
        {
            _titleModalProgressLabel = [[UILabel alloc] init];
            _titleModalProgressLabel.clipsToBounds = false;
            _titleModalProgressLabel.backgroundColor = [UIColor clearColor];
            _titleModalProgressLabel.textColor = OGCompatNavTitleColor(self.presentation);
            _titleModalProgressLabel.font = TGBoldSystemFontOfSize(16.0f);
            
            _titleModalProgressIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
            _titleModalProgressIndicator.color = self.presentation.navigationBarSpinnerColor;
        }
        
        if (modalProgressStatus != nil)
        {
            _titleModalProgressLabel.text = modalProgressStatus;
            [_titleModalProgressLabel sizeToFit];
            
            if (_titleModalProgressLabel.superview == nil)
                [self addSubview:_titleModalProgressLabel];
            
            if (_titleModalProgressIndicator.superview == nil)
            {
                [self addSubview:_titleModalProgressIndicator];
                [_titleModalProgressIndicator startAnimating];
            }
            
            [self setNeedsLayout];
        }
        else
        {
            [_titleModalProgressLabel removeFromSuperview];
            [_titleModalProgressIndicator stopAnimating];
            [_titleModalProgressIndicator removeFromSuperview];
        }
        
        
        [self updateHiddenStatuses];
    }
}

- (bool)normalTitleHidden {
    return _modalProgressStatus != nil;
}

- (bool)normalStatusHidden {
    return _modalProgressStatus != nil || _toggleMode != TGModernConversationControllerTitleToggleNone;
}

- (bool)toggleHidden {
    return _modalProgressStatus != nil || _toggleMode == TGModernConversationControllerTitleToggleNone;
}

static UIFont *TGModernConversationTitleNavigationButtonFont(void)
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationButtonFont];
    return TGSystemFontOfSize([TGPresentation messagesStyle] ? 17.0f : 16.0f);
}

static CGFloat TGModernConversationTitleDetailsButtonWidth(void)
{
    bool glossyMessagesStyle = [TGPresentation glossyMessagesStyle];
    NSString *title = TGLocalized(glossyMessagesStyle ? @"MessagesStyle.Edit" : @"MessagesStyle.Details");
    return CGCeil([title sizeWithFont:TGModernConversationTitleNavigationButtonFont()].width) + (glossyMessagesStyle ? 33.0f : 16.0f);
}

static CGFloat TGModernConversationTitlePortraitWidth(CGFloat screenWidth)
{
    return [TGMessagesNavigationButton isRequired] ? screenWidth : screenWidth - 12.0f;
}

static UIView *findNavigationBar(UIView *view)
{
    if (view == nil)
        return nil;
    
    if ([view isKindOfClass:[UINavigationBar class]])
        return view;
    
    return findNavigationBar(view.superview);
}

- (CGRect)_classicUnreadBadgeFrame
{
    UIView *containerSuperview = _unreadContainer.superview;
    bool mirrored = iosMajorVersion() >= 9 && TGAppDelegateInstance.rootController.isRTL && containerSuperview != nil;
    UIEdgeInsets safeAreaInset = [TGViewController safeAreaInsetForOrientation:_orientation];
    CGFloat badgeWidth = MAX(25.0f, CGCeil(_unreadLabel.frame.size.width) + 18.0f);
    CGFloat backButtonWidth = CGCeil([_backButtonTitle sizeWithFont:[TGPresentation classicTelegramBoldFontOfSize:12.0f]].width) + 25.0f;
    CGFloat badgeEdge = (iosMajorVersion() >= 7 ? 8.0f : 5.0f) + backButtonWidth + 12.0f;
    CGRect frame = CGRectMake(safeAreaInset.left + badgeEdge - badgeWidth, UIInterfaceOrientationIsPortrait(_orientation) ? 0.0f : -1.0f, badgeWidth, 25.0f);
    if (mirrored)
        frame.origin.x = containerSuperview.bounds.size.width - safeAreaInset.right - badgeEdge - _unreadContainer.frame.origin.x;
    return frame;
}

- (void)_layoutUnreadBadge
{
    if (_unreadContainer == nil || _unreadLabel.text.length == 0)
        return;
    
    CGSize textSize = [_unreadLabel sizeThatFits:CGSizeZero];
    _unreadLabel.frame = CGRectMake(_unreadLabel.frame.origin.x, _unreadLabel.frame.origin.y, textSize.width, textSize.height);
    
    if (_materialLayout)
    {
        CGFloat side = [TGPresentation brandedIOS6Style] ? 18.0f : 19.0f;
        CGRect frame = CGRectMake([TGViewController safeAreaInsetForOrientation:_orientation].left + TGModernConversationTitleMaterialBadgeOffset, 2.0f, MAX(side, textSize.width + 10.0f), side);
        _unreadBackground.frame = frame;
        if ([TGPresentation brandedIOS6Style])
            _unreadBackground.image = [TGPresentation brandedIOS6BadgeImageForWidth:frame.size.width];
        _unreadLabel.textAlignment = NSTextAlignmentCenter;
        _unreadLabel.frame = frame;
        return;
    }
    
    if ([TGPresentation classicTelegramStyle])
    {
        CGRect frame = [self _classicUnreadBadgeFrame];
        _unreadBackground.frame = frame;
        _unreadLabel.textAlignment = NSTextAlignmentCenter;
        _unreadLabel.frame = CGRectMake(frame.origin.x, frame.origin.y + 7.0f + TGRetinaPixel, frame.size.width, 10.0f);
        return;
    }
    
    CGPoint offset = CGPointMake(14.0f, UIInterfaceOrientationIsPortrait(_orientation) ? 2.0f : 0.0f);
    offset.x += [TGViewController safeAreaInsetForOrientation:_orientation].left - 1.0f;
    offset.y -= 1.0f;
    
    bool brandedBadge = [TGPresentation brandedIOS6Style];
    CGFloat badgeWidth = MAX(textSize.width + 10.0f, brandedBadge ? 18.0f : 19.0f);
    CGFloat badgeHeight = brandedBadge ? 18.0f : 19.0f;
    if ([TGPresentation glossyMessagesStyle])
    {
        CGSize badgeSize = [TGGlossyMessagesStyle badgeSizeForText:_unreadLabel.text textWidth:textSize.width];
        badgeWidth = badgeSize.width;
        badgeHeight = badgeSize.height;
    }
    CGRect frame = CGRectMake(offset.x, offset.y, badgeWidth, badgeHeight);
    if (TGAppDelegateInstance.rootController.isRTL)
        frame.origin.x = 10.0f - badgeWidth - [TGViewController safeAreaInsetForOrientation:_orientation].right;
    _unreadBackground.frame = frame;
    
    if (brandedBadge)
    {
        _unreadBackground.image = [TGPresentation brandedIOS6BadgeImageForWidth:badgeWidth];
        _unreadLabel.textAlignment = NSTextAlignmentCenter;
        _unreadLabel.frame = frame;
    }
    else if ([TGPresentation glossyMessagesStyle])
        _unreadLabel.frame = [TGGlossyMessagesStyle badgeTextFrameForBadgeFrame:frame textSize:textSize];
    else
    {
        _unreadLabel.textAlignment = NSTextAlignmentLeft;
        _unreadLabel.frame = CGRectMake(frame.origin.x + TGScreenPixelFloor((badgeWidth - textSize.width) / 2.0f), offset.y + 1.0f + (TGIsLocaleArabic() ? 1.0f : 0.0f) + 1.0f, textSize.width, textSize.height);
    }
}

- (UIFont *)_unreadBadgeFont
{
    if ([TGPresentation brandedIOS6Style])
        return TGBoldSystemFontOfSize(11.0f);
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation classicTelegramBoldFontOfSize:12.0f];
    return [TGPresentation glossyMessagesStyle] ? [TGGlossyMessagesStyle badgeFont] : TGSystemFontOfSize(12.0f);
}

- (NSString *)_unreadBadgeText
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6BadgeTextForCount:_unreadCount];
    if ([TGPresentation classicTelegramStyle])
        return TGMainTabsBadgeText(_unreadCount);
    NSString *text = [[NSString alloc] initWithFormat:@"%d", _unreadCount];
    return TGIsLocaleArabic() ? [TGStringUtils stringWithLocalizedNumberCharacters:text] : text;
}

- (void)setUnreadCount:(int)unreadCount
{
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad || _disableUnreadCount)
        return;
    
    if (_unreadCount != unreadCount)
    {
        _unreadCount = unreadCount;
        
        if (_unreadCount > 0)
        {
            if (_unreadContainer == nil)
            {
                _unreadContainer = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 10.0f, 10.0f)];
                if (iosMajorVersion() >= 9 && TGAppDelegateInstance.rootController.isRTL) {
                    _unreadContainer.frame = CGRectMake(findNavigationBar(self.superview).frame.size.width - 10.0f, 0.0f, 10.0f, 10.0f);
                    _unreadContainer.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
                }
                _unreadContainer.userInteractionEnabled = false;
                _unreadContainer.layer.zPosition = 1000;
                if (self.superview != nil)
                    [findNavigationBar(self.superview) addSubview:_unreadContainer];
                
                UIImage *badgeImage = [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6BadgeImage] : _presentation.images.chatNavBadgeImage;
                _unreadBackground = [[UIImageView alloc] initWithImage:badgeImage];
                [_unreadContainer addSubview:_unreadBackground];
                
                _unreadLabel = [[UILabel alloc] init];
                _unreadLabel.backgroundColor = [UIColor clearColor];
                if ([TGPresentation brandedIOS6Style])
                {
                    OGPlatformApplyViewShadow(_unreadBackground, [UIColor blackColor], 0.80f, 1.5f, CGSizeMake(0.0f, 2.0f));
                    _unreadLabel.font = [self _unreadBadgeFont];
                    _unreadLabel.textColor = [UIColor whiteColor];
                    _unreadLabel.textAlignment = NSTextAlignmentCenter;
                }
                else
                {
                    _unreadLabel.textColor = _presentation.pallete.navigationBadgeTextColor;
                    _unreadLabel.font = [self _unreadBadgeFont];
                }
                [_unreadContainer addSubview:_unreadLabel];
                
                _unreadBackground.alpha = _editingMode ? 0.0f : 1.0f;
                _unreadLabel.alpha = _editingMode ? 0.0f : 1.0f;
            }
            
            _unreadContainer.hidden = false;
            
            _unreadLabel.text = [self _unreadBadgeText];
            [self _layoutUnreadBadge];
        }
        else if (_unreadContainer != nil)
        {
            _unreadContainer.hidden = true;
        }
    }
}

- (bool)unreadBadgeVisible
{
    return _unreadContainer != nil && !_unreadContainer.hidden && _unreadCount > 0;
}

- (void)setShowUnreadCount:(bool)showUnreadCount {
    _showUnreadCount = showUnreadCount;
    _unreadContainer.alpha = self.alpha * (showUnreadCount ? 1.0f : 0.0f);
}

- (void)disableUnreadCount {
    _disableUnreadCount = true;
    [_unreadContainer removeFromSuperview];
}

- (void)willMoveToSuperview:(UIView *)newSuperview
{
    [super willMoveToSuperview:newSuperview];
    
    if (_unreadContainer != nil)
        [_unreadContainer removeFromSuperview];
}

- (void)didMoveToSuperview
{
    [super didMoveToSuperview];
    [self setNeedsLayout];

    if (iosMajorVersion() == 8 && self.superview != nil)
    {
        self.clipsToBounds = false;
        self.layer.masksToBounds = false;

        UIView *container = self.superview;
        while (container != nil && ![container isKindOfClass:[UINavigationBar class]])
        {
            container.clipsToBounds = false;
            container.layer.masksToBounds = false;
            container = container.superview;
        }
    }
    
    if (_unreadContainer != nil && self.superview != nil && !_disableUnreadCount)
    {
        if (iosMajorVersion() >= 9 && TGAppDelegateInstance.rootController.isRTL) {
            _unreadContainer.frame = CGRectMake(findNavigationBar(self.superview).frame.size.width - 20.0f, 0.0f, 10.0f, 10.0f);
        }
        
        [findNavigationBar(self.superview) addSubview:_unreadContainer];
        [self _layoutUnreadBadge];
    }
}

- (void)setAlpha:(CGFloat)alpha
{
    [super setAlpha:alpha];
    
    _unreadContainer.alpha = alpha * (_showUnreadCount ? 1.0f : 0.0f);
}

- (void)_animateStatus
{
    CGPoint titlePosition = _titleLabel.frame.origin;
    [UIView performWithoutAnimation:^{
        [self layoutIfNeeded];
    }];
    CGRect targetFrame = _titleLabel.frame;
    if (!CGPointEqualToPoint(titlePosition, targetFrame.origin))
    {
        _titleLabel.frame = (CGRect){ titlePosition, targetFrame.size };
        [UIView animateWithDuration:0.12 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            _titleLabel.frame = targetFrame;
        } completion:nil];
    }

    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @0.0f;
    fade.toValue = @1.0f;
    fade.duration = 0.12;
    [_statusLabel.layer addAnimation:fade forKey:@"statusOpacity"];
}

- (void)setOrientation:(UIInterfaceOrientation)orientation
{
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
        orientation = UIInterfaceOrientationPortrait;
    
    if (_orientation != orientation)
    {
        _orientation = orientation;
        [self _updateLabelsForCurrentOrientation];
        [self setNeedsLayout];
        
        [self _layoutUnreadBadge];
    }
}

- (void)setLeadingAccessoryView:(UIView *)leadingAccessoryView
{
    if (_leadingAccessoryView == leadingAccessoryView)
        return;
    if (_leadingAccessoryView.superview == self)
        [_leadingAccessoryView removeFromSuperview];
    _leadingAccessoryView.hidden = false;
    _leadingAccessoryView = leadingAccessoryView;
    if (leadingAccessoryView != nil)
        [self addSubview:leadingAccessoryView];
    [self setNeedsLayout];
}

+ (CGFloat)personalLayoutExtraHeight
{
    CGFloat height = TGModernConversationTitlePersonalAvatarTop + TGModernConversationTitlePersonalAvatarSide() + TGModernConversationTitlePersonalTextSpacing + TGModernConversationTitlePersonalTextHeight() + TGModernConversationTitlePersonalBottomInset;
    return MAX(0.0f, height - TGModernConversationTitleBarHeight);
}

- (TGPresentationPallete *)materialNavigationPallete
{
    return _presentation.pallete;
}

- (void)setPersonalLayout:(bool)personalLayout
{
    if (_personalLayout == personalLayout)
        return;
    _personalLayout = personalLayout;
    [self setNeedsLayout];
}

- (void)setMaterialLayout:(bool)materialLayout
{
    if (_materialLayout == materialLayout)
        return;
    _materialLayout = materialLayout;
    if (!materialLayout)
    {
        _titleLabel.font = TGModernConversationTitleFont(_statusLabel != nil);
        _statusLabel.font = TGModernConversationTitleStatusFont();
    }
    [self _layoutUnreadBadge];
    [self setNeedsLayout];
}

- (bool)layoutLeadingCapsule
{
    UIView *accessory = _leadingAccessoryView;
    bool material = _materialLayout;
    UIView *navigationBar = accessory != nil || material ? findNavigationBar(self.superview) : nil;
    bool active = navigationBar != nil && (material || (accessory != nil && TGModernConversationTitleCurrentStyle())) && !_editingMode && _titleLabel != nil && !_titleLabel.hidden && _titleLabel.alpha > FLT_EPSILON;
    _leadingLayoutActive = active;
    accessory.hidden = !active;
    if (!active)
        return false;

    CGRect barBounds = navigationBar.bounds;
    UIEdgeInsets safeAreaInsets = OGPlatformSafeAreaInsets(navigationBar);
    CGFloat buttonArea = material ? TGModernConversationTitleMaterialButtonArea : TGModernConversationTitleCurrentButtonArea;
    CGFloat capsuleHeight = material ? MIN(TGModernConversationTitleMaterialAvatarSide, barBounds.size.height - TGModernConversationTitleMaterialAvatarMargin * 2.0f) : TGModernConversationTitleCurrentCapsuleHeight;
    CGFloat capsuleInset = material ? 0.0f : TGModernConversationTitleCurrentCapsuleInset;
    CGFloat avatarInset = material ? 0.0f : 2.0f;
    CGFloat avatarSide = capsuleHeight - avatarInset * 2.0f;
    CGFloat avatarAreaX = safeAreaInsets.left + buttonArea;
    CGFloat leftEdge = avatarAreaX + capsuleHeight + 8.0f;
    if (material)
        leftEdge = accessory != nil ? avatarAreaX + capsuleHeight + TGModernConversationTitleMaterialTextSpacing : avatarAreaX;
    CGFloat linesHeight = material ? barBounds.size.height : capsuleHeight;
    CGFloat rightEdge = barBounds.size.width - safeAreaInsets.right - buttonArea - (material ? TGModernConversationTitleMaterialAvatarMargin : 0.0f);
    bool personal = material && _personalLayout && accessory != nil;
    bool pill = material && !personal && [TGPresentation materialStyle];
    _leadingPillFrame = CGRectZero;
    if (pill)
    {
        CGFloat pillX = safeAreaInsets.left + TGModernConversationTitlePillButtonArea;
        CGFloat pillWidth = MAX(TGModernConversationTitlePillHeight, barBounds.size.width - safeAreaInsets.right - TGModernConversationTitlePillButtonArea - pillX);
        CGFloat pillY = CGFloor((barBounds.size.height - TGModernConversationTitlePillHeight) / 2.0f);
        _leadingPillFrame = [navigationBar convertRect:CGRectMake(pillX, pillY, pillWidth, TGModernConversationTitlePillHeight) toView:self];
        capsuleHeight = TGModernConversationTitlePillHeight - TGModernConversationTitlePillAvatarInset * 2.0f;
        avatarSide = capsuleHeight;
        avatarAreaX = pillX + TGModernConversationTitlePillAvatarInset;
        leftEdge = accessory != nil ? avatarAreaX + capsuleHeight + TGModernConversationTitlePillTextSpacing : pillX + TGModernConversationTitlePillTextInset;
        rightEdge = pillX + pillWidth - TGModernConversationTitlePillTextInset;
        linesHeight = TGModernConversationTitlePillHeight;
    }
    else if (personal)
    {
        capsuleHeight = TGModernConversationTitlePersonalAvatarSide();
        avatarSide = capsuleHeight;
        avatarAreaX = CGFloor((barBounds.size.width - capsuleHeight) / 2.0f);
        leftEdge = safeAreaInsets.left + TGModernConversationTitlePersonalSideInset;
        rightEdge = barBounds.size.width - safeAreaInsets.right - TGModernConversationTitlePersonalSideInset;
        linesHeight = TGModernConversationTitlePersonalTextHeight() + 4.0f;
    }
    bool leftAligned = material && !personal;
    CGFloat maxTextWidth = MAX(0.0f, rightEdge - leftEdge - capsuleInset * 2.0f);

    UIFont *titleFont = TGModernConversationTitleFont(_showStatus);
    UIFont *statusFont = material ? TGModernConversationTitleStatusFont() : TGSystemFontOfSize(13.0f);
    CGFloat lines = ceil(OGPlatformFontLineHeight(titleFont)) + (_showStatus ? ceil(OGPlatformFontLineHeight(statusFont)) : 0.0f);
    if (lines > linesHeight - 4.0f)
    {
        CGFloat factor = (linesHeight - 4.0f) / lines;
        titleFont = [titleFont fontWithSize:floor(titleFont.pointSize * factor * 2) / 2];
        statusFont = [statusFont fontWithSize:floor(statusFont.pointSize * factor * 2) / 2];
    }
    if (![_titleLabel.font isEqual:titleFont])
        _titleLabel.font = titleFont;
    if (_statusLabel != nil && ![_statusLabel.font isEqual:statusFont])
        _statusLabel.font = statusFont;

    CGFloat beforeWidth = 0.0f;
    CGFloat afterWidth = 0.0f;
    for (TGModernConversationTitleIcon *icon in _icons)
    {
        if (icon.iconPosition == TGModernConversationTitleIconPositionBeforeTitle)
            beforeWidth += icon.bounds.size.width;
        else
            afterWidth += icon.bounds.size.width;
    }
#if OG_PLUGINS_AVAILABLE
    CGFloat pluginEmojiWidth = _pluginNameEmoji != nil ? 23.0f : 0.0f;
#else
    CGFloat pluginEmojiWidth = 0.0f;
#endif
    CGFloat arrowWidth = _arrowView != nil ? CGCeil(_arrowView.image.size.width * 0.6f) + 3.0f : 0.0f;
    CGFloat titleMaxWidth = MAX(0.0f, maxTextWidth - beforeWidth - afterWidth - pluginEmojiWidth - arrowWidth);
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(titleMaxWidth, 1000.0f)];
    titleSize.width = MIN(CGCeil(titleSize.width) + 1.0f, titleMaxWidth);
    CGFloat typingOffset = _typingStatus != nil ? 22.0f : 0.0f;
    CGSize statusSize = CGSizeZero;
    if (_showStatus && _statusLabel != nil)
    {
        statusSize = [_statusLabel sizeThatFits:CGSizeMake(MAX(0.0f, maxTextWidth - typingOffset), 1000.0f)];
        statusSize.width = MIN(CGCeil(statusSize.width), MAX(0.0f, maxTextWidth - typingOffset));
    }
    CGFloat toggleWidth = _toggleIcon != nil ? _toggleIcon.bounds.size.width + 5.0f + _toggleLabel.bounds.size.width : 0.0f;
    CGFloat titleRowWidth = beforeWidth + titleSize.width + pluginEmojiWidth + afterWidth + arrowWidth;
    CGFloat statusTextWidth = statusSize.width + typingOffset;
    CGFloat statusRowWidth = _showStatus ? MAX(statusTextWidth, toggleWidth) : 0.0f;
    CGFloat contentWidth = MIN(maxTextWidth, MAX(titleRowWidth, statusRowWidth));

    CGFloat capsuleWidth = MIN(rightEdge - leftEdge, CGCeil(contentWidth + capsuleInset * 2.0f));
    CGFloat capsuleX = leftAligned ? leftEdge : CGFloor(barBounds.size.width / 2.0f - capsuleWidth / 2.0f);
    capsuleX = MAX(leftEdge, MIN(capsuleX, rightEdge - capsuleWidth));
    CGFloat contentCenterX = capsuleX + capsuleWidth / 2.0f;

    CGFloat centerY = CGRectGetMidY(barBounds);
    CGFloat textCenterY = personal ? TGModernConversationTitlePersonalAvatarTop + capsuleHeight + TGModernConversationTitlePersonalTextSpacing + TGModernConversationTitlePersonalTextHeight() / 2.0f : centerY;
    CGFloat statusLineHeight = _showStatus ? MAX(statusSize.height, ceil(OGPlatformFontLineHeight(statusFont))) : 0.0f;
    CGFloat blockHeight = titleSize.height + (_showStatus ? statusLineHeight - 2.0f : 0.0f);
    CGFloat titleY = TGScreenPixelFloor(textCenterY - blockHeight / 2.0f);
    if ((pill || personal) && !_showStatus)
        titleY = [TGMaterialDesign titleTopForFont:titleFont centerY:textCenterY];
    CGFloat statusY = titleY + titleSize.height - 2.0f;

    CGRect (^convert)(CGRect) = ^CGRect(CGRect rect)
    {
        return [navigationBar convertRect:rect toView:self];
    };

    CGFloat avatarAreaY = personal ? TGModernConversationTitlePersonalAvatarTop : CGFloor(centerY - capsuleHeight / 2.0f);
    _leadingAvatarFrame = convert(CGRectMake(avatarAreaX, avatarAreaY, capsuleHeight, capsuleHeight));
    accessory.frame = convert(CGRectMake(avatarAreaX + avatarInset, avatarAreaY + avatarInset, avatarSide, avatarSide));

    CGFloat titleRowX = leftAligned ? capsuleX : TGScreenPixelFloor(contentCenterX - titleRowWidth / 2.0f);
    CGFloat titleX = titleRowX + beforeWidth;
    _titleLabel.frame = convert(CGRectMake(titleX, titleY, titleSize.width, titleSize.height));

    int index = -1;
    CGFloat beforeX = titleRowX;
    CGFloat afterX = titleX + titleSize.width + pluginEmojiWidth;
    for (TGModernConversationTitleIcon *icon in _icons)
    {
        index++;
        if (index >= (int)_iconViews.count)
            break;
        UIImageView *iconView = _iconViews[index];
        CGSize iconSize = iconView.image.size;
        if (icon.iconPosition == TGModernConversationTitleIconPositionBeforeTitle)
        {
            iconView.frame = convert(CGRectMake(beforeX + icon.imageOffset.x, titleY + icon.imageOffset.y, iconSize.width, iconSize.height));
            beforeX += icon.bounds.size.width;
        }
        else
        {
            iconView.frame = convert(CGRectMake(afterX + icon.imageOffset.x, titleY + icon.imageOffset.y, iconSize.width, iconSize.height));
            afterX += icon.bounds.size.width;
        }
    }

    if (_arrowView != nil)
    {
        CGSize arrowSize = CGSizeMake(_arrowView.image.size.width * 0.6f, _arrowView.image.size.height * 0.6f);
        _arrowView.frame = convert(CGRectMake(afterX + 3.0f, titleY + 8.0f, arrowSize.width, arrowSize.height));
    }

    CGFloat statusX = leftAligned ? capsuleX : TGScreenPixelFloor(contentCenterX - statusTextWidth / 2.0f);
    if (_statusLabel != nil)
        _statusLabel.frame = convert(CGRectMake(statusX + typingOffset, statusY, statusSize.width, statusSize.height));
    if (_typingStatus != nil)
        _activityIndicator.frame = convert(CGRectMake(statusX + typingOffset - 24.0f, statusY, 24.0f, 16.0f));
    if (_toggleIcon != nil)
    {
        CGFloat toggleX = leftAligned ? capsuleX : TGScreenPixelFloor(contentCenterX - toggleWidth / 2.0f);
        _toggleIcon.frame = convert(CGRectMake(toggleX, statusY + 3.0f, _toggleIcon.bounds.size.width, _toggleIcon.bounds.size.height));
        _toggleLabel.frame = convert(CGRectMake(toggleX + _toggleIcon.bounds.size.width + 5.0f, statusY, _toggleLabel.bounds.size.width, _toggleLabel.bounds.size.height));
    }

    if (pill)
        _leadingCapsuleFrame = _leadingPillFrame;
    else
        _leadingCapsuleFrame = convert(CGRectMake(capsuleX, CGFloor(centerY - capsuleHeight / 2.0f), capsuleWidth, capsuleHeight));
    return true;
}

- (NSString *)fittingBackButtonTitleFromTitles:(NSArray *)titles
{
    CGSize screenSize = [TGViewController screenSizeForInterfaceOrientation:_orientation == 0 ? UIInterfaceOrientationPortrait : _orientation];
    CGFloat availableWidth = TGModernConversationTitlePortraitWidth(screenSize.width) - TGModernConversationTitleBackButtonInsets - TGModernConversationTitleDetailsButtonWidth();
    availableWidth -= CGCeil([_titleLabel.text sizeWithFont:_titleLabel.font].width) + 1.0f;
    for (TGModernConversationTitleIcon *icon in _icons)
        availableWidth -= icon.bounds.size.width;
    
    UIFont *buttonFont = TGModernConversationTitleNavigationButtonFont();
    for (NSString *title in titles)
    {
        if ([title sizeWithFont:buttonFont].width <= availableWidth)
            return title;
    }
    return titles.lastObject;
}

- (void)setBackButtonTitle:(NSString *)backButtonTitle
{
    _backButtonTitle = backButtonTitle;
    [self _layoutUnreadBadge];
    [self setNeedsLayout];
}

- (void)setEditingMode:(bool)editingMode animated:(bool)animated
{
    if (_editingMode != editingMode)
    {
        CGRect titleFrame = _titleLabel.frame;
        CGRect statusFrame = _statusLabel.frame;
        
        _editingMode = !_editingMode;
        [self layoutSubviews];
        
        if (animated && (!CGRectEqualToRect(titleFrame, _titleLabel.frame) || !CGRectEqualToRect(statusFrame, _statusLabel.frame)))
        {
            _editingMode = !_editingMode;
            [self layoutSubviews];
            
            _editingMode = editingMode;
            [UIView animateWithDuration:editingMode ? 0.2 : 0.3 animations:^
            {
                [self layoutSubviews];
            }];
        }
        
        if (_unreadContainer != nil)
        {
            if (animated && !_unreadContainer.hidden)
            {
                [UIView animateWithDuration:editingMode ? 0.2 : 0.3 animations:^
                {
                    _unreadBackground.alpha = editingMode ? 0.0f : 1.0f;
                    _unreadLabel.alpha = editingMode ? 0.0f : 1.0f;
                }];
            }
            else
            {
                _unreadBackground.alpha = editingMode ? 0.0f : 1.0f;
                _unreadLabel.alpha = editingMode ? 0.0f : 1.0f;
            }
        }
    }
}

- (void)layoutSubviews
{
    CGFloat modalProgressPortraitOffset = 0.0f;
    CGFloat modalProgressLandscapeOffset = 0.0f;
    CGFloat modalProgressIndicatorOffset = 0.0f;
    
    CGFloat titlePortraitOffset = 0.0f;
    CGFloat statusPortraitOffset = 0.0f;
    
    CGFloat titleLandscapeOffset = 0.0f;
    CGFloat statusLandscapeOffset = 0.0f;
    
    CGFloat titleWithoutStatusPortraitShift = 8.0f;
    
    if (iosMajorVersion() >= 7)
    {
        modalProgressPortraitOffset = 1.0f;
        modalProgressLandscapeOffset = 0.0f;
        modalProgressIndicatorOffset = -1.0f;
        
        if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
        {
            titlePortraitOffset = -1.0f - TGRetinaPixel;
            statusPortraitOffset = -TGRetinaPixel;
        }
        else if (iosMajorVersion() >= 11)
        {
            titleLandscapeOffset = 1.0f;
            statusLandscapeOffset = 1.0f;
        }
    }
    else
    {
        modalProgressPortraitOffset = -1.0f;
        modalProgressLandscapeOffset = 1.0f;
        modalProgressIndicatorOffset = 0.0f;
        
        titlePortraitOffset = -4.0f;
        statusPortraitOffset = -2.0f;
        
        titleLandscapeOffset = 1.0f;
        statusLandscapeOffset = 2.0f;
        
        titleWithoutStatusPortraitShift = 6.0f;
    }
    
    if ([TGPresentation brandedIOS6Style] && !TGIsPad())
    {
        OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
        titlePortraitOffset = appearance.titlePortraitOffset;
        statusPortraitOffset = appearance.subtitlePortraitOffset;
    }
    
    CGRect bounds = self.bounds;
    
    if (_titleLabel != nil && ![self layoutLeadingCapsule])
    {
        bool usesNavigationButtons = [TGMessagesNavigationButton isRequired];
        CGFloat portraitScreenWidth = TGModernConversationTitlePortraitWidth([TGViewController screenSizeForInterfaceOrientation:UIInterfaceOrientationPortrait].width);
        CGFloat landscapeScreenWidth = [TGViewController screenSizeForInterfaceOrientation:UIInterfaceOrientationLandscapeLeft].width;
        
        if (TGIsPad())
        {
            portraitScreenWidth = 367.0f;
            landscapeScreenWidth = 1267.0f;
        }
        
        static const CGFloat avatarButtonSize = 50.0f;
        static CGFloat backButtonSize = 0.0f;
        
        static CGFloat clearAllButtonSize = 0.0f;
        static CGFloat cancelButtonSize = 0.0f;
        
        UIFont *buttonFont = TGModernConversationTitleNavigationButtonFont();
        
        backButtonSize = [_backButtonTitle sizeWithFont:buttonFont].width + TGModernConversationTitleBackButtonInsets;
        
        clearAllButtonSize = [TGLocalized(@"Conversation.ClearAll") sizeWithFont:buttonFont].width + 16.0f;
        cancelButtonSize = [TGLocalized(@"Common.Cancel") sizeWithFont:buttonFont].width + 16.0f;
        
        CGFloat buttonsWidth = _editingMode ? (clearAllButtonSize + cancelButtonSize) : (backButtonSize + avatarButtonSize);
        if (TGModernConversationTitleCurrentStyle() && !_editingMode)
            buttonsWidth = TGModernConversationTitleCurrentButtonArea * 2.0f + TGModernConversationTitleCurrentCapsuleInset * 2.0f;
        
        CGFloat screenWidth = (UIInterfaceOrientationIsPortrait(_orientation) ? portraitScreenWidth : landscapeScreenWidth);
        CGFloat maxTitleWidth = UIInterfaceOrientationIsPortrait(_orientation) ? (screenWidth - buttonsWidth) : CGFloor((screenWidth - buttonsWidth) / 2.0f);
        CGFloat maxStatusWidth = UIInterfaceOrientationIsPortrait(_orientation) ? (screenWidth - buttonsWidth) : CGFloor((screenWidth - buttonsWidth) / 2.0f);
        
        CGFloat portraitAdjustmentBounds = CGFloor(screenWidth - (_editingMode ? clearAllButtonSize : backButtonSize) * 2.0f);
        CGFloat horizontalAdjustmentDirection = 1.0f;
        if ([TGPresentation messagesStyle] && !_editingMode)
        {
            CGFloat detailsButtonSize = TGModernConversationTitleDetailsButtonWidth();
            buttonsWidth = backButtonSize + detailsButtonSize;
            maxTitleWidth = UIInterfaceOrientationIsPortrait(_orientation) ? (screenWidth - buttonsWidth) : CGFloor((screenWidth - buttonsWidth) / 2.0f);
            maxStatusWidth = maxTitleWidth;
            if (detailsButtonSize > backButtonSize)
            {
                portraitAdjustmentBounds = CGFloor(screenWidth - detailsButtonSize * 2.0f);
                horizontalAdjustmentDirection = -1.0f;
            }
        }

        if (_typingStatus != nil)
            maxStatusWidth -= usesNavigationButtons ? TGModernConversationTitleTypingIndicatorWidth : 18.0f;
        
        CGFloat titleHorizontalOffset = 0.0f;
        CGFloat iconsWeightedWidth = 0.0f;
        CGFloat iconsTotalWidth = 0.0f;
        
        for (TGModernConversationTitleIcon *icon in _icons)
        {
            if (icon.iconPosition == TGModernConversationTitleIconPositionBeforeTitle)
                titleHorizontalOffset += icon.bounds.size.width;
            iconsWeightedWidth += CGFloor(icon.bounds.size.width * icon.offsetWeight);
            iconsTotalWidth += icon.bounds.size.width;
            maxTitleWidth -= icon.bounds.size.width;
        }
#if OG_PLUGINS_AVAILABLE
        CGFloat pluginEmojiWidth = _pluginNameEmoji != nil ? 23.0f : 0.0f;
#else
        CGFloat pluginEmojiWidth = 0.0f;
#endif
        maxTitleWidth -= pluginEmojiWidth;
        
        if ([TGPresentation classicTelegramStyle] || [TGPresentation glossyMessagesStyle])
        {
            UIFont *titleFont = TGModernConversationTitleFont(_showStatus);
            if ([TGPresentation glossyMessagesStyle] && CGCeil([_titleLabel.text sizeWithFont:titleFont].width) + 1.0f > maxTitleWidth)
                titleFont = TGModernConversationTitleFont(true);
            if (![_titleLabel.font isEqual:titleFont])
                _titleLabel.font = titleFont;
        }
        
        if (!UIInterfaceOrientationIsPortrait(_orientation)) {
            CGFloat availableWidth = MAX(0.0f, screenWidth - buttonsWidth);
            CGFloat spacing = _showStatus ? 6.0f + (_typingStatus != nil ? 18.0f : 0.0f) : 0.0f;
            CGFloat naturalTitleWidth = CGCeil([_titleLabel.text sizeWithFont:_titleLabel.font].width) + 1.0f;
            CGFloat naturalStatusWidth = _showStatus ? CGCeil([_statusLabel.text sizeWithFont:_statusLabel.font].width) : 0.0f;
            maxStatusWidth = MIN(naturalStatusWidth, MAX(availableWidth / 2.0f, availableWidth - naturalTitleWidth - iconsTotalWidth - pluginEmojiWidth - spacing));
            maxTitleWidth = MAX(0.0f, availableWidth - maxStatusWidth - iconsTotalWidth - pluginEmojiWidth - spacing);
        }
        maxTitleWidth = MAX(0.0f, maxTitleWidth);
        maxStatusWidth = MAX(0.0f, maxStatusWidth);
        bool stackedTitle = TGModernConversationTitleCurrentStyle() && _showStatus && UIInterfaceOrientationIsPortrait(_orientation);
        if (TGModernConversationTitleCurrentStyle())
        {
            UIFont *titleFont = TGModernConversationTitleFont(_showStatus);
            UIFont *statusFont = TGSystemFontOfSize(13.0f);
            CGFloat lines = ceil(OGPlatformFontLineHeight(titleFont)) + ceil(OGPlatformFontLineHeight(statusFont));
            if (stackedTitle && lines > TGModernConversationTitleCurrentCapsuleHeight - 4.0f)
            {
                CGFloat factor = (TGModernConversationTitleCurrentCapsuleHeight - 4.0f) / lines;
                titleFont = [titleFont fontWithSize:floor(titleFont.pointSize * factor * 2) / 2];
                statusFont = [statusFont fontWithSize:floor(statusFont.pointSize * factor * 2) / 2];
            }
            if (![_titleLabel.font isEqual:titleFont])
                _titleLabel.font = titleFont;
            if (![_statusLabel.font isEqual:statusFont])
                _statusLabel.font = statusFont;
        }
        CGSize titleLabelSize = [_titleLabel sizeThatFits:CGSizeMake(maxTitleWidth, 1000.0f)];
        titleLabelSize.width = MIN(CGCeil(titleLabelSize.width) + 1.0f, maxTitleWidth);
        CGSize statusLabelSize = [_statusLabel sizeThatFits:CGSizeMake(maxStatusWidth, 1000.0f)];
        statusLabelSize.width = MIN(CGCeil(statusLabelSize.width), maxStatusWidth);
        if ([TGPresentation messagesStyle] && !_showStatus)
            statusLabelSize.width = 0.0f;
        
        if (UIInterfaceOrientationIsPortrait(_orientation))
        {
            CGFloat titleTotalWidth = titleLabelSize.width + iconsWeightedWidth + pluginEmojiWidth;
            
            CGFloat titleHorizontalAdjustment = CGFloor(MAX(0, titleTotalWidth - portraitAdjustmentBounds) / 2.0f);
            CGFloat statusTotalWidth = statusLabelSize.width + (usesNavigationButtons && _typingStatus != nil ? TGModernConversationTitleTypingIndicatorWidth : 0.0f);
            CGFloat statusHorizontalAdjustment = CGFloor(MAX(0, statusTotalWidth - portraitAdjustmentBounds) / 2.0f);
            if (titleHorizontalAdjustment < statusHorizontalAdjustment)
                titleHorizontalAdjustment = MIN(titleHorizontalAdjustment + 10.0f, statusHorizontalAdjustment);
            titleHorizontalAdjustment *= horizontalAdjustmentDirection;
            statusHorizontalAdjustment *= horizontalAdjustmentDirection;
            
            CGPoint titleOrigin = CGPointMake(titleHorizontalAdjustment + CGFloor((bounds.size.width - titleTotalWidth) / 2.0f), -17.0f + titlePortraitOffset);
            if (stackedTitle)
            {
                UIView *bar = findNavigationBar(self.superview);
                CGFloat center = bar == nil ? 0.0f : [bar convertPoint:CGPointMake(0, CGRectGetMidY(bar.bounds)) toView:self].y;
                titleOrigin.y = TGScreenPixelFloor(center - (titleLabelSize.height + statusLabelSize.height) / 2.0f);
                statusPortraitOffset = titleOrigin.y + titleLabelSize.height - 2.0f;
            }
            if (!_showStatus) {
                titleOrigin.y += titleWithoutStatusPortraitShift;
                if (TGModernConversationTitleCurrentStyle() || [TGPresentation brandedIOS6Style] || [TGPresentation messagesStyle] || [TGPresentation classicTelegramStyle])
                {
                    UIView *navigationBar = findNavigationBar(self.superview);
                    if (navigationBar != nil)
                    {
                        CGPoint center = CGPointMake(0.0f, CGRectGetMidY(navigationBar.bounds));
                        if (usesNavigationButtons)
                            titleOrigin.y = [navigationBar convertPoint:CGPointZero toView:self].y + [TGMessagesNavigationButton captionTopForHeight:titleLabelSize.height inBarHeight:navigationBar.bounds.size.height];
                        else
                            titleOrigin.y = TGScreenPixelFloor([navigationBar convertPoint:center toView:self].y - titleLabelSize.height / 2.0f);
                    }
                }
            }
            
            titleOrigin.y += TGModernConversationTitleBaselineCorrection(_titleLabel.font);
            
            for (TGModernConversationTitleIcon *icon in _icons)
            {
                if (icon.iconPosition == TGModernConversationTitleIconPositionBeforeTitle)
                {
                    titleOrigin.x -= CGFloor(icon.image.size.width / 2.0f);
                }
                else
                {
                    titleOrigin.x += CGFloor(icon.image.size.width / 2.0f);
                }
            }
            
            _titleLabel.frame = CGRectMake(titleOrigin.x + titleHorizontalOffset, titleOrigin.y, titleLabelSize.width, titleLabelSize.height);
            CGFloat typingOffset = _typingStatus == nil ? 0.0f : (usesNavigationButtons ? TGModernConversationTitleTypingIndicatorWidth / 2.0f : 10.0f);
            _statusLabel.frame = CGRectMake(statusHorizontalAdjustment + typingOffset + CGFloor((bounds.size.width - statusLabelSize.width) / 2.0f), 2.0f + statusPortraitOffset, statusLabelSize.width, statusLabelSize.height);

            if (_arrowView != nil) {
                static const CGFloat arrowScale = 0.6f;
                CGRect arrowFrame = CGRectZero;
                arrowFrame.origin = CGPointMake(CGRectGetMaxX(_titleLabel.frame) + pluginEmojiWidth + 3.0f, _titleLabel.frame.origin.y + 8.0f);
                arrowFrame.size = CGSizeApplyAffineTransform(_arrowView.image.size, CGAffineTransformMakeScale(arrowScale, arrowScale));
                _arrowView.frame = arrowFrame;
            }
            
            if (_toggleIcon != nil) {
                CGSize toggleIconSize = _toggleIcon.bounds.size;
                CGSize toggleLabelSize = _toggleLabel.bounds.size;
                _toggleLabel.frame = CGRectOffset(_toggleLabel.bounds, CGFloor((bounds.size.width - toggleLabelSize.width + toggleIconSize.width + 2.0f) / 2.0f), 2.0f + statusPortraitOffset);
                _toggleIcon.frame = CGRectOffset(_toggleIcon.bounds, _toggleLabel.frame.origin.x - toggleIconSize.width - 5.0f, 5.0f + statusPortraitOffset);
            }
            
            int index = -1;
            CGPoint currentLeftIconOrigin = titleOrigin;
            CGPoint currentRightIconOrigin = CGPointMake(titleOrigin.x + titleHorizontalOffset + titleLabelSize.width + pluginEmojiWidth, titleOrigin.y);
            for (TGModernConversationTitleIcon *icon in _icons)
            {
                index++;
                UIImageView *iconView = _iconViews[index];
                
                if (icon.iconPosition == TGModernConversationTitleIconPositionBeforeTitle)
                {
                    CGSize iconSize = iconView.image.size;
                    iconView.frame = CGRectMake(currentLeftIconOrigin.x + icon.imageOffset.x, currentLeftIconOrigin.y + icon.imageOffset.y, iconSize.width, iconSize.height);
                    currentLeftIconOrigin.x += icon.bounds.size.width;
                }
                else
                {
                    CGSize iconSize = iconView.image.size;
                    iconView.frame = CGRectMake(currentRightIconOrigin.x + icon.imageOffset.x, currentRightIconOrigin.y + icon.imageOffset.y, iconSize.width, iconSize.height);
                    currentRightIconOrigin.x += icon.bounds.size.width;
                }
            }
            
            if (_typingStatus != nil)
            {
                _activityIndicator.frame = CGRectMake(_statusLabel.frame.origin.x - 24.0f, _statusLabel.frame.origin.y, 24.0f, 16.0f);
            }
        }
        else
        {
            CGFloat spacing = _showStatus ? 6.0f : 0.0f;
            
            if (_showStatus && _typingStatus != nil)
                spacing += 18.0f;
            
            CGFloat totalTitleWidth = titleLabelSize.width + iconsTotalWidth + pluginEmojiWidth;
            CGFloat commonWidth = totalTitleWidth + spacing + statusLabelSize.width;
            
            CGPoint titleOrigin = CGPointMake(CGFloor((bounds.size.width - commonWidth) / 2.0f), -12.0f + titleLandscapeOffset + TGModernConversationTitleBaselineCorrection(_titleLabel.font));
            
            _titleLabel.frame = CGRectMake(titleOrigin.x + titleHorizontalOffset, titleOrigin.y, titleLabelSize.width, titleLabelSize.height);
            _statusLabel.frame = CGRectMake(CGFloor((bounds.size.width - commonWidth) / 2.0f) + totalTitleWidth + spacing, -9.0f + TGRetinaPixel + statusLandscapeOffset, statusLabelSize.width, statusLabelSize.height);

            if (_toggleIcon != nil) {
                _toggleIcon.frame = CGRectOffset(_toggleIcon.bounds, CGFloor((bounds.size.width - commonWidth) / 2.0f) + totalTitleWidth + spacing, -9.0f + TGRetinaPixel + statusLandscapeOffset + 3.0f);
                _toggleLabel.frame = CGRectOffset(_toggleLabel.bounds, CGRectGetMaxX(_toggleIcon.frame) + 5.0f, -9.0f + TGRetinaPixel + statusLandscapeOffset);
            }
            
            int index = -1;
            CGPoint currentLeftIconOrigin = titleOrigin;
            CGPoint currentRightIconOrigin = CGPointMake(titleOrigin.x + titleHorizontalOffset + titleLabelSize.width + pluginEmojiWidth, titleOrigin.y);
            
            for (TGModernConversationTitleIcon *icon in _icons)
            {
                index++;
                UIImageView *iconView = _iconViews[index];
                
                if (icon.iconPosition == TGModernConversationTitleIconPositionBeforeTitle)
                {
                    CGSize iconSize = iconView.image.size;
                    iconView.frame = CGRectMake(currentLeftIconOrigin.x + icon.imageOffset.x, currentLeftIconOrigin.y + icon.imageOffset.y, iconSize.width, iconSize.height);
                    currentLeftIconOrigin.x += icon.bounds.size.width;
                }
                else
                {
                    CGSize iconSize = iconView.image.size;
                    iconView.frame = CGRectMake(currentRightIconOrigin.x + icon.imageOffset.x, currentRightIconOrigin.y + icon.imageOffset.y, iconSize.width, iconSize.height);
                    currentRightIconOrigin.x += icon.bounds.size.width;
                }
            }
            
            if (_typingStatus != nil)
            {
                _activityIndicator.frame = CGRectMake(_statusLabel.frame.origin.x - 24.0f, _statusLabel.frame.origin.y, 24.0f, 16.0f);
            }
        }
    }
    
#if OG_PLUGINS_AVAILABLE
    if (_pluginNameEmoji != nil && _titleLabel != nil)
        _pluginNameEmoji.frame = CGRectMake(CGRectGetMaxX(_titleLabel.frame) + 3.0f, CGRectGetMidY(_titleLabel.frame) - 10.0f, 20.0f, 20.0f);
    if (_pluginNameLayer != nil && _titleLabel != nil)
    {
        _pluginNameLayer.frame = _titleLabel.frame;
        _pluginNameMask.frame = CGRectMake(0, 0, _titleLabel.frame.size.width, _titleLabel.frame.size.height);
        _pluginNameMask.string = _titleLabel.text;
        _pluginNameMask.font = (__bridge CFTypeRef)_titleLabel.font.fontName;
        _pluginNameMask.fontSize = _titleLabel.font.pointSize;
        _pluginNameMask.contentsScale = [UIScreen mainScreen].scale;
        _pluginNameMask.alignmentMode = kCAAlignmentCenter;
    }
#endif
    [self layoutCurrentGlass];

    if (_titleModalProgressLabel != nil && _modalProgressStatus != nil)
    {
        CGRect titleStatusLabelFrame = _titleModalProgressLabel.frame;
        titleStatusLabelFrame.origin = CGPointMake(CGFloor((bounds.size.width - titleStatusLabelFrame.size.width) / 2.0f) + 16.0f, CGFloor((bounds.size.height - titleStatusLabelFrame.size.height) / 2.0f) + (UIInterfaceOrientationIsPortrait(_orientation) ? modalProgressPortraitOffset : modalProgressLandscapeOffset));
        _titleModalProgressLabel.frame = titleStatusLabelFrame;
        
        CGRect titleIndicatorFrame = _titleModalProgressIndicator.frame;
        titleIndicatorFrame.origin = CGPointMake(titleStatusLabelFrame.origin.x - titleIndicatorFrame.size.width - 4.0f, titleStatusLabelFrame.origin.y + modalProgressIndicatorOffset);
        _titleModalProgressIndicator.frame = titleIndicatorFrame;
    }
}

- (void)layoutCurrentGlass
{
    bool visible = TGModernConversationTitleCurrentStyle() && !(_materialLayout && _leadingLayoutActive && CGRectIsEmpty(_leadingPillFrame)) && _titleLabel != nil && !_titleLabel.hidden && _titleLabel.alpha > FLT_EPSILON && _titleLabel.text.length != 0;
    if (!visible)
    {
        _currentGlassView.hidden = true;
        _leadingAvatarGlassView.hidden = true;
        return;
    }
    if (_currentGlassView == nil)
    {
        _currentGlassView = [[OGCurrentGlassView alloc] init];
        _currentGlassView.userInteractionEnabled = false;
        [self insertSubview:_currentGlassView atIndex:0];
    }
    [TGCurrentStyle configureGlassView:_currentGlassView pallete:_presentation.pallete];
    _currentGlassView.hidden = false;
    if (_leadingLayoutActive && _materialLayout)
    {
        _leadingAvatarGlassView.hidden = true;
        _currentGlassView.frame = _leadingPillFrame;
        _currentGlassView.cornerRadius = _leadingPillFrame.size.height / 2.0f;
        return;
    }
    if (_leadingLayoutActive)
    {
        _currentGlassView.frame = _leadingCapsuleFrame;
        _currentGlassView.cornerRadius = _leadingCapsuleFrame.size.height / 2.0f;
        if (_leadingAvatarGlassView == nil)
        {
            _leadingAvatarGlassView = [[OGCurrentGlassView alloc] init];
            _leadingAvatarGlassView.userInteractionEnabled = false;
            [self insertSubview:_leadingAvatarGlassView atIndex:0];
        }
        [TGCurrentStyle configureGlassView:_leadingAvatarGlassView pallete:_presentation.pallete];
        _leadingAvatarGlassView.hidden = false;
        _leadingAvatarGlassView.frame = _leadingAvatarFrame;
        _leadingAvatarGlassView.cornerRadius = _leadingAvatarFrame.size.height / 2.0f;
        return;
    }
    _leadingAvatarGlassView.hidden = true;

    CGRect contentFrame = _titleLabel.frame;
    if (_statusLabel != nil && !_statusLabel.hidden && _statusLabel.alpha > FLT_EPSILON && _statusLabel.text.length != 0)
        contentFrame = CGRectUnion(contentFrame, _statusLabel.frame);
    if (_typingStatus != nil && _activityIndicator != nil)
        contentFrame = CGRectUnion(contentFrame, _activityIndicator.frame);
    for (UIImageView *iconView in _iconViews)
    {
        if (!iconView.hidden && iconView.image != nil)
            contentFrame = CGRectUnion(contentFrame, iconView.frame);
    }
    CGFloat height = TGModernConversationTitleCurrentCapsuleHeight;
    CGFloat glassY = CGFloor(CGRectGetMidY(contentFrame) - height / 2.0f);
    UIView *navigationBar = findNavigationBar(self.superview);
    if (navigationBar != nil)
    {
        CGPoint origin = CGPointMake(0.0f, CGFloor((navigationBar.bounds.size.height - height) / 2.0f));
        glassY = [navigationBar convertPoint:origin toView:self].y;
    }
    CGRect glassFrame = CGRectMake(CGFloor(contentFrame.origin.x - TGModernConversationTitleCurrentCapsuleInset), glassY, CGCeil(contentFrame.size.width + TGModernConversationTitleCurrentCapsuleInset * 2.0f), height);
    _currentGlassView.frame = glassFrame;
    _currentGlassView.cornerRadius = height / 2.0f;
}

#pragma mark -

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (_leadingLayoutActive)
    {
        UIView *accessory = _leadingAccessoryView;
        if (accessory != nil && !accessory.hidden && accessory.superview == self)
        {
            UIView *result = [accessory hitTest:[self convertPoint:point toView:accessory] withEvent:event];
            if (result != nil)
                return result;
        }
        return CGRectContainsPoint(_leadingCapsuleFrame, point) ? self : nil;
    }
    CGRect frame = CGRectUnion(_titleLabel.frame, _statusLabel.frame);
    CGFloat nominalWidth = (_editingMode ? 160.0f : 176.0f);
    if (frame.size.width < nominalWidth)
    {
        frame.origin.x -= CGFloor((nominalWidth - frame.size.width) / 2.0f);
        frame.size.width = nominalWidth;
    }
    if (CGRectContainsPoint(frame, point))
        return self;
    
    return nil;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)__unused gestureRecognizer shouldReceiveTouch:(UITouch *)touch
{
    UIView *accessory = _leadingAccessoryView;
    return accessory == nil || accessory.hidden || ![touch.view isDescendantOfView:accessory];
}

- (void)tapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        id<TGModernConversationTitleViewDelegate> delegate = _delegate;
        if ([delegate respondsToSelector:@selector(titleViewTapped:)])
            [delegate titleViewTapped:self];
    }
}

@end
