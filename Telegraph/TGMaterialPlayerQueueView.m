#import "TGMaterialPlayerQueueView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "OGMusicCollection.h"
#import "TGMaterialBundle.h"
#import "TGMaterialPlayerCoverView.h"
#import "TGMaterialPlayerGlyphs.h"
#import "TGMaterialPlayerIconButton.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerController.h"
#import "TGTelegraph.h"

static const CGFloat TGMaterialQueueHeightFraction = 0.78f;
static const CGFloat TGMaterialQueueCompactHeight = 400.0f;
static const CGFloat TGMaterialQueueCompactHeightFraction = 0.92f;
static const CGFloat TGMaterialQueueMaximumWidth = 600.0f;
static const CGFloat TGMaterialQueueCornerRadius = 28.0f;
static const CGFloat TGMaterialQueueHandleTop = 18.0f;
static const CGFloat TGMaterialQueueHeaderTop = 34.0f;
static const CGFloat TGMaterialQueueHeaderHeight = 56.0f;
static const CGFloat TGMaterialQueueHeaderPadding = 24.0f;
static const CGFloat TGMaterialQueueListTop = 142.0f;
static const CGFloat TGMaterialQueueListPadding = 12.0f;
static const CGFloat TGMaterialQueueRowHeight = 72.0f;
static const CGFloat TGMaterialQueueChipHeight = 40.0f;
static const CGFloat TGMaterialQueueChipIcon = 18.0f;
static const CGFloat TGMaterialQueueChipLeading = 12.0f;
static const CGFloat TGMaterialQueueChipIconGap = 8.0f;
static const CGFloat TGMaterialQueueChipTrailing = 16.0f;
static const CGFloat TGMaterialQueueChipSpacing = 8.0f;
static const CGFloat TGMaterialQueueChipsTop = 92.0f;
static const CGFloat TGMaterialQueueSearchSide = 48.0f;
static const CGFloat TGMaterialQueueSearchIcon = 24.0f;
static const CGFloat TGMaterialQueueHandleSide = 22.0f;
static const CGFloat TGMaterialQueueHandleTouchWidth = 48.0f;
static const CGFloat TGMaterialQueueDimAlpha = 51.0f / 255.0f;
static const CGFloat TGMaterialQueueDismissVelocity = 800.0f;
static const CGFloat TGMaterialQueueScrollEdge = 56.0f;
static const CGFloat TGMaterialQueueScrollSpeed = 420.0f;
static const NSTimeInterval TGMaterialQueuePresentDuration = 0.35;
static const NSTimeInterval TGMaterialQueueDismissDuration = 0.25;
static const NSInteger TGMaterialEqualizerBarCount = 3;

static CAShapeLayer *TGMaterialQueueGlyphLayer(NSString *glyph, CGFloat size)
{
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.path = TGMaterialPlayerGlyphPath(glyph, size);
    layer.bounds = CGRectMake(0.0f, 0.0f, size, size);
    layer.fillColor = [UIColor clearColor].CGColor;
    layer.lineWidth = 2.0f * size / 24.0f;
    layer.lineCap = kCALineCapRound;
    layer.lineJoin = kCALineJoinRound;
    return layer;
}

typedef enum {
    TGMaterialQueueModeShuffle = 0,
    TGMaterialQueueModeReverse = 1,
    TGMaterialQueueModeRepeatList = 2,
    TGMaterialQueueModeRepeatTrack = 3,
    TGMaterialQueueModePlayOnce = 4
} TGMaterialQueueMode;

@interface TGMaterialPlayerQueueChip : UIButton
{
    CAShapeLayer *_glyphLayer;
}

@property (nonatomic, assign) TGMaterialQueueMode mode;

@end

@implementation TGMaterialPlayerQueueChip

- (void)setGlyph:(NSString *)glyph title:(NSString *)title
{
    self.titleLabel.font = TGBoldSystemFontOfSize(14.0f);
    self.titleEdgeInsets = UIEdgeInsetsMake(0.0f, TGMaterialQueueChipLeading + TGMaterialQueueChipIcon + TGMaterialQueueChipIconGap, 0.0f, TGMaterialQueueChipTrailing);
    self.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [self setTitle:title forState:UIControlStateNormal];
    _glyphLayer = TGMaterialQueueGlyphLayer(glyph, TGMaterialQueueChipIcon);
    _glyphLayer.position = CGPointMake(TGMaterialQueueChipLeading + TGMaterialQueueChipIcon / 2.0f, TGMaterialQueueChipHeight / 2.0f);
    [self.layer addSublayer:_glyphLayer];
}

- (CGFloat)preferredWidth
{
    return TGMaterialQueueChipLeading + TGMaterialQueueChipIcon + TGMaterialQueueChipIconGap + ceil([[self titleForState:UIControlStateNormal] sizeWithFont:self.titleLabel.font].width) + TGMaterialQueueChipTrailing;
}

- (void)setPalette:(NSDictionary *)palette on:(bool)on
{
    UIColor *color = palette[on ? OGMaterialPaletteOnSecondaryContainer : OGMaterialPaletteOnSurfaceVariant];
    self.selected = on;
    self.backgroundColor = on ? palette[OGMaterialPaletteSecondaryContainer] : [UIColor clearColor];
    self.layer.cornerRadius = on ? 12.0f : 20.0f;
    self.layer.borderWidth = on ? 0.0f : 1.0f;
    self.layer.borderColor = ((UIColor *)palette[OGMaterialPaletteOutlineVariant]).CGColor;
    [self setTitleColor:color forState:UIControlStateNormal];
    [self setTitleColor:color forState:UIControlStateSelected];
    _glyphLayer.strokeColor = color.CGColor;
}

@end

@interface TGMaterialPlayerQueueChipsView : UIScrollView

@end

@implementation TGMaterialPlayerQueueChipsView

- (BOOL)touchesShouldCancelInContentView:(UIView *)__unused view
{
    return true;
}

@end

@interface TGMaterialPlayerEqualizerView : UIView
{
    NSMutableArray *_barLayers;
}

@end

@implementation TGMaterialPlayerEqualizerView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        _barLayers = [[NSMutableArray alloc] init];
        CGFloat left = floor((frame.size.width - 18.0f) / 2.0f);
        for (NSInteger index = 0; index < TGMaterialEqualizerBarCount; index++)
        {
            CALayer *bar = [CALayer layer];
            bar.anchorPoint = CGPointMake(0.0f, 1.0f);
            bar.cornerRadius = 2.0f;
            bar.position = CGPointMake(left + index * 7.0f, frame.size.height);
            bar.bounds = CGRectMake(0.0f, 0.0f, 4.0f, [self restingHeightAtIndex:index]);
            [self.layer addSublayer:bar];
            [_barLayers addObject:bar];
        }
    }
    return self;
}

- (CGFloat)restingHeightAtIndex:(NSInteger)index
{
    return index == 0 ? 6.0f : (index == 1 ? 11.0f : 8.0f);
}

- (void)setColor:(UIColor *)color
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (CALayer *bar in _barLayers)
        bar.backgroundColor = color.CGColor;
    [CATransaction commit];
}

- (void)setPlaying:(bool)playing
{
    NSInteger index = 0;
    for (CALayer *bar in _barLayers)
    {
        if (!playing)
            [bar removeAnimationForKey:@"level"];
        else if ([bar animationForKey:@"level"] == nil)
        {
            NSMutableArray *heights = [[NSMutableArray alloc] init];
            for (NSInteger step = 0; step <= 12; step++)
                [heights addObject:@(5.0 + fabs(sin(step * M_PI / 12.0 + index * 2.1)) * 13.0)];
            CAKeyframeAnimation *level = [CAKeyframeAnimation animationWithKeyPath:@"bounds.size.height"];
            level.values = heights;
            level.duration = M_PI / 9.6;
            level.repeatCount = HUGE_VALF;
            level.removedOnCompletion = false;
            [bar addAnimation:level forKey:@"level"];
        }
        index++;
    }
}

@end

@interface TGMaterialPlayerQueueCell : UITableViewCell
{
    UIView *_rowView;
    TGMaterialPlayerCoverView *_coverView;
    UILabel *_titleLabel;
    UILabel *_performerLabel;
    UILabel *_durationLabel;
    TGMaterialPlayerEqualizerView *_equalizerView;
    CAShapeLayer *_handleLayer;
    SMetaDisposable *_artworkDisposable;
    TGMusicPlayerItem *_item;
}

@end

@implementation TGMaterialPlayerQueueCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil)
    {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        _artworkDisposable = [[SMetaDisposable alloc] init];

        _rowView = [[UIView alloc] init];
        _rowView.layer.cornerRadius = 20.0f;
        [self.contentView addSubview:_rowView];

        _coverView = [[TGMaterialPlayerCoverView alloc] initWithNoteSize:22.0f cornerRadius:14.0f];
        [_rowView addSubview:_coverView];

        _titleLabel = [self createLabelWithFont:TGBoldSystemFontOfSize(16.0f)];
        _performerLabel = [self createLabelWithFont:TGSystemFontOfSize(14.0f)];
        _durationLabel = [self createLabelWithFont:TGSystemFontOfSize(13.0f)];

        _equalizerView = [[TGMaterialPlayerEqualizerView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 22.0f, 20.0f)];
        [_rowView addSubview:_equalizerView];

        _handleLayer = TGMaterialQueueGlyphLayer(TGMaterialPlayerGlyphDrag(), TGMaterialQueueHandleSide);
        [_rowView.layer addSublayer:_handleLayer];
    }
    return self;
}

- (void)dealloc
{
    [_artworkDisposable dispose];
}

- (UILabel *)createLabelWithFont:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [_rowView addSubview:label];
    return label;
}

- (void)setItem:(TGMusicPlayerItem *)item queuePosition:(NSUInteger)queuePosition
{
    NSString *performer = item.performer.length != 0 ? item.performer : TGLocalized(@"OnegramPlayer.UnknownArtist");
    NSString *queueLabel = [TGMusicPlayerController queueLabelForPosition:queuePosition];
    _titleLabel.text = item.title.length != 0 ? item.title : TGLocalized(@"OnegramPlayer.UnknownTrack");
    _performerLabel.text = queueLabel != nil ? [[NSString alloc] initWithFormat:@"%@ · %@", queueLabel, performer] : performer;
    int32_t duration = item.duration;
    if (duration >= 60 * 60)
        _durationLabel.text = [[NSString alloc] initWithFormat:@"%d:%02d:%02d", duration / 3600, duration / 60 % 60, duration % 60];
    else
        _durationLabel.text = duration > 0 ? [[NSString alloc] initWithFormat:@"%d:%02d", duration / 60, duration % 60] : nil;
    [self setNeedsLayout];

    if (_item != nil && TGObjectCompare(_item.key, item.key))
        return;
    _item = item;
    UIImage *cached = [OGMusicCollection cachedThumbnailForKey:[OGMusicCollection thumbnailKeyForItem:item]];
    [_coverView setImage:cached];
    [_artworkDisposable setDisposable:nil];
    if (cached != nil)
        return;
    __weak TGMaterialPlayerQueueCell *weakSelf = self;
    [_artworkDisposable setDisposable:[[[OGMusicCollection thumbnailForItem:item] deliverOn:[SQueue mainQueue]] startWithNext:^(id image)
    {
        __strong TGMaterialPlayerQueueCell *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_item == item && [image isKindOfClass:[UIImage class]])
            [strongSelf->_coverView setImage:image];
    }]];
}

- (void)setPalette:(NSDictionary *)palette current:(bool)current playing:(bool)playing dragging:(bool)dragging handleVisible:(bool)handleVisible
{
    UIColor *textColor = palette[current ? OGMaterialPaletteOnSecondaryContainer : OGMaterialPaletteOnSurface];
    UIColor *secondaryColor = palette[OGMaterialPaletteOnSurfaceVariant];
    _rowView.backgroundColor = current ? palette[OGMaterialPaletteSecondaryContainer] : (dragging ? palette[OGMaterialPaletteSurfaceHigh] : [UIColor clearColor]);
    _rowView.layer.shadowOpacity = dragging ? 0.3f : 0.0f;
    _rowView.layer.shadowRadius = 4.0f;
    _rowView.layer.shadowOffset = CGSizeMake(0.0f, 2.0f);
    _titleLabel.textColor = textColor;
    _performerLabel.textColor = current ? textColor : secondaryColor;
    _durationLabel.textColor = secondaryColor;
    _durationLabel.hidden = current;
    _equalizerView.hidden = !current;
    [_equalizerView setColor:palette[OGMaterialPalettePrimary]];
    [_equalizerView setPlaying:current && playing];
    [_coverView setPlaceholderColor:palette[OGMaterialPalettePrimaryContainer] noteColor:palette[OGMaterialPaletteOnPrimaryContainer]];
    _handleLayer.strokeColor = secondaryColor.CGColor;
    _handleLayer.hidden = !handleVisible;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGRect rowFrame = CGRectMake(TGMaterialQueueListPadding, 0.0f, MAX(0.0f, size.width - TGMaterialQueueListPadding * 2.0f), size.height);
    _rowView.frame = rowFrame;
    _coverView.frame = CGRectMake(10.0f, floor((size.height - 52.0f) / 2.0f), 52.0f, 52.0f);

    CGFloat right = rowFrame.size.width - 14.0f;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _handleLayer.position = CGPointMake(right - TGMaterialQueueHandleSide / 2.0f, size.height / 2.0f);
    [CATransaction commit];
    CGFloat trailing = right - 36.0f;
    CGFloat durationWidth = ceil([_durationLabel.text sizeWithFont:_durationLabel.font].width);
    CGFloat durationHeight = ceil(OGPlatformFontLineHeight(_durationLabel.font));
    _durationLabel.frame = CGRectMake(trailing - durationWidth, floor((size.height - durationHeight) / 2.0f), durationWidth, durationHeight);
    _equalizerView.frame = CGRectMake(trailing - 22.0f, floor((size.height - 20.0f) / 2.0f), 22.0f, 20.0f);

    CGFloat textLeft = 76.0f;
    CGFloat textWidth = MAX(0.0f, right - 88.0f - textLeft);
    CGFloat titleHeight = ceil(OGPlatformFontLineHeight(_titleLabel.font));
    CGFloat performerHeight = ceil(OGPlatformFontLineHeight(_performerLabel.font));
    CGFloat textTop = floor((size.height - titleHeight - 2.0f - performerHeight) / 2.0f);
    _titleLabel.frame = CGRectMake(textLeft, textTop, textWidth, titleHeight);
    _performerLabel.frame = CGRectMake(textLeft, textTop + titleHeight + 2.0f, textWidth, performerHeight);
}

@end

@interface TGMaterialPlayerQueueView () <UITableViewDataSource, UITableViewDelegate, UIGestureRecognizerDelegate>
{
    NSDictionary *_palette;
    TGMusicPlayerPlaylist *_playlist;
    TGMusicPlayerStatus *_status;
    NSArray *_queuedKeys;
    NSMutableArray *_items;

    UIView *_dimView;
    UIView *_panelView;
    UIView *_handleView;
    UILabel *_titleLabel;
    UILabel *_countLabel;
    TGMaterialPlayerIconButton *_searchButton;
    TGMaterialPlayerQueueChipsView *_chipsView;
    NSMutableArray *_chips;
    UITableView *_tableView;

    UIPanGestureRecognizer *_panRecognizer;
    UILongPressGestureRecognizer *_dragRecognizer;
    UILongPressGestureRecognizer *_actionRecognizer;
    SMetaDisposable *_queueDisposable;

    CGFloat _panelOffset;
    bool _presented;
    bool _dismissing;
    bool _scrolledToCurrent;
    bool _awaitingArrangement;

    TGMaterialPlayerQueueCell *_draggedCell;
    TGMusicPlayerItem *_draggedItem;
    NSUInteger _draggedFromIndex;
    CGFloat _dragOffset;
    CADisplayLink *_dragLink;
}

@end

@implementation TGMaterialPlayerQueueView

- (instancetype)initWithFrame:(CGRect)frame palette:(NSDictionary *)palette
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _items = [[NSMutableArray alloc] init];

        _dimView = [[UIView alloc] initWithFrame:self.bounds];
        _dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dimView.backgroundColor = [UIColor blackColor];
        _dimView.alpha = 0.0f;
        [_dimView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
        [self addSubview:_dimView];

        _panelView = [[UIView alloc] init];
        _panelView.layer.cornerRadius = TGMaterialQueueCornerRadius;
        [self addSubview:_panelView];

        _handleView = [[UIView alloc] init];
        _handleView.layer.cornerRadius = 2.0f;
        [_panelView addSubview:_handleView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGBoldSystemFontOfSize(22.0f);
        _titleLabel.text = TGLocalized(@"OnegramPlayer.UpNext");
        [_panelView addSubview:_titleLabel];

        _countLabel = [[UILabel alloc] init];
        _countLabel.backgroundColor = [UIColor clearColor];
        _countLabel.font = TGSystemFontOfSize(14.0f);
        [_panelView addSubview:_countLabel];

        _searchButton = [[TGMaterialPlayerIconButton alloc] initWithGlyph:TGMaterialPlayerGlyphSearch() size:TGMaterialQueueSearchIcon stroke:true];
        _searchButton.isAccessibilityElement = true;
        _searchButton.accessibilityLabel = TGLocalized(@"OnegramMusic.Menu");
        [_searchButton addTarget:self action:@selector(searchButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_searchButton];

        _chipsView = [[TGMaterialPlayerQueueChipsView alloc] init];
        _chipsView.backgroundColor = [UIColor clearColor];
        _chipsView.showsHorizontalScrollIndicator = false;
        _chipsView.showsVerticalScrollIndicator = false;
        _chipsView.scrollsToTop = false;
        [_panelView addSubview:_chipsView];

        _chips = [[NSMutableArray alloc] init];
        [self addChipWithMode:TGMaterialQueueModeShuffle glyph:TGMaterialPlayerGlyphShuffle() title:TGLocalized(@"OnegramPlayer.Shuffle")];
        [self addChipWithMode:TGMaterialQueueModeRepeatList glyph:TGMaterialPlayerGlyphRepeat() title:TGLocalized(@"OnegramPlayer.RepeatList")];
        [self addChipWithMode:TGMaterialQueueModeRepeatTrack glyph:TGMaterialPlayerGlyphRepeatOne() title:TGLocalized(@"OnegramPlayer.RepeatTrack")];
        [self addChipWithMode:TGMaterialQueueModeReverse glyph:TGMaterialPlayerGlyphReverse() title:TGLocalized(@"OnegramPlayer.ReverseOrder")];
        [self addChipWithMode:TGMaterialQueueModePlayOnce glyph:TGMaterialPlayerGlyphOnce() title:TGLocalized(@"OnegramPlayer.PlayOnce")];

        _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
        _tableView.dataSource = self;
        _tableView.delegate = self;
        _tableView.rowHeight = TGMaterialQueueRowHeight;
        _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        _tableView.backgroundColor = [UIColor clearColor];
        _tableView.showsVerticalScrollIndicator = false;
        [_panelView addSubview:_tableView];

        _panRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        _panRecognizer.delegate = self;
        [_panelView addGestureRecognizer:_panRecognizer];
        if ([_tableView respondsToSelector:@selector(panGestureRecognizer)])
        {
            [_tableView.panGestureRecognizer requireGestureRecognizerToFail:_panRecognizer];
            [_chipsView.panGestureRecognizer requireGestureRecognizerToFail:_panRecognizer];
        }

        _dragRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleDrag:)];
        _dragRecognizer.minimumPressDuration = 0.0;
        _dragRecognizer.delegate = self;
        [_tableView addGestureRecognizer:_dragRecognizer];

        _actionRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleAction:)];
        _actionRecognizer.delegate = self;
        [_tableView addGestureRecognizer:_actionRecognizer];

        [self setPalette:palette];

        __weak TGMaterialPlayerQueueView *weakSelf = self;
        _queueDisposable = [[SMetaDisposable alloc] init];
        [_queueDisposable setDisposable:[[TGTelegraphInstance.musicPlayer queuedItemKeys] startWithNext:^(NSArray *keys)
        {
            __strong TGMaterialPlayerQueueView *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_queuedKeys = keys;
            [strongSelf updateVisibleCells];
        }]];
    }
    return self;
}

- (void)dealloc
{
    [_queueDisposable dispose];
    [_dragLink invalidate];
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
}

- (void)addChipWithMode:(TGMaterialQueueMode)mode glyph:(NSString *)glyph title:(NSString *)title
{
    TGMaterialPlayerQueueChip *chip = [[TGMaterialPlayerQueueChip alloc] init];
    chip.mode = mode;
    [chip setGlyph:glyph title:title];
    [chip addTarget:self action:@selector(chipPressed:) forControlEvents:UIControlEventTouchUpInside];
    [_chipsView addSubview:chip];
    [_chips addObject:chip];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window == nil)
    {
        [_dragLink invalidate];
        _dragLink = nil;
    }
}

- (bool)shuffled
{
    return _status.orderType == TGMusicPlayerOrderTypeShuffle;
}

- (void)setPalette:(NSDictionary *)palette
{
    _palette = palette;
    _panelView.backgroundColor = palette[OGMaterialPaletteSurfaceLow];
    _handleView.backgroundColor = [(UIColor *)palette[OGMaterialPaletteOnSurfaceVariant] colorWithAlphaComponent:0.45f];
    _titleLabel.textColor = palette[OGMaterialPaletteOnSurface];
    _countLabel.textColor = palette[OGMaterialPaletteOnSurfaceVariant];
    [_searchButton setIconColor:palette[OGMaterialPaletteOnSurfaceVariant] highlightColor:[(UIColor *)palette[OGMaterialPaletteOnSurface] colorWithAlphaComponent:0x1f / 255.0f]];
    [self updateChips];
    [self updateVisibleCells];
}

- (void)setBottomInset:(CGFloat)bottomInset
{
    _bottomInset = bottomInset;
    _tableView.contentInset = UIEdgeInsetsMake(0.0f, 0.0f, 24.0f + bottomInset + TGMaterialQueueCornerRadius, 0.0f);
}

- (bool)modeEnabled:(TGMaterialQueueMode)mode
{
    if (_status == nil)
        return false;
    switch (mode)
    {
        case TGMaterialQueueModeShuffle:
            return [self shuffled];
        case TGMaterialQueueModeReverse:
            return _status.orderType == TGMusicPlayerOrderTypeNewestFirst;
        case TGMaterialQueueModeRepeatList:
            return _status.repeatType == TGMusicPlayerRepeatTypeAll;
        case TGMaterialQueueModeRepeatTrack:
            return _status.repeatType == TGMusicPlayerRepeatTypeOne;
        case TGMaterialQueueModePlayOnce:
            return _status.repeatType == TGMusicPlayerRepeatTypeOnce;
    }
    return false;
}

- (void)updateChips
{
    for (TGMaterialPlayerQueueChip *chip in _chips)
        [chip setPalette:_palette on:[self modeEnabled:chip.mode]];
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerStatus *previousStatus = _status;
    _status = status;
    if (previousStatus == nil || previousStatus.orderType != status.orderType || previousStatus.repeatType != status.repeatType)
        [self updateChips];
    if (previousStatus == nil || previousStatus.orderType != status.orderType)
    {
        _awaitingArrangement = false;
        [self updateItems];
    }
    else if (!TGObjectCompare(previousStatus.item.key, status.item.key) || previousStatus.paused != status.paused)
        [self updateVisibleCells];
    [self scrollToCurrentIfNeeded];
}

- (void)setPlaylist:(TGMusicPlayerPlaylist *)playlist
{
    _playlist = playlist;
    _awaitingArrangement = false;
    [self updateItems];
    [self scrollToCurrentIfNeeded];
}

- (void)updateItems
{
    if (_draggedItem != nil || _awaitingArrangement || _playlist == nil || _status == nil)
        return;
    NSArray *items = [TGMusicPlayerController orderedItemsForPlaylist:_playlist orderType:_status.orderType];
    bool changed = items.count != _items.count;
    for (NSUInteger index = 0; !changed && index < items.count; index++)
        changed = !TGObjectCompare(((TGMusicPlayerItem *)items[index]).key, ((TGMusicPlayerItem *)_items[index]).key);
    [_items setArray:items];
    _countLabel.text = [effectiveLocalization() getPluralized:@"OnegramMusic.TrackCount" count:(int32_t)_items.count];
    if (changed)
        [_tableView reloadData];
    else
        [self updateVisibleCells];
}

- (NSUInteger)currentIndex
{
    NSUInteger index = 0;
    for (TGMusicPlayerItem *item in _items)
    {
        if (TGObjectCompare(item.key, _status.item.key))
            return index;
        index++;
    }
    return NSNotFound;
}

- (void)scrollToCurrentIfNeeded
{
    if (_scrolledToCurrent || _items.count == 0 || _tableView.bounds.size.height < FLT_EPSILON)
        return;
    NSUInteger index = [self currentIndex];
    if (index == NSNotFound)
        return;
    _scrolledToCurrent = true;
    CGFloat maximum = MAX(0.0f, _items.count * TGMaterialQueueRowHeight + _tableView.contentInset.bottom - _tableView.bounds.size.height);
    CGFloat offset = MAX(0.0f, MIN(maximum, (CGFloat)index * TGMaterialQueueRowHeight - TGMaterialQueueRowHeight));
    [_tableView setContentOffset:CGPointMake(0.0f, offset) animated:false];
}

- (void)configureCell:(TGMaterialPlayerQueueCell *)cell item:(TGMusicPlayerItem *)item dragging:(bool)dragging
{
    NSUInteger queueIndex = item.key != nil && _queuedKeys != nil ? [_queuedKeys indexOfObject:item.key] : NSNotFound;
    [cell setItem:item queuePosition:queueIndex != NSNotFound ? queueIndex + 1 : 0];
    [cell setPalette:_palette current:TGObjectCompare(item.key, _status.item.key) playing:!_status.paused dragging:dragging handleVisible:![self shuffled]];
    cell.contentView.hidden = !dragging && item == _draggedItem;
}

- (void)updateVisibleCells
{
    for (NSIndexPath *indexPath in _tableView.indexPathsForVisibleRows)
    {
        TGMaterialPlayerQueueCell *cell = (TGMaterialPlayerQueueCell *)[_tableView cellForRowAtIndexPath:indexPath];
        if (cell != nil && indexPath.row < (NSInteger)_items.count)
            [self configureCell:cell item:_items[(NSUInteger)indexPath.row] dragging:false];
    }
    if (_draggedCell != nil)
        [self configureCell:_draggedCell item:_draggedItem dragging:true];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat width = MIN(size.width, TGMaterialQueueMaximumWidth);
    CGFloat height = floor(size.height * (size.height < TGMaterialQueueCompactHeight ? TGMaterialQueueCompactHeightFraction : TGMaterialQueueHeightFraction));
    CGAffineTransform transform = _panelView.transform;
    _panelView.transform = CGAffineTransformIdentity;
    _panelView.frame = CGRectMake(floor((size.width - width) / 2.0f), size.height - height, width, height + TGMaterialQueueCornerRadius);
    _panelView.transform = transform;

    _handleView.frame = CGRectMake(floor((width - 32.0f) / 2.0f), TGMaterialQueueHandleTop, 32.0f, 4.0f);
    _searchButton.frame = CGRectMake(width - TGMaterialQueueHeaderPadding + (TGMaterialQueueSearchSide - TGMaterialQueueSearchIcon) / 2.0f - TGMaterialQueueSearchSide, TGMaterialQueueHeaderTop + (TGMaterialQueueHeaderHeight - TGMaterialQueueSearchSide) / 2.0f, TGMaterialQueueSearchSide, TGMaterialQueueSearchSide);

    CGFloat chipLeft = TGMaterialQueueHeaderPadding;
    for (TGMaterialPlayerQueueChip *chip in _chips)
    {
        CGFloat chipWidth = [chip preferredWidth];
        chip.frame = CGRectMake(chipLeft, 0.0f, chipWidth, TGMaterialQueueChipHeight);
        chipLeft += chipWidth + TGMaterialQueueChipSpacing;
    }
    _chipsView.frame = CGRectMake(0.0f, TGMaterialQueueChipsTop, width, TGMaterialQueueChipHeight);
    _chipsView.contentSize = CGSizeMake(chipLeft - TGMaterialQueueChipSpacing + TGMaterialQueueHeaderPadding, TGMaterialQueueChipHeight);

    CGFloat textWidth = MAX(0.0f, _searchButton.frame.origin.x - 12.0f - TGMaterialQueueHeaderPadding);
    CGFloat titleHeight = ceil(OGPlatformFontLineHeight(_titleLabel.font));
    CGFloat countHeight = ceil(OGPlatformFontLineHeight(_countLabel.font));
    CGFloat textTop = TGMaterialQueueHeaderTop + floor((TGMaterialQueueHeaderHeight - titleHeight - 2.0f - countHeight) / 2.0f);
    _titleLabel.frame = CGRectMake(TGMaterialQueueHeaderPadding, textTop, textWidth, titleHeight);
    _countLabel.frame = CGRectMake(TGMaterialQueueHeaderPadding, textTop + titleHeight + 2.0f, textWidth, countHeight);
    _tableView.frame = CGRectMake(0.0f, TGMaterialQueueListTop, width, height + TGMaterialQueueCornerRadius - TGMaterialQueueListTop);
    [self scrollToCurrentIfNeeded];
}

- (void)setPanelOffset:(CGFloat)offset
{
    _panelOffset = offset;
    CGFloat height = MAX(1.0f, _panelView.bounds.size.height);
    _panelView.transform = CGAffineTransformMakeTranslation(0.0f, offset);
    _dimView.alpha = TGMaterialQueueDimAlpha * MAX(0.0f, 1.0f - offset / height);
}

- (void)present
{
    if (_presented)
        return;
    _presented = true;
    [self layoutIfNeeded];
    [self setPanelOffset:_panelView.bounds.size.height];
    [UIView animateWithDuration:TGMaterialQueuePresentDuration delay:0.0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^
    {
        [self setPanelOffset:0.0f];
    } completion:nil];
}

- (void)dismiss
{
    if (_dismissing)
        return;
    _dismissing = true;
    self.userInteractionEnabled = false;
    [self finishDragging];
    if (_willDismiss != nil)
        _willDismiss();
    [UIView animateWithDuration:TGMaterialQueueDismissDuration delay:0.0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^
    {
        [self setPanelOffset:_panelView.bounds.size.height];
    } completion:^(__unused BOOL finished)
    {
        [self removeFromSuperview];
    }];
}

- (void)searchButtonPressed
{
    if (_searchPressed != nil)
        _searchPressed();
}

- (void)chipPressed:(TGMaterialPlayerQueueChip *)chip
{
    TGMusicPlayer *musicPlayer = TGTelegraphInstance.musicPlayer;
    bool enabled = [self modeEnabled:chip.mode];
    switch (chip.mode)
    {
        case TGMaterialQueueModeShuffle:
            [musicPlayer controlSetOrderType:enabled ? TGMusicPlayerOrderTypeOldestFirst : TGMusicPlayerOrderTypeShuffle];
            break;
        case TGMaterialQueueModeReverse:
            [musicPlayer controlSetOrderType:enabled ? TGMusicPlayerOrderTypeOldestFirst : TGMusicPlayerOrderTypeNewestFirst];
            break;
        case TGMaterialQueueModeRepeatList:
            [musicPlayer controlSetRepeatType:enabled ? TGMusicPlayerRepeatTypeNone : TGMusicPlayerRepeatTypeAll];
            break;
        case TGMaterialQueueModeRepeatTrack:
            [musicPlayer controlSetRepeatType:enabled ? TGMusicPlayerRepeatTypeNone : TGMusicPlayerRepeatTypeOne];
            break;
        case TGMaterialQueueModePlayOnce:
            [musicPlayer controlSetRepeatType:enabled ? TGMusicPlayerRepeatTypeNone : TGMusicPlayerRepeatTypeOnce];
            break;
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch
{
    if (gestureRecognizer == _panRecognizer)
        return ![self dragHandleContainsTouch:touch];
    if (gestureRecognizer == _dragRecognizer)
        return [self dragHandleContainsTouch:touch];
    if (gestureRecognizer == _actionRecognizer)
        return ![self dragHandleContainsTouch:touch];
    return true;
}

- (bool)dragHandleContainsTouch:(UITouch *)touch
{
    if ([self shuffled] || _items.count < 2)
        return false;
    CGPoint point = [touch locationInView:_tableView];
    return CGRectContainsPoint(_tableView.bounds, point) && point.x >= _tableView.bounds.size.width - TGMaterialQueueHandleTouchWidth && [_tableView indexPathForRowAtPoint:point] != nil;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    if (gestureRecognizer != _panRecognizer)
        return true;
    CGPoint velocity = [_panRecognizer velocityInView:self];
    if (_draggedItem != nil || velocity.y <= 0.0f || fabs(velocity.y) < fabs(velocity.x))
        return false;
    return [_panRecognizer locationInView:_panelView].y < TGMaterialQueueListTop || _tableView.contentOffset.y <= 0.0f;
}

- (void)handlePan:(UIPanGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateChanged)
        [self setPanelOffset:MAX(0.0f, [recognizer translationInView:self].y)];
    else if (recognizer.state == UIGestureRecognizerStateEnded || recognizer.state == UIGestureRecognizerStateCancelled)
    {
        bool dismiss = recognizer.state == UIGestureRecognizerStateEnded && ([recognizer velocityInView:self].y > TGMaterialQueueDismissVelocity || _panelOffset > _panelView.bounds.size.height / 3.0f);
        if (dismiss)
            [self dismiss];
        else
            [UIView animateWithDuration:TGMaterialQueueDismissDuration delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^
            {
                [self setPanelOffset:0.0f];
            } completion:nil];
    }
}

- (void)handleAction:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan || _itemLongPressed == nil)
        return;
    NSIndexPath *indexPath = [_tableView indexPathForRowAtPoint:[recognizer locationInView:_tableView]];
    if (indexPath == nil || indexPath.row >= (NSInteger)_items.count)
        return;
    TGMusicPlayerItem *item = _items[(NSUInteger)indexPath.row];
    if (!TGObjectCompare(item.key, _status.item.key))
        _itemLongPressed(item, [_queuedKeys containsObject:item.key]);
}

- (void)handleDrag:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan)
    {
        CGPoint point = [recognizer locationInView:_tableView];
        NSIndexPath *indexPath = [_tableView indexPathForRowAtPoint:point];
        if (indexPath == nil || indexPath.row >= (NSInteger)_items.count)
            return;
        CGRect rowRect = [_tableView rectForRowAtIndexPath:indexPath];
        _draggedFromIndex = (NSUInteger)indexPath.row;
        _draggedItem = _items[_draggedFromIndex];
        _dragOffset = CGRectGetMidY(rowRect) - point.y;
        _draggedCell = [[TGMaterialPlayerQueueCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        _draggedCell.userInteractionEnabled = false;
        _draggedCell.frame = [_tableView convertRect:rowRect toView:_panelView];
        [_panelView addSubview:_draggedCell];
        [self updateVisibleCells];
        _dragLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(dragFrame:)];
        [_dragLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    else if (recognizer.state == UIGestureRecognizerStateChanged)
        [self updateDragPosition];
    else if (recognizer.state == UIGestureRecognizerStateEnded || recognizer.state == UIGestureRecognizerStateCancelled || recognizer.state == UIGestureRecognizerStateFailed)
        [self finishDragging];
}

- (void)dragFrame:(CADisplayLink *)link
{
    CGFloat y = [_dragRecognizer locationInView:_panelView].y;
    CGFloat top = _tableView.frame.origin.y + TGMaterialQueueScrollEdge;
    CGFloat bottom = CGRectGetMaxY(_tableView.frame) - TGMaterialQueueCornerRadius - _bottomInset - TGMaterialQueueScrollEdge;
    CGFloat direction = y < top ? -MIN(1.0f, (top - y) / TGMaterialQueueScrollEdge) : (y > bottom ? MIN(1.0f, (y - bottom) / TGMaterialQueueScrollEdge) : 0.0f);
    if (fabs(direction) < FLT_EPSILON)
        return;
    CGFloat maximum = MAX(0.0f, _tableView.contentSize.height + _tableView.contentInset.bottom - _tableView.bounds.size.height);
    CGFloat offset = MAX(0.0f, MIN(maximum, _tableView.contentOffset.y + direction * TGMaterialQueueScrollSpeed * (CGFloat)link.duration));
    [_tableView setContentOffset:CGPointMake(0.0f, offset) animated:false];
    [self updateDragPosition];
}

- (void)updateDragPosition
{
    if (_draggedItem == nil)
        return;
    CGFloat centerY = [_dragRecognizer locationInView:_tableView].y + _dragOffset;
    _draggedCell.center = CGPointMake(_draggedCell.center.x, [_tableView convertPoint:CGPointMake(0.0f, centerY) toView:_panelView].y);
    NSUInteger from = [_items indexOfObjectIdenticalTo:_draggedItem];
    NSInteger target = (NSInteger)floor(centerY / TGMaterialQueueRowHeight);
    NSUInteger to = (NSUInteger)MAX(0, MIN((NSInteger)_items.count - 1, target));
    if (from == NSNotFound || from == to)
        return;
    [_items removeObjectAtIndex:from];
    [_items insertObject:_draggedItem atIndex:to];
    if ([_tableView respondsToSelector:@selector(moveRowAtIndexPath:toIndexPath:)])
        [_tableView moveRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)from inSection:0] toIndexPath:[NSIndexPath indexPathForRow:(NSInteger)to inSection:0]];
    else
        [_tableView reloadData];
}

- (void)finishDragging
{
    if (_dragLink == nil)
        return;
    [_dragLink invalidate];
    _dragLink = nil;
    TGMusicPlayerItem *item = _draggedItem;
    TGMaterialPlayerQueueCell *cell = _draggedCell;
    NSUInteger index = [_items indexOfObjectIdenticalTo:item];
    if (index != NSNotFound && index != _draggedFromIndex)
    {
        bool reversed = _status.orderType == TGMusicPlayerOrderTypeNewestFirst;
        TGMusicPlayerItem *beforeItem = nil;
        if (reversed)
            beforeItem = index > 0 ? _items[index - 1] : nil;
        else
            beforeItem = index + 1 < _items.count ? _items[index + 1] : nil;
        _awaitingArrangement = true;
        [TGTelegraphInstance.musicPlayer controlMoveItem:item beforeItem:beforeItem];
    }
    CGRect targetRect = index != NSNotFound ? [_tableView convertRect:[_tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)index inSection:0]] toView:_panelView] : cell.frame;
    [UIView animateWithDuration:0.2 animations:^
    {
        cell.frame = targetRect;
    } completion:^(__unused BOOL finished)
    {
        if (_draggedCell == cell)
        {
            _draggedItem = nil;
            _draggedCell = nil;
            [self updateItems];
            [self updateVisibleCells];
        }
        [cell removeFromSuperview];
    }];
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return (NSInteger)_items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    TGMaterialPlayerQueueCell *cell = (TGMaterialPlayerQueueCell *)[tableView dequeueReusableCellWithIdentifier:@"track"];
    if (cell == nil)
        cell = [[TGMaterialPlayerQueueCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"track"];
    [self configureCell:cell item:_items[(NSUInteger)indexPath.row] dragging:false];
    return cell;
}

- (void)tableView:(UITableView *)__unused tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.row >= (NSInteger)_items.count)
        return;
    TGMusicPlayerItem *item = _items[(NSUInteger)indexPath.row];
    if (TGObjectCompare(item.key, _status.item.key))
        [TGTelegraphInstance.musicPlayer controlPlayPause];
    else
        [TGTelegraphInstance.musicPlayer playMediaFromItem:item];
}

@end
