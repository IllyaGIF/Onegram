#import "TGMaterialMusicPlayerMiniView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialBundle.h"
#import "TGMaterialMusicPlayerBarView.h"
#import "TGMaterialMusicPlayerView.h"
#import "TGMaterialPlayerCoverView.h"
#import "TGMaterialPlayerGlyphs.h"
#import "TGMaterialPlayerIconButton.h"
#import "TGMaterialPlayerStyle.h"
#import "TGMaterialRingPlayButton.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGTelegraph.h"

static const CGFloat TGMaterialMiniCardHeight = 64.0f;
static const CGFloat TGMaterialMiniCompactCardHeight = 52.0f;
static const CGFloat TGMaterialMiniCardGap = 8.0f;
static const CGFloat TGMaterialMiniCardInset = 12.0f;
static const CGFloat TGMaterialMiniCardRadius = 20.0f;
static const CGFloat TGMaterialMiniSquareCardRadius = 10.0f;
static const CGFloat TGMaterialMiniCoverSize = 44.0f;
static const CGFloat TGMaterialMiniCompactCoverSize = 36.0f;
static const CGFloat TGMaterialMiniCoverRadius = 12.0f;
static const CGFloat TGMaterialMiniCompactCoverRadius = 10.0f;
static const CGFloat TGMaterialMiniTextLeading = 12.0f;
static const CGFloat TGMaterialMiniCoverlessTextLeading = 6.0f;
static const CGFloat TGMaterialMiniCoverlessPillTextLeading = 10.0f;
static const CGFloat TGMaterialMiniProgressWidth = 3.0f;
static const CGFloat TGMaterialMiniProgressBottom = 4.0f;
static const CGFloat TGMaterialMiniProgressInset = 16.0f;
static const CGFloat TGMaterialMiniProgressTrackAlpha = 46.0f / 255.0f;
static const CGFloat TGMaterialMiniTextTrailing = 4.0f;
static const CGFloat TGMaterialMiniTrailingPadding = 6.0f;
static const CGFloat TGMaterialMiniPlaySize = 48.0f;
static const CGFloat TGMaterialMiniButtonWidth = 44.0f;
static const CGFloat TGMaterialMiniButtonHeight = 48.0f;
static const CGFloat TGMaterialMiniHiddenOffset = 24.0f;
static const NSTimeInterval TGMaterialMiniColorDuration = 0.32;
static const NSTimeInterval TGMaterialMiniStyleDuration = 0.25;

static NSCache *TGMaterialMiniSeedCache(void)
{
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 64;
    });
    return cache;
}

static void TGMaterialMiniComponents(UIColor *color, CGFloat *components)
{
    CGColorRef cgColor = color.CGColor;
    size_t count = CGColorGetNumberOfComponents(cgColor);
    const CGFloat *values = CGColorGetComponents(cgColor);
    if (count >= 4)
    {
        components[0] = values[0];
        components[1] = values[1];
        components[2] = values[2];
        components[3] = values[3];
    }
    else if (count == 2)
    {
        components[0] = values[0];
        components[1] = values[0];
        components[2] = values[0];
        components[3] = values[1];
    }
    else
    {
        components[0] = 0.0f;
        components[1] = 0.0f;
        components[2] = 0.0f;
        components[3] = 1.0f;
    }
}

static UIColor *TGMaterialMiniMix(UIColor *from, UIColor *to, CGFloat t)
{
    CGFloat a[4];
    CGFloat b[4];
    TGMaterialMiniComponents(from, a);
    TGMaterialMiniComponents(to, b);
    return [UIColor colorWithRed:a[0] + (b[0] - a[0]) * t green:a[1] + (b[1] - a[1]) * t blue:a[2] + (b[2] - a[2]) * t alpha:a[3] + (b[3] - a[3]) * t];
}

@interface TGMaterialMusicPlayerMiniView ()
{
    TGPresentation *_presentation;

    UIView *_cardView;
    UIControl *_cardControl;
    UIView *_highlightView;
    TGMaterialPlayerCoverView *_coverView;
    UILabel *_titleLabel;
    UILabel *_performerLabel;
    TGMaterialPlayerIconButton *_previousButton;
    TGMaterialRingPlayButton *_playButton;
    TGMaterialPlayerIconButton *_nextButton;
    TGMaterialPlayerIconButton *_closeButton;
    CAShapeLayer *_progressTrackLayer;
    CAShapeLayer *_progressLayer;

    SMetaDisposable *_statusDisposable;
    SMetaDisposable *_artworkDisposable;
    TGMusicPlayerStatus *_status;
    UIImage *_coverImage;
    UIColor *_seed;
    NSUInteger _seedGeneration;

    bool _preview;
    bool _styleUpdateScheduled;
    CGFloat _cardHeight;
    CGFloat _cardRadius;

    bool _visible;
    CGFloat _showProgress;
    CGFloat _hostFactor;
    bool _transitionHidden;
}

@end

@implementation TGMaterialMusicPlayerMiniView

+ (CGFloat)cardHeight
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingPlayerStyleMiniCompact] ? TGMaterialMiniCompactCardHeight : TGMaterialMiniCardHeight;
}

+ (CGFloat)reservedHeight
{
    return [self cardHeight] + TGMaterialMiniCardGap;
}

+ (CGFloat)styledCardRadius
{
    switch ([TGOnegramSettings integerForKey:TGOnegramSettingPlayerStyleMiniShape])
    {
        case TGMaterialMiniShapePill:
            return [self cardHeight] / 2.0f;
        case TGMaterialMiniShapeSquare:
            return TGMaterialMiniSquareCardRadius;
        default:
            return TGMaterialMiniCardRadius;
    }
}

+ (bool)enabled
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingPlayerMaterialMini];
}

+ (bool)handlesStatus:(TGMusicPlayerStatus *)status
{
    return [self enabled] && [TGMaterialMusicPlayerBarView handlesStatus:status];
}

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    return [self initWithPresentation:presentation preview:false];
}

- (instancetype)initPreviewWithPresentation:(TGPresentation *)presentation
{
    return [self initWithPresentation:presentation preview:true];
}

- (instancetype)initWithPresentation:(TGPresentation *)presentation preview:(bool)preview
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _preview = preview;
        self.userInteractionEnabled = !preview;
        _hostFactor = 1.0f;
        self.hidden = true;
        self.alpha = 0.0f;

        _cardView = [[UIView alloc] init];
        _cardView.layer.shadowOpacity = 0.3f;
        _cardView.layer.shadowRadius = 6.0f;
        _cardView.layer.shadowOffset = CGSizeMake(0.0f, 3.0f);
        [self addSubview:_cardView];

        _cardControl = [[UIControl alloc] init];
        [_cardControl addTarget:self action:@selector(cardPressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardControl addTarget:self action:@selector(cardHighlightChanged) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter | UIControlEventTouchDragExit | UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [_cardView addSubview:_cardControl];

        _highlightView = [[UIView alloc] init];
        _highlightView.userInteractionEnabled = false;
        _highlightView.alpha = 0.0f;
        [_cardView addSubview:_highlightView];

        _progressTrackLayer = [self createProgressLayer];
        _progressLayer = [self createProgressLayer];

        _coverView = [[TGMaterialPlayerCoverView alloc] initWithNoteSize:22.0f cornerRadius:TGMaterialMiniCoverRadius];
        [_cardView addSubview:_coverView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.userInteractionEnabled = false;
        [_cardView addSubview:_titleLabel];

        _performerLabel = [[UILabel alloc] init];
        _performerLabel.backgroundColor = [UIColor clearColor];
        _performerLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _performerLabel.alpha = 0.8f;
        _performerLabel.userInteractionEnabled = false;
        [_cardView addSubview:_performerLabel];

        _previousButton = [[TGMaterialPlayerIconButton alloc] initWithGlyph:TGMaterialPlayerGlyphPrevious() size:24.0f stroke:false];
        [_previousButton addTarget:self action:@selector(previousPressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_previousButton];

        _playButton = [[TGMaterialRingPlayButton alloc] initWithRadius:20.0f strokeWidth:3.0f iconSize:22.0f amplitude:1.3f waves:12];
        [_playButton addTarget:self action:@selector(playPressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_playButton];

        _nextButton = [[TGMaterialPlayerIconButton alloc] initWithGlyph:TGMaterialPlayerGlyphNext() size:24.0f stroke:false];
        [_nextButton addTarget:self action:@selector(nextPressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_nextButton];

        _closeButton = [[TGMaterialPlayerIconButton alloc] initWithGlyph:TGMaterialPlayerGlyphClose() size:22.0f stroke:true];
        [_closeButton addTarget:self action:@selector(closePressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_closeButton];

        _artworkDisposable = [[SMetaDisposable alloc] init];
        _statusDisposable = [[SMetaDisposable alloc] init];

        [self applyStyle];
        [self setPresentation:presentation];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];

        __weak TGMaterialMusicPlayerMiniView *weakSelf = self;
        [_statusDisposable setDisposable:[[[TGTelegraphInstance.musicPlayer playingStatus] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
        {
            __strong TGMaterialMusicPlayerMiniView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setStatus:status];
        }]];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_statusDisposable dispose];
    [_artworkDisposable dispose];
}

- (bool)visible
{
    return _visible;
}

- (CGFloat)cardRadius
{
    return _cardRadius;
}

- (CAShapeLayer *)createProgressLayer
{
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.fillColor = [UIColor clearColor].CGColor;
    layer.lineWidth = TGMaterialMiniProgressWidth;
    layer.lineCap = kCALineCapRound;
    [_cardView.layer addSublayer:layer];
    return layer;
}

- (void)settingsChanged:(NSNotification *)notification
{
    if (_styleUpdateScheduled || ![TGMaterialPlayerStyle miniPlayerAffectedByNotification:notification])
        return;
    _styleUpdateScheduled = true;
    __weak TGMaterialMusicPlayerMiniView *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [weakSelf updateStyle];
    });
}

- (void)updateStyle
{
    _styleUpdateScheduled = false;
    CGFloat previousHeight = _cardHeight;
    [self applyStyle];
    [self applyPaletteAnimated:true];
    [self setNeedsLayout];
    [UIView animateWithDuration:TGMaterialMiniStyleDuration animations:^
    {
        [self layoutIfNeeded];
    }];
    if (_cardHeight != previousHeight && _visibilityChanged != nil)
        _visibilityChanged(_visible);
}

- (void)applyStyle
{
    bool compact = [TGOnegramSettings boolForKey:TGOnegramSettingPlayerStyleMiniCompact];
    NSInteger cover = [TGOnegramSettings integerForKey:TGOnegramSettingPlayerStyleMiniCover];
    NSInteger progress = [TGOnegramSettings integerForKey:TGOnegramSettingPlayerStyleMiniProgress];
    bool progressLineVisible = progress == TGMaterialMiniProgressLine || progress == TGMaterialMiniProgressBorder;

    _cardHeight = [TGMaterialMusicPlayerMiniView cardHeight];
    _cardRadius = [TGMaterialMusicPlayerMiniView styledCardRadius];
    _cardView.layer.cornerRadius = _cardRadius;
    _highlightView.layer.cornerRadius = _cardRadius;

    _coverView.hidden = cover == TGMaterialMiniCoverHidden;
    if (cover == TGMaterialMiniCoverRound)
        _coverView.layer.cornerRadius = (compact ? TGMaterialMiniCompactCoverSize : TGMaterialMiniCoverSize) / 2.0f;
    else
        _coverView.layer.cornerRadius = compact ? TGMaterialMiniCompactCoverRadius : TGMaterialMiniCoverRadius;

    _titleLabel.font = TGMediumSystemFontOfSize(compact ? 14.0f : 15.0f);
    _performerLabel.font = TGSystemFontOfSize(compact ? 14.0f : 13.0f);
    _performerLabel.hidden = ![TGOnegramSettings boolForKey:TGOnegramSettingPlayerStyleMiniArtist];
    [self updatePerformerText];

    _previousButton.hidden = ![TGOnegramSettings boolForKey:TGOnegramSettingPlayerStyleMiniPrevious];
    _nextButton.hidden = ![TGOnegramSettings boolForKey:TGOnegramSettingPlayerStyleMiniNext];
    _closeButton.hidden = ![TGOnegramSettings boolForKey:TGOnegramSettingPlayerStyleMiniClose];

    [_playButton setRingVisible:progress == TGMaterialMiniProgressRing];
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _progressTrackLayer.hidden = !progressLineVisible;
    _progressLayer.hidden = !progressLineVisible;
    [CATransaction commit];
    [self updateProgressLine];
}

- (void)updatePerformerText
{
    if (_status.item == nil)
        return;
    NSString *performer = _status.item.performer.length != 0 ? _status.item.performer : TGLocalized(@"OnegramPlayer.UnknownArtist");
    _performerLabel.text = [TGOnegramSettings boolForKey:TGOnegramSettingPlayerStyleMiniCompact] ? [@"· " stringByAppendingString:performer] : performer;
}

- (void)updateProgressLine
{
    [_progressLayer removeAnimationForKey:@"progress"];
    if (_progressLayer.hidden || _status == nil)
        return;
    CGFloat rate = MAX(0.1f, _status.rate);
    NSTimeInterval elapsed = !_status.paused && _status.timestamp > 0.0 ? MAX(0.0, CACurrentMediaTime() - _status.timestamp) * rate : 0.0;
    CGFloat progress = _status.duration > 0.0 ? (CGFloat)MAX(0.0, MIN(1.0, _status.offset + elapsed / _status.duration)) : 0.0f;

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _progressLayer.strokeEnd = progress;
    [CATransaction commit];
    if (_status.paused || _status.duration <= 0.0 || progress >= 1.0f)
        return;

    CABasicAnimation *advance = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    advance.fromValue = @(progress);
    advance.toValue = @1.0f;
    advance.duration = (1.0 - progress) * _status.duration / rate;
    advance.fillMode = kCAFillModeForwards;
    advance.removedOnCompletion = false;
    [_progressLayer addAnimation:advance forKey:@"progress"];
}

- (void)layoutProgressLine
{
    CGSize size = _cardView.bounds.size;
    CGMutablePathRef path = CGPathCreateMutable();
    if ([TGOnegramSettings integerForKey:TGOnegramSettingPlayerStyleMiniProgress] == TGMaterialMiniProgressBorder)
    {
        CGFloat inset = TGMaterialMiniProgressWidth / 2.0f;
        CGFloat right = MAX(inset, size.width - inset);
        CGFloat bottom = MAX(inset, size.height - inset);
        CGFloat radius = MIN(MAX(2.0f, _cardRadius - inset), MIN(right - inset, bottom - inset) / 2.0f);
        CGFloat middle = size.width / 2.0f;
        CGPathMoveToPoint(path, NULL, middle, inset);
        CGPathAddArcToPoint(path, NULL, right, inset, right, bottom, radius);
        CGPathAddArcToPoint(path, NULL, right, bottom, inset, bottom, radius);
        CGPathAddArcToPoint(path, NULL, inset, bottom, inset, inset, radius);
        CGPathAddArcToPoint(path, NULL, inset, inset, middle, inset, radius);
        CGPathCloseSubpath(path);
    }
    else
    {
        CGFloat inset = MAX(TGMaterialMiniProgressInset, _cardRadius);
        CGFloat y = size.height - TGMaterialMiniProgressBottom;
        CGPathMoveToPoint(path, NULL, inset, y);
        CGPathAddLineToPoint(path, NULL, MAX(inset, size.width - inset), y);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _progressTrackLayer.path = path;
    _progressLayer.path = path;
    [CATransaction commit];
    CGPathRelease(path);
}

- (UIColor *)cardColor
{
    return _cardView.backgroundColor;
}

- (CGRect)cardFrame
{
    return _cardView.frame;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    [self applyPaletteAnimated:false];
}

- (void)applyPaletteAnimated:(bool)animated
{
    TGPresentationPallete *pallete = _presentation.pallete;
    bool themeColors = [TGOnegramSettings integerForKey:TGOnegramSettingPlayerStyleMiniColors] == TGMaterialPlayerColorsTheme;
    UIColor *seed = !themeColors && _seed != nil ? _seed : pallete.accentColor;
    Class<OGMaterialRuntime> runtime = [TGMaterialBundle loadedRuntime];
    if (runtime == nil)
    {
        __weak TGMaterialMusicPlayerMiniView *weakSelf = self;
        [TGMaterialBundle loadInBackground:^
        {
            __strong TGMaterialMusicPlayerMiniView *strongSelf = weakSelf;
            if (strongSelf != nil && [TGMaterialBundle loadedRuntime] != nil)
                [strongSelf applyPaletteAnimated:false];
        }];
        return;
    }
    NSDictionary *palette = [runtime playerPaletteWithSeed:seed dark:pallete.isDark];
    UIColor *container = [palette objectForKey:OGMaterialPalettePrimaryContainer];
    UIColor *onContainer = [palette objectForKey:OGMaterialPaletteOnPrimaryContainer];
    UIColor *primary = [palette objectForKey:OGMaterialPalettePrimary];
    UIColor *highlight = [onContainer colorWithAlphaComponent:0x1f / 255.0f];

    void (^apply)(void) = ^
    {
        _cardView.backgroundColor = container;
        _highlightView.backgroundColor = highlight;
        _cardView.layer.shadowColor = (pallete.isDark ? [UIColor blackColor] : TGMaterialMiniMix(primary, [UIColor blackColor], 0.4f)).CGColor;
        [_coverView setPlaceholderColor:[palette objectForKey:OGMaterialPaletteSecondaryContainer] noteColor:[palette objectForKey:OGMaterialPaletteOnSecondaryContainer]];
        [_previousButton setIconColor:onContainer highlightColor:highlight];
        [_nextButton setIconColor:onContainer highlightColor:highlight];
        _progressTrackLayer.strokeColor = [onContainer colorWithAlphaComponent:TGMaterialMiniProgressTrackAlpha].CGColor;
        _progressLayer.strokeColor = onContainer.CGColor;
        [_closeButton setIconColor:onContainer highlightColor:highlight];
        [_playButton setRingColor:onContainer trackColor:[onContainer colorWithAlphaComponent:TGMaterialMiniProgressTrackAlpha] iconColor:onContainer highlightColor:highlight];
    };

    if (animated && self.window != nil)
    {
        [CATransaction begin];
        [CATransaction setAnimationDuration:TGMaterialMiniColorDuration];
        [UIView animateWithDuration:TGMaterialMiniColorDuration animations:apply];
        [CATransaction commit];
        [UIView transitionWithView:_titleLabel duration:TGMaterialMiniColorDuration options:UIViewAnimationOptionTransitionCrossDissolve animations:^
        {
            _titleLabel.textColor = onContainer;
        } completion:nil];
        [UIView transitionWithView:_performerLabel duration:TGMaterialMiniColorDuration options:UIViewAnimationOptionTransitionCrossDissolve animations:^
        {
            _performerLabel.textColor = onContainer;
        } completion:nil];
    }
    else
    {
        apply();
        _titleLabel.textColor = onContainer;
        _performerLabel.textColor = onContainer;
    }
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerStatus *previousStatus = _status;
    _status = status;

    bool wanted = _preview ? status.item != nil : [TGMaterialMusicPlayerMiniView handlesStatus:status];
    if (wanted)
    {
        bool itemChanged = !TGObjectCompare(status.item.key, previousStatus.item.key);
        bool itemDownloaded = !itemChanged && status.downloadedStatus.downloaded && !previousStatus.downloadedStatus.downloaded;
        if (itemChanged)
        {
            _titleLabel.text = status.item.title.length != 0 ? status.item.title : TGLocalized(@"OnegramPlayer.UnknownTrack");
            [self updatePerformerText];
            _coverImage = nil;
            [_coverView setImage:nil];
            [self applySeed:[TGMaterialMiniSeedCache() objectForKey:[status.item.key description]] animated:previousStatus != nil];
        }
        if (itemChanged || itemDownloaded)
            [self loadArtworkForItem:status.item];
        if (itemChanged && !_preview)
            [TGMaterialMusicPlayerView prepareForPresentation];
        [_playButton setPlaying:!status.paused animated:previousStatus != nil && self.window != nil];
        [_playButton setPosition:status.offset * status.duration duration:status.duration rate:status.rate timestamp:status.timestamp];
        [self updateProgressLine];
        if (itemChanged)
            [self setNeedsLayout];
    }
    [self setShown:wanted animated:self.window != nil];
}

- (void)applySeed:(UIColor *)seed animated:(bool)animated
{
    if (seed == _seed || [seed isEqual:_seed])
        return;
    _seed = seed;
    [self applyPaletteAnimated:animated];
}

- (void)loadArtworkForItem:(TGMusicPlayerItem *)item
{
    __weak TGMaterialMusicPlayerMiniView *weakSelf = self;
    id<NSObject, NSCopying> itemKey = item.key;
    SSignal *artwork = [[[TGMusicPlayerItemSignals albumArtForItem:item thumbnail:true] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:nil];
    }] deliverOn:[SQueue mainQueue]];
    [_artworkDisposable setDisposable:[artwork startWithNext:^(id image)
    {
        __strong TGMaterialMusicPlayerMiniView *strongSelf = weakSelf;
        if (strongSelf == nil || !TGObjectCompare(strongSelf->_status.item.key, itemKey))
            return;
        UIImage *cover = [image isKindOfClass:[UIImage class]] ? image : nil;
        strongSelf->_coverImage = cover;
        [strongSelf->_coverView setImage:cover];
        if (cover != nil)
            [strongSelf requestSeedForImage:cover key:[itemKey description]];
    }]];
}

- (void)requestSeedForImage:(UIImage *)image key:(NSString *)key
{
    UIColor *cached = [TGMaterialMiniSeedCache() objectForKey:key];
    if (cached != nil)
    {
        [self applySeed:cached animated:true];
        return;
    }
    NSUInteger generation = ++_seedGeneration;
    __weak TGMaterialMusicPlayerMiniView *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        UIColor *seed = [[TGMaterialBundle runtime] playerSeedForImage:image];
        dispatch_async(dispatch_get_main_queue(), ^
        {
            if (seed != nil)
                [TGMaterialMiniSeedCache() setObject:seed forKey:key];
            __strong TGMaterialMusicPlayerMiniView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_seedGeneration == generation && seed != nil)
                [strongSelf applySeed:seed animated:true];
        });
    });
}

- (void)setShown:(bool)shown animated:(bool)animated
{
    if (_visible == shown)
        return;
    _visible = shown;
    if (_visibilityChanged != nil)
        _visibilityChanged(shown);

    CGFloat target = shown ? 1.0f : 0.0f;
    if (!animated)
    {
        _showProgress = target;
        [self applyTransform];
        return;
    }

    CGFloat fromProgress = [self effectiveProgress];
    CGFloat fromAlpha = self.alpha;
    _showProgress = target;
    if (shown)
        self.hidden = false;

    NSTimeInterval duration = shown ? 0.45 : 0.3;
    CAMediaTimingFunction *timing = shown ? [CAMediaTimingFunction functionWithControlPoints:0.05f :0.7f :0.1f :1.0f] : [CAMediaTimingFunction functionWithControlPoints:0.3f :0.0f :0.8f :0.15f];

    __weak TGMaterialMusicPlayerMiniView *weakSelf = self;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^
    {
        __strong TGMaterialMusicPlayerMiniView *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_visible == shown)
            [strongSelf applyTransform];
    }];
    [self applyVisualState];

    CABasicAnimation *offset = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    offset.fromValue = @(TGMaterialMiniHiddenOffset * (1.0f - fromProgress));
    offset.toValue = @(TGMaterialMiniHiddenOffset * (1.0f - [self effectiveProgress]));
    offset.duration = duration;
    offset.timingFunction = timing;
    [_cardView.layer addAnimation:offset forKey:@"miniShow"];

    CABasicAnimation *opacity = [CABasicAnimation animationWithKeyPath:@"opacity"];
    opacity.fromValue = @(fromAlpha);
    opacity.toValue = @(self.alpha);
    opacity.duration = duration;
    opacity.timingFunction = timing;
    [self.layer addAnimation:opacity forKey:@"miniShow"];
    [CATransaction commit];
}

- (CGFloat)effectiveProgress
{
    return _showProgress * _hostFactor;
}

- (void)applyVisualState
{
    CGFloat p = [self effectiveProgress];
    _cardView.transform = CGAffineTransformMakeTranslation(0.0f, TGMaterialMiniHiddenOffset * (1.0f - p));
    self.alpha = _transitionHidden ? 0.0f : p;
}

- (void)applyTransform
{
    [self applyVisualState];
    self.hidden = [self effectiveProgress] <= 0.0f;
}

- (void)setHostFactor:(CGFloat)factor
{
    _hostFactor = factor;
    [self applyTransform];
}

- (void)setTransitionHidden:(bool)hidden
{
    _transitionHidden = hidden;
    [self applyVisualState];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGAffineTransform transform = _cardView.transform;
    _cardView.transform = CGAffineTransformIdentity;
    _cardView.frame = CGRectMake(TGMaterialMiniCardInset, 0.0f, MAX(0.0f, size.width - TGMaterialMiniCardInset * 2.0f), _cardHeight);
    _cardView.transform = transform;
    _cardView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_cardView.bounds cornerRadius:_cardRadius].CGPath;

    CGSize card = _cardView.bounds.size;
    _cardControl.frame = _cardView.bounds;
    _highlightView.frame = _cardView.bounds;

    [self layoutProgressLine];

    bool compact = [TGOnegramSettings boolForKey:TGOnegramSettingPlayerStyleMiniCompact];
    CGFloat coverSize = compact ? TGMaterialMiniCompactCoverSize : TGMaterialMiniCoverSize;
    CGFloat leading = (card.height - coverSize) / 2.0f;
    _coverView.frame = CGRectMake(leading, leading, coverSize, coverSize);

    CGFloat x = card.width - TGMaterialMiniTrailingPadding;
    x = [self layoutButton:_closeButton width:TGMaterialMiniButtonWidth trailing:x];
    x = [self layoutButton:_nextButton width:TGMaterialMiniButtonWidth trailing:x];
    x = [self layoutButton:_playButton width:TGMaterialMiniPlaySize trailing:x];
    x = [self layoutButton:_previousButton width:TGMaterialMiniButtonWidth trailing:x];

    CGFloat textX = leading + coverSize + TGMaterialMiniTextLeading;
    if (_coverView.hidden)
    {
        bool pill = [TGOnegramSettings integerForKey:TGOnegramSettingPlayerStyleMiniShape] == TGMaterialMiniShapePill;
        textX = leading + (pill ? TGMaterialMiniCoverlessPillTextLeading : TGMaterialMiniCoverlessTextLeading);
    }
    [self layoutTextInFrame:CGRectMake(textX, 0.0f, MAX(0.0f, x - TGMaterialMiniTextTrailing - textX), card.height) compact:compact];
}

- (CGFloat)layoutButton:(UIView *)button width:(CGFloat)width trailing:(CGFloat)trailing
{
    CGFloat x = trailing - width;
    button.frame = CGRectMake(x, (_cardHeight - TGMaterialMiniButtonHeight) / 2.0f, width, TGMaterialMiniButtonHeight);
    return button.hidden ? trailing : x;
}

- (void)layoutTextInFrame:(CGRect)frame compact:(bool)compact
{
    CGFloat titleHeight = (CGFloat)ceil(_titleLabel.font.lineHeight);
    CGFloat performerHeight = (CGFloat)ceil(_performerLabel.font.lineHeight);
    if (compact)
    {
        CGFloat titleWidth = _performerLabel.hidden ? frame.size.width : MIN(frame.size.width, (CGFloat)ceil([_titleLabel sizeThatFits:CGSizeZero].width));
        CGFloat performerX = titleWidth + (CGFloat)ceil(_titleLabel.font.pointSize / 4.0f);
        _titleLabel.frame = CGRectMake(frame.origin.x, (CGFloat)floor((frame.size.height - titleHeight) / 2.0f), titleWidth, titleHeight);
        _performerLabel.frame = CGRectMake(frame.origin.x + performerX, (CGFloat)floor((frame.size.height - performerHeight) / 2.0f), MAX(0.0f, frame.size.width - performerX), performerHeight);
        return;
    }
    CGFloat textHeight = _performerLabel.hidden ? titleHeight : titleHeight + 2.0f + performerHeight;
    CGFloat textY = (CGFloat)floor((frame.size.height - textHeight) / 2.0f);
    _titleLabel.frame = CGRectMake(frame.origin.x, textY, frame.size.width, titleHeight);
    _performerLabel.frame = CGRectMake(frame.origin.x, textY + titleHeight + 2.0f, frame.size.width, performerHeight);
}

- (void)cardHighlightChanged
{
    bool highlighted = _cardControl.highlighted;
    [UIView animateWithDuration:highlighted ? 0.08 : 0.2 animations:^
    {
        _highlightView.alpha = highlighted ? 1.0f : 0.0f;
    }];
}

- (void)cardPressed
{
    if (_openPressed != nil)
        _openPressed();
}

- (void)playPressed
{
    [TGTelegraphInstance.musicPlayer controlPlayPause];
}

- (void)previousPressed
{
    [TGTelegraphInstance.musicPlayer controlPrevious];
}

- (void)nextPressed
{
    [TGTelegraphInstance.musicPlayer controlNext];
}

- (void)closePressed
{
    [TGTelegraphInstance.musicPlayer setPlaylist:nil initialItemKey:nil metadata:nil];
}

@end
