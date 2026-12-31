#import "TGMusicPlayerView.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <MediaPlayer/MediaPlayer.h>

#import "TGTelegraph.h"
#import "TGInterfaceManager.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGMusicPlayerController.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialMusicPlayerBarView.h"
#import "TGMaterialMusicPlayerView.h"
#endif
#import "TGMusicPlayerItemSignals.h"
#import <objc/message.h>
#import "TGBrandedMusicPlayerController.h"
#import "TGVideoMessagePIPController.h"

#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "TGCurrentStyle.h"
#import "TGBrandedPlayerStyle.h"
#import "TGClassicPlayerStyle.h"
#import "TGMaterialPlayerGlyphs.h"
#import "TGOnegramSettings.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginUI.h"
#endif
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGMusicPlayerAppearance.h"
#import "../OnegramUI/Core/OGSurfaceStyle.h"
#import "../OnegramUI/Core/OGSurfaceRenderer.h"

extern UIColor *TGPlayerPluginColor(id value);
extern NSArray *TGPlayerPluginArtworkColors(UIImage *image);
extern NSCache *TGPlayerPluginPaletteCache(void);

static const CGFloat TGMusicPlayerBarHeight = 37.0f;
static const CGFloat TGMusicPlayerCardVerticalMargin = 2.0f;
static const CGFloat TGMusicPlayerCardHorizontalMargin = 8.0f;
static const CGFloat TGMusicPlayerCardRadius = 9.0f;
static const CGFloat TGMusicPlayerGlassCardRadius = 12.0f;
static const CGFloat TGMusicPlayerCoverInset = 4.0f;
static const CGFloat TGMusicPlayerCoverRadius = 5.0f;
static const CGFloat TGMusicPlayerSkipWidth = 34.0f;
static const CGFloat TGMusicPlayerSkipGlyphSize = 22.0f;
static const CGFloat TGMusicPlayerFillAlpha = 0.16f;
static const CGFloat TGMusicPlayerGlassAccentAlpha = 0.35f;
static const CGFloat TGMusicPlayerBrandedNextWidth = 26.0f;
static const CGFloat TGMusicPlayerBrandedCoverSide = 19.0f;
static const CGFloat TGMusicPlayerBrandedHiddenCloseInset = 9.0f;

static UIImage *TGMusicPlayerGlyphImage(NSString *glyph, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(TGMusicPlayerSkipGlyphSize, TGMusicPlayerSkipGlyphSize), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextAddPath(context, TGMaterialPlayerGlyphPath(glyph, TGMusicPlayerSkipGlyphSize));
    CGContextFillPath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGMusicPlayerTitleLabel : UILabel
@property (nonatomic) bool embossedTitle;
@end

@implementation TGMusicPlayerTitleLabel

- (void)setEmbossedTitle:(bool)embossedTitle
{
    if (_embossedTitle != embossedTitle)
    {
        _embossedTitle = embossedTitle;
        [self setNeedsDisplay];
    }
}

- (void)drawTextInRect:(CGRect)rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    if (_embossedTitle)
        CGContextSetShadowWithColor(context, CGSizeMake(0.0f, 1.0f), 0.5f, [UIColor colorWithWhite:0.0f alpha:0.3f].CGColor);
    [super drawTextInRect:rect];
    CGContextRestoreGState(context);
}

@end

@interface TGMusicPlayerView ()
{
    __weak UINavigationController *_navigationController;
    
    UIView *_minimizedBar;
    UIButton *_minimizedButton;
    UIView *_minimizedBarStripe;
    TGMusicPlayerTitleLabel *_titleLabel;
    UILabel *_performerLabel;
    UIView *_scrubbingIndicator;
    UIImageView *_brandedBackgroundView;
    UIImageView *_brandedDisplayView;
    UIImageView *_musicGlyphView;
    UILabel *_remainingTimeLabel;
    OGMusicPlayerAppearance *_brandedAppearance;
    UIImageView *_compactChevronView;
    TGNavigationBarMusicPlayerLayout _playerLayout;
    void (^_compactHeaderActivated)(void);
    
    TGModernButton *_closeButton;
    TGModernButton *_pauseButton;
    TGModernButton *_playButton;
    TGModernButton *_rateButton;
    TGModernButton *_previousButton;
    TGModernButton *_nextButton;
    TGImageView *_coverView;
    id<NSObject, NSCopying> _coverKey;
    
    TGClassicPlayerStyle *_classicStyle;
    TGBrandedPlayerStyle *_brandedStyle;
    bool _styleUpdateScheduled;
    bool _preview;
    
    id<SDisposable> _playerStatusDisposable;
    
    TGMusicPlayerStatus *_currentStatus;
    NSString *_title;
    NSString *_performer;
    CGFloat _playbackOffset;
    bool _isVoice;
    
    
    MPVolumeView *_volumeOverlayFixView;
    
    TGVideoMessagePIPController *_pipController;
    
    TGPresentation *_presentation;
    id<SDisposable> _presentationDisposable;
    CAGradientLayer *_pluginGradient;
    id<SDisposable> _pluginArtDisposable;
    NSUInteger _pluginThemeGeneration;
    OGCurrentGlassView *_currentGlassView;
#if ONEGRAM_MATERIAL
    TGMaterialMusicPlayerBarView *_materialBar;
#endif
}
@end

@implementation TGMusicPlayerView

- (instancetype)initWithNavigationController:(UINavigationController *)navigationController
{
    return [self initWithNavigationController:navigationController previewPresentation:nil];
}

- (instancetype)initPreviewWithPresentation:(TGPresentation *)presentation
{
    return [self initWithNavigationController:nil previewPresentation:presentation];
}

- (instancetype)initWithNavigationController:(UINavigationController *)navigationController previewPresentation:(TGPresentation *)previewPresentation
{
    self = [super init];
    if (self != nil)
    {
        _navigationController = navigationController;
        _preview = previewPresentation != nil;
        _classicStyle = [TGClassicPlayerStyle currentStyle];
        _brandedStyle = [TGBrandedPlayerStyle currentStyle];
#if ONEGRAM_MATERIAL
        if (!_preview)
            [TGMaterialMusicPlayerView preload];
#endif
        
        self.clipsToBounds = true;
        
        __weak TGMusicPlayerView *weakSelf = self;
        if (_preview)
            _presentation = previewPresentation;
        else
        {
            _presentationDisposable = [TGPresentation.signal startWithNext:^(TGPresentation *next)
            {
                __strong TGMusicPlayerView *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf setPresentation:next];
            }];
        }
        
        _minimizedBar = [[UIView alloc] init];
        _minimizedBar.backgroundColor = _presentation.pallete.navigationPanelBackgroundColor;
        _minimizedButton = [[UIButton alloc] init];
        [_minimizedButton addTarget:self action:@selector(minimizedButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_minimizedBar addSubview:_minimizedButton];
        [self addSubview:_minimizedBar];
        
        _minimizedBarStripe = [[UIView alloc] init];
        _minimizedBarStripe.backgroundColor = _presentation.pallete.barSeparatorColor;
        [_minimizedBar addSubview:_minimizedBarStripe];
        
        _closeButton = [[TGModernButton alloc] init];
        _closeButton.adjustsImageWhenHighlighted = false;
        [_closeButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerMinimizedClose.png"), _presentation.pallete.navigationSubtitleColor) forState:UIControlStateNormal];
        [_closeButton addTarget:self action:@selector(closeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_minimizedBar addSubview:_closeButton];
        
        _playButton = [[TGModernButton alloc] init];
        _playButton.adjustsImageWhenHighlighted = false;
        [_playButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerMinimizedPlay.png"), _presentation.pallete.navigationButtonColor) forState:UIControlStateNormal];
        [_playButton addTarget:self action:@selector(playButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_minimizedBar addSubview:_playButton];
        _playButton.hidden = true;
        
        _pauseButton = [[TGModernButton alloc] init];
        _pauseButton.adjustsImageWhenHighlighted = false;
        [_pauseButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerMinimizedPause.png"), _presentation.pallete.navigationButtonColor) forState:UIControlStateNormal];
        [_pauseButton addTarget:self action:@selector(pauseButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_minimizedBar addSubview:_pauseButton];
        _pauseButton.hidden = true;
        
        _rateButton = [[TGModernButton alloc] init];
        [_rateButton setImage:_presentation.images.musicPlayerRate2xIcon forState:UIControlStateNormal];
        [_rateButton addTarget:self action:@selector(rateButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_minimizedBar addSubview:_rateButton];
        
        _previousButton = [[TGModernButton alloc] init];
        _previousButton.adjustsImageWhenHighlighted = false;
        _previousButton.hidden = true;
        [_previousButton addTarget:self action:@selector(previousButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_minimizedBar addSubview:_previousButton];
        
        _nextButton = [[TGModernButton alloc] init];
        _nextButton.adjustsImageWhenHighlighted = false;
        _nextButton.hidden = true;
        [_nextButton addTarget:self action:@selector(nextButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_minimizedBar addSubview:_nextButton];
        
        _titleLabel = [[TGMusicPlayerTitleLabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = _presentation.pallete.navigationTitleColor;
        _titleLabel.font = TGSystemFontOfSize(12.0f);
        [_minimizedBar addSubview:_titleLabel];
        
        _performerLabel = [[UILabel alloc] init];
        _performerLabel.backgroundColor = [UIColor clearColor];
        _performerLabel.textColor = _presentation.pallete.navigationSubtitleColor;
        _performerLabel.font = TGSystemFontOfSize(10.0f);
        [_minimizedBar addSubview:_performerLabel];
        
        _scrubbingIndicator = [[UIView alloc] init];
        _scrubbingIndicator.backgroundColor = _presentation.pallete.navigationButtonColor;
        [_minimizedBar addSubview:_scrubbingIndicator];

        _brandedBackgroundView = [[UIImageView alloc] init];
        [_minimizedBar insertSubview:_brandedBackgroundView atIndex:0];
        _brandedDisplayView = [[UIImageView alloc] init];
        [_minimizedBar insertSubview:_brandedDisplayView aboveSubview:_brandedBackgroundView];
        _compactChevronView = [[UIImageView alloc] init];
        [_minimizedBar addSubview:_compactChevronView];
        _musicGlyphView = [[UIImageView alloc] init];
        [_minimizedBar addSubview:_musicGlyphView];
        _remainingTimeLabel = [[UILabel alloc] init];
        _remainingTimeLabel.backgroundColor = [UIColor clearColor];
        _remainingTimeLabel.textAlignment = NSTextAlignmentCenter;
        [_minimizedBar addSubview:_remainingTimeLabel];
        _coverView = [[TGImageView alloc] init];
        _coverView.clipsToBounds = true;
        _coverView.userInteractionEnabled = false;
        _coverView.hidden = true;
        [_minimizedBar addSubview:_coverView];
        [self setPresentation:_presentation];
        
        _playerStatusDisposable = [[TGTelegraphInstance.musicPlayer playingStatus] startWithNext:^(TGMusicPlayerStatus *status)
        {
            __strong TGMusicPlayerView *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                [strongSelf setStatus:status];
            }
        }];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pluginThemeChanged:) name:@"OGSDKPlayerThemeChanged" object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
        if (_preview)
            return self;

        _pipController = [[TGVideoMessagePIPController alloc] init];
        _pipController.messageVisibilitySignal = ^SSignal *(int64_t cid, int32_t messageId, int64_t peerId)
        {
            return [[[TGInterfaceManager instance] messageVisibilitySignalWithConversationId:cid messageId:messageId peerId:peerId] deliverOn:[SQueue mainQueue]];
        };
        _pipController.requestedDismissal = ^
        {
            [TGTelegraphInstance.musicPlayer setPlaylist:nil initialItemKey:nil metadata:nil];
        };
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_volumeOverlayFixView removeFromSuperview];
    [_pluginArtDisposable dispose];
    [_playerStatusDisposable dispose];
    [_presentationDisposable dispose];
}

- (void)settingsChanged:(NSNotification *)notification
{
    if (_styleUpdateScheduled || (![TGClassicPlayerStyle affectedByNotification:notification] && ![TGBrandedPlayerStyle affectedByNotification:notification]))
        return;
    _styleUpdateScheduled = true;
    __weak TGMusicPlayerView *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [weakSelf applyStyle];
    });
}

- (void)applyStyle
{
    _styleUpdateScheduled = false;
    _classicStyle = [TGClassicPlayerStyle currentStyle];
    _brandedStyle = [TGBrandedPlayerStyle currentStyle];
    [self setPresentation:_presentation];
}

- (bool)showsMusic
{
    return _currentStatus.item != nil && !_currentStatus.item.isVoice && !_currentStatus.isVoice && !_currentStatus.item.isVideo;
}

- (bool)showsCard
{
    return _brandedAppearance == nil && ![self usesCurrentGlass] && _classicStyle.miniShape != TGClassicMiniShapeBar;
}

- (bool)showsCover
{
    if (![self showsMusic])
        return false;
    if (_brandedAppearance != nil)
        return _playerLayout != TGNavigationBarMusicPlayerLayoutCompactConversation && _brandedStyle.miniIcon == TGBrandedMiniIconCover;
    return _classicStyle.miniCover != TGClassicMiniCoverHidden;
}

- (UIEdgeInsets)barMargins
{
    if ([self usesCurrentGlass])
        return [self currentMargins];
    if ([self showsCard])
        return UIEdgeInsetsMake(TGMusicPlayerCardVerticalMargin, TGMusicPlayerCardHorizontalMargin, TGMusicPlayerCardVerticalMargin, TGMusicPlayerCardHorizontalMargin);
    return UIEdgeInsetsZero;
}

- (CGFloat)barHeight
{
    return [self showsCard] ? TGMusicPlayerBarHeight - TGMusicPlayerCardVerticalMargin * 2.0f : TGMusicPlayerBarHeight;
}

- (CGFloat)barCornerRadius
{
    if ([self usesCurrentGlass])
        return _classicStyle.miniGlassShape == TGClassicMiniGlassShapeRounded ? TGMusicPlayerGlassCardRadius : TGMusicPlayerBarHeight / 2.0f;
    if (![self showsCard])
        return 0.0f;
    return _classicStyle.miniShape == TGClassicMiniShapePill ? [self barHeight] / 2.0f : TGMusicPlayerCardRadius;
}

- (UIColor *)barBackgroundColor
{
    if (_brandedAppearance != nil || [self usesCurrentGlass])
        return [UIColor clearColor];
    if ([self showsCard])
        return _presentation.pallete.isDark ? [UIColor colorWithWhite:1.0f alpha:0.1f] : [UIColor colorWithWhite:0.0f alpha:0.06f];
    return _presentation.pallete.navigationPanelBackgroundColor;
}

- (void)configureGlassTint
{
    switch (_classicStyle.miniGlassTint)
    {
        case TGClassicMiniGlassTintPanel:
            _currentGlassView.tint = OGCurrentGlassTintPanel;
            break;
        case TGClassicMiniGlassTintClear:
            _currentGlassView.tint = OGCurrentGlassTintClear;
            break;
        case TGClassicMiniGlassTintAccent:
            _currentGlassView.customTintColor = [_presentation.pallete.accentColor colorWithAlphaComponent:TGMusicPlayerGlassAccentAlpha];
            _currentGlassView.tint = OGCurrentGlassTintCustom;
            break;
    }
}

- (void)applyControlColor:(UIColor *)color
{
    [_playButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerMinimizedPlay.png"), color) forState:UIControlStateNormal];
    [_pauseButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerMinimizedPause.png"), color) forState:UIControlStateNormal];
    [_previousButton setImage:TGMusicPlayerGlyphImage(TGMaterialPlayerGlyphPrevious(), color) forState:UIControlStateNormal];
    [_nextButton setImage:TGMusicPlayerGlyphImage(TGMaterialPlayerGlyphNext(), color) forState:UIControlStateNormal];
    _scrubbingIndicator.backgroundColor = color;
}

- (void)applyClassicStyle
{
    bool fill = _classicStyle.miniProgress == TGClassicMiniProgressFill;
    if (fill)
        [_minimizedBar insertSubview:_scrubbingIndicator belowSubview:_minimizedButton];
    else
        [_minimizedBar insertSubview:_scrubbingIndicator aboveSubview:_performerLabel];
    _scrubbingIndicator.alpha = _classicStyle.miniProgress == TGClassicMiniProgressNone ? 0.0f : (fill ? TGMusicPlayerFillAlpha : 1.0f);

    if ([self showsCard])
        [self addSubview:_minimizedBarStripe];
    else
        [_minimizedBar insertSubview:_minimizedBarStripe aboveSubview:_minimizedButton];
}

- (void)applyBrandedStyle
{
    [_minimizedBar insertSubview:_scrubbingIndicator aboveSubview:_brandedDisplayView];
    _scrubbingIndicator.alpha = _brandedStyle.miniProgress && _playerLayout != TGNavigationBarMusicPlayerLayoutCompactConversation ? 0.55f : 0.0f;
    if (_playerLayout == TGNavigationBarMusicPlayerLayoutCompactConversation)
        return;
    _remainingTimeLabel.textColor = OGPlayerDisplayTextColor(_brandedAppearance.timeColor, _brandedStyle.miniDisplay);
    _scrubbingIndicator.backgroundColor = [self brandedTitleColor];
}

- (UIColor *)brandedTitleColor
{
    if (_playerLayout == TGNavigationBarMusicPlayerLayoutCompactConversation)
        return _brandedAppearance.titleColor;
    return OGPlayerDisplayTextColor(_brandedAppearance.titleColor, _brandedStyle.miniDisplay);
}

- (void)updateCover
{
    bool shown = [self showsCover];
    TGMusicPlayerItem *item = shown ? _currentStatus.item : nil;
    _coverView.hidden = !shown;
    if (TGObjectCompare(item.key, _coverKey))
        return;
    _coverKey = item.key;
    if (item == nil)
    {
        [_coverView reset];
        return;
    }
    [_coverView setSignal:[[TGMusicPlayerItemSignals albumArtForItem:item thumbnail:true] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:TGImageNamed(@"MusicPlayerAlbumArtPlaceholder")];
    }]];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    _brandedAppearance = [TGPresentation brandedIOS6Style] ? (_playerLayout == TGNavigationBarMusicPlayerLayoutStandard ? [OGTheme brandedTheme].musicPlayerAppearance : [OGMusicPlayerAppearance conversationAppearanceDark:[OGTheme brandedTheme].dark compact:_playerLayout == TGNavigationBarMusicPlayerLayoutCompactConversation]) : nil;
    
#if ONEGRAM_MATERIAL
    [_materialBar setPresentation:presentation];
#endif
    _minimizedBar.backgroundColor = presentation.pallete.navigationPanelBackgroundColor;
    _minimizedBarStripe.backgroundColor = presentation.pallete.barSeparatorColor;
    _titleLabel.textColor = presentation.pallete.navigationTitleColor;
    _performerLabel.textColor = presentation.pallete.navigationSubtitleColor;
    
    [_closeButton setImage:presentation.images.navigationPanelCloseIcon forState:UIControlStateNormal];
    [self applyControlColor:presentation.pallete.navigationButtonColor];

    _playButton.imageEdgeInsets = UIEdgeInsetsZero;
    _pauseButton.imageEdgeInsets = UIEdgeInsetsZero;
    _closeButton.imageEdgeInsets = UIEdgeInsetsZero;
    bool branded = _brandedAppearance != nil;
    _brandedBackgroundView.hidden = !branded;
    _brandedDisplayView.hidden = !branded;
    _musicGlyphView.hidden = !branded;
    _remainingTimeLabel.hidden = !branded;
    _minimizedBarStripe.hidden = branded || [self materialBarActive];
    if (branded)
        [self applyBrandedStyle];
    else
        [self applyClassicStyle];
    _titleLabel.font = branded ? _brandedAppearance.font : TGSystemFontOfSize(12.0f);
    _performerLabel.hidden = branded;
    if (branded)
    {
        _minimizedBar.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = [self brandedTitleColor];
        _remainingTimeLabel.font = _brandedAppearance.font;
        [_nextButton setImage:[_brandedAppearance imageForGlyph:OGMusicPlayerGlyphNext] forState:UIControlStateNormal];
        [_playButton setImage:[_brandedAppearance imageForGlyph:OGMusicPlayerGlyphPlay] forState:UIControlStateNormal];
        [_pauseButton setImage:[_brandedAppearance imageForGlyph:OGMusicPlayerGlyphPause] forState:UIControlStateNormal];
        [_closeButton setImage:[_brandedAppearance imageForGlyph:OGMusicPlayerGlyphClose] forState:UIControlStateNormal];
        _musicGlyphView.image = [_brandedAppearance imageForGlyph:OGMusicPlayerGlyphMusic];
        _compactChevronView.image = [_brandedAppearance imageForGlyph:OGMusicPlayerGlyphChevron];
    }
    _playButton.alpha = branded ? 0.8f : 1.0f;
    _pauseButton.alpha = branded ? 0.8f : 1.0f;
    _closeButton.alpha = branded ? 0.8f : 1.0f;
    _nextButton.alpha = branded ? 0.8f : 1.0f;
    _nextButton.imageEdgeInsets = UIEdgeInsetsZero;
    bool current = [self usesCurrentGlass];
    if (current && _currentGlassView == nil)
    {
        _currentGlassView = [[OGCurrentGlassView alloc] init];
        _currentGlassView.userInteractionEnabled = false;
    }
    if (current && _currentGlassView.superview != self)
        [self insertSubview:_currentGlassView atIndex:0];
    _currentGlassView.hidden = !current || [self materialBarActive];
    if (current)
    {
        [TGCurrentStyle configureGlassView:_currentGlassView dark:presentation.pallete.isDark];
        [self configureGlassTint];
        _minimizedBar.backgroundColor = [UIColor clearColor];
        _minimizedBarStripe.hidden = true;
    }
    _minimizedBar.layer.cornerRadius = [self barCornerRadius];
    _minimizedBar.clipsToBounds = current || [self showsCard];
    bool compact = _playerLayout == TGNavigationBarMusicPlayerLayoutCompactConversation && branded;
    _titleLabel.embossedTitle = compact;
    [self updateTrackLabels];
    [self updateRateButton];
    [self updatePlayerVisibility];
    [self updateCover];
    [self setNeedsLayout];
    [self refreshPluginTheme];
}

- (void)pluginThemeChanged:(NSNotification *)__unused notification
{
    [self refreshPluginTheme];
}

- (void)applyPluginColors:(NSArray *)colors
{
    if (colors.count == 0)
        return;
    if (_pluginGradient == nil)
    {
        _pluginGradient = [CAGradientLayer layer];
        [_minimizedBar.layer insertSublayer:_pluginGradient atIndex:0];
    }
    NSMutableArray *layers = [[NSMutableArray alloc] init];
    for (UIColor *color in colors)
        if ([color isKindOfClass:[UIColor class]])
            [layers addObject:(id)color.CGColor];
    _pluginGradient.colors = layers;
    _pluginGradient.frame = _minimizedBar.bounds;
    _minimizedBar.backgroundColor = [UIColor clearColor];
    _brandedBackgroundView.hidden = true;
    _brandedDisplayView.hidden = true;
    _titleLabel.textColor = [UIColor whiteColor];
    _performerLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.8f];
    if ([self usesCoverColors])
    {
        [self applyControlColor:[UIColor whiteColor]];
        [_closeButton setImage:TGTintedImage(_presentation.images.navigationPanelCloseIcon, [UIColor colorWithWhite:1.0f alpha:0.8f]) forState:UIControlStateNormal];
    }
}

- (bool)usesCoverColors
{
    return _brandedAppearance == nil && _classicStyle.miniColors == TGClassicMiniColorsCover;
}

- (void)refreshPluginTheme
{
    _pluginThemeGeneration++;
    [_pluginArtDisposable dispose];
    _pluginArtDisposable = nil;
    [_pluginGradient removeFromSuperlayer];
    _pluginGradient = nil;
    bool branded = _brandedAppearance != nil;
    _minimizedBar.backgroundColor = [self barBackgroundColor];
    if (!branded)
    {
        [self applyControlColor:_presentation.pallete.navigationButtonColor];
        [_closeButton setImage:_presentation.images.navigationPanelCloseIcon forState:UIControlStateNormal];
    }
    _brandedBackgroundView.hidden = !branded;
    _brandedDisplayView.hidden = !branded || _playerLayout == TGNavigationBarMusicPlayerLayoutCompactConversation;
    _titleLabel.textColor = branded ? [self brandedTitleColor] : _presentation.pallete.navigationTitleColor;
    _performerLabel.textColor = _presentation.pallete.navigationSubtitleColor;
    if (_currentStatus.item == nil || _currentStatus.item.isVoice)
        return;
    Class cls = NSClassFromString(@"OGPluginSDKDecoration");
    SEL selector = NSSelectorFromString(@"playerThemeForTrack:");
    NSString *track = [_currentStatus.item.key description] ?: @"";
    NSDictionary *theme = [cls respondsToSelector:selector] ? ((id (*)(id, SEL, id))objc_msgSend)(cls, selector, track) : nil;
    if (![theme isKindOfClass:[NSDictionary class]] || theme.count == 0)
        theme = nil;
    if (theme == nil && ![self usesCoverColors])
        return;
    NSMutableArray *colors = [[NSMutableArray alloc] init];
    for (id value in theme[@"palette"])
    {
        UIColor *color = TGPlayerPluginColor(value);
        if (color != nil)
            [colors addObject:color];
    }
    if (colors.count != 0)
    {
        [self applyPluginColors:colors];
        return;
    }
    NSString *key = [NSString stringWithFormat:@"%lld:%lld:%@", (long long)TGTelegraphInstance.clientUserId, (long long)_currentStatus.item.peerId, track];
    NSArray *cached = [TGPlayerPluginPaletteCache() objectForKey:key];
    if (cached != nil)
    {
        [self applyPluginColors:cached];
        return;
    }
    NSUInteger generation = _pluginThemeGeneration;
    __weak TGMusicPlayerView *weakSelf = self;
    SSignal *art = _currentStatus.albumArt ?: [TGMusicPlayerItemSignals albumArtForItem:_currentStatus.item thumbnail:true];
    _pluginArtDisposable = [[art deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
    {
        if (![image isKindOfClass:[UIImage class]])
            return;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
        {
            NSArray *palette = TGPlayerPluginArtworkColors(image);
            if (palette != nil)
                [TGPlayerPluginPaletteCache() setObject:palette forKey:key];
            dispatch_async(dispatch_get_main_queue(), ^
            {
                TGMusicPlayerView *strongSelf = weakSelf;
                if (strongSelf != nil && strongSelf->_pluginThemeGeneration == generation && palette != nil)
                    [strongSelf applyPluginColors:palette];
            });
        });
    }];
}

- (bool)usesCurrentGlass
{
    return _brandedAppearance == nil && [TGPresentation floatingStyle];
}

- (CGFloat)preferredHeight
{
#if ONEGRAM_MATERIAL
    if ([self materialBarActive])
        return [TGMaterialMusicPlayerBarView height];
#endif
    if ([TGPresentation brandedIOS6Style])
        return [OGTheme brandedTheme].musicPlayerAppearance.height;
    UIEdgeInsets margins = [self currentMargins];
    return 37.0f + margins.top + margins.bottom;
}

- (UIEdgeInsets)currentMargins
{
    if (![TGPresentation floatingStyle] || [TGPresentation brandedIOS6Style])
        return UIEdgeInsetsZero;
    return UIEdgeInsetsMake(6.0f, 8.0f, 6.0f, 8.0f);
}

- (void)setCompactHeaderActivated:(void (^)(void))activated
{
    _compactHeaderActivated = [activated copy];
}

- (void)setPlayerLayout:(TGNavigationBarMusicPlayerLayout)layout
{
    if (_playerLayout != layout)
    {
        _playerLayout = layout;
        [self setPresentation:_presentation];
        [self updateMaterialBar];
    }
}

- (void)updatePlayerVisibility
{
    bool branded = _brandedAppearance != nil;
    bool compact = branded && _playerLayout == TGNavigationBarMusicPlayerLayoutCompactConversation;
    _brandedDisplayView.hidden = !branded || compact;
    _remainingTimeLabel.hidden = !branded || compact || ([self showsMusic] && _brandedStyle.miniTime == TGBrandedMiniTimeNone);
    bool music = [self showsMusic];
    _musicGlyphView.hidden = !branded || compact || (_playerLayout != TGNavigationBarMusicPlayerLayoutStandard && _currentStatus.item.isVoice) || (music && _brandedStyle.miniIcon != TGBrandedMiniIconNote);
    _compactChevronView.hidden = !compact;
    _playButton.hidden = compact || !_currentStatus.paused;
    _pauseButton.hidden = compact || _currentStatus.paused;
    _closeButton.hidden = compact || (music && !(branded ? _brandedStyle.miniClose : _classicStyle.miniClose));
    _previousButton.hidden = branded || !music || !_classicStyle.miniPrevious;
    _nextButton.hidden = compact || !music || !(branded ? _brandedStyle.miniNext : _classicStyle.miniNext);
    _rateButton.hidden = compact || !_currentStatus.item.isVoice;
}

- (void)updateTrackLabels
{
    if (_brandedAppearance != nil && _playerLayout != TGNavigationBarMusicPlayerLayoutStandard && _currentStatus.item.isVoice)
        _titleLabel.text = TGLocalized(@"MusicPlayer.VoiceNote");
    else if (_brandedAppearance != nil && _performer.length != 0 && _title.length != 0)
        _titleLabel.text = _currentStatus.item.isVoice ? [NSString stringWithFormat:@"%@ · %@", _title, _performer] : [NSString stringWithFormat:@"%@ - %@", _performer, _title];
    else
        _titleLabel.text = _title;
    _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _performerLabel.text = _performer;
    
    bool styled = _brandedAppearance == nil && [self showsMusic];
    bool showsPerformer = _classicStyle.miniArtist && _performer.length != 0;
    if (styled && _classicStyle.miniCompact && showsPerformer)
        _titleLabel.text = [NSString stringWithFormat:@"%@ — %@", _performer, _title];
    if (styled && (_classicStyle.miniCompact || !showsPerformer))
        _performerLabel.text = nil;
    bool leading = _brandedAppearance != nil || (styled && _classicStyle.miniAlign != 0);
    _titleLabel.textAlignment = leading ? NSTextAlignmentLeft : NSTextAlignmentCenter;
    _performerLabel.textAlignment = leading ? NSTextAlignmentLeft : NSTextAlignmentCenter;
}

- (void)updateRateButton
{
    if (_brandedAppearance != nil)
    {
        [_rateButton setImage:nil forState:UIControlStateNormal];
        [_rateButton setTitle:[NSString stringWithFormat:@"%gx", _currentStatus != nil ? _currentStatus.rate : 1.0f] forState:UIControlStateNormal];
        [_rateButton setTitleColor:_brandedAppearance.timeColor forState:UIControlStateNormal];
        _rateButton.titleLabel.font = _brandedAppearance.font;
    }
    else
    {
        [_rateButton setTitle:nil forState:UIControlStateNormal];
        [_rateButton setImage:_currentStatus.rate > 1.5f ? _presentation.images.musicPlayerRate2xActiveIcon : _presentation.images.musicPlayerRate2xIcon forState:UIControlStateNormal];
    }
}

- (void)inhibitVolumeOverlay
{
    if (_volumeOverlayFixView != nil || _preview)
        return;
    
    UIWindow *keyWindow = [UIApplication sharedApplication].keyWindow;
    UIView *rootView = keyWindow.rootViewController.view;
    
    _volumeOverlayFixView = [[MPVolumeView alloc] initWithFrame:CGRectMake(10000, 10000, 20, 20)];
    [rootView addSubview:_volumeOverlayFixView];
}

- (void)releaseVolumeOverlay
{
    [_volumeOverlayFixView removeFromSuperview];
    _volumeOverlayFixView = nil;
}

- (bool)materialBarActive
{
#if ONEGRAM_MATERIAL
    return !_preview && _playerLayout != TGNavigationBarMusicPlayerLayoutCompactConversation && [TGMaterialMusicPlayerBarView handlesStatus:_currentStatus];
#else
    return false;
#endif
}

- (void)updateMaterialBar
{
#if ONEGRAM_MATERIAL
    bool active = [self materialBarActive];
    if (active && _materialBar == nil)
    {
        __weak TGMusicPlayerView *weakSelf = self;
        _materialBar = [[TGMaterialMusicPlayerBarView alloc] initWithFrame:self.bounds];
        _materialBar.openPressed = ^
        {
            [weakSelf minimizedButtonPressed];
        };
        _materialBar.closePressed = ^
        {
            [weakSelf closeButtonPressed];
        };
        [_materialBar setPresentation:_presentation];
        [self addSubview:_materialBar];
    }
    if (active)
        [_materialBar setStatus:_currentStatus];
    _materialBar.hidden = !active;
    _currentGlassView.hidden = active || ![self usesCurrentGlass];
    _minimizedBar.hidden = active;
    _minimizedBarStripe.hidden = active || _brandedAppearance != nil || [self usesCurrentGlass];
#endif
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerStatus *previousStatus = _currentStatus;
    bool musicShown = [self showsMusic];
    _currentStatus = status;
    [self updateMaterialBar];
    if (!TGObjectCompare(status.item.key, previousStatus.item.key))
    {
#if OG_PLUGINS_AVAILABLE
        if (!_preview)
            OGPluginUIPlayerTrackChangedWithAudio([status.item.key description], status.item.title, status.item.performer, status.item.duration, status.item.isVoice, TGMusicPlayerCurrentLocalAudioPath(status));
#endif
        [self refreshPluginTheme];
    }
    else if (status.downloadedStatus.downloaded && !previousStatus.downloadedStatus.downloaded)
    {
        _coverKey = nil;
#if OG_PLUGINS_AVAILABLE
        if (!_preview)
            OGPluginUIPlayerTrackChangedWithAudio([status.item.key description], status.item.title, status.item.performer, status.item.duration, status.item.isVoice, TGMusicPlayerCurrentLocalAudioPath(status));
#endif
    }
    if (!TGObjectCompare(status.item, previousStatus.item))
    {
        NSString *title = nil;
        NSString *performer = nil;
        
        if (status.item.isVoice) {
            if (status.item.author != nil) {
                NSString *authorName = [status.item.author displayFirstName];
                if (TGTelegraphInstance.clientUserId == status.item.author.uid) {
                    authorName = TGLocalized(@"DialogList.You");
                }
                title = authorName;
                performer = [TGDateUtils stringForApproximateDate:status.item.date];
            } else {
                if (status.item.isVideo) {
                    title = TGLocalized(@"Message.VideoMessage");
                } else {
                    title = TGLocalized(@"MusicPlayer.VoiceNote");
                }
                if (status.item.date > 0)
                    performer = [TGDateUtils stringForApproximateDate:status.item.date];
            }
        } else {
            title = status.item.title;
            performer = status.item.performer;
            
            if (title.length == 0)
                title = @"Unknown Track";
            
            if (performer.length == 0)
                performer = @"Unknown Artist";
        }
        
        if (status != nil)
        {
            if (status.item.isVoice != previousStatus.item.isVoice)
                [self setNeedsLayout];
            _rateButton.hidden = !status.item.isVoice;
            
            if (!TGStringCompare(_title, title) || !TGStringCompare(_performer, performer))
            {
                _title = title;
                _performer = performer;
                
                [self updateTrackLabels];
                
                [self setNeedsLayout];
            }
        }
    }
    
    if (_currentStatus != nil)
        [self inhibitVolumeOverlay];
    else
        [self releaseVolumeOverlay];
    
    static POPAnimatableProperty *property = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        property = [POPAnimatableProperty propertyWithName:@"playbackOffset" initializer:^(POPMutableAnimatableProperty *prop)
        {
            prop.readBlock = ^(TGMusicPlayerView *strongSelf, CGFloat *values)
            {
                values[0] = strongSelf->_playbackOffset;
            };
            
            prop.writeBlock = ^(TGMusicPlayerView *strongSelf, CGFloat const *values)
            {
                strongSelf->_playbackOffset = values[0];
                [strongSelf layoutScrubbingIndicator];
            };
        }];
    });
    
    if ([self showsMusic] != musicShown)
    {
        [self updateTrackLabels];
        [self setNeedsLayout];
    }
    [self updatePlayerVisibility];
    [self updateCover];
    _scrubbingIndicator.hidden = status.isVoice;
    
    if (status != nil && fabs(previousStatus.rate - status.rate) > FLT_EPSILON)
    {
        [self updateRateButton];
    }
    
    if (status == nil || status.paused || status.duration < FLT_EPSILON || status.offset < 0.01 || (_scrubbingIndicator.hidden && _brandedAppearance == nil))
    {
        [self pop_removeAnimationForKey:@"scrubbingIndicator"];
        
        _playbackOffset = status.offset;
        [self layoutScrubbingIndicator];
    }
    else
    {
        [self pop_removeAnimationForKey:@"scrubbingIndicator"];
        POPBasicAnimation *animation = [self pop_animationForKey:@"scrubbingIndicator"];
        if (animation == nil)
        {
            animation = [POPBasicAnimation linearAnimation];
            [animation setProperty:property];
            animation.removedOnCompletion = true;
            animation.fromValue = @(status.offset);
            animation.toValue = @(1.0f);
            animation.beginTime = status.timestamp;
            animation.duration = (1.0f - status.offset) * status.duration / (_brandedAppearance != nil ? MAX(0.1f, status.rate) : 1.0f);
            [self pop_addAnimation:animation forKey:@"scrubbingIndicator"];
        }
    }
}

- (NSString *)brandedTimeText
{
    CGFloat offset = MIN(1.0f, MAX(0.0f, _playbackOffset));
    bool elapsed = [self showsMusic] && _brandedStyle.miniTime == TGBrandedMiniTimeElapsed;
    NSInteger seconds = elapsed ? (NSInteger)(_currentStatus.duration * offset) : (NSInteger)ceil(MAX(0.0f, _currentStatus.duration * (1.0f - offset)));
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
}

- (void)layoutScrubbingIndicator
{
    if (_brandedAppearance != nil)
    {
        NSString *time = [self brandedTimeText];
        if (![_remainingTimeLabel.text isEqualToString:time])
        {
            _remainingTimeLabel.text = time;
            [self setNeedsLayout];
        }
        CGRect displayFrame = _brandedDisplayView.frame;
        _scrubbingIndicator.frame = CGRectMake(displayFrame.origin.x + 12.0f, CGRectGetMaxY(displayFrame) - 5.0f, TGRetinaFloor(MAX(0.0f, displayFrame.size.width - 24.0f) * _playbackOffset), 1.5f);
        return;
    }
    CGSize barSize = _minimizedBar.frame.size;
    CGFloat indicatorWidth = TGRetinaFloor(barSize.width * _playbackOffset);
    CGFloat indicatorHeight = 2.0f - TGRetinaPixel;
    switch (_classicStyle.miniProgress)
    {
        case TGClassicMiniProgressTop:
            _scrubbingIndicator.frame = CGRectMake(0.0f, 0.0f, indicatorWidth, indicatorHeight);
            break;
        case TGClassicMiniProgressFill:
            _scrubbingIndicator.frame = CGRectMake(0.0f, 0.0f, indicatorWidth, barSize.height);
            break;
        case TGClassicMiniProgressBottom:
        case TGClassicMiniProgressNone:
            _scrubbingIndicator.frame = CGRectMake(0.0f, [self barHeight] - indicatorHeight, indicatorWidth, indicatorHeight);
            break;
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
#if ONEGRAM_MATERIAL
    _materialBar.frame = self.bounds;
#endif

    if (_brandedAppearance != nil)
    {
        OGMusicPlayerAppearance *appearance = _brandedAppearance;
        OGTheme *theme = [OGTheme brandedTheme];
        CGSize size = CGSizeMake(self.bounds.size.width, appearance.height);
        self.backgroundColor = [UIColor clearColor];
        _minimizedBar.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);
        _pluginGradient.frame = _minimizedBar.bounds;
        UIEdgeInsets outsets = [appearance.backgroundSurfaceStyle dropShadowOutsets];
        CGSize backgroundSize = CGSizeMake(size.width, size.height + outsets.bottom);
        _brandedBackgroundView.frame = CGRectMake(0.0f, 0.0f, backgroundSize.width, backgroundSize.height);
        _brandedBackgroundView.image = [theme.surfaceRenderer imageWithStyle:appearance.backgroundSurfaceStyle size:backgroundSize bodyFrame:CGRectMake(0.0f, 0.0f, size.width, size.height)];
        if (_playerLayout == TGNavigationBarMusicPlayerLayoutCompactConversation)
        {
            _compactChevronView.frame = CGRectMake(8.0f, 9.0f, 13.0f, 9.0f);
            _titleLabel.frame = CGRectMake((size.width - 130.0f) / 2.0f, 4.0f, 130.0f, 17.0f);
            _minimizedButton.frame = _minimizedBar.bounds;
            return;
        }
        bool music = [self showsMusic];
        CGFloat displayRightInset = music && _closeButton.hidden ? TGMusicPlayerBrandedHiddenCloseInset : appearance.displayRightInset;
        if (!_nextButton.hidden)
            displayRightInset += TGMusicPlayerBrandedNextWidth;
        CGRect displayFrame = CGRectMake(appearance.displayLeftInset, appearance.displayTopInset, MAX(0.0f, size.width - appearance.displayLeftInset - displayRightInset), 29.0f);
        _nextButton.frame = CGRectMake(CGRectGetMaxX(displayFrame), 0.0f, TGMusicPlayerBrandedNextWidth, size.height);
        _nextButton.imageEdgeInsets = UIEdgeInsetsMake(appearance.controlTopInset * 2.0f + 16.0f - size.height, 0.0f, 0.0f, 0.0f);
        _coverView.frame = CGRectMake(displayFrame.origin.x + 7.0f, displayFrame.origin.y + 5.0f, TGMusicPlayerBrandedCoverSide, TGMusicPlayerBrandedCoverSide);
        _coverView.layer.cornerRadius = 2.0f;
        _brandedDisplayView.frame = displayFrame;
        _brandedDisplayView.image = [theme.surfaceRenderer imageWithStyle:OGPlayerDisplaySurfaceStyle(appearance.displaySurfaceStyle, _brandedStyle.miniDisplay) size:displayFrame.size bodyFrame:CGRectMake(0.0f, 0.0f, displayFrame.size.width, displayFrame.size.height)];
        _minimizedButton.frame = displayFrame;
        _musicGlyphView.frame = CGRectMake(displayFrame.origin.x + 7.0f, appearance.controlTopInset, 16.0f, 16.0f);
        _playButton.frame = CGRectMake(0.0f, 0.0f, appearance.displayLeftInset, size.height);
        _pauseButton.frame = _playButton.frame;
        UIEdgeInsets playInsets = UIEdgeInsetsMake(appearance.controlTopInset * 2.0f + 16.0f - size.height, appearance.controlLeftInset * 2.0f + 16.0f - appearance.displayLeftInset, 0.0f, 0.0f);
        _playButton.imageEdgeInsets = playInsets;
        _pauseButton.imageEdgeInsets = playInsets;
        bool conversation = _playerLayout == TGNavigationBarMusicPlayerLayoutConversation;
        CGFloat closeWidth = conversation ? 24.0f : 44.0f;
        _closeButton.frame = CGRectMake(size.width - closeWidth, 0.0f, closeWidth, size.height);
        _closeButton.imageEdgeInsets = UIEdgeInsetsMake(appearance.closeTopInset * 2.0f + 20.0f - size.height, closeWidth - 20.0f - 2.0f * appearance.closeRightInset, 0.0f, 0.0f);
        CGFloat timeWidth = MAX(29.0f, ceil([_remainingTimeLabel.text sizeWithFont:appearance.font].width));
        _remainingTimeLabel.frame = CGRectMake(CGRectGetMaxX(displayFrame) - 6.0f - timeWidth, displayFrame.origin.y + 7.0f, timeWidth, 15.0f);
        _rateButton.frame = conversation ? CGRectMake(CGRectGetMaxX(displayFrame) + 6.0f, displayFrame.origin.y, MAX(0.0f, _closeButton.frame.origin.x - CGRectGetMaxX(displayFrame) - 6.0f), displayFrame.size.height) : CGRectMake(_remainingTimeLabel.frame.origin.x - 28.0f, displayFrame.origin.y, 24.0f, displayFrame.size.height);
        CGFloat titleRight = conversation || _rateButton.hidden ? _remainingTimeLabel.frame.origin.x - 6.0f : _rateButton.frame.origin.x - 4.0f;
        if (music && _remainingTimeLabel.hidden)
            titleRight = CGRectGetMaxX(displayFrame) - 10.0f;
        bool iconHidden = music ? _brandedStyle.miniIcon == TGBrandedMiniIconNone : conversation && _currentStatus.item.isVoice;
        CGFloat titleInset = iconHidden ? 10.0f : (_coverView.hidden ? 29.0f : 32.0f);
        _titleLabel.frame = CGRectMake(displayFrame.origin.x + titleInset, displayFrame.origin.y + 7.0f, MAX(0.0f, titleRight - displayFrame.origin.x - titleInset), 15.0f);
        [self layoutScrubbingIndicator];
        return;
    }
    
    bool current = [self usesCurrentGlass];
    self.backgroundColor = current ? [UIColor clearColor] : _presentation.pallete.navigationPanelBackgroundColor;
    
    UIEdgeInsets margins = [self barMargins];
    CGFloat barHeight = [self barHeight];
    CGFloat buttonHeight = barHeight - 1.0f;
    CGFloat barWidth = MAX(0.0f, self.bounds.size.width - margins.left - margins.right);
    _minimizedBar.frame = CGRectMake(margins.left, margins.top, barWidth, barHeight);
    _currentGlassView.frame = _minimizedBar.frame;
    _currentGlassView.cornerRadius = [self barCornerRadius];
    _pluginGradient.frame = _minimizedBar.bounds;
    CGFloat separatorHeight = TGScreenPixel;
    _minimizedBarStripe.frame = CGRectMake(0.0f, TGMusicPlayerBarHeight - separatorHeight, [self showsCard] ? self.bounds.size.width : barWidth, separatorHeight);
    _closeButton.frame = CGRectMake(barWidth - 44.0f, TGRetinaPixel, 44.0f, buttonHeight);
    
    CGFloat leading = current ? 4.0f : 0.0f;
    if (!_coverView.hidden)
    {
        CGFloat coverSide = barHeight - TGMusicPlayerCoverInset * 2.0f;
        CGFloat coverX = [self barCornerRadius] > TGMusicPlayerGlassCardRadius ? 10.0f : 6.0f;
        _coverView.frame = CGRectMake(coverX, TGMusicPlayerCoverInset, coverSide, coverSide);
        _coverView.layer.cornerRadius = _classicStyle.miniCover == TGClassicMiniCoverRound ? coverSide / 2.0f : TGMusicPlayerCoverRadius;
        leading = CGRectGetMaxX(_coverView.frame);
    }
    if (!_previousButton.hidden)
    {
        _previousButton.frame = CGRectMake(leading, 0.0f, TGMusicPlayerSkipWidth, buttonHeight);
        leading += TGMusicPlayerSkipWidth;
    }
    _pauseButton.frame = CGRectMake(leading, 0.0f, 46.0f, buttonHeight);
    _playButton.frame = CGRectMake(leading, 0.0f, 48.0f, buttonHeight);
    leading += 46.0f;
    if (!_nextButton.hidden)
    {
        _nextButton.frame = CGRectMake(leading, 0.0f, TGMusicPlayerSkipWidth, buttonHeight);
        leading += TGMusicPlayerSkipWidth;
    }
    _rateButton.frame = CGRectMake(barWidth - 80.0f, 0.0f, 48.0f, buttonHeight);
    
    bool music = [self showsMusic];
    CGFloat controlsInset = _coverView.hidden && _previousButton.hidden && _nextButton.hidden ? 54.0f : leading + 6.0f;
    CGFloat trailingInset = _closeButton.hidden ? 12.0f : 54.0f;
    CGFloat textLeft = _rateButton.hidden ? controlsInset : 82.0f;
    CGFloat textRight = _rateButton.hidden ? trailingInset : 82.0f;
    if (!music || _classicStyle.miniAlign == 0)
    {
        CGFloat symmetricInset = MAX(textLeft, textRight);
        if (barWidth - symmetricInset * 2.0f >= barWidth / 3.0f)
        {
            textLeft = symmetricInset;
            textRight = symmetricInset;
        }
    }
    CGFloat textWidth = MAX(0.0f, barWidth - textLeft - textRight);
    CGFloat titleHeight = ceil(OGPlatformFontLineHeight(_titleLabel.font));
    CGFloat performerHeight = ceil(OGPlatformFontLineHeight(_performerLabel.font));
    CGFloat textHeight = titleHeight + (_performerLabel.text.length == 0 ? 0.0f : performerHeight);
    CGFloat top = TGRetinaFloor((_minimizedBar.bounds.size.height - textHeight) / 2.0f);
    _titleLabel.frame = CGRectMake(textLeft, top, textWidth, titleHeight);
    _performerLabel.frame = CGRectMake(textLeft, top + titleHeight, textWidth, performerHeight);

    CGFloat openLeft = _coverView.hidden ? 44.0f : 0.0f;
    CGFloat openRight = _closeButton.hidden ? 0.0f : 44.0f;
    _minimizedButton.frame = CGRectMake(openLeft, 0.0f, MAX(0.0f, barWidth - openLeft - openRight), barHeight);
    
    [self layoutScrubbingIndicator];
}

- (void)closeButtonPressed
{
    [TGTelegraphInstance.musicPlayer setPlaylist:nil initialItemKey:nil metadata:nil];
}

- (void)pauseButtonPressed
{
    [TGTelegraphInstance.musicPlayer controlPause];
}

- (void)playButtonPressed
{
    [TGTelegraphInstance.musicPlayer controlPlay];
}

- (void)previousButtonPressed
{
    [TGTelegraphInstance.musicPlayer controlPrevious];
}

- (void)nextButtonPressed
{
    [TGTelegraphInstance.musicPlayer controlNext];
}

- (void)rateButtonPressed
{
    [TGTelegraphInstance.musicPlayer controlToggleRate];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    CGRect closeButtonFrame = CGRectOffset(_closeButton.frame, _minimizedBar.frame.origin.x, _minimizedBar.frame.origin.y);
    if (!_minimizedBar.hidden && !_closeButton.hidden && _closeButton.alpha > FLT_EPSILON && CGRectContainsPoint(closeButtonFrame, point))
    {
        return _closeButton;
    }
    
    return [super hitTest:point withEvent:event];
}

- (void)minimizedButtonPressed
{
    if (_playerLayout == TGNavigationBarMusicPlayerLayoutCompactConversation && _compactHeaderActivated != nil)
    {
        _compactHeaderActivated();
        return;
    }
    if (_currentStatus.item == nil)
        return;
    
    if (_currentStatus.item.isVoice)
    {
        NSNumber *key = (NSNumber *)_currentStatus.item.key;
        int32_t mid = 0;
        if ([key isKindOfClass:[NSNumber class]])
            mid = [key intValue];
        
        if (mid == 0)
            return;
        
        [[TGInterfaceManager instance] navigateToConversationWithId:_currentStatus.item.conversationId conversation:nil performActions:nil atMessage:@{ @"mid": @(mid), @"useExisting": @true } clearStack:true openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
        return;
    }
    
    [TGMusicPlayerController presentFromNavigationController:_navigationController presentation:_presentation];
}

@end
