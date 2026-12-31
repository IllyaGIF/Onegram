#import "TGMaterialMusicPlayerBarView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialBundle.h"
#import "TGMaterialDesign.h"
#import "TGMaterialMusicPlayerView.h"
#import "TGMaterialPlayerCoverView.h"
#import "TGMaterialPlayerGlyphs.h"
#import "TGMaterialPlayerIconButton.h"
#import "TGMaterialRingPlayButton.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGModernConversationTitlePanel.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"
#import "TGTelegraph.h"

static const CGFloat TGMaterialMusicPlayerBarHeight = 52.0f;
static const CGFloat TGMaterialMusicPlayerBarCoverSize = 36.0f;
static const CGFloat TGMaterialMusicPlayerBarCoverInset = 12.0f;
static const CGFloat TGMaterialMusicPlayerBarTextInset = 60.0f;
static const CGFloat TGMaterialMusicPlayerBarButtonSize = 40.0f;
static const CGFloat TGMaterialMusicPlayerBarTrailingInset = 6.0f;
static const CGFloat TGMaterialMusicPlayerBarTextTrailingGap = 4.0f;

@interface TGMaterialMusicPlayerBarView ()
{
    UIView *_cardView;
    UIView *_separatorView;
    UIButton *_openButton;
    TGMaterialPlayerCoverView *_coverView;
    UILabel *_titleLabel;
    UILabel *_performerLabel;
    TGMaterialRingPlayButton *_playButton;
    TGMaterialPlayerIconButton *_nextButton;
    TGMaterialPlayerIconButton *_closeButton;

    TGPresentation *_presentation;
    TGMusicPlayerStatus *_status;
    SMetaDisposable *_artworkDisposable;
}

@end

@implementation TGMaterialMusicPlayerBarView

+ (CGFloat)height
{
    UIEdgeInsets margins = [TGModernConversationTitlePanel currentStyleMargins];
    return TGMaterialMusicPlayerBarHeight + margins.top + margins.bottom;
}

+ (bool)handlesStatus:(TGMusicPlayerStatus *)status
{
    if (status.item == nil || status.item.isVoice || status.isVoice || status.isRoundMessage || status.item.isVideo)
        return false;
    return [TGMaterialMusicPlayerView enabled];
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _cardView = [[UIView alloc] init];
        [self addSubview:_cardView];

        _openButton = [[UIButton alloc] init];
        [_openButton addTarget:self action:@selector(openButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_openButton];

        _separatorView = [[UIView alloc] init];
        [_cardView addSubview:_separatorView];

        _coverView = [[TGMaterialPlayerCoverView alloc] initWithNoteSize:18.0f cornerRadius:10.0f];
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
        _performerLabel.userInteractionEnabled = false;
        [_cardView addSubview:_performerLabel];

        _playButton = [[TGMaterialRingPlayButton alloc] initWithRadius:15.0f strokeWidth:2.5f iconSize:16.0f amplitude:1.1f waves:10];
        [_playButton addTarget:self action:@selector(playButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_playButton];

        _nextButton = [[TGMaterialPlayerIconButton alloc] initWithGlyph:TGMaterialPlayerGlyphNext() size:22.0f stroke:false];
        [_nextButton addTarget:self action:@selector(nextButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_nextButton];

        _closeButton = [[TGMaterialPlayerIconButton alloc] initWithGlyph:TGMaterialPlayerGlyphClose() size:20.0f stroke:true];
        [_closeButton addTarget:self action:@selector(closeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_closeButton];

        _artworkDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_artworkDisposable dispose];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    TGPresentationPallete *pallete = presentation.pallete;

    bool floating = [TGPresentation floatingStyle];
    self.backgroundColor = [UIColor clearColor];
    _cardView.backgroundColor = floating ? [TGMaterialDesign floatingSurfaceColorForPallete:pallete] : pallete.barBackgroundColor;
    _cardView.layer.cornerRadius = floating ? TGMaterialMusicPlayerBarHeight / 2.0f : 0.0f;
    _separatorView.hidden = floating;
    _separatorView.backgroundColor = pallete.barSeparatorColor;
    _titleLabel.textColor = pallete.navigationTitleColor;
    _performerLabel.textColor = [pallete.navigationSubtitleColor colorWithAlphaComponent:0xbf / 255.0f];

    UIColor *iconColor = pallete.navigationSubtitleColor;
    UIColor *highlightColor = [iconColor colorWithAlphaComponent:0x19 / 255.0f];
    [_nextButton setIconColor:iconColor highlightColor:highlightColor];
    [_closeButton setIconColor:iconColor highlightColor:highlightColor];

    UIColor *accentColor = pallete.navigationButtonColor;
    [_playButton setRingColor:accentColor trackColor:[accentColor colorWithAlphaComponent:51.0f / 255.0f] iconColor:accentColor highlightColor:highlightColor];

    Class<OGMaterialRuntime> runtime = [TGMaterialBundle loadedRuntime];
    if (runtime == nil)
    {
        [_coverView setPlaceholderColor:pallete.barSeparatorColor noteColor:iconColor];
        __weak TGMaterialMusicPlayerBarView *weakSelf = self;
        [TGMaterialBundle loadInBackground:^
        {
            __strong TGMaterialMusicPlayerBarView *strongSelf = weakSelf;
            if (strongSelf != nil && [TGMaterialBundle loadedRuntime] != nil)
                [strongSelf setPresentation:strongSelf->_presentation];
        }];
        return;
    }
    NSDictionary *palette = [runtime playerPaletteWithSeed:pallete.accentColor dark:pallete.isDark];
    [_coverView setPlaceholderColor:[palette objectForKey:OGMaterialPalettePrimaryContainer] noteColor:[palette objectForKey:OGMaterialPaletteOnPrimaryContainer]];
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerStatus *previousStatus = _status;
    _status = status;
    if (status == nil)
        return;

    bool itemChanged = !TGObjectCompare(status.item.key, previousStatus.item.key);
    bool itemDownloaded = !itemChanged && status.downloadedStatus.downloaded && !previousStatus.downloadedStatus.downloaded;

    if (itemChanged)
    {
        _titleLabel.text = status.item.title.length != 0 ? status.item.title : TGLocalized(@"OnegramPlayer.UnknownTrack");
        _performerLabel.text = status.item.performer.length != 0 ? status.item.performer : TGLocalized(@"OnegramPlayer.UnknownArtist");
        [_coverView setImage:nil];
        [TGMaterialMusicPlayerView prepareForPresentation];
    }
    if (itemChanged || itemDownloaded)
        [self loadArtworkForItem:status.item];

    [_playButton setPlaying:!status.paused animated:previousStatus != nil && self.window != nil];
    [_playButton setPosition:status.offset * status.duration duration:status.duration rate:status.rate timestamp:status.timestamp];
}

- (void)loadArtworkForItem:(TGMusicPlayerItem *)item
{
    __weak TGMaterialMusicPlayerBarView *weakSelf = self;
    id<NSObject, NSCopying> itemKey = item.key;
    SSignal *artwork = [[[TGMusicPlayerItemSignals albumArtForItem:item thumbnail:true] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:nil];
    }] deliverOn:[SQueue mainQueue]];
    [_artworkDisposable setDisposable:[artwork startWithNext:^(id image)
    {
        __strong TGMaterialMusicPlayerBarView *strongSelf = weakSelf;
        if (strongSelf == nil || !TGObjectCompare(strongSelf->_status.item.key, itemKey))
            return;
        [strongSelf->_coverView setImage:[image isKindOfClass:[UIImage class]] ? image : nil];
    }]];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _cardView.frame = UIEdgeInsetsInsetRect(self.bounds, [TGModernConversationTitlePanel currentStyleMargins]);
    CGSize size = _cardView.bounds.size;
    CGFloat separatorHeight = TGScreenPixel;

    _openButton.frame = _cardView.bounds;
    _separatorView.frame = CGRectMake(0.0f, size.height - separatorHeight, size.width, separatorHeight);

    _coverView.frame = CGRectMake(TGMaterialMusicPlayerBarCoverInset, (CGFloat)floor((size.height - TGMaterialMusicPlayerBarCoverSize) / 2.0f), TGMaterialMusicPlayerBarCoverSize, TGMaterialMusicPlayerBarCoverSize);

    CGFloat buttonY = (CGFloat)floor((size.height - TGMaterialMusicPlayerBarButtonSize) / 2.0f);
    CGFloat x = size.width - TGMaterialMusicPlayerBarTrailingInset - TGMaterialMusicPlayerBarButtonSize;
    _closeButton.frame = CGRectMake(x, buttonY, TGMaterialMusicPlayerBarButtonSize, TGMaterialMusicPlayerBarButtonSize);
    x -= TGMaterialMusicPlayerBarButtonSize;
    _nextButton.frame = CGRectMake(x, buttonY, TGMaterialMusicPlayerBarButtonSize, TGMaterialMusicPlayerBarButtonSize);
    x -= TGMaterialMusicPlayerBarButtonSize;
    _playButton.frame = CGRectMake(x, buttonY, TGMaterialMusicPlayerBarButtonSize, TGMaterialMusicPlayerBarButtonSize);

    CGFloat textWidth = MAX(0.0f, x - TGMaterialMusicPlayerBarTextTrailingGap - TGMaterialMusicPlayerBarTextInset);
    CGFloat titleHeight = (CGFloat)ceil(_titleLabel.font.lineHeight);
    CGFloat performerHeight = (CGFloat)ceil(_performerLabel.font.lineHeight);
    CGFloat textHeight = titleHeight + 1.0f + performerHeight;
    CGFloat textY = (CGFloat)floor((size.height - textHeight) / 2.0f);
    _titleLabel.frame = CGRectMake(TGMaterialMusicPlayerBarTextInset, textY, textWidth, titleHeight);
    _performerLabel.frame = CGRectMake(TGMaterialMusicPlayerBarTextInset, textY + titleHeight + 1.0f, textWidth, performerHeight);
}

- (void)openButtonPressed
{
    if (_openPressed != nil)
        _openPressed();
}

- (void)closeButtonPressed
{
    if (_closePressed != nil)
        _closePressed();
}

- (void)playButtonPressed
{
    [TGTelegraphInstance.musicPlayer controlPlayPause];
}

- (void)nextButtonPressed
{
    [TGTelegraphInstance.musicPlayer controlNext];
}

@end
