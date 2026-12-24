#import "OGMusicMiniPlayer.h"
#import "OGMusicCollection.h"
#import "OGRuTracker.h"
#import "TGMusicPlayer.h"
#import "TGPresentation.h"
#import "TGGlossyMessagesStyle.h"
#import "TGTelegraph.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import <QuartzCore/QuartzCore.h>

#if ONEGRAM_MATERIAL
#import "TGMaterialMusicPlayerMiniView.h"
#endif

static const CGFloat OGMusicMiniPlayerHeight = 58;
static const CGFloat OGMusicMiniPlayerArtSide = 42;
static const CGFloat OGMusicMiniPlayerButtonWidth = 44;
static const CGFloat OGMusicMiniPlayerIconSide = 24;
static const CGFloat OGMusicMiniPlayerProgressHeight = 2;

typedef enum {
    OGMusicMiniIconPlay,
    OGMusicMiniIconPause,
    OGMusicMiniIconNext,
    OGMusicMiniIconHeart,
    OGMusicMiniIconHeartFilled
} OGMusicMiniIcon;

static UIImage *OGMusicMiniPlayerIcon(OGMusicMiniIcon kind, UIColor *color)
{
    CGFloat side = OGMusicMiniPlayerIconSide;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineCap(context, kCGLineCapRound);
    switch (kind) {
        case OGMusicMiniIconPlay:
            CGContextSetLineWidth(context, 2);
            CGContextMoveToPoint(context, 7.5f, 5);
            CGContextAddLineToPoint(context, 7.5f, 19);
            CGContextAddLineToPoint(context, 19, 12);
            CGContextClosePath(context);
            CGContextDrawPath(context, kCGPathFillStroke);
            break;
        case OGMusicMiniIconPause:
            CGContextFillRect(context, CGRectMake(6.5f, 5, 4, 14));
            CGContextFillRect(context, CGRectMake(13.5f, 5, 4, 14));
            break;
        case OGMusicMiniIconNext:
            CGContextSetLineWidth(context, 1.6f);
            CGContextMoveToPoint(context, 5, 6);
            CGContextAddLineToPoint(context, 5, 18);
            CGContextAddLineToPoint(context, 14.5f, 12);
            CGContextClosePath(context);
            CGContextDrawPath(context, kCGPathFillStroke);
            CGContextFillRect(context, CGRectMake(16, 5.5f, 2.5f, 13));
            break;
        case OGMusicMiniIconHeart:
        case OGMusicMiniIconHeartFilled:
            CGContextSetLineWidth(context, 1.8f);
            CGContextMoveToPoint(context, 12, 20);
            CGContextAddCurveToPoint(context, 5, 15.2f, 3, 12, 3, 8.8f);
            CGContextAddCurveToPoint(context, 3, 6, 5.1f, 4, 7.6f, 4);
            CGContextAddCurveToPoint(context, 9.5f, 4, 11.1f, 5.1f, 12, 6.7f);
            CGContextAddCurveToPoint(context, 12.9f, 5.1f, 14.5f, 4, 16.4f, 4);
            CGContextAddCurveToPoint(context, 18.9f, 4, 21, 6, 21, 8.8f);
            CGContextAddCurveToPoint(context, 21, 12, 19, 15.2f, 12, 20);
            CGContextClosePath(context);
            CGContextDrawPath(context, kind == OGMusicMiniIconHeartFilled ? kCGPathFillStroke : kCGPathStroke);
            break;
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static bool OGMusicMiniPlayerHandlesStatus(TGMusicPlayerStatus *status)
{
#if ONEGRAM_MATERIAL
    if ([TGMaterialMusicPlayerMiniView handlesStatus:status]) return false;
#endif
    return status.item != nil;
}

@interface OGMusicMiniPlayerBody : UIControl
@property (nonatomic, copy) void (^highlightChanged)(bool highlighted);
@end

@implementation OGMusicMiniPlayerBody

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    if (_highlightChanged) _highlightChanged(highlighted);
}

@end

@interface OGMusicMiniPlayer ()
{
    TGPresentation *_presentation;
    UIImageView *_panel;
    OGMusicMiniPlayerBody *_body;
    UIView *_separator;
    UIView *_progress;
    UIImageView *_art;
    UILabel *_title;
    UILabel *_performer;
    UIButton *_like;
    UIButton *_play;
    UIButton *_next;
    UIImage *_playIcon;
    UIImage *_pauseIcon;
    UIImage *_likeIcon;
    UIImage *_likedIcon;
    SMetaDisposable *_statusDisposable;
    SMetaDisposable *_artDisposable;
    NSString *_artworkKey;
    TGMusicPlayerStatus *_status;
    OGMusicCollectionTrack *_track;
    bool _visible;
}
@end

@implementation OGMusicMiniPlayer

+ (CGFloat)height
{
    return OGMusicMiniPlayerHeight;
}

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _presentation = presentation;
        TGPresentationPallete *colors = presentation.pallete;
        self.hidden = true;
        self.backgroundColor = colors.barBackgroundColor;
        bool glossyStyle = [TGPresentation glossyMessagesStyle];
        if (glossyStyle) {
            _panel = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle panelImage] highlightedImage:[TGGlossyMessagesStyle conversationSelectionImage]];
            _panel.userInteractionEnabled = false;
            [self addSubview:_panel];
        }
        _body = [[OGMusicMiniPlayerBody alloc] init];
        [_body addTarget:self action:@selector(bodyPressed) forControlEvents:UIControlEventTouchUpInside];
        __weak OGMusicMiniPlayer *weakPlayer = self;
        _body.highlightChanged = ^(bool highlighted) {
            [weakPlayer setBodyHighlighted:highlighted];
        };
        [self addSubview:_body];
        _separator = [[UIView alloc] init];
        _separator.backgroundColor = glossyStyle ? [TGGlossyMessagesStyle panelSeparatorColor] : colors.barSeparatorColor;
        _separator.userInteractionEnabled = false;
        [self addSubview:_separator];
        _art = [[UIImageView alloc] init];
        _art.clipsToBounds = true;
        _art.layer.cornerRadius = glossyStyle ? 0 : 4;
        _art.userInteractionEnabled = false;
        [self addSubview:_art];
        _title = [[UILabel alloc] init];
        _title.font = glossyStyle ? [UIFont boldSystemFontOfSize:15] : TGMediumSystemFontOfSize(15);
        _title.textColor = colors.textColor;
        _performer = [[UILabel alloc] init];
        _performer.font = TGSystemFontOfSize(13);
        _performer.textColor = colors.secondaryTextColor;
        for (UILabel *label in @[_title, _performer]) {
            label.backgroundColor = [UIColor clearColor];
            label.userInteractionEnabled = false;
            if (glossyStyle) label.highlightedTextColor = [UIColor whiteColor];
            [self addSubview:label];
        }
        _playIcon = OGMusicMiniPlayerIcon(OGMusicMiniIconPlay, colors.textColor);
        _pauseIcon = OGMusicMiniPlayerIcon(OGMusicMiniIconPause, colors.textColor);
        _likeIcon = OGMusicMiniPlayerIcon(OGMusicMiniIconHeart, colors.secondaryTextColor);
        _likedIcon = OGMusicMiniPlayerIcon(OGMusicMiniIconHeartFilled, colors.accentColor);
        _like = [self buttonWithImage:_likeIcon action:@selector(likePressed)];
        _play = [self buttonWithImage:_playIcon action:@selector(playPressed)];
        _next = [self buttonWithImage:OGMusicMiniPlayerIcon(OGMusicMiniIconNext, colors.textColor) action:@selector(nextPressed)];
        _progress = [[UIView alloc] init];
        _progress.backgroundColor = colors.accentColor;
        _progress.userInteractionEnabled = false;
        [self addSubview:_progress];
        _artDisposable = [[SMetaDisposable alloc] init];
        _statusDisposable = [[SMetaDisposable alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(trackArtworkLoaded:) name:OGMusicTrackArtworkLoaded object:nil];
        [self setStatus:[OGMusicCollection playingStatus]];
        __weak OGMusicMiniPlayer *weakSelf = self;
        [_statusDisposable setDisposable:[[TGTelegraphInstance.musicPlayer playingStatus] startWithNext:^(TGMusicPlayerStatus *status) {
            [weakSelf setStatus:status];
        }]];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(collectionChanged) name:OGMusicCollectionChanged object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_statusDisposable dispose];
    [_artDisposable dispose];
}

- (UIButton *)buttonWithImage:(UIImage *)image action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.showsTouchWhenHighlighted = true;
    [button setImage:image forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    return button;
}

- (bool)visible
{
    return _visible;
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerItem *previous = _status.item;
    bool downloaded = status.downloadedStatus.downloaded && !_status.downloadedStatus.downloaded;
    _status = status;
    TGMusicPlayerItem *item = status.item;
    if (!TGObjectCompare(item.key, previous.key) || item.conversationId != previous.conversationId || item.isVoice != previous.isVoice ||
        (item != previous && !TGObjectCompare(_artworkKey, [OGMusicCollection thumbnailKeyForItem:item]))) {
        if (item.isVoice) {
            _title.text = TGLocalized(@"MusicPlayer.VoiceNote");
            _performer.text = item.author.displayFirstName;
        } else {
            _title.text = item.title.length ? item.title : TGLocalized(@"OnegramPlayer.UnknownTrack");
            _performer.text = item.performer.length ? item.performer : TGLocalized(@"OnegramPlayer.UnknownArtist");
        }
        [self updateLike];
        [self loadArtOf:item];
        [self setNeedsLayout];
    } else if (downloaded && _artworkKey && ![OGMusicCollection cachedThumbnailForKey:_artworkKey]) {
        [self loadArtOf:item];
    }
    [_play setImage:status == nil || status.paused ? _playIcon : _pauseIcon forState:UIControlStateNormal];
    _next.enabled = !item.isVoice;
    [self layoutProgress];
    [self setVisible:OGMusicMiniPlayerHandlesStatus(status)];
}

- (void)displayArtwork:(UIImage *)image
{
    _art.image = image ?: TGImageNamed(@"MusicPlayerSmallAlbumArtPlaceholder");
    _art.contentMode = image ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    _art.backgroundColor = image ? nil : _presentation.pallete.sectionHeaderBackgroundColor;
}

- (void)loadArtOf:(TGMusicPlayerItem *)item
{
    [_artDisposable setDisposable:nil];
    _artworkKey = [OGMusicCollection thumbnailKeyForItem:item];
    UIImage *cached = [OGMusicCollection cachedThumbnailForKey:_artworkKey] ?: _track.track.thumbnail;
    [self displayArtwork:cached ?: _track.topic.thumbnail ?: _track.topic.cover];
    if (cached || !_artworkKey) return;
    [_artDisposable setDisposable:[[OGMusicCollection thumbnailForItem:item] startWithNext:nil]];
}

- (void)trackArtworkLoaded:(NSNotification *)notification
{
    if ([_artworkKey isEqual:notification.object]) [self displayArtwork:notification.userInfo[@"image"]];
}

- (void)updateLike
{
    _track = _status.item ? [OGMusicCollection trackForItem:_status.item] : nil;
    _like.hidden = _track == nil;
    [_like setImage:[OGMusicCollection isLiked:_track] ? _likedIcon : _likeIcon forState:UIControlStateNormal];
}

- (void)collectionChanged
{
    [self updateLike];
    [self setNeedsLayout];
}

- (void)setVisible:(bool)visible
{
    if (_visible == visible) return;
    _visible = visible;
    if (!self.superview) {
        self.hidden = !visible;
        self.alpha = visible ? 1 : 0;
        return;
    }
    if (visible) {
        self.hidden = false;
        self.alpha = 0;
    }
    [UIView animateWithDuration:0.2 animations:^{
        self.alpha = visible ? 1 : 0;
    } completion:^(__unused BOOL finished) {
        if (!self->_visible) self.hidden = true;
    }];
    if (_visibilityChanged) _visibilityChanged(visible);
}

- (void)layoutProgress
{
    CGFloat width = self.bounds.size.width;
    CGFloat fraction = _status.duration > 0 && !_status.item.isVoice ? MAX(0, MIN(1, _status.offset)) : 0;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _progress.frame = CGRectMake(0, 0, CGFloor(width * fraction), OGMusicMiniPlayerProgressHeight);
    [CATransaction commit];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _panel.frame = self.bounds;
    _body.frame = self.bounds;
    _separator.frame = CGRectMake(0, 0, size.width, TGScreenPixel);
    CGFloat contentHeight = OGMusicMiniPlayerHeight;
    _art.frame = CGRectMake(10, CGFloor((contentHeight - OGMusicMiniPlayerArtSide) / 2), OGMusicMiniPlayerArtSide, OGMusicMiniPlayerArtSide);
    CGFloat right = size.width - 4;
    for (UIButton *button in @[_next, _play, _like]) {
        if (button.hidden) continue;
        right -= OGMusicMiniPlayerButtonWidth;
        button.frame = CGRectMake(right, CGFloor((contentHeight - 44) / 2), OGMusicMiniPlayerButtonWidth, 44);
    }
    CGFloat left = CGRectGetMaxX(_art.frame) + 10;
    CGFloat width = MAX(0, right - 4 - left);
    CGFloat titleHeight = ceil(OGPlatformFontLineHeight(_title.font));
    CGFloat performerHeight = _performer.text.length ? ceil(OGPlatformFontLineHeight(_performer.font)) : 0;
    CGFloat top = CGFloor((contentHeight - titleHeight - (performerHeight ? performerHeight + 1 : 0)) / 2);
    _title.frame = CGRectMake(left, top, width, titleHeight);
    _performer.frame = CGRectMake(left, top + titleHeight + 1, width, performerHeight);
    [self layoutProgress];
}

- (void)setBodyHighlighted:(bool)highlighted
{
    if (_panel) {
        _panel.highlighted = highlighted;
        _title.highlighted = highlighted;
        _performer.highlighted = highlighted;
        return;
    }
    self.backgroundColor = highlighted ? _presentation.pallete.selectionColor : _presentation.pallete.barBackgroundColor;
}

- (void)bodyPressed
{
    if (_openPressed && _status.item) _openPressed();
}

- (void)playPressed
{
    if (_status.paused) [TGTelegraphInstance.musicPlayer controlPlay];
    else [TGTelegraphInstance.musicPlayer controlPause];
}

- (void)nextPressed
{
    [TGTelegraphInstance.musicPlayer controlNext];
}

- (void)likePressed
{
    if (_track) [OGMusicCollection setLiked:![OGMusicCollection isLiked:_track] track:_track];
}

@end
