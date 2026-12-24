#import "TGMaterialMusicPlayerMiniView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialBundle.h"
#import "TGMaterialMusicPlayerBarView.h"
#import "TGMaterialMusicPlayerView.h"
#import "TGMaterialPlayerCoverView.h"
#import "TGMaterialPlayerGlyphs.h"
#import "TGMaterialPlayerIconButton.h"
#import "TGMaterialRingPlayButton.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGTelegraph.h"

static const CGFloat TGMaterialMiniCardHeight = 64.0f;
static const CGFloat TGMaterialMiniCardGap = 8.0f;
static const CGFloat TGMaterialMiniCardInset = 12.0f;
static const CGFloat TGMaterialMiniCardRadius = 20.0f;
static const CGFloat TGMaterialMiniCoverSize = 44.0f;
static const CGFloat TGMaterialMiniTextLeading = 12.0f;
static const CGFloat TGMaterialMiniTextTrailing = 4.0f;
static const CGFloat TGMaterialMiniTrailingPadding = 6.0f;
static const CGFloat TGMaterialMiniPlaySize = 48.0f;
static const CGFloat TGMaterialMiniButtonWidth = 44.0f;
static const CGFloat TGMaterialMiniButtonHeight = 48.0f;
static const CGFloat TGMaterialMiniHiddenOffset = 24.0f;
static const NSTimeInterval TGMaterialMiniColorDuration = 0.32;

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
    TGMaterialRingPlayButton *_playButton;
    TGMaterialPlayerIconButton *_nextButton;
    TGMaterialPlayerIconButton *_closeButton;

    SMetaDisposable *_statusDisposable;
    SMetaDisposable *_artworkDisposable;
    TGMusicPlayerStatus *_status;
    UIImage *_coverImage;
    UIColor *_seed;
    NSUInteger _seedGeneration;

    bool _visible;
    CGFloat _showProgress;
    CGFloat _hostFactor;
    bool _transitionHidden;
}

@end

@implementation TGMaterialMusicPlayerMiniView

+ (CGFloat)cardHeight
{
    return TGMaterialMiniCardHeight;
}

+ (CGFloat)reservedHeight
{
    return TGMaterialMiniCardHeight + TGMaterialMiniCardGap;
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
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _hostFactor = 1.0f;
        self.hidden = true;
        self.alpha = 0.0f;

        _cardView = [[UIView alloc] init];
        _cardView.layer.cornerRadius = TGMaterialMiniCardRadius;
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
        _highlightView.layer.cornerRadius = TGMaterialMiniCardRadius;
        _highlightView.alpha = 0.0f;
        [_cardView addSubview:_highlightView];

        _coverView = [[TGMaterialPlayerCoverView alloc] initWithNoteSize:22.0f cornerRadius:12.0f];
        [_cardView addSubview:_coverView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGMediumSystemFontOfSize(15.0f);
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.userInteractionEnabled = false;
        [_cardView addSubview:_titleLabel];

        _performerLabel = [[UILabel alloc] init];
        _performerLabel.backgroundColor = [UIColor clearColor];
        _performerLabel.font = TGSystemFontOfSize(13.0f);
        _performerLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _performerLabel.alpha = 0.8f;
        _performerLabel.userInteractionEnabled = false;
        [_cardView addSubview:_performerLabel];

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

        [self setPresentation:presentation];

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
    [_statusDisposable dispose];
    [_artworkDisposable dispose];
}

- (bool)visible
{
    return _visible;
}

- (CGFloat)cardRadius
{
    return TGMaterialMiniCardRadius;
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
    UIColor *seed = _seed ?: pallete.accentColor;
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
        [_nextButton setIconColor:onContainer highlightColor:highlight];
        [_closeButton setIconColor:onContainer highlightColor:highlight];
        [_playButton setRingColor:onContainer trackColor:[onContainer colorWithAlphaComponent:46.0f / 255.0f] iconColor:onContainer highlightColor:highlight];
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

    bool wanted = [TGMaterialMusicPlayerMiniView handlesStatus:status];
    if (wanted)
    {
        bool itemChanged = !TGObjectCompare(status.item.key, previousStatus.item.key);
        bool itemDownloaded = !itemChanged && status.downloadedStatus.downloaded && !previousStatus.downloadedStatus.downloaded;
        if (itemChanged)
        {
            _titleLabel.text = status.item.title.length != 0 ? status.item.title : TGLocalized(@"OnegramPlayer.UnknownTrack");
            _performerLabel.text = status.item.performer.length != 0 ? status.item.performer : TGLocalized(@"OnegramPlayer.UnknownArtist");
            _coverImage = nil;
            [_coverView setImage:nil];
            [self applySeed:[TGMaterialMiniSeedCache() objectForKey:[status.item.key description]] animated:previousStatus != nil];
        }
        if (itemChanged || itemDownloaded)
            [self loadArtworkForItem:status.item];
        if (itemChanged)
            [TGMaterialMusicPlayerView prepareForPresentation];
        [_playButton setPlaying:!status.paused animated:previousStatus != nil && self.window != nil];
        [_playButton setPosition:status.offset * status.duration duration:status.duration rate:status.rate timestamp:status.timestamp];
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
    _cardView.frame = CGRectMake(TGMaterialMiniCardInset, 0.0f, MAX(0.0f, size.width - TGMaterialMiniCardInset * 2.0f), TGMaterialMiniCardHeight);
    _cardView.transform = transform;
    _cardView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_cardView.bounds cornerRadius:TGMaterialMiniCardRadius].CGPath;

    CGSize card = _cardView.bounds.size;
    _cardControl.frame = _cardView.bounds;
    _highlightView.frame = _cardView.bounds;

    CGFloat leading = (TGMaterialMiniCardHeight - TGMaterialMiniCoverSize) / 2.0f;
    _coverView.frame = CGRectMake(leading, leading, TGMaterialMiniCoverSize, TGMaterialMiniCoverSize);

    CGFloat x = card.width - TGMaterialMiniTrailingPadding - TGMaterialMiniButtonWidth;
    CGFloat buttonY = (card.height - TGMaterialMiniButtonHeight) / 2.0f;
    _closeButton.frame = CGRectMake(x, buttonY, TGMaterialMiniButtonWidth, TGMaterialMiniButtonHeight);
    x -= TGMaterialMiniButtonWidth;
    _nextButton.frame = CGRectMake(x, buttonY, TGMaterialMiniButtonWidth, TGMaterialMiniButtonHeight);
    x -= TGMaterialMiniPlaySize;
    _playButton.frame = CGRectMake(x, (card.height - TGMaterialMiniPlaySize) / 2.0f, TGMaterialMiniPlaySize, TGMaterialMiniPlaySize);

    CGFloat textX = leading + TGMaterialMiniCoverSize + TGMaterialMiniTextLeading;
    CGFloat textWidth = MAX(0.0f, x - TGMaterialMiniTextTrailing - textX);
    CGFloat titleHeight = (CGFloat)ceil(_titleLabel.font.lineHeight);
    CGFloat performerHeight = (CGFloat)ceil(_performerLabel.font.lineHeight);
    CGFloat textHeight = titleHeight + 2.0f + performerHeight;
    CGFloat textY = (CGFloat)floor((card.height - textHeight) / 2.0f);
    _titleLabel.frame = CGRectMake(textX, textY, textWidth, titleHeight);
    _performerLabel.frame = CGRectMake(textX, textY + titleHeight + 2.0f, textWidth, performerHeight);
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

- (void)nextPressed
{
    [TGTelegraphInstance.musicPlayer controlNext];
}

- (void)closePressed
{
    [TGTelegraphInstance.musicPlayer setPlaylist:nil initialItemKey:nil metadata:nil];
}

@end
