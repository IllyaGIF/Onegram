#import "TGMaterialPlayerLyricsView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGMaterialBundle.h"
#import "TGMaterialPlayerCoverView.h"
#import "TGMusicPlayer.h"
#import "TGOnegramLyrics.h"
#import "TGTelegraph.h"

static const CGFloat TGMaterialLyricsCompactHeight = 260.0f;
static const CGFloat TGMaterialLyricsCoverRadius = 16.0f;
static const CGFloat TGMaterialLyricsSourceHeight = 16.0f;
static const CGFloat TGMaterialLyricsAnchorLimit = 108.0f;
static const CGFloat TGMaterialLyricsAnchorFraction = 0.3f;
static const CGFloat TGMaterialLyricsAnchorRow = 72.0f;
static const CGFloat TGMaterialLyricsTopFade = 32.0f;
static const CGFloat TGMaterialLyricsBottomFade = 40.0f;
static const CGFloat TGMaterialLyricsActiveScale = 1.05f;
static const CGFloat TGMaterialLyricsInactiveOpacity = 0.5f;
static const CGFloat TGMaterialLyricsUnfilledOpacity = 0.45f;
static const CGFloat TGMaterialLyricsUnlitOpacity = 0.35f;
static const CGFloat TGMaterialLyricsFillFeather = 0.2f;
static const CGFloat TGMaterialLyricsTileSide = 64.0f;
static const CGFloat TGMaterialLyricsMessageWidth = 260.0f;
static const CGFloat TGMaterialLyricsButtonHeight = 44.0f;
static const NSInteger TGMaterialLyricsDotCount = 3;
static const NSTimeInterval TGMaterialLyricsFollowDelay = 0.75;
static const NSTimeInterval TGMaterialLyricsRoleDuration = 0.35;
static const NSTimeInterval TGMaterialLyricsLastLineDuration = 4.0;
static const NSTimeInterval TGMaterialLyricsFillDrift = 0.25;

typedef enum {
    TGMaterialLyricsRoleInactive,
    TGMaterialLyricsRoleActive,
    TGMaterialLyricsRolePlain
} TGMaterialLyricsRole;

static CGFloat TGMaterialLyricsPadding(bool plain)
{
    return plain ? 6.0f : 10.0f;
}

@interface TGMaterialPlayerLyricsCell : UITableViewCell
{
    UIView *_lineView;
    UILabel *_baseLabel;
    UILabel *_fillLabel;
    CAGradientLayer *_fillMask;
    UIView *_dotsView;
    NSMutableArray *_dotLayers;
    TGMaterialLyricsRole _role;
    bool _interlude;
}

@end

@implementation TGMaterialPlayerLyricsCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil)
    {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];

        _lineView = [[UIView alloc] init];
        _lineView.layer.anchorPoint = CGPointMake(0.0f, 0.5f);
        [self.contentView addSubview:_lineView];

        _baseLabel = [self createLabel];
        _fillLabel = [self createLabel];
        _fillLabel.hidden = true;

        _fillMask = [CAGradientLayer layer];
        _fillMask.colors = @[(__bridge id)[UIColor blackColor].CGColor, (__bridge id)[UIColor blackColor].CGColor, (__bridge id)[UIColor clearColor].CGColor];
        _fillMask.locations = @[@0.0f, @(1.0f / (1.0f + TGMaterialLyricsFillFeather)), @1.0f];
        _fillMask.anchorPoint = CGPointZero;
        _fillLabel.layer.mask = _fillMask;

        _dotsView = [[UIView alloc] init];
        _dotsView.hidden = true;
        [_lineView addSubview:_dotsView];
        _dotLayers = [[NSMutableArray alloc] init];
        for (NSInteger index = 0; index < TGMaterialLyricsDotCount; index++)
        {
            CALayer *dot = [CALayer layer];
            [_dotsView.layer addSublayer:dot];
            [_dotLayers addObject:dot];
        }
    }
    return self;
}

- (UILabel *)createLabel
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    [_lineView addSubview:label];
    return label;
}

- (void)setText:(NSString *)text font:(UIFont *)font color:(UIColor *)color interlude:(bool)interlude
{
    _interlude = interlude;
    for (UILabel *label in @[_baseLabel, _fillLabel])
    {
        label.text = text;
        label.font = font;
    }
    _baseLabel.hidden = interlude;
    _dotsView.hidden = !interlude;
    [self setColor:color];
    [self setNeedsLayout];
}

- (void)setColor:(UIColor *)color
{
    _baseLabel.textColor = color;
    _fillLabel.textColor = color;
    for (CALayer *dot in _dotLayers)
        dot.backgroundColor = color.CGColor;
}

- (void)setRole:(TGMaterialLyricsRole)role animated:(bool)animated
{
    _role = role;
    bool active = role == TGMaterialLyricsRoleActive;
    _fillLabel.hidden = !active || _interlude;
    void (^apply)(void) = ^
    {
        _lineView.alpha = role == TGMaterialLyricsRoleInactive ? TGMaterialLyricsInactiveOpacity : 1.0f;
        _lineView.transform = active ? CGAffineTransformMakeScale(TGMaterialLyricsActiveScale, TGMaterialLyricsActiveScale) : CGAffineTransformIdentity;
        _baseLabel.alpha = active ? TGMaterialLyricsUnfilledOpacity : 1.0f;
    };
    if (animated)
        [UIView animateWithDuration:TGMaterialLyricsRoleDuration delay:0.0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:apply completion:nil];
    else
        apply();
    if (!active)
    {
        [_fillMask removeAnimationForKey:@"fill"];
        [_dotsView.layer removeAnimationForKey:@"breathe"];
        [self setDotProgress:0.0f remaining:0.0];
    }
}

- (void)setDotProgress:(CGFloat)progress remaining:(NSTimeInterval)remaining
{
    bool animated = remaining > 0.0 && progress < 1.0f;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    NSInteger index = 0;
    for (CALayer *dot in _dotLayers)
    {
        CGFloat lit = MAX(0.0f, MIN(1.0f, progress * TGMaterialLyricsDotCount - index));
        CGFloat opacity = TGMaterialLyricsUnlitOpacity + (1.0f - TGMaterialLyricsUnlitOpacity) * lit;
        dot.opacity = animated ? 1.0f : (float)opacity;
        [dot removeAnimationForKey:@"progress"];
        if (animated && lit < 1.0f)
        {
            CGFloat start = MAX(0.0f, ((CGFloat)index / TGMaterialLyricsDotCount - progress) / (1.0f - progress));
            CGFloat end = MIN(1.0f, ((CGFloat)(index + 1) / TGMaterialLyricsDotCount - progress) / (1.0f - progress));
            CAKeyframeAnimation *lighting = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            lighting.values = @[@(opacity), @(opacity), @1.0f, @1.0f];
            lighting.keyTimes = @[@0.0f, @(start), @(end), @1.0f];
            lighting.duration = remaining;
            lighting.removedOnCompletion = false;
            [dot addAnimation:lighting forKey:@"progress"];
        }
        index++;
    }
    [CATransaction commit];
}

- (CGFloat)fillPositionForProgress:(CGFloat)progress
{
    return (progress - 1.0f) * (1.0f + TGMaterialLyricsFillFeather) * _fillLabel.bounds.size.height;
}

- (void)setProgress:(CGFloat)progress remaining:(NSTimeInterval)remaining playing:(bool)playing
{
    [self layoutIfNeeded];
    if (_interlude)
    {
        [self setDotProgress:progress remaining:playing ? remaining : 0.0];
        if (playing && [_dotsView.layer animationForKey:@"breathe"] == nil)
        {
            CABasicAnimation *breathe = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            breathe.fromValue = @0.94f;
            breathe.toValue = @1.06f;
            breathe.duration = 0.8;
            breathe.autoreverses = true;
            breathe.repeatCount = HUGE_VALF;
            breathe.removedOnCompletion = false;
            breathe.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            [_dotsView.layer addAnimation:breathe forKey:@"breathe"];
        }
        else if (!playing)
            [_dotsView.layer removeAnimationForKey:@"breathe"];
        return;
    }

    CGFloat from = [self fillPositionForProgress:progress];
    CGFloat to = playing ? [self fillPositionForProgress:1.0f] : from;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _fillMask.position = CGPointMake(0.0f, to);
    [CATransaction commit];
    [_fillMask removeAnimationForKey:@"fill"];
    if (playing && remaining > 0.0)
    {
        CABasicAnimation *fill = [CABasicAnimation animationWithKeyPath:@"position.y"];
        fill.fromValue = @(from);
        fill.toValue = @(to);
        fill.duration = remaining;
        fill.removedOnCompletion = false;
        [_fillMask addAnimation:fill forKey:@"fill"];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat padding = TGMaterialLyricsPadding(_role == TGMaterialLyricsRolePlain);
    CGFloat height = MAX(0.0f, size.height - padding * 2.0f);
    CGFloat width = floor(size.width / TGMaterialLyricsActiveScale);
    _lineView.bounds = CGRectMake(0.0f, 0.0f, width, height);
    _lineView.center = CGPointMake(0.0f, padding + height / 2.0f);
    _baseLabel.frame = _lineView.bounds;
    _fillLabel.frame = _lineView.bounds;

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _fillMask.bounds = CGRectMake(0.0f, 0.0f, width, height * (1.0f + TGMaterialLyricsFillFeather));
    CGFloat textSize = _baseLabel.font.pointSize;
    CGFloat dotSide = textSize * 0.32f;
    CGFloat gap = dotSide * 0.55f;
    _dotsView.bounds = CGRectMake(0.0f, 0.0f, dotSide * TGMaterialLyricsDotCount + gap * (TGMaterialLyricsDotCount - 1), dotSide);
    _dotsView.center = CGPointMake(_dotsView.bounds.size.width / 2.0f, height / 2.0f);
    NSInteger index = 0;
    for (CALayer *dot in _dotLayers)
    {
        dot.frame = CGRectMake(index * (dotSide + gap), 0.0f, dotSide, dotSide);
        dot.cornerRadius = dotSide / 2.0f;
        index++;
    }
    [CATransaction commit];
}

@end

@interface TGMaterialPlayerLyricsView () <UITableViewDataSource, UITableViewDelegate>
{
    NSDictionary *_palette;

    TGMaterialPlayerCoverView *_coverView;
    UILabel *_titleLabel;
    UILabel *_performerLabel;
    UILabel *_sourceLabel;

    UIView *_linesView;
    UITableView *_tableView;
    CAGradientLayer *_edgeMask;

    UIView *_messageView;
    TGMaterialPlayerCoverView *_messageTile;
    TGActivityIndicatorView *_activityIndicator;
    UILabel *_messageTitleLabel;
    UILabel *_messageTextLabel;
    UIButton *_reloadButton;

    TGMusicPlayerStatus *_status;
    TGMusicPlayerItem *_item;
    int32_t _lookupDuration;
    TGOnegramLyricsResult *_result;
    NSUInteger _request;
    SMetaDisposable *_lyricsDisposable;

    NSInteger _currentLine;
    NSTimer *_lineTimer;
    bool _userScrolling;
    CGSize _laidOutLinesSize;

    NSTimeInterval _fillTime;
    CFTimeInterval _fillTimestamp;
    CGFloat _fillRate;
    bool _fillPlaying;
}

@end

@implementation TGMaterialPlayerLyricsView

- (instancetype)initWithFrame:(CGRect)frame palette:(NSDictionary *)palette
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _currentLine = -1;
        _lyricsDisposable = [[SMetaDisposable alloc] init];

        _coverView = [[TGMaterialPlayerCoverView alloc] initWithNoteSize:28.0f cornerRadius:TGMaterialLyricsCoverRadius];
        [self addSubview:_coverView];

        _titleLabel = [self createLabelWithFont:TGBoldSystemFontOfSize(18.0f) inView:self];
        _performerLabel = [self createLabelWithFont:TGSystemFontOfSize(14.0f) inView:self];
        _sourceLabel = [self createLabelWithFont:TGSystemFontOfSize(12.0f) inView:self];

        _linesView = [[UIView alloc] init];
        _linesView.clipsToBounds = true;
        [self addSubview:_linesView];

        _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
        _tableView.dataSource = self;
        _tableView.delegate = self;
        _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        _tableView.backgroundColor = [UIColor clearColor];
        _tableView.showsVerticalScrollIndicator = false;
        _tableView.scrollsToTop = false;
        [_linesView addSubview:_tableView];

        id visible = (__bridge id)[UIColor blackColor].CGColor;
        id hidden = (__bridge id)[UIColor clearColor].CGColor;
        _edgeMask = [CAGradientLayer layer];
        _edgeMask.colors = @[hidden, visible, visible, hidden];
        _linesView.layer.mask = _edgeMask;

        _messageView = [[UIView alloc] init];
        _messageView.hidden = true;
        [self addSubview:_messageView];

        _messageTile = [[TGMaterialPlayerCoverView alloc] initWithNoteSize:28.0f cornerRadius:22.0f];
        [_messageView addSubview:_messageTile];

        _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:[palette[@"dark"] boolValue] ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray];
        [_messageView addSubview:_activityIndicator];

        _messageTitleLabel = [self createLabelWithFont:TGBoldSystemFontOfSize(18.0f) inView:_messageView];
        _messageTextLabel = [self createLabelWithFont:TGSystemFontOfSize(14.0f) inView:_messageView];
        for (UILabel *label in @[_messageTitleLabel, _messageTextLabel])
        {
            label.numberOfLines = 0;
            label.lineBreakMode = NSLineBreakByWordWrapping;
            label.textAlignment = NSTextAlignmentCenter;
        }

        _reloadButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _reloadButton.titleLabel.font = TGBoldSystemFontOfSize(15.0f);
        _reloadButton.layer.cornerRadius = TGMaterialLyricsButtonHeight / 2.0f;
        _reloadButton.layer.borderWidth = 1.0f;
        [_reloadButton setTitle:TGLocalized(@"OnegramLyrics.Reload") forState:UIControlStateNormal];
        [_reloadButton addTarget:self action:@selector(reloadPressed) forControlEvents:UIControlEventTouchUpInside];
        [_messageView addSubview:_reloadButton];

        [self setPalette:palette];
    }
    return self;
}

- (void)dealloc
{
    [_lineTimer invalidate];
    [_lyricsDisposable dispose];
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
}

- (UILabel *)createLabelWithFont:(UIFont *)font inView:(UIView *)view
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [view addSubview:label];
    return label;
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window == nil)
    {
        [_lineTimer invalidate];
        _lineTimer = nil;
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(resumeFollowing) object:nil];
    }
    else
        [self updateLine];
}

- (void)setPalette:(NSDictionary *)palette
{
    _palette = palette;
    UIColor *textColor = palette[OGMaterialPaletteOnSurface];
    UIColor *secondaryColor = palette[OGMaterialPaletteOnSurfaceVariant];
    _titleLabel.textColor = textColor;
    _performerLabel.textColor = secondaryColor;
    _sourceLabel.textColor = secondaryColor;
    _messageTitleLabel.textColor = textColor;
    _messageTextLabel.textColor = secondaryColor;
    [_coverView setPlaceholderColor:palette[OGMaterialPalettePrimaryContainer] noteColor:palette[OGMaterialPaletteOnPrimaryContainer]];
    [_messageTile setPlaceholderColor:palette[OGMaterialPaletteSecondaryContainer] noteColor:palette[OGMaterialPaletteOnSecondaryContainer]];
    [_reloadButton setTitleColor:palette[OGMaterialPalettePrimary] forState:UIControlStateNormal];
    _reloadButton.layer.borderColor = ((UIColor *)palette[OGMaterialPaletteOutlineVariant]).CGColor;
    if ([_activityIndicator respondsToSelector:@selector(setColor:)])
        _activityIndicator.color = palette[OGMaterialPalettePrimary];

    for (TGMaterialPlayerLyricsCell *cell in _tableView.visibleCells)
        [cell setColor:textColor];
}

- (void)setCoverImage:(UIImage *)image
{
    [_coverView setImage:image];
}

- (bool)compact
{
    return self.bounds.size.height < TGMaterialLyricsCompactHeight;
}

- (UIFont *)lineFont
{
    if (!_result.synced)
        return TGBoldSystemFontOfSize([self compact] ? 17.0f : 20.0f);
    return TGBoldSystemFontOfSize([self compact] ? 22.0f : 28.0f);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    bool compact = [self compact];
    CGFloat coverSide = compact ? 44.0f : 56.0f;
    CGFloat coverTop = compact ? 4.0f : 12.0f;
    CGFloat linesGap = compact ? 8.0f : 16.0f;

    _coverView.frame = CGRectMake(0.0f, coverTop, coverSide, coverSide);
    CGFloat textLeft = coverSide + 14.0f;
    CGFloat textWidth = MAX(0.0f, size.width - textLeft);
    CGFloat titleHeight = ceil(OGPlatformFontLineHeight(_titleLabel.font));
    CGFloat performerHeight = ceil(OGPlatformFontLineHeight(_performerLabel.font));
    CGFloat textTop = coverTop + floor((coverSide - titleHeight - 2.0f - performerHeight) / 2.0f);
    _titleLabel.frame = CGRectMake(textLeft, textTop, textWidth, titleHeight);
    _performerLabel.frame = CGRectMake(textLeft, textTop + titleHeight + 2.0f, textWidth, performerHeight);

    CGFloat linesTop = coverTop + coverSide + linesGap;
    CGFloat linesBottom = compact ? size.height : size.height - TGMaterialLyricsSourceHeight - 8.0f;
    _sourceLabel.hidden = compact;
    _sourceLabel.frame = CGRectMake(0.0f, size.height - TGMaterialLyricsSourceHeight, size.width, TGMaterialLyricsSourceHeight);
    CGRect linesFrame = CGRectMake(0.0f, linesTop, size.width, MAX(0.0f, linesBottom - linesTop));
    _linesView.frame = linesFrame;

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    CGFloat maskHeight = MAX(linesFrame.size.height, TGMaterialLyricsTopFade + TGMaterialLyricsBottomFade);
    _edgeMask.frame = CGRectMake(0.0f, 0.0f, linesFrame.size.width, linesFrame.size.height);
    _edgeMask.locations = @[@0.0f, @(TGMaterialLyricsTopFade / maskHeight), @(1.0f - TGMaterialLyricsBottomFade / maskHeight), @1.0f];
    [CATransaction commit];

    if (!CGSizeEqualToSize(_laidOutLinesSize, linesFrame.size))
    {
        _laidOutLinesSize = linesFrame.size;
        _tableView.frame = _linesView.bounds;
        [self reloadLines];
    }
    [self layoutMessageInFrame:linesFrame];
}

- (void)layoutMessageInFrame:(CGRect)frame
{
    _messageView.frame = frame;
    CGFloat width = MIN(TGMaterialLyricsMessageWidth, frame.size.width - 32.0f);
    CGSize limit = CGSizeMake(width, CGFLOAT_MAX);
    bool loading = _activityIndicator.isAnimating;
    CGFloat titleHeight = _messageTitleLabel.text.length != 0 ? ceil([_messageTitleLabel.text sizeWithFont:_messageTitleLabel.font constrainedToSize:limit lineBreakMode:NSLineBreakByWordWrapping].height) : 0.0f;
    CGFloat textHeight = _messageTextLabel.text.length != 0 ? ceil([_messageTextLabel.text sizeWithFont:_messageTextLabel.font constrainedToSize:limit lineBreakMode:NSLineBreakByWordWrapping].height) : 0.0f;
    CGFloat contentHeight = (titleHeight > 0.0f ? titleHeight : 0.0f) + (textHeight > 0.0f ? 12.0f + textHeight : 0.0f) + (_reloadButton.hidden ? 0.0f : 16.0f + TGMaterialLyricsButtonHeight);
    CGFloat markSide = loading ? 48.0f : TGMaterialLyricsTileSide;
    bool markShown = loading || contentHeight + markSide + 12.0f <= frame.size.height;
    _messageTile.hidden = loading || !markShown;
    if (markShown)
        contentHeight += markSide + (titleHeight > 0.0f ? 12.0f : 0.0f);

    CGFloat centerX = frame.size.width / 2.0f;
    CGFloat y = MAX(0.0f, floor((frame.size.height - contentHeight) / 2.0f));
    if (markShown)
    {
        _messageTile.frame = CGRectMake(floor(centerX - TGMaterialLyricsTileSide / 2.0f), y, TGMaterialLyricsTileSide, TGMaterialLyricsTileSide);
        _activityIndicator.center = CGPointMake(floor(centerX), floor(y + markSide / 2.0f));
        y += markSide + (titleHeight > 0.0f ? 12.0f : 0.0f);
    }
    CGFloat textLeft = floor(centerX - width / 2.0f);
    _messageTitleLabel.frame = CGRectMake(textLeft, y, width, titleHeight);
    y += titleHeight;
    if (textHeight > 0.0f)
    {
        y += 12.0f;
        _messageTextLabel.frame = CGRectMake(textLeft, y, width, textHeight);
        y += textHeight;
    }
    CGFloat buttonWidth = ceil([[_reloadButton titleForState:UIControlStateNormal] sizeWithFont:_reloadButton.titleLabel.font].width) + 40.0f;
    _reloadButton.frame = CGRectMake(floor(centerX - buttonWidth / 2.0f), y + 16.0f, buttonWidth, TGMaterialLyricsButtonHeight);
}

- (void)showMessageWithTitle:(NSString *)title text:(NSString *)text loading:(bool)loading reloadable:(bool)reloadable
{
    _linesView.hidden = true;
    _messageView.hidden = false;
    _messageTitleLabel.text = title;
    _messageTextLabel.text = text;
    _reloadButton.hidden = !reloadable;
    if (loading)
        [_activityIndicator startAnimating];
    else
        [_activityIndicator stopAnimating];
    [self setNeedsLayout];
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    _status = status;
    TGMusicPlayerItem *item = status.isVoice ? nil : status.item;
    double seconds = status.duration;
    int32_t duration = item != nil && isfinite(seconds) && seconds >= 1.0 && seconds < INT32_MAX ? (int32_t)round(seconds) : 0;
    if (!TGObjectCompare(item.key, _item.key) || (item == nil) != (_item == nil) || !TGObjectCompare(item.title, _item.title) || !TGObjectCompare(item.performer, _item.performer))
    {
        _item = item;
        _lookupDuration = duration > 0 ? duration : MAX(0, item.duration);
        _titleLabel.text = item.title.length != 0 ? item.title : TGLocalized(@"OnegramPlayer.UnknownTrack");
        _performerLabel.text = item.performer.length != 0 ? item.performer : TGLocalized(@"OnegramPlayer.UnknownArtist");
        [self loadLyrics];
    }
    else if (item != nil && duration > 0 && (_lookupDuration == 0 || abs(duration - _lookupDuration) >= 2))
    {
        _lookupDuration = duration;
        [self loadLyrics];
    }
    [self updateLine];
}

- (void)reloadPressed
{
    [TGOnegramLyrics forgetLyricsForItem:_item duration:_lookupDuration];
    [self loadLyrics];
}

- (void)loadLyrics
{
    NSUInteger request = ++_request;
    _result = nil;
    _sourceLabel.text = nil;
    [self reloadLines];
    [_lyricsDisposable setDisposable:nil];
    if (_item == nil)
    {
        [self showMessageWithTitle:nil text:TGLocalized(@"OnegramLyrics.NothingPlaying") loading:false reloadable:false];
        return;
    }

    [self showMessageWithTitle:nil text:TGLocalized(@"OnegramPlayer.LyricsSearching") loading:true reloadable:false];
    __weak TGMaterialPlayerLyricsView *weakSelf = self;
    [_lyricsDisposable setDisposable:[[[TGOnegramLyrics lyricsForItem:_item geniusOnly:false duration:_lookupDuration] deliverOn:[SQueue mainQueue]] startWithNext:^(TGOnegramLyricsResult *result)
    {
        __strong TGMaterialPlayerLyricsView *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_request == request)
            [strongSelf showResult:result];
    } error:^(id error)
    {
        __strong TGMaterialPlayerLyricsView *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_request != request)
            return;
        NSString *key = [error isKindOfClass:[NSString class]] ? error : @"OnegramLyrics.NotFound";
        [strongSelf showMessageWithTitle:TGLocalized(@"OnegramPlayer.LyricsNotFound") text:TGLocalized(key) loading:false reloadable:true];
    } completed:nil]];
}

- (void)showResult:(TGOnegramLyricsResult *)result
{
    _result = result;
    _sourceLabel.text = result.source.length != 0 ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramLyrics.Source"), result.source] : nil;
    if (result.instrumental)
    {
        [self showMessageWithTitle:TGLocalized(@"OnegramLyrics.Instrumental") text:nil loading:false reloadable:false];
        return;
    }
    [_activityIndicator stopAnimating];
    _messageView.hidden = true;
    _linesView.hidden = false;
    [self reloadLines];
}

- (void)reloadLines
{
    _currentLine = -1;
    _userScrolling = false;
    CGFloat height = _linesView.bounds.size.height;
    if (_result.synced)
    {
        CGFloat anchor = MIN(TGMaterialLyricsAnchorLimit, floor(height * TGMaterialLyricsAnchorFraction));
        _tableView.contentInset = UIEdgeInsetsMake(anchor, 0.0f, MAX(0.0f, height - anchor - TGMaterialLyricsAnchorRow), 0.0f);
    }
    else
        _tableView.contentInset = UIEdgeInsetsMake(8.0f, 0.0f, 24.0f, 0.0f);
    [_tableView reloadData];
    [_tableView setContentOffset:CGPointMake(0.0f, -_tableView.contentInset.top) animated:false];
    [self updateLine];
}

- (NSTimeInterval)playbackTime
{
    NSTimeInterval time = _status.offset * _status.duration;
    if (!_status.paused)
        time += MAX(0.0, CACurrentMediaTime() - _status.timestamp) * MAX(0.1f, _status.rate);
    return time;
}

- (void)updateLine
{
    [_lineTimer invalidate];
    _lineTimer = nil;
    if (self.window == nil || !_result.synced || _result.lines.count == 0)
        return;

    NSTimeInterval delay = 0.0;
    NSInteger line = [_result lineForStatus:_status nextDelay:&delay];
    if (delay > 0.0)
        _lineTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(updateLine) interval:delay repeat:false];

    bool changed = line != _currentLine;
    if (changed)
    {
        NSInteger previousLine = _currentLine;
        _currentLine = line;
        for (NSIndexPath *indexPath in _tableView.indexPathsForVisibleRows)
        {
            if (indexPath.row == previousLine || indexPath.row == line)
                [(TGMaterialPlayerLyricsCell *)[_tableView cellForRowAtIndexPath:indexPath] setRole:[self roleForLine:indexPath.row] animated:true];
        }
        if (!_userScrolling)
            [self scrollToCurrentLineAnimated:previousLine >= 0];
    }
    [self updateFillForced:changed];
}

- (TGMaterialLyricsRole)roleForLine:(NSInteger)line
{
    if (!_result.synced)
        return TGMaterialLyricsRolePlain;
    return line == _currentLine ? TGMaterialLyricsRoleActive : TGMaterialLyricsRoleInactive;
}

- (void)updateFillForced:(bool)forced
{
    if (_currentLine < 0 || _currentLine >= (NSInteger)_result.lines.count)
        return;
    TGMaterialPlayerLyricsCell *cell = (TGMaterialPlayerLyricsCell *)[_tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:_currentLine inSection:0]];
    if (cell == nil)
        return;

    NSTimeInterval time = [self playbackTime];
    CGFloat rate = MAX(0.1f, _status.rate);
    bool playing = !_status.paused;
    CFTimeInterval now = CACurrentMediaTime();
    NSTimeInterval expected = _fillTime + (_fillPlaying ? (now - _fillTimestamp) * _fillRate : 0.0);
    bool steady = playing == _fillPlaying && fabs(rate - _fillRate) < FLT_EPSILON && fabs(expected - time) < TGMaterialLyricsFillDrift;
    if (!forced && steady)
        return;
    _fillTime = time;
    _fillTimestamp = now;
    _fillRate = rate;
    _fillPlaying = playing;

    NSTimeInterval start = ((TGOnegramLyricsLine *)_result.lines[(NSUInteger)_currentLine]).time;
    NSUInteger following = (NSUInteger)_currentLine + 1;
    NSTimeInterval end = following < _result.lines.count ? ((TGOnegramLyricsLine *)_result.lines[following]).time : start + TGMaterialLyricsLastLineDuration;
    CGFloat progress = end > start ? (CGFloat)MAX(0.0, MIN(1.0, (time - start) / (end - start))) : 1.0f;
    [cell setProgress:progress remaining:MAX(0.0, end - time) / rate playing:playing];
}

- (void)scrollToCurrentLineAnimated:(bool)animated
{
    NSInteger line = MAX(0, _currentLine);
    if (!_result.synced || line >= (NSInteger)_result.lines.count)
        return;
    CGRect rowRect = [_tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:line inSection:0]];
    CGFloat minimum = -_tableView.contentInset.top;
    CGFloat maximum = MAX(minimum, _tableView.contentSize.height + _tableView.contentInset.bottom - _tableView.bounds.size.height);
    CGFloat offset = MAX(minimum, MIN(maximum, rowRect.origin.y - _tableView.contentInset.top));
    [_tableView setContentOffset:CGPointMake(0.0f, offset) animated:animated];
}

- (void)resumeFollowing
{
    _userScrolling = false;
    [self scrollToCurrentLineAnimated:true];
}

- (void)scheduleFollowing
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(resumeFollowing) object:nil];
    if (_result.synced)
        [self performSelector:@selector(resumeFollowing) withObject:nil afterDelay:TGMaterialLyricsFollowDelay inModes:@[NSRunLoopCommonModes]];
}

- (NSString *)textAtLine:(NSInteger)line
{
    NSString *text = ((TGOnegramLyricsLine *)_result.lines[(NSUInteger)line]).text;
    return text.length != 0 ? text : @" ";
}

- (bool)interludeAtLine:(NSInteger)line
{
    return _result.synced && ((TGOnegramLyricsLine *)_result.lines[(NSUInteger)line]).text.length == 0;
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return (NSInteger)_result.lines.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UIFont *font = [self lineFont];
    CGFloat padding = TGMaterialLyricsPadding(!_result.synced) * 2.0f;
    if ([self interludeAtLine:indexPath.row])
        return ceil(font.pointSize * 0.9f) + padding;
    CGFloat width = floor(tableView.bounds.size.width / TGMaterialLyricsActiveScale);
    CGSize size = [[self textAtLine:indexPath.row] sizeWithFont:font constrainedToSize:CGSizeMake(width, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    return ceil(size.height) + padding;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    TGMaterialPlayerLyricsCell *cell = (TGMaterialPlayerLyricsCell *)[tableView dequeueReusableCellWithIdentifier:@"line"];
    if (cell == nil)
        cell = [[TGMaterialPlayerLyricsCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"line"];
    [cell setText:[self textAtLine:indexPath.row] font:[self lineFont] color:_palette[OGMaterialPaletteOnSurface] interlude:[self interludeAtLine:indexPath.row]];
    [cell setRole:[self roleForLine:indexPath.row] animated:false];
    return cell;
}

- (void)tableView:(UITableView *)__unused tableView willDisplayCell:(UITableViewCell *)__unused cell forRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.row != _currentLine)
        return;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [self updateFillForced:true];
    });
}

- (void)tableView:(UITableView *)__unused tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (!_result.synced || _item == nil || indexPath.row >= (NSInteger)_result.lines.count)
        return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(resumeFollowing) object:nil];
    _userScrolling = false;
    TGOnegramLyricsLine *line = _result.lines[(NSUInteger)indexPath.row];
    [TGTelegraphInstance.musicPlayer controlSeekToSeconds:line.time forItem:_item];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)__unused scrollView
{
    _userScrolling = true;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(resumeFollowing) object:nil];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)__unused scrollView willDecelerate:(BOOL)decelerate
{
    if (!decelerate)
        [self scheduleFollowing];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)__unused scrollView
{
    [self scheduleFollowing];
}

@end
