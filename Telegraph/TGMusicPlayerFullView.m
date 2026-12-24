#import "TGMusicPlayerFullView.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "TGMusicPlayerModeButton.h"
#import "TGMusicPlayerScrubbingArea.h"
#import "TGMusicPlaylistCell.h"
#import "TGScrollIndicatorView.h"

#import "TGMusicPlayerItemSignals.h"
#import "TGMusicPlayer.h"
#import "OGMediaBitrateIndicatorView.h"
#import "TGTelegraph.h"
#import <objc/message.h>
#import <QuartzCore/QuartzCore.h>

#import "TGPresentation.h"
#import "TGCurrentStyle.h"
#import "TGNightPresentationPallete.h"
#import "TGOnegramSettings.h"
#import "TGOnegramLyricsController.h"
#import "TGOnegramLyrics.h"
#import "OGMusicCollection.h"
#import "OGTorrentAlbum.h"
#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginUI.h"
#endif

UIColor *TGPlayerPluginColor(id value)
{
    if (![value isKindOfClass:[NSString class]] || [value length] != 7 || ![value hasPrefix:@"#"])
        return nil;
    unsigned int rgb = 0;
    NSScanner *scanner = [NSScanner scannerWithString:[value substringFromIndex:1]];
    if (![scanner scanHexInt:&rgb] || !scanner.isAtEnd)
        return nil;
    return [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0f green:((rgb >> 8) & 255) / 255.0f blue:(rgb & 255) / 255.0f alpha:1];
}

NSArray *TGPlayerPluginArtworkColors(UIImage *image)
{
    if (image.CGImage == NULL)
        return nil;
    unsigned char pixels[16 * 16 * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 16, 16, 8, 16 * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return nil;
    CGContextDrawImage(context, CGRectMake(0, 0, 16, 16), image.CGImage);
    CGContextRelease(context);
    NSMutableArray *colors = [[NSMutableArray alloc] init];
    for (int part = 0; part < 2; part++)
    {
        NSUInteger totals[3] = {0, 0, 0};
        NSUInteger count = 0;
        for (int y = part * 8; y < part * 8 + 8; y++)
            for (int x = 0; x < 16; x++)
            {
                unsigned char *pixel = pixels + (y * 16 + x) * 4;
                if (pixel[3] < 32)
                    continue;
                for (int channel = 0; channel < 3; channel++)
                    totals[channel] += pixel[channel];
                count++;
            }
        if (count == 0)
            return nil;
        CGFloat red = MIN(0.65f, (CGFloat)totals[0] / (255.0f * count) * 0.7f);
        CGFloat green = MIN(0.65f, (CGFloat)totals[1] / (255.0f * count) * 0.7f);
        CGFloat blue = MIN(0.65f, (CGFloat)totals[2] / (255.0f * count) * 0.7f);
        [colors addObject:[UIColor colorWithRed:red green:green blue:blue alpha:1]];
    }
    return colors;
}

NSCache *TGPlayerPluginPaletteCache(void)
{
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 64;
    });
    return cache;
}

static const CGFloat TGMusicPlayerFullMargin = 24.0f;
static const CGFloat TGMusicPlayerFullSmallCover = 56.0f;
static const CGFloat TGMusicPlayerFullPausedScale = 0.86f;
static const CGFloat TGMusicPlayerFullFlowAngle = 22.0f;
static const CGFloat TGMusicPlayerFullFlowShrink = 0.14f;
static const CGFloat TGMusicPlayerFullFlowAlpha = 0.55f;
static const CGFloat TGMusicPlayerFullFlowPeek = 14.0f;
static const CGFloat TGMusicPlayerFullSwipeVelocity = 500.0f;
static const CGFloat TGMusicPlayerFullSheetRadius = 12.0f;

static CATransform3D TGMusicPlayerFullFlowTransform(CGFloat position, CGFloat scale)
{
    CGFloat clamped = MAX(-1.0f, MIN(1.0f, position));
    CATransform3D transform = CATransform3DIdentity;
    transform.m34 = -1.0f / 500.0f;
    transform = CATransform3DRotate(transform, -clamped * TGMusicPlayerFullFlowAngle * (CGFloat)M_PI / 180.0f, 0.0f, 1.0f, 0.0f);
    CGFloat shrink = scale * (1.0f - TGMusicPlayerFullFlowShrink * (CGFloat)fabs(clamped));
    return CATransform3DScale(transform, shrink, shrink, 1.0f);
}

static UIImage *TGMusicPlayerFullLyricsIcon(UIColor *color)
{
    CGSize size = CGSizeMake(22.0f, 20.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.8f);
    CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1.0f, 1.0f, 20.0f, 14.0f) cornerRadius:4.0f].CGPath);
    CGContextStrokePath(context);
    CGContextMoveToPoint(context, 4.5f, 14.0f);
    CGContextAddLineToPoint(context, 4.5f, 19.5f);
    CGContextAddLineToPoint(context, 10.0f, 14.0f);
    CGContextClosePath(context);
    CGContextFillPath(context);
    CGContextFillRect(context, CGRectMake(6.0f, 5.0f, 10.0f, 1.8f));
    CGContextFillRect(context, CGRectMake(6.0f, 9.0f, 7.0f, 1.8f));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGMusicPlayerFullQueueIcon(UIColor *color)
{
    CGSize size = CGSizeMake(22.0f, 18.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    for (int row = 0; row < 3; row++)
    {
        CGFloat y = 2.0f + row * 6.0f;
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, y - 1.5f, 3.0f, 3.0f));
        CGContextFillRect(context, CGRectMake(6.0f, y - 1.0f, 16.0f, 2.0f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGMusicPlayerFullCircleIcon(void (^glyph)(CGContextRef context))
{
    CGSize size = CGSizeMake(30.0f, 30.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:1.0f alpha:0.18f].CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height));
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    glyph(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGMusicPlayerFullShareIcon(void)
{
    return TGMusicPlayerFullCircleIcon(^(CGContextRef context)
    {
        CGContextSetLineWidth(context, 1.6f);
        CGContextMoveToPoint(context, 15.0f, 7.5f);
        CGContextAddLineToPoint(context, 15.0f, 17.0f);
        CGContextMoveToPoint(context, 11.5f, 11.0f);
        CGContextAddLineToPoint(context, 15.0f, 7.5f);
        CGContextAddLineToPoint(context, 18.5f, 11.0f);
        CGContextMoveToPoint(context, 12.0f, 13.5f);
        CGContextAddLineToPoint(context, 9.5f, 13.5f);
        CGContextAddLineToPoint(context, 9.5f, 22.5f);
        CGContextAddLineToPoint(context, 20.5f, 22.5f);
        CGContextAddLineToPoint(context, 20.5f, 13.5f);
        CGContextAddLineToPoint(context, 18.0f, 13.5f);
        CGContextStrokePath(context);
    });
}

static UIImage *TGMusicPlayerFullLikeIcon(bool liked)
{
    return TGMusicPlayerFullCircleIcon(^(CGContextRef context)
    {
        CGContextSetLineWidth(context, 1.6f);
        CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextMoveToPoint(context, 15.0f, 21.5f);
        CGContextAddCurveToPoint(context, 10.2f, 18.3f, 8.0f, 15.9f, 8.0f, 13.1f);
        CGContextAddCurveToPoint(context, 8.0f, 10.9f, 9.6f, 9.3f, 11.6f, 9.3f);
        CGContextAddCurveToPoint(context, 13.1f, 9.3f, 14.3f, 10.2f, 15.0f, 11.4f);
        CGContextAddCurveToPoint(context, 15.7f, 10.2f, 16.9f, 9.3f, 18.4f, 9.3f);
        CGContextAddCurveToPoint(context, 20.4f, 9.3f, 22.0f, 10.9f, 22.0f, 13.1f);
        CGContextAddCurveToPoint(context, 22.0f, 15.9f, 19.8f, 18.3f, 15.0f, 21.5f);
        CGContextClosePath(context);
        CGContextDrawPath(context, liked ? kCGPathFillStroke : kCGPathStroke);
    });
}

static UIImage *TGMusicPlayerFullDownloadIcon(NSNumber *progress)
{
    return TGMusicPlayerFullCircleIcon(^(CGContextRef context)
    {
        CGContextSetLineWidth(context, 1.6f);
        if (progress)
        {
            CGContextAddArc(context, 15, 15, 8, -M_PI_2, -M_PI_2 + 2 * M_PI * progress.doubleValue, false);
            CGContextStrokePath(context);
            CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
            CGContextFillRect(context, CGRectMake(12, 12, 6, 6));
        }
        else
        {
            CGContextMoveToPoint(context, 15, 7);
            CGContextAddLineToPoint(context, 15, 18);
            CGContextMoveToPoint(context, 10.5f, 14);
            CGContextAddLineToPoint(context, 15, 18.5f);
            CGContextAddLineToPoint(context, 19.5f, 14);
            CGContextMoveToPoint(context, 9, 22);
            CGContextAddLineToPoint(context, 21, 22);
            CGContextStrokePath(context);
        }
    });
}

static UIImage *TGMusicPlayerFullSearchIcon(void)
{
    return TGMusicPlayerFullCircleIcon(^(CGContextRef context)
    {
        CGContextSetLineWidth(context, 1.8f);
        CGContextStrokeEllipseInRect(context, CGRectMake(8.5f, 8.5f, 10.0f, 10.0f));
        CGContextSetLineWidth(context, 2.2f);
        CGContextMoveToPoint(context, 17.2f, 17.2f);
        CGContextAddLineToPoint(context, 21.5f, 21.5f);
        CGContextStrokePath(context);
    });
}

static NSArray *TGMusicPlayerFullGradientColors(NSArray *colors)
{
    NSMutableArray *layers = [[NSMutableArray alloc] init];
    for (UIColor *color in colors)
        if ([color isKindOfClass:[UIColor class]])
            [layers addObject:(id)color.CGColor];
    if (layers.count == 1)
        [layers addObject:layers.firstObject];
    return layers.count == 0 ? nil : layers;
}

static UIImage *TGMusicPlayerFullDot(CGFloat side, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, side, side));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static NSArray *TGMusicPlayerFullDefaultPalette(void)
{
    return @[UIColorRGB(0x3a3a3c), UIColorRGB(0x1c1c1e)];
}

@interface TGMusicPlayerCollectionView : PSUICollectionView

@end

@interface TGMusicPlayerGradientView : UIView

@end

@implementation TGMusicPlayerGradientView

+ (Class)layerClass
{
    return [CAGradientLayer class];
}

@end

@interface TGMusicPlayerCoverView : UIView
@property (nonatomic, strong, readonly) TGImageView *artwork;
@end

@implementation TGMusicPlayerCoverView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.clipsToBounds = true;
        self.layer.cornerRadius = 10.0f;
        _artwork = [[TGImageView alloc] initWithFrame:self.bounds];
        _artwork.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.12f];
        _artwork.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_artwork];
    }
    return self;
}

@end

@interface TGMusicPlayerFullView () <PSUICollectionViewDelegate, PSUICollectionViewDataSource, UIScrollViewDelegate, UIGestureRecognizerDelegate>
{
    TGPresentation *_presentation;
    TGPresentation *_listPresentation;
    
    UIView *_dimView;
    
    UIView *_containerView;

    TGModernButton *_arrowView;
    UIView *_panelView;
    UIView *_controlsView;
    TGMusicPlayerScrubbingArea *_scrubbingArea;
    UIImageView *_scrubbingBackground;
    UIImageView *_playbackScrubbingForeground;
    UIImageView *_downloadingScrubbingForeground;
    UIImageView *_scrubbingHandle;
    
    UILabel *_titleLabel;
    UILabel *_performerLabel;
    TGModernButton *_controlBackButton;
    TGModernButton *_controlForwardButton;
    TGModernButton *_controlPlayButton;
    TGModernButton *_controlPauseButton;
    TGMusicPlayerModeButton *_controlShuffleButton;
    TGMusicPlayerModeButton *_controlRepeatButton;
    TGMusicPlayerModeButton *_queueButton;
    TGMusicPlayerModeButton *_lyricsButton;
    TGModernButton *_shareButton;
    OGCurrentGlassView *_shareGlass;
    TGModernButton *_downloadButton;
    OGCurrentGlassView *_downloadGlass;
    NSNumber *_saveProgress;
    TGModernButton *_searchButton;
    OGCurrentGlassView *_searchGlass;
    TGModernButton *_likeButton;
    OGCurrentGlassView *_likeGlass;
    OGMusicCollectionTrack *_likeTrack;
    
    UILabel *_positionLabel;
    int _positionLabelValue;
    UILabel *_durationLabel;
    int _durationLabelValue;
    OGMediaBitrateIndicatorView *_bitrateView;
    TGModernButton *_formatButton;
    
    bool _shouldBeginScrubbing;
    bool _scrubbing;
    CGPoint _scrubbingReferencePoint;
    CGFloat _scrubbingReferenceOffset;
    CGFloat _scrubbingOffset;
    
    CGFloat _playbackOffset;
    CGFloat _downloadProgress;
    
    id<SDisposable> _playerStatusDisposable;
    id<SDisposable> _playlistDisposable;
    id<SDisposable> _queueDisposable;
    NSArray *_queuedKeys;
    
    TGMusicPlayerStatus *_currentStatus;
    TGMusicPlayerPlaylist *_currentPlaylist;
    NSString *_title;
    NSString *_performer;
    TGMusicPlayerItemPosition _currentItemPosition;
    
    TGMusicPlayerCoverView *_coverView;
    UIView *_coverShadow;
    TGMusicPlayerCoverView *_previousCoverView;
    TGMusicPlayerCoverView *_nextCoverView;
    TGMusicPlayerItem *_previousItem;
    TGMusicPlayerItem *_nextItem;
    NSArray *_previousPalette;
    NSArray *_nextPalette;
    NSArray *_currentPalette;
    SMetaDisposable *_previousPaletteDisposable;
    SMetaDisposable *_nextPaletteDisposable;
    TGMusicPlayerGradientView *_swipeBackgroundView;
    NSArray *_swipeBackgroundPalette;
    UIPanGestureRecognizer *_dismissRecognizer;
    UIPanGestureRecognizer *_swipeRecognizer;
    CGFloat _swipeOffset;
    CGFloat _coverScale;
    CGFloat _flowDistance;
    TGOnegramLyricsView *_lyricsView;
    bool _lyricsShown;
    
    CGFloat _coverExpandProgress;
    
    TGMusicPlayerCollectionView *_collectionView;
    UIView *_separator;
    TGScrollIndicatorView *_scrollIndicator;
    
    bool _updateLabelsLayout;
    
    bool _presented;
    
    CGFloat _panelScrollingReferencePoint;
    
    id<LegacyComponentsContext> _context;
    CAGradientLayer *_backgroundLayer;
    UIView *_pluginLyricsContainer;
    UILabel *_pluginLyricsLabel;
    UIView *_pluginLyricsScene;
    TGOnegramLyricsResult *_pluginLyrics;
    NSTimer *_pluginLyricsTimer;
    id<SDisposable> _artworkPaletteDisposable;
    NSString *_paletteKey;
    NSUInteger _themeGeneration;
}
@end

@implementation TGMusicPlayerFullView

- (instancetype)initWithFrame:(CGRect)frame context:(id<LegacyComponentsContext>)context presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _context = context;
        _presentation = presentation;
        
        _dimView = [[UIView alloc] init];
        _dimView.alpha = 0.0f;
        _dimView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.4f];
        [self addSubview:_dimView];
        
        _listPresentation = [TGPresentation presentationWithPallete:[[TGNightPresentationPallete alloc] init] bubbleRadius:[TGOnegramSettings integerForKey:TGOnegramSettingMessagesBubbleRadius]];
        
        _containerView = [[UIView alloc] init];
        _containerView.backgroundColor = UIColorRGB(0x1c1c1e);
        _containerView.clipsToBounds = true;
        _containerView.layer.cornerRadius = TGMusicPlayerFullSheetRadius;
        _containerView.hidden = true;
        [self addSubview:_containerView];
        
        _swipeBackgroundView = [[TGMusicPlayerGradientView alloc] init];
        _swipeBackgroundView.userInteractionEnabled = false;
        _swipeBackgroundView.alpha = 0.0f;
        [_containerView insertSubview:_swipeBackgroundView atIndex:0];
        _backgroundLayer = [CAGradientLayer layer];
        [_containerView.layer insertSublayer:_backgroundLayer atIndex:0];
        [self applyPalette:TGMusicPlayerFullDefaultPalette()];
        _previousPaletteDisposable = [[SMetaDisposable alloc] init];
        _nextPaletteDisposable = [[SMetaDisposable alloc] init];
        
        PSUICollectionViewFlowLayout *collectionLayout = [[PSUICollectionViewFlowLayout alloc] init];
        collectionLayout.minimumLineSpacing = 0.0f;
        collectionLayout.minimumInteritemSpacing = 0.0f;

        _collectionView = [[TGMusicPlayerCollectionView alloc] initWithFrame:self.bounds collectionViewLayout:collectionLayout];
        if (iosMajorVersion() >= 11)
            _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _collectionView.backgroundColor = [UIColor clearColor];
        _collectionView.alpha = 0.0f;
        _collectionView.hidden = true;
        _collectionView.delegate = self;
        _collectionView.dataSource = self;
        _collectionView.scrollsToTop = false;
        _collectionView.showsVerticalScrollIndicator = false;
        _collectionView.delaysContentTouches = false;
        _collectionView.canCancelContentTouches = true;
        [_collectionView registerClass:[TGMusicPlaylistCell class] forCellWithReuseIdentifier:TGMusicPlaylistCellKind];
        [_containerView addSubview:_collectionView];
        
        _panelView = [[UIView alloc] init];
        _panelView.backgroundColor = [UIColor clearColor];
        [_containerView addSubview:_panelView];
        
        _separator = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, TGScreenPixel)];
        _separator.alpha = 0.0f;
        _separator.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.15f];
        [_panelView addSubview:_separator];
        
        _controlsView = [[UIView alloc] init];
        _controlsView.backgroundColor = [UIColor clearColor];
        [_containerView addSubview:_controlsView];
        
        CGSize grabberSize = CGSizeMake(36.0f, 5.0f);
        UIGraphicsBeginImageContextWithOptions(grabberSize, false, 0.0f);
        CGContextRef grabberContext = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(grabberContext, [UIColor colorWithWhite:1.0f alpha:0.35f].CGColor);
        CGContextAddPath(grabberContext, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, grabberSize.width, grabberSize.height) cornerRadius:grabberSize.height / 2.0f].CGPath);
        CGContextFillPath(grabberContext);
        UIImage *grabberImage = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        
        _arrowView = [[TGModernButton alloc] init];
        _arrowView.adjustsImageWhenHighlighted = false;
        [_arrowView setImage:grabberImage forState:UIControlStateNormal];
        [_arrowView addTarget:self action:@selector(arrowPressed) forControlEvents:UIControlEventTouchUpInside];
        _arrowView.frame = CGRectMake(0.0f, 0.0f, 60.0f, 20.0f);
        [_panelView addSubview:_arrowView];
        
        UIImage *trackImage = TGMusicPlayerFullDot(4.0f, [UIColor whiteColor]);
        UIEdgeInsets trackInsets = UIEdgeInsetsMake(0.0f, 2.0f, 0.0f, 2.0f);
        
        _scrubbingBackground = [[UIImageView alloc] initWithImage:[TGMusicPlayerFullDot(4.0f, [UIColor colorWithWhite:1.0f alpha:0.22f]) resizableImageWithCapInsets:trackInsets]];
        [_controlsView addSubview:_scrubbingBackground];
        
        _downloadingScrubbingForeground = [[UIImageView alloc] initWithImage:[TGMusicPlayerFullDot(4.0f, [UIColor colorWithWhite:1.0f alpha:0.4f]) resizableImageWithCapInsets:trackInsets]];
        [_controlsView addSubview:_downloadingScrubbingForeground];
        
        _playbackScrubbingForeground = [[UIImageView alloc] initWithImage:[trackImage resizableImageWithCapInsets:trackInsets]];
        [_controlsView addSubview:_playbackScrubbingForeground];
        
        _scrubbingHandle = [[UIImageView alloc] initWithImage:TGMusicPlayerFullDot(10.0f, [UIColor whiteColor])];
        [_controlsView addSubview:_scrubbingHandle];
        
        _scrubbingArea = [[TGMusicPlayerScrubbingArea alloc] init];
        __weak TGMusicPlayerFullView *weakSelf = self;
        _scrubbingArea.didBeginDragging = ^(UITouch *touch)
        {
            __strong TGMusicPlayerFullView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf beginScrubbingAtPoint:[strongSelf scrubbingLocationForTouch:touch]];
        };
        _scrubbingArea.willMove = ^(UITouch *touch)
        {
            __strong TGMusicPlayerFullView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf continueScrubbingAtPoint:[strongSelf scrubbingLocationForTouch:touch]];
        };
        _scrubbingArea.didFinishDragging = ^
        {
            __strong TGMusicPlayerFullView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf finishScrubbing];
        };
        _scrubbingArea.didCancelDragging = ^
        {
            __strong TGMusicPlayerFullView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf cancelScrubbing];
        };
        [_controlsView addSubview:_scrubbingArea];
        
        _positionLabel = [[UILabel alloc] init];
        _positionLabel.backgroundColor = [UIColor clearColor];
        _positionLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.6f];
        _positionLabel.font = TGMediumSystemFontOfSize(12.0f);
        [_controlsView addSubview:_positionLabel];
        _positionLabelValue = INT_MIN;
        
        _durationLabel = [[UILabel alloc] init];
        _durationLabel.backgroundColor = [UIColor clearColor];
        _durationLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.6f];
        _durationLabel.font = TGMediumSystemFontOfSize(12.0f);
        [_controlsView addSubview:_durationLabel];
        
        _bitrateView = [[OGMediaBitrateIndicatorView alloc] init];
        _bitrateView.font = TGMediumSystemFontOfSize(12.0f);
        _bitrateView.rateProvider = ^double
        {
            return [TGTelegraphInstance.musicPlayer currentStreamDownloadRate];
        };
        [_controlsView addSubview:_bitrateView];
        _durationLabelValue = INT_MIN;
        
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.font = TGBoldSystemFontOfSize(20.0f);
        [_panelView addSubview:_titleLabel];
        
        _performerLabel = [[UILabel alloc] init];
        _performerLabel.backgroundColor = [UIColor clearColor];
        _performerLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.65f];
        _performerLabel.font = TGSystemFontOfSize(17.0f);
        _performerLabel.userInteractionEnabled = true;
        [_performerLabel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(searchButtonPressed)]];
        [_panelView addSubview:_performerLabel];
        
        _coverShadow = [[UIView alloc] init];
        _coverShadow.backgroundColor = [UIColor blackColor];
        _coverShadow.layer.cornerRadius = 10.0f;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        _coverShadow.layer.shadowColor = [UIColor blackColor].CGColor;
        _coverShadow.layer.shadowOpacity = 0.45f;
        _coverShadow.layer.shadowRadius = 18.0f;
        _coverShadow.layer.shadowOffset = CGSizeMake(0.0f, 10.0f);
#endif
        _coverShadow.userInteractionEnabled = false;
        [_panelView addSubview:_coverShadow];
        
        _previousCoverView = [self flowCoverView];
        [_panelView insertSubview:_previousCoverView belowSubview:_coverShadow];
        _nextCoverView = [self flowCoverView];
        [_panelView insertSubview:_nextCoverView belowSubview:_coverShadow];
        
        _coverView = [[TGMusicPlayerCoverView alloc] initWithFrame:CGRectZero];
        [_panelView addSubview:_coverView];
        _coverScale = 1.0f;
        
        if (iosMajorVersion() >= 11)
            _coverView.artwork.accessibilityIgnoresInvertColors = true;
        
        [_coverView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(coverTapped)]];
        
        [_dimView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped:)]];
        
        _dismissRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        _dismissRecognizer.delegate = self;
        [_panelView addGestureRecognizer:_dismissRecognizer];
        
        _swipeRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipe:)];
        _swipeRecognizer.delegate = self;
        [_coverView addGestureRecognizer:_swipeRecognizer];
        
        _controlPlayButton = [[TGModernButton alloc] init];
        _controlPlayButton.adjustsImageWhenHighlighted = false;
        [_controlPlayButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlPlay.png"), [UIColor whiteColor]) forState:UIControlStateNormal];
        [_controlPlayButton setContentEdgeInsets:UIEdgeInsetsMake(0.0f, 5.0f, 0.0f, 0.0f)];
        [_controlPlayButton addTarget:self action:@selector(controlPlay) forControlEvents:UIControlEventTouchUpInside];
        [_controlsView addSubview:_controlPlayButton];
        
        _controlPauseButton = [[TGModernButton alloc] init];
        _controlPauseButton.adjustsImageWhenHighlighted = false;
        [_controlPauseButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlPause.png"), [UIColor whiteColor]) forState:UIControlStateNormal];
        [_controlPauseButton addTarget:self action:@selector(controlPause) forControlEvents:UIControlEventTouchUpInside];
        [_controlsView addSubview:_controlPauseButton];
        
        _controlBackButton = [[TGModernButton alloc] init];
        _controlBackButton.adjustsImageWhenHighlighted = false;
        [_controlBackButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlBack.png"), [UIColor whiteColor]) forState:UIControlStateNormal];
        [_controlBackButton addTarget:self action:@selector(controlBack) forControlEvents:UIControlEventTouchUpInside];
        [_controlsView addSubview:_controlBackButton];
        
        _controlForwardButton = [[TGModernButton alloc] init];
        _controlForwardButton.adjustsImageWhenHighlighted = false;
        [_controlForwardButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlForward.png"), [UIColor whiteColor]) forState:UIControlStateNormal];
        [_controlForwardButton addTarget:self action:@selector(controlForward) forControlEvents:UIControlEventTouchUpInside];
        [_controlsView addSubview:_controlForwardButton];
        
        _controlShuffleButton = [[TGMusicPlayerModeButton alloc] init];
        _controlShuffleButton.accentColor = [UIColor whiteColor];
        _controlShuffleButton.adjustsImageWhenHighlighted = false;
        [_controlShuffleButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlReverse.png"), [self modeColor]) forState:UIControlStateNormal];
        [_controlShuffleButton addTarget:self action:@selector(controlOrder) forControlEvents:UIControlEventTouchUpInside];
        [_controlsView addSubview:_controlShuffleButton];
        
        _controlRepeatButton = [[TGMusicPlayerModeButton alloc] init];
        _controlRepeatButton.accentColor = [UIColor whiteColor];
        _controlRepeatButton.adjustsImageWhenHighlighted = false;
        [_controlRepeatButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlRepeat.png"), [self modeColor]) forState:UIControlStateNormal];
        [_controlRepeatButton addTarget:self action:@selector(controlRepeat) forControlEvents:UIControlEventTouchUpInside];
        [_controlsView addSubview:_controlRepeatButton];
        
        _queueButton = [[TGMusicPlayerModeButton alloc] init];
        _queueButton.accentColor = [UIColor whiteColor];
        _queueButton.adjustsImageWhenHighlighted = false;
        [_queueButton setImage:TGMusicPlayerFullQueueIcon([self modeColor]) forState:UIControlStateNormal];
        [_queueButton addTarget:self action:@selector(queuePressed) forControlEvents:UIControlEventTouchUpInside];
        [_controlsView addSubview:_queueButton];
        
        _lyricsButton = [[TGMusicPlayerModeButton alloc] init];
        _lyricsButton.accentColor = [UIColor whiteColor];
        _lyricsButton.adjustsImageWhenHighlighted = false;
        [_lyricsButton setImage:TGMusicPlayerFullLyricsIcon([self modeColor]) forState:UIControlStateNormal];
        [_lyricsButton addTarget:self action:@selector(lyricsPressed) forControlEvents:UIControlEventTouchUpInside];
        [_controlsView addSubview:_lyricsButton];
        
        _lyricsView = [[TGOnegramLyricsView alloc] initWithFrame:CGRectZero darkBackground:true];
        _lyricsView.lineFont = TGBoldSystemFontOfSize(24.0f);
        _lyricsView.lineColor = [UIColor colorWithWhite:1.0f alpha:0.45f];
        _lyricsView.currentLineColor = [UIColor whiteColor];
        _lyricsView.passedLineColor = [UIColor colorWithWhite:1.0f alpha:0.3f];
        _lyricsView.statusColor = [UIColor colorWithWhite:1.0f alpha:0.6f];
        _lyricsView.horizontalInset = TGMusicPlayerFullMargin;
        _lyricsView.contentInset = UIEdgeInsetsMake(16.0f, 0.0f, 32.0f, 0.0f);
        _lyricsView.alpha = 0.0f;
        _lyricsView.hidden = true;
        [_containerView insertSubview:_lyricsView aboveSubview:_collectionView];
        
        _formatButton = [[TGModernButton alloc] init];
        _formatButton.extendedEdgeInsets = UIEdgeInsetsMake(6, 6, 6, 6);
        _formatButton.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12f];
        _formatButton.layer.cornerRadius = 16;
        _formatButton.titleLabel.font = TGMediumSystemFontOfSize(13);
        _formatButton.titleLabel.adjustsFontSizeToFitWidth = true;
        _formatButton.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);
        _formatButton.hidden = true;
        [_formatButton addTarget:self action:@selector(versionsButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_formatButton];

        _shareButton = [[TGModernButton alloc] init];
        _shareButton.adjustsImageWhenHighlighted = false;
        [_shareButton setImage:TGMusicPlayerFullShareIcon() forState:UIControlStateNormal];
        [_shareButton addTarget:self action:@selector(shareButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_shareButton];
        
        _downloadButton = [[TGModernButton alloc] init];
        _downloadButton.hidden = true;
        _downloadButton.extendedEdgeInsets = UIEdgeInsetsMake(6, 4, 6, 4);
        [_downloadButton addTarget:self action:@selector(downloadPressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_downloadButton];

        _searchButton = [[TGModernButton alloc] init];
        _searchButton.adjustsImageWhenHighlighted = false;
        [_searchButton setImage:TGMusicPlayerFullSearchIcon() forState:UIControlStateNormal];
        [_searchButton addTarget:self action:@selector(searchButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_searchButton];
        
        _likeButton = [[TGModernButton alloc] init];
        _likeButton.adjustsImageWhenHighlighted = false;
        _likeButton.hidden = true;
        [_likeButton setImage:TGMusicPlayerFullLikeIcon(false) forState:UIControlStateNormal];
        [_likeButton addTarget:self action:@selector(likeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_likeButton];
        
        if ([TGPresentation currentStyle])
        {
            _shareGlass = [[OGCurrentGlassView alloc] init];
            _shareGlass.userInteractionEnabled = false;
            [TGCurrentStyle configureGlassView:_shareGlass dark:true];
            [_panelView insertSubview:_shareGlass belowSubview:_shareButton];
            _downloadGlass = [[OGCurrentGlassView alloc] init];
            _downloadGlass.userInteractionEnabled = false;
            _downloadGlass.hidden = true;
            [TGCurrentStyle configureGlassView:_downloadGlass dark:true];
            [_panelView insertSubview:_downloadGlass belowSubview:_downloadButton];
            _searchGlass = [[OGCurrentGlassView alloc] init];
            _searchGlass.userInteractionEnabled = false;
            [TGCurrentStyle configureGlassView:_searchGlass dark:true];
            [_panelView insertSubview:_searchGlass belowSubview:_searchButton];
            _likeGlass = [[OGCurrentGlassView alloc] init];
            _likeGlass.userInteractionEnabled = false;
            [TGCurrentStyle configureGlassView:_likeGlass dark:true];
            [_panelView insertSubview:_likeGlass belowSubview:_likeButton];
        }
        
        _coverExpandProgress = 1.0f;
        
        _currentItemPosition = (TGMusicPlayerItemPosition){.index = 0, .count = -1};
        
        _playerStatusDisposable = [[TGTelegraphInstance.musicPlayer playingStatus] startWithNext:^(TGMusicPlayerStatus *status)
        {
            __strong TGMusicPlayerFullView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setStatus:status];
        }];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeDidChange:) name:@"OGSDKPlayerThemeChanged" object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateDownload) name:OGTorrentAlbumSavesChanged object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateLike) name:OGMusicCollectionChanged object:nil];
        
        _playlistDisposable = [[TGTelegraphInstance.musicPlayer playlist] startWithNext:^(TGMusicPlayerPlaylist *playlist)
        {
            __strong TGMusicPlayerFullView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setPlaylist:playlist];
        }];
        
        _queueDisposable = [[TGTelegraphInstance.musicPlayer queuedItemKeys] startWithNext:^(NSArray *keys)
        {
            __strong TGMusicPlayerFullView *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                strongSelf->_queuedKeys = keys;
                [strongSelf updateCells];
                [strongSelf updateNeighbors];
            }
        }];
        
        UILongPressGestureRecognizer *itemLongPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(itemLongPressed:)];
        [_collectionView addGestureRecognizer:itemLongPressRecognizer];
        
        _updateLabelsLayout = true;
        
        _scrollIndicator = [[TGScrollIndicatorView alloc] init];
        [_scrollIndicator setHidden:true animated:false];
        [_collectionView addSubview:_scrollIndicator];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_artworkPaletteDisposable dispose];
    [_pluginLyricsTimer invalidate];
    [_playerStatusDisposable dispose];
    [_queueDisposable dispose];
    [_playlistDisposable dispose];
    [_previousPaletteDisposable dispose];
    [_nextPaletteDisposable dispose];
}

- (NSUInteger)queuePositionForItem:(TGMusicPlayerItem *)item
{
    NSUInteger position = 0;
    for (id key in _queuedKeys)
    {
        position++;
        if ([key isEqual:item.key])
            return position;
    }
    return 0;
}

- (void)itemLongPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan || self.itemLongPressed == nil)
        return;
    NSIndexPath *indexPath = [_collectionView indexPathForItemAtPoint:[recognizer locationInView:_collectionView]];
    if (indexPath == nil || indexPath.row < 0 || (NSUInteger)indexPath.row >= _currentPlaylist.items.count)
        return;
    NSUInteger index = [self reversePlaylist] ? _currentPlaylist.items.count - indexPath.row - 1 : indexPath.row;
    TGMusicPlayerItem *item = _currentPlaylist.items[index];
    if ([item.key isEqual:_currentStatus.item.key])
        return;
    self.itemLongPressed(item, [self queuePositionForItem:item] != 0);
}

- (void)setFrame:(CGRect)frame
{
    _updateLabelsLayout = ABS(self.frame.size.width - frame.size.width) > FLT_EPSILON;
    [super setFrame:frame];
    
    if (_updateLabelsLayout)
    {
        [self setNeedsLayout];
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [self scrollViewDidScroll:_collectionView];
        });
    }
}

- (UIColor *)modeColor
{
    return [UIColor colorWithWhite:1.0f alpha:0.45f];
}

- (void)applyPalette:(NSArray *)colors
{
    [self applyPalette:colors animated:true];
}

- (void)applyPalette:(NSArray *)colors animated:(bool)animated
{
    NSArray *layers = TGMusicPlayerFullGradientColors(colors);
    if (layers == nil)
        return;
    _currentPalette = colors;
    [CATransaction begin];
    if (animated)
        [CATransaction setAnimationDuration:0.4];
    else
        [CATransaction setDisableActions:true];
    _backgroundLayer.colors = layers;
    [CATransaction commit];
    _backgroundLayer.frame = _containerView.bounds;
}

- (NSString *)paletteKeyForItem:(TGMusicPlayerItem *)item
{
    return [NSString stringWithFormat:@"%lld:%lld:%@", (long long)TGTelegraphInstance.clientUserId, (long long)item.peerId, [item.key description] ?: @""];
}

- (id<SDisposable>)loadPaletteForItem:(TGMusicPlayerItem *)item completion:(void (^)(NSArray *colors))completion
{
    NSString *cacheKey = [self paletteKeyForItem:item];
    NSArray *cached = [TGPlayerPluginPaletteCache() objectForKey:cacheKey];
    if (cached != nil)
    {
        completion(cached);
        return nil;
    }
    SSignal *colors = [[[OGMusicCollection thumbnailForItem:item] filter:^bool(id image)
    {
        return [image isKindOfClass:[UIImage class]];
    }] mapToSignal:^SSignal *(UIImage *image)
    {
        return [[SSignal defer:^SSignal *
        {
            NSArray *result = TGPlayerPluginArtworkColors(image);
            if (result == nil)
                return [SSignal complete];
            [TGPlayerPluginPaletteCache() setObject:result forKey:cacheKey];
            return [SSignal single:result];
        }] startOn:[SQueue concurrentDefaultQueue]];
    }];
    return [[colors deliverOn:[SQueue mainQueue]] startWithNext:completion];
}

- (void)themeDidChange:(NSNotification *)__unused notification
{
    [self refreshTheme];
}

- (void)pluginLyricsTapped:(UITapGestureRecognizer *)__unused gesture
{
#if OG_PLUGINS_AVAILABLE
    if (_currentStatus != nil && !_currentStatus.item.isVoice)
        OGPluginUIPlayerLyricsRequested([_currentStatus.item.key description], _currentStatus.item.title, _currentStatus.item.performer, _currentStatus.item.duration);
#endif
}

- (void)updatePluginLyrics
{
    [_pluginLyricsTimer invalidate];
    _pluginLyricsTimer = nil;
    if (!_pluginLyrics || !_pluginLyricsLabel || !_currentStatus)
        return;
    NSTimeInterval delay;
    NSInteger index = [_pluginLyrics lineForStatus:_currentStatus nextDelay:&delay];
    NSString *line = index < 0 ? @"" : ((TGOnegramLyricsLine *)_pluginLyrics.lines[index]).text;
    if (![_pluginLyricsLabel.text isEqualToString:line])
        _pluginLyricsLabel.text = line;
    if (delay > 0)
        _pluginLyricsTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(updatePluginLyrics) interval:delay repeat:false];
}

- (void)refreshTheme
{
    _themeGeneration++;
    [_artworkPaletteDisposable dispose];
    _artworkPaletteDisposable = nil;
    if ([_pluginLyricsScene respondsToSelector:@selector(stop)])
        ((void (*)(id, SEL))objc_msgSend)(_pluginLyricsScene, @selector(stop));
    [_pluginLyricsScene removeFromSuperview];
    _pluginLyricsScene = nil;
    [_pluginLyricsContainer removeFromSuperview];
    _pluginLyricsContainer = nil;
    _pluginLyricsLabel = nil;
    [_pluginLyricsTimer invalidate];
    _pluginLyricsTimer = nil;
    _pluginLyrics = nil;
    if (_currentStatus.item == nil || _currentStatus.item.isVoice)
    {
        _paletteKey = nil;
        [self applyPalette:TGMusicPlayerFullDefaultPalette()];
        return;
    }
    Class cls = NSClassFromString(@"OGPluginSDKDecoration");
    SEL selector = NSSelectorFromString(@"playerThemeForTrack:");
    NSString *track = [_currentStatus.item.key description] ?: @"";
    NSDictionary *theme = [cls respondsToSelector:selector] ? ((id (*)(id, SEL, id))objc_msgSend)(cls, selector, track) : nil;
    if (![theme isKindOfClass:[NSDictionary class]])
        theme = nil;
    _paletteKey = [self paletteKeyForItem:_currentStatus.item];
    NSMutableArray *palette = [[NSMutableArray alloc] init];
    for (NSString *value in [theme[@"palette"] isKindOfClass:[NSArray class]] ? theme[@"palette"] : nil)
    {
        UIColor *color = TGPlayerPluginColor(value);
        if (color != nil)
            [palette addObject:color];
    }
    if (palette.count != 0)
        [self applyPalette:palette];
    else
    {
        NSArray *cached = [TGPlayerPluginPaletteCache() objectForKey:_paletteKey];
        if (cached != nil)
            [self applyPalette:cached];
        else
        {
            [self applyPalette:TGMusicPlayerFullDefaultPalette()];
            NSUInteger generation = _themeGeneration;
            NSString *cacheKey = _paletteKey;
            __weak TGMusicPlayerFullView *weakSelf = self;
            SSignal *artwork = _currentStatus.albumArt ?: [TGMusicPlayerItemSignals albumArtForItem:_currentStatus.item thumbnail:true];
            _artworkPaletteDisposable = [[artwork deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
            {
                if (![image isKindOfClass:[UIImage class]])
                    return;
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
                {
                    NSArray *colors = TGPlayerPluginArtworkColors(image);
                    if (colors != nil)
                        [TGPlayerPluginPaletteCache() setObject:colors forKey:cacheKey];
                    dispatch_async(dispatch_get_main_queue(), ^
                    {
                        TGMusicPlayerFullView *strongSelf = weakSelf;
                        if (strongSelf != nil && generation == strongSelf->_themeGeneration && colors != nil)
                            [strongSelf applyPalette:colors];
                    });
                });
            }];
        }
    }
    NSDictionary *scene = [theme[@"scene"] isKindOfClass:[NSDictionary class]] ? theme[@"scene"] : nil;
    NSArray *lines = [theme[@"lines"] isKindOfClass:[NSArray class]] ? theme[@"lines"] : nil;
    if (scene != nil || lines.count != 0)
    {
        _pluginLyricsContainer = [[UIView alloc] init];
        _pluginLyricsContainer.userInteractionEnabled = true;
        [_pluginLyricsContainer addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pluginLyricsTapped:)]];
        _pluginLyricsContainer.clipsToBounds = true;
        _pluginLyricsContainer.layer.cornerRadius = 8.0f;
        _pluginLyricsContainer.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.42f];
        [_panelView addSubview:_pluginLyricsContainer];
        if (scene != nil)
        {
            Class sceneClass = NSClassFromString(@"OGPluginSceneView");
            SEL sceneSelector = NSSelectorFromString(@"viewWithDescription:");
            if ([sceneClass respondsToSelector:sceneSelector])
            {
                _pluginLyricsScene = ((id (*)(id, SEL, id))objc_msgSend)(sceneClass, sceneSelector, scene);
                _pluginLyricsScene.userInteractionEnabled = false;
                _pluginLyricsScene.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                [_pluginLyricsContainer addSubview:_pluginLyricsScene];
            }
        }
        if (lines.count != 0)
        {
            _pluginLyrics = [TGOnegramLyricsResult resultWithTimeline:lines];
            _pluginLyricsLabel = [[UILabel alloc] init];
            _pluginLyricsLabel.font = [UIFont boldSystemFontOfSize:OGInterfaceFontSize(13.0f)];
            _pluginLyricsLabel.textColor = [UIColor whiteColor];
            _pluginLyricsLabel.textAlignment = NSTextAlignmentCenter;
            _pluginLyricsLabel.numberOfLines = 2;
            _pluginLyricsLabel.backgroundColor = [UIColor clearColor];
            _pluginLyricsLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [_pluginLyricsContainer addSubview:_pluginLyricsLabel];
            [self updatePluginLyrics];
        }
        [self setNeedsLayout];
    }
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerStatus *previousStatus = _currentStatus;
    _currentStatus = status;
    if (status.item != previousStatus.item || status.duration != previousStatus.duration) {
        NSString *format = [TGMusicPlayer formatForStatus:status];
        _formatButton.hidden = !format.length;
        [_formatButton setTitle:format.length ? [format stringByAppendingString:@"  ▾"] : nil forState:UIControlStateNormal];
        [self setNeedsLayout];
    }
    
    if (_currentItemPosition.index != status.position.index || _currentItemPosition.count != status.position.count)
    {
        _currentItemPosition = status.position;
        [self updateCells];
    }
    
    if (previousStatus.paused != status.paused)
        [self updateCells];
    
    bool itemChanged = !TGObjectCompare(status.item.key, previousStatus.item.key);
    if (itemChanged)
    {
#if OG_PLUGINS_AVAILABLE
        OGPluginUIPlayerTrackChangedWithAudio([status.item.key description], status.item.title, status.item.performer, status.item.duration, status.item.isVoice, TGMusicPlayerCurrentLocalAudioPath(status));
#endif
        [self refreshTheme];
    }
    else if (_pluginLyrics)
        [self updatePluginLyrics];
    bool itemDownloaded = !itemChanged && status.downloadedStatus.downloaded && !previousStatus.downloadedStatus.downloaded;
    if (itemDownloaded)
    {
#if OG_PLUGINS_AVAILABLE
        OGPluginUIPlayerTrackChangedWithAudio([status.item.key description], status.item.title, status.item.performer, status.item.duration, status.item.isVoice, TGMusicPlayerCurrentLocalAudioPath(status));
#endif
    }
    if (itemChanged)
    {
        [self updateLike];
        [self updateDownload];
        _bitrateView.mediaBitrate = [TGMusicPlayer mediaBitrateForItem:status.item];
        NSString *title = status.item.title;
        NSString *performer = status.item.performer;
        
        if (title.length == 0)
            title = @"Unknown Track";
        
        if (performer.length == 0)
            performer = @"Unknown Artist";
        
        if (status != nil)
        {
            if (!TGStringCompare(_title, title) || !TGStringCompare(_performer, performer))
            {
                _title = title;
                _performer = performer;
                
                _updateLabelsLayout = true;
                
                _titleLabel.text = title;
                _performerLabel.text = performer;
                
                [self setNeedsLayout];
            }
        }
    }
    
    if (itemChanged || itemDownloaded)
    {
        [_coverView.artwork setSignal:[[TGMusicPlayerItemSignals albumArtForItem:status.item thumbnail:false] catch:^(__unused id error)
        {
            CGSize size = CGSizeMake(390.0f, 390.0f);
            UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
            CGContextRef context = UIGraphicsGetCurrentContext();
            [UIColorRGB(0xeeeeee) setFill];
            CGContextFillRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height));
            
            UIImage *icon = TGImageNamed(@"MusicPlayerAlbumArtPlaceholder");
            [icon drawAtPoint:CGPointMake((size.width - icon.size.width) / 2.0f - 10.0f, (size.height - icon.size.height) / 2.0f)];
            
            UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
            
            return [SSignal single:image];
        }]];
    }
    
    if (itemDownloaded)
    {
        for (TGMusicPlaylistCell *cell in _collectionView.visibleCells)
        {
            if ([cell.item.key isEqual:status.item.key])
                [cell setItem:cell.item];
        }
    }
    
    _controlPlayButton.hidden = !status.paused;
    _controlPauseButton.hidden = status.paused;
    
    if (previousStatus == nil || previousStatus.paused != status.paused)
        [self updateCoverScaleAnimated:previousStatus != nil];
    
    if (itemChanged || status.orderType != previousStatus.orderType || status.repeatType != previousStatus.repeatType)
        [self updateNeighbors];
    
    if ([self reversePlaylistForOrderType:status.orderType] != [self reversePlaylistForOrderType:previousStatus.orderType])
        [_collectionView reloadData];
    
    if (previousStatus == nil || status.orderType != previousStatus.orderType)
    {
        switch (status.orderType)
        {
            case TGMusicPlayerOrderTypeOldestFirst:
                [_controlShuffleButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlReverse.png"), [self modeColor]) forState:UIControlStateNormal];
                _controlShuffleButton.selected = false;
                break;
                
            case TGMusicPlayerOrderTypeNewestFirst:
                [_controlShuffleButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlReverse.png"), [self modeColor]) forState:UIControlStateNormal];
                _controlShuffleButton.selected = true;
                break;
                
            case TGMusicPlayerOrderTypeShuffle:
                [_controlShuffleButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlShuffle.png"), [self modeColor]) forState:UIControlStateNormal];
                _controlShuffleButton.selected = true;
                break;
        }
    }
    if (status.repeatType != previousStatus.repeatType)
    {
        switch (status.repeatType)
        {
            case TGMusicPlayerRepeatTypeNone:
                [_controlRepeatButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlRepeat.png"), [self modeColor]) forState:UIControlStateNormal];
                _controlRepeatButton.selected = false;
                break;
                
            case TGMusicPlayerRepeatTypeAll:
                [_controlRepeatButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlRepeat.png"), [self modeColor]) forState:UIControlStateNormal];
                _controlRepeatButton.selected = true;
                break;
                
            case TGMusicPlayerRepeatTypeOne:
                [_controlRepeatButton setImage:TGTintedImage(TGImageNamed(@"MusicPlayerControlRepeatOne.png"), [self modeColor]) forState:UIControlStateNormal];
                _controlRepeatButton.selected = true;
                break;
        }
    }
    
    CGFloat disabledAlpha = 0.6f;
    
    _scrubbingHandle.hidden = !status.downloadedStatus.playable;
    _bitrateView.hidden = status == nil || status.downloadedStatus.downloaded;
    
    bool buttonsEnabled = status.downloadedStatus.playable;
    if (buttonsEnabled != _controlPlayButton.enabled)
    {
        _controlPlayButton.enabled = buttonsEnabled;
        _controlPauseButton.enabled = buttonsEnabled;
        _controlPlayButton.alpha = buttonsEnabled ? 1.0f : disabledAlpha;
        _controlPauseButton.alpha = buttonsEnabled ? 1.0f : disabledAlpha;
        _scrubbingArea.enabled = buttonsEnabled;
    }
    
    static POPAnimatableProperty *playbackOffsetProperty = nil;
    static POPAnimatableProperty *downloadProgressProperty = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        playbackOffsetProperty = [POPAnimatableProperty propertyWithName:@"playbackOffset" initializer:^(POPMutableAnimatableProperty *prop)
        {
            prop.readBlock = ^(TGMusicPlayerFullView *strongSelf, CGFloat *values)
            {
                values[0] = strongSelf->_playbackOffset;
            };
            
            prop.writeBlock = ^(TGMusicPlayerFullView *strongSelf, CGFloat const *values)
            {
                strongSelf->_playbackOffset = values[0];
                if (!strongSelf->_scrubbing)
                    [strongSelf layoutScrubbingIndicator];
            };
        }];
        
        downloadProgressProperty = [POPAnimatableProperty propertyWithName:@"downloadProgress" initializer:^(POPMutableAnimatableProperty *prop)
        {
            prop.readBlock = ^(TGMusicPlayerFullView *strongSelf, CGFloat *values)
            {
                values[0] = strongSelf->_downloadProgress;
            };
            
            prop.writeBlock = ^(TGMusicPlayerFullView *strongSelf, CGFloat const *values)
            {
                strongSelf->_downloadProgress = values[0];
                [strongSelf layoutScrubbingIndicator];
            };
        }];
    });
    
    if (!status.downloadedStatus.downloaded)
    {
        if (status.downloadedStatus.downloading)
        {
            _downloadingScrubbingForeground.alpha = 1.0f;
            if (TGObjectCompare(previousStatus.item.key, status.item.key))
            {
                [self pop_removeAnimationForKey:@"downloadIndicator"];
                POPBasicAnimation *animation = [self pop_animationForKey:@"downloadIndicator"];
                if (animation == nil)
                {
                    animation = [POPBasicAnimation linearAnimation];
                    [animation setProperty:downloadProgressProperty];
                    animation.removedOnCompletion = true;
                    animation.fromValue = @(_downloadProgress);
                    animation.toValue = @(status.downloadedStatus.progress);
                    animation.beginTime = status.timestamp;
                    animation.duration = 0.25;
                    [self pop_addAnimation:animation forKey:@"downloadIndicator"];
                }
            }
            else
            {
                [self pop_removeAnimationForKey:@"downloadIndicator"];
                _downloadProgress = status.downloadedStatus.progress;
                [self layoutScrubbingIndicator];
            }
        }
        else
        {
            _downloadProgress = status.downloadedStatus.progress;
            _downloadingScrubbingForeground.alpha = 0.0f;
            [self layoutScrubbingIndicator];
        }
    }
    else
    {
        if (TGObjectCompare(previousStatus.item.key, status.item.key))
        {
            if (!previousStatus.downloadedStatus.downloaded)
            {
                [self pop_removeAnimationForKey:@"downloadIndicator"];
                POPBasicAnimation *animation = [self pop_animationForKey:@"downloadIndicator"];
                if (animation == nil)
                {
                    animation = [POPBasicAnimation linearAnimation];
                    [animation setProperty:downloadProgressProperty];
                    animation.removedOnCompletion = true;
                    animation.fromValue = @(_downloadProgress);
                    animation.toValue = @(1.0f);
                    animation.beginTime = status.timestamp;
                    animation.duration = 0.25;
                    
                    __weak TGMusicPlayerFullView *weakSelf = self;
                    animation.completionBlock = ^(__unused POPAnimation *animation, BOOL finished)
                    {
                        if (finished)
                        {
                            __strong TGMusicPlayerFullView *strongSelf = weakSelf;
                            if (strongSelf != nil)
                            {
                                [UIView animateWithDuration:0.3 animations:^
                                {
                                    strongSelf->_downloadingScrubbingForeground.alpha = 0.0f;
                                }];
                            }
                        }
                    };
                    [self pop_addAnimation:animation forKey:@"downloadIndicator"];
                }
            }
        }
        else
            _downloadingScrubbingForeground.alpha = 0.0f;
    }
    
    if (status == nil || status.paused || status.duration < FLT_EPSILON)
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
            [animation setProperty:playbackOffsetProperty];
            animation.removedOnCompletion = true;
            _playbackOffset = status.offset;
            animation.fromValue = @(status.offset);
            animation.toValue = @(1.0f);
            animation.beginTime = status.timestamp;
            animation.duration = (1.0f - status.offset) * status.duration;
            [self pop_addAnimation:animation forKey:@"scrubbingIndicator"];
        }
    }
}

- (void)setPlaylist:(TGMusicPlayerPlaylist *)playlist
{
    if (playlist.voice)
    {
        [self dismissAnimated:true completion:nil];
        return;
    }
    
    _currentPlaylist = playlist;
    [_collectionView reloadData];
    [self updateNeighbors];
    [_collectionView layoutSubviews];
    
    if (!_presented)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [self layoutControls];
            [self setDimViewHidden:false animated:true];
            [self scrollToCurrentItem];
            
            [self applyViewOffset:self.bounds.size.height];
            _containerView.hidden = false;
            
            [self animateSheetViewToPosition:0.0f velocity:0.0f present:true completion:nil];
            
            TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
            {
                _presented = true;
            });
        });
    }
}

- (void)scrollToCurrentItem
{
    NSUInteger count = (NSUInteger)[self collectionView:_collectionView numberOfItemsInSection:0];
    if (_currentItemPosition.index >= count)
        return;
    
    NSUInteger row = [self reversePlaylist] ? count - _currentItemPosition.index - 1 : _currentItemPosition.index;
    CGFloat visibleHeight = _collectionView.frame.size.height - _collectionView.contentInset.bottom;
    CGFloat maxOffset = MAX(0.0f, count * TGMusicPlaylistCellHeight - visibleHeight);
    CGFloat offset = row * TGMusicPlaylistCellHeight - (visibleHeight - TGMusicPlaylistCellHeight) / 2.0f;
    [_collectionView setContentOffset:CGPointMake(0.0f, MAX(0.0f, MIN(maxOffset, offset))) animated:false];
}

- (bool)isGrabAreaPoint:(CGPoint)point
{
    return CGRectContainsPoint(_panelView.bounds, point) && (_formatButton.hidden || !CGRectContainsPoint(_formatButton.frame, point)) && !CGRectContainsPoint(_shareButton.frame, point) && !CGRectContainsPoint(_searchButton.frame, point) && !CGRectContainsPoint(_downloadButton.frame, point) && (_likeButton.hidden || !CGRectContainsPoint(_likeButton.frame, point));
}

- (void)controlPlay
{
    [TGTelegraphInstance.musicPlayer controlPlay];
}

- (void)controlPause
{
    [TGTelegraphInstance.musicPlayer controlPause];
}

- (void)controlBack
{
    [TGTelegraphInstance.musicPlayer controlPrevious];
}

- (void)controlForward
{
    [TGTelegraphInstance.musicPlayer controlNext];
}

- (void)controlOrder
{
    [TGTelegraphInstance.musicPlayer controlOrder];
}

- (void)controlRepeat
{
    [TGTelegraphInstance.musicPlayer controlRepeat];
}

- (void)shareButtonPressed
{
    if (self.sharePressed != nil)
        self.sharePressed();
}

- (void)setMusicTab:(bool)musicTab
{
    _musicTab = musicTab;
    _searchButton.hidden = musicTab;
    _searchGlass.hidden = musicTab;
    [self setNeedsLayout];
}

- (void)updateDownload
{
    OGTorrentTrack *track = [TGMusicPlayer manualDownloadForItem:_currentStatus.item];
    NSNumber *progress = track.saveProgress;
    bool hidden = track == nil;
    if (!hidden && (_downloadButton.hidden || !TGObjectCompare(progress, _saveProgress))) {
        [_downloadButton setImage:TGMusicPlayerFullDownloadIcon(progress) forState:UIControlStateNormal];
        _downloadButton.accessibilityLabel = TGLocalized(progress ? @"OnegramMusic.CancelDownload" : @"OnegramMusic.Download");
    }
    _saveProgress = progress;
    if (_downloadButton.hidden != hidden) {
        _downloadButton.hidden = hidden;
        _downloadGlass.hidden = hidden;
        [self setNeedsLayout];
    }
}

- (void)downloadPressed
{
    [TGMusicPlayer toggleDownloadForItem:_currentStatus.item];
}

- (void)updateLike
{
    _likeTrack = _currentStatus.item != nil ? [OGMusicCollection trackForItem:_currentStatus.item] : nil;
    bool hidden = _likeTrack == nil;
    [_likeButton setImage:TGMusicPlayerFullLikeIcon([OGMusicCollection isLiked:_likeTrack]) forState:UIControlStateNormal];
    if (_likeButton.hidden != hidden)
    {
        _likeButton.hidden = hidden;
        _likeGlass.hidden = hidden;
        [self layoutControls];
    }
}

- (void)versionsButtonPressed
{
    if (_versionsPressed) _versionsPressed(_formatButton, _formatButton.bounds);
}

- (void)likeButtonPressed
{
    if (_likeTrack != nil)
        [OGMusicCollection setLiked:![OGMusicCollection isLiked:_likeTrack] track:_likeTrack];
}

- (void)searchButtonPressed
{
    if (self.searchPressed == nil)
        return;
    NSString *performer = [_currentStatus.item.performer stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *title = [_currentStatus.item.title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.searchPressed(performer.length != 0 ? performer : title);
}

- (CGPoint)scrubbingLocationForTouch:(UITouch *)touch
{
    return [touch locationInView:_scrubbingArea];
}

- (void)beginScrubbingAtPoint:(CGPoint)point
{
    _shouldBeginScrubbing = true;
    _scrubbingReferencePoint = point;
    _scrubbingOffset = _playbackOffset;
    _scrubbingReferenceOffset = _playbackOffset;
}

- (void)continueScrubbingAtPoint:(CGPoint)point
{
    if (_shouldBeginScrubbing && !_scrubbing && fabs(point.x - _scrubbingReferencePoint.x) > 4.0f)
    {
        _shouldBeginScrubbing = false;
        _scrubbing = true;
        [TGTelegraphInstance.musicPlayer controlPause];
    }
    
    if (_scrubbing && _scrubbingArea.frame.size.width > FLT_EPSILON)
    {
        _scrubbingOffset = MAX(0.0f, MIN(1.0f, _scrubbingReferenceOffset + (point.x - _scrubbingReferencePoint.x) / _scrubbingArea.frame.size.width));
        [self layoutScrubbingIndicator];
    }
}

- (void)finishScrubbing
{
    if (_scrubbing)
    {
        [TGTelegraphInstance.musicPlayer controlSeekToPosition:_scrubbingOffset];
        [TGTelegraphInstance.musicPlayer controlPlay];
    }
    
    _shouldBeginScrubbing = false;
    _scrubbing = false;
    _playbackOffset = _scrubbingOffset;
    _scrubbingOffset = 0.0f;
    [self layoutScrubbingIndicator];
}

- (void)cancelScrubbing
{
    _scrubbing = false;
    _scrubbingOffset = 0.0f;
    [self layoutScrubbingIndicator];
    [TGTelegraphInstance.musicPlayer controlPlay];
}

#pragma mark -

- (void)applyViewOffset:(CGFloat)position
{
    _containerView.frame = CGRectMake(_containerView.frame.origin.x, position, _containerView.frame.size.width, _containerView.frame.size.height);
}

- (void)animateSheetViewToPosition:(CGFloat)position velocity:(CGFloat)velocity present:(bool)present completion:(void (^)(void))completion
{
    CGFloat animationVelocity = position > 0 ? fabs(velocity) / fabs(position - self.frame.origin.y) : 0;
    
    void (^changeBlock)(void) = ^
    {
        [self applyViewOffset:position];
    };
    void (^completionBlock)(BOOL) = ^(__unused BOOL finished)
    {
        if (completion != nil)
            completion();
    };
    
    CGFloat duration = 0.45;
    
    if (present)
    {
        UIViewAnimationOptions options = UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionAllowAnimatedContent;
        if (iosMajorVersion() >= 7)
            options |= 7 << 16;
        [UIView animateWithDuration:0.3 delay:0.0 options:options animations:changeBlock completion:completionBlock];
    }
    else
    {
        if (iosMajorVersion() >= 7)
        {
            [UIView animateWithDuration:duration delay:0.0 usingSpringWithDamping:1.5 initialSpringVelocity:animationVelocity options:UIViewAnimationOptionCurveLinear | UIViewAnimationOptionAllowAnimatedContent animations:changeBlock completion:completionBlock];
        }
        else
        {
            [UIView animateWithDuration:duration delay:0.0 options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionAllowAnimatedContent animations:changeBlock completion:completionBlock];
        }
    }
}

- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion
{
    if (animated)
    {
        [self setDimViewHidden:true animated:true];
        
        [self animateSheetViewToPosition:self.bounds.size.height velocity:0.0 present:false completion:^
        {
           if (self.dismissed != nil)
               self.dismissed();
            
            if (completion != nil)
                completion();
        }];
    }
    else
    {
        if (self.dismissed != nil)
            self.dismissed();
        
        if (completion != nil)
            completion();
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch
{
    if ([touch.view isDescendantOfView:_formatButton] || [touch.view isDescendantOfView:_downloadButton])
        return false;
    if (gestureRecognizer == _swipeRecognizer)
        return true;
    return [self isGrabAreaPoint:[touch locationInView:_panelView]];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    CGPoint velocity = [(UIPanGestureRecognizer *)gestureRecognizer velocityInView:self];
    if (gestureRecognizer == _swipeRecognizer)
        return [self nowPlayingShown] && (_nextItem != nil || _previousItem != nil) && fabs(velocity.x) > fabs(velocity.y);
    return velocity.y > -FLT_EPSILON && fabs(velocity.y) >= fabs(velocity.x);
}

- (bool)nowPlayingShown
{
    return _coverExpandProgress > 1.0f - FLT_EPSILON;
}

- (void)handleSwipe:(UIPanGestureRecognizer *)recognizer
{
    CGFloat translation = [recognizer translationInView:self].x;
    CGFloat distance = MAX(1.0f, _flowDistance);
    if (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged)
    {
        bool blocked = (translation > 0.0f && _previousItem == nil) || (translation < 0.0f && _nextItem == nil);
        _swipeOffset = blocked ? translation * 0.3f : MAX(-distance, MIN(distance, translation));
        [self layoutControls];
        return;
    }
    CGFloat velocity = [recognizer velocityInView:self].x;
    bool ended = recognizer.state == UIGestureRecognizerStateEnded;
    bool forward = ended && _swipeOffset < 0.0f && _nextItem != nil && (_swipeOffset < -distance * 0.3f || velocity < -TGMusicPlayerFullSwipeVelocity);
    bool backward = ended && _swipeOffset > 0.0f && _previousItem != nil && (_swipeOffset > distance * 0.3f || velocity > TGMusicPlayerFullSwipeVelocity);
    CGFloat target = forward ? -distance : (backward ? distance : 0.0f);
    [UIView animateWithDuration:0.3 delay:0.0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^
    {
        _swipeOffset = target;
        [self layoutControls];
    } completion:^(__unused BOOL finished)
    {
        if (forward || backward)
            [self commitSwipeForward:forward];
    }];
}

- (void)commitSwipeForward:(bool)forward
{
    TGMusicPlayerItem *incomingItem = forward ? _nextItem : _previousItem;
    TGImageView *incomingView = forward ? _nextCoverView.artwork : _previousCoverView.artwork;
    TGImageView *outgoingView = forward ? _previousCoverView.artwork : _nextCoverView.artwork;
    NSArray *incomingPalette = forward ? _nextPalette : _previousPalette;
    UIImage *currentImage = _coverView.artwork.image;
    NSArray *currentPalette = _currentPalette;
    TGMusicPlayerItem *currentItem = _currentStatus.item;
    
    if (incomingView.image != nil) {
        [_coverView.artwork reset];
        _coverView.artwork.image = incomingView.image;
    }
    if (incomingPalette != nil)
        [self applyPalette:incomingPalette animated:false];
    [outgoingView reset];
    outgoingView.image = currentImage;
    [incomingView reset];
    if (forward)
    {
        [_previousPaletteDisposable setDisposable:nil];
        [_nextPaletteDisposable setDisposable:nil];
        _previousItem = currentItem;
        _previousPalette = currentPalette;
        _nextItem = nil;
        _nextPalette = nil;
    }
    else
    {
        [_previousPaletteDisposable setDisposable:nil];
        [_nextPaletteDisposable setDisposable:nil];
        _nextItem = currentItem;
        _nextPalette = currentPalette;
        _previousItem = nil;
        _previousPalette = nil;
    }
    _swipeOffset = 0.0f;
    [self layoutControls];
    if (forward)
        [TGTelegraphInstance.musicPlayer controlNext];
    else
        [TGTelegraphInstance.musicPlayer playMediaFromItem:incomingItem];
}

- (TGMusicPlayerCoverView *)flowCoverView
{
    TGMusicPlayerCoverView *view = [[TGMusicPlayerCoverView alloc] initWithFrame:CGRectZero];
    view.alpha = 0.0f;
    view.userInteractionEnabled = false;
    return view;
}

- (SSignal *)artworkForItem:(TGMusicPlayerItem *)item
{
    return [[TGMusicPlayerItemSignals albumArtForItem:item thumbnail:false] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:TGImageNamed(@"MusicPlayerAlbumArtPlaceholder")];
    }];
}

- (TGMusicPlayerItem *)playlistItemWithKey:(id)key
{
    for (TGMusicPlayerItem *item in _currentPlaylist.items)
        if (TGObjectCompare(item.key, key))
            return item;
    return nil;
}

- (void)updateNeighbors
{
    bool shuffle = _currentStatus.orderType == TGMusicPlayerOrderTypeShuffle && _currentPlaylist.shuffledItems.count != 0;
    NSArray *items = shuffle ? _currentPlaylist.shuffledItems : _currentPlaylist.items;
    TGMusicPlayerItem *previous = nil;
    TGMusicPlayerItem *next = nil;
    NSUInteger index = NSNotFound;
    for (NSUInteger i = 0; i < items.count && _currentStatus.item != nil; i++)
        if (TGObjectCompare([items[i] key], _currentStatus.item.key))
            index = i;
    if (index != NSNotFound && items.count > 1 && !_currentStatus.item.isVoice)
    {
        NSInteger count = (NSInteger)items.count;
        NSInteger step = _currentStatus.orderType == TGMusicPlayerOrderTypeOldestFirst ? 1 : -1;
        next = items[(NSUInteger)(((NSInteger)index + step + count) % count)];
        previous = items[(NSUInteger)(((NSInteger)index - step + count) % count)];
        for (id key in _queuedKeys)
        {
            TGMusicPlayerItem *queued = [self playlistItemWithKey:key];
            if (queued != nil)
            {
                next = queued;
                break;
            }
        }
    }
    __weak TGMusicPlayerFullView *weakSelf = self;
    if (!TGObjectCompare(next.key, _nextItem.key) || (next == nil) != (_nextItem == nil))
    {
        _nextItem = next;
        _nextPalette = nil;
        [_nextPaletteDisposable setDisposable:nil];
        if (next != nil)
        {
            [_nextCoverView.artwork setSignal:[self artworkForItem:next]];
            [_nextPaletteDisposable setDisposable:[self loadPaletteForItem:next completion:^(NSArray *colors)
            {
                TGMusicPlayerFullView *strongSelf = weakSelf;
                if (strongSelf != nil && strongSelf->_nextItem == next)
                    strongSelf->_nextPalette = colors;
            }]];
        }
        else
            [_nextCoverView.artwork reset];
    }
    if (!TGObjectCompare(previous.key, _previousItem.key) || (previous == nil) != (_previousItem == nil))
    {
        _previousItem = previous;
        _previousPalette = nil;
        [_previousPaletteDisposable setDisposable:nil];
        if (previous != nil)
        {
            [_previousCoverView.artwork setSignal:[self artworkForItem:previous]];
            [_previousPaletteDisposable setDisposable:[self loadPaletteForItem:previous completion:^(NSArray *colors)
            {
                TGMusicPlayerFullView *strongSelf = weakSelf;
                if (strongSelf != nil && strongSelf->_previousItem == previous)
                    strongSelf->_previousPalette = colors;
            }]];
        }
        else
            [_previousCoverView.artwork reset];
    }
    [self setNeedsLayout];
}

- (void)handlePan:(UIPanGestureRecognizer *)gestureRecognizer
{
    CGFloat location = [gestureRecognizer locationInView:self].y;
    if (gestureRecognizer.state == UIGestureRecognizerStateBegan)
    {
        _panelScrollingReferencePoint = location;
    }
    else if (gestureRecognizer.state == UIGestureRecognizerStateChanged)
    {
        [self applyViewOffset:MAX(0.0f, location - _panelScrollingReferencePoint)];
    }
    else if (gestureRecognizer.state == UIGestureRecognizerStateEnded && (location - _panelScrollingReferencePoint > self.frame.size.height / 3.0f || [gestureRecognizer velocityInView:self].y > 1000.0f))
    {
        [self dismissAnimated:true completion:nil];
    }
    else if (gestureRecognizer.state == UIGestureRecognizerStateEnded || gestureRecognizer.state == UIGestureRecognizerStateCancelled)
    {
        [self animateSheetViewToPosition:0.0f velocity:0.0f present:true completion:nil];
    }
}

- (void)dimTapped:(UIGestureRecognizer *)__unused gestureRecognizer
{
    [self dismissAnimated:true completion:nil];
}

- (void)setDimViewHidden:(bool)hidden animated:(bool)animated
{
    void (^changeBlock)(void) = ^
    {
        _dimView.alpha = hidden ? 0.0f : 1.0f;
    };
    
    if (animated)
        [UIView animateWithDuration:0.25f animations:changeBlock];
    else
        changeBlock();
}

- (void)setSeparatorHidden:(bool)hidden animated:(bool)animated
{
    if ((hidden && _separator.alpha < FLT_EPSILON) || (!hidden && _separator.alpha > FLT_EPSILON))
        return;
    
    if (animated)
    {
        [UIView animateWithDuration:0.25 animations:^
         {
             _separator.alpha = hidden ? 0.0f : 1.0f;
         }];
    }
    else
    {
        _separator.alpha = hidden ? 0.0f : 1.0f;
    }
}

- (void)coverTapped
{
    if (![self nowPlayingShown])
        [self showNowPlaying:true lyrics:_lyricsShown animated:true];
}

- (void)queuePressed
{
    bool showQueue = [self nowPlayingShown] || _lyricsShown;
    if (showQueue)
        [self scrollToCurrentItem];
    [self showNowPlaying:!showQueue lyrics:false animated:true];
}

- (void)lyricsPressed
{
    bool showLyrics = [self nowPlayingShown] || !_lyricsShown;
    [self showNowPlaying:!showLyrics lyrics:showLyrics || _lyricsShown animated:true];
}

- (void)applyCoverTransforms
{
    CGFloat position = _flowDistance > FLT_EPSILON ? _swipeOffset / _flowDistance : 0.0f;
    _coverView.layer.transform = TGMusicPlayerFullFlowTransform(position, _coverScale);
    _coverShadow.layer.transform = _coverView.layer.transform;
    _previousCoverView.layer.transform = TGMusicPlayerFullFlowTransform(position - 1.0f, 1.0f);
    _nextCoverView.layer.transform = TGMusicPlayerFullFlowTransform(position + 1.0f, 1.0f);
}

- (void)updateCoverScaleAnimated:(bool)animated
{
    CGFloat scale = _currentStatus.paused && [self nowPlayingShown] ? TGMusicPlayerFullPausedScale : 1.0f;
    void (^change)(void) = ^
    {
        _coverScale = scale;
        [self applyCoverTransforms];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        _coverShadow.layer.shadowOpacity = scale < 1.0f ? 0.25f : 0.45f;
#endif
    };
    if (animated && iosMajorVersion() >= 7)
        [UIView animateWithDuration:0.5 delay:0.0 usingSpringWithDamping:0.7f initialSpringVelocity:0.0f options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:change completion:nil];
    else if (animated)
        [UIView animateWithDuration:0.3 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:change completion:nil];
    else
        change();
}

- (void)arrowPressed
{
    [self dismissAnimated:true completion:nil];
}

- (void)showNowPlaying:(bool)nowPlaying lyrics:(bool)lyrics animated:(bool)animated
{
    _lyricsShown = lyrics;
    _queueButton.selected = !nowPlaying && !lyrics;
    _lyricsButton.selected = !nowPlaying && lyrics;
    _collectionView.hidden = false;
    _lyricsView.hidden = false;
    _collectionView.userInteractionEnabled = !lyrics && !nowPlaying;
    _lyricsView.userInteractionEnabled = !nowPlaying && lyrics;
    _lyricsView.active = !nowPlaying && lyrics;
    void (^change)(void) = ^
    {
        _coverExpandProgress = nowPlaying ? 1.0f : 0.0f;
        [self layoutSubviews];
    };
    void (^completion)(BOOL) = ^(__unused BOOL finished)
    {
        bool expanded = [self nowPlayingShown];
        _collectionView.hidden = expanded || _lyricsShown;
        _lyricsView.hidden = expanded || !_lyricsShown;
        [self updateCoverScaleAnimated:true];
    };
    if (animated)
    {
        _coverScale = 1.0f;
        [self applyCoverTransforms];
        [UIView animateWithDuration:0.35 delay:0.0 options:7 << 16 animations:change completion:completion];
    }
    else
    {
        change();
        completion(true);
    }
}

#pragma mark -

- (void)updateCells
{
    for (TGMusicPlaylistCell *cell in _collectionView.visibleCells)
    {
        bool isCurrent = [cell.item.key isEqual:_currentStatus.item.key];
        [cell setCurrent:isCurrent];
        [cell setPlaying:isCurrent && !_currentStatus.paused];
        [cell setQueuePosition:[self queuePositionForItem:cell.item]];
    }
}

- (PSUICollectionViewCell *)collectionView:(PSUICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGMusicPlaylistCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:TGMusicPlaylistCellKind forIndexPath:indexPath];
    cell.presentation = _listPresentation;
    cell.backgroundColor = [UIColor clearColor];
    cell.contentView.backgroundColor = [UIColor clearColor];
    cell.selectedBackgroundView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.1f];
    NSUInteger index = [self reversePlaylist] ? _currentPlaylist.items.count - indexPath.row - 1 : indexPath.row;
    TGMusicPlayerItem *item = _currentPlaylist.items[index];
    [cell setItem:item];

    bool isCurrent = [item.key isEqual:_currentStatus.item.key];
    [cell setCurrent:isCurrent];
    [cell setPlaying:isCurrent && !_currentStatus.paused];
    [cell setQueuePosition:[self queuePositionForItem:item]];
    
    return cell;
}

- (NSInteger)collectionView:(PSUICollectionView *)__unused collectionView numberOfItemsInSection:(NSInteger)__unused section
{
    return _currentPlaylist.items.count > 1 ? _currentPlaylist.items.count : 0;
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (_lyricsShown || (NSUInteger)indexPath.row >= _currentPlaylist.items.count) return;
    NSUInteger index = [self reversePlaylist] ? _currentPlaylist.items.count - indexPath.row - 1 : indexPath.row;
    TGMusicPlayerItem *item = _currentPlaylist.items[index];
    [TGTelegraphInstance.musicPlayer playMediaFromItem:item];

    [collectionView deselectItemAtIndexPath:collectionView.indexPathsForSelectedItems.firstObject animated:true];
}

- (CGSize)collectionView:(PSUICollectionView *)collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)__unused indexPath
{
    CGFloat width = collectionView.frame.size.width;
    if (iosMajorVersion() < 7)
        width = MAX(1.0f, width - 1.0f);
    return CGSizeMake(width, TGMusicPlaylistCellHeight);
}

- (bool)reversePlaylistForOrderType:(TGMusicPlayerOrderType)orderType
{
    return orderType == TGMusicPlayerOrderTypeNewestFirst;
}

- (bool)reversePlaylist
{
    return [self reversePlaylistForOrderType:_currentStatus.orderType];
}

#pragma mark -

- (CGFloat)progressHeight
{
    return 4.0f;
}

- (CGSize)handleSize
{
    return CGSizeMake(10.0f, 10.0f);
}

- (void)scrollViewDidScroll:(UIScrollView *)__unused scrollView
{
    [self layoutControls];
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    [self layoutSubviews];
}

- (void)layoutScrubbingIndicator
{
    CGFloat displayOffset = _scrubbing ? _scrubbingOffset : _playbackOffset;
    
    CGFloat progressHeight = [self progressHeight];
    CGSize handleSize = [self handleSize];
    
    CGFloat padding = TGMusicPlayerFullMargin;
    CGFloat side = MAX(0.0f, _controlsView.bounds.size.width - padding * 2.0f);
    CGFloat handleOriginX = TGScreenPixelFloor((side - handleSize.width) * displayOffset);
    CGFloat trackY = _scrubbingBackground.frame.origin.y;
    _playbackScrubbingForeground.frame = CGRectMake(padding, trackY, MAX(progressHeight, handleOriginX + handleSize.width / 2.0f), progressHeight);
    _downloadingScrubbingForeground.frame = CGRectMake(padding, trackY, MAX(progressHeight, _downloadProgress * side), progressHeight);
    _scrubbingHandle.frame = CGRectMake(padding + handleOriginX, trackY + (progressHeight - handleSize.height) / 2.0f, handleSize.width, handleSize.height);
    
    int positionLabelValue = (int)(displayOffset * _currentStatus.duration);
    int durationLabelValue = (int)(_currentStatus.duration) - positionLabelValue;
    
    if (_positionLabelValue != positionLabelValue)
    {
        _positionLabelValue = positionLabelValue;
        
        if (positionLabelValue > 60 * 60)
        {
            _positionLabel.text = [[NSString alloc] initWithFormat:@"%d:%02d:%02d", positionLabelValue / (60 * 60), (positionLabelValue % (60 * 60)) / 60, positionLabelValue % 60];
        }
        else
        {
            _positionLabel.text = [[NSString alloc] initWithFormat:@"%d:%02d", positionLabelValue / 60, positionLabelValue % 60];
        }
        [_positionLabel sizeToFit];
    }
    _positionLabel.frame = CGRectMake(padding, trackY + 12.0f, _positionLabel.frame.size.width, _positionLabel.frame.size.height);
    
    if (_durationLabelValue != durationLabelValue)
    {
        _durationLabelValue = durationLabelValue;
        
        if (durationLabelValue > 60 * 60)
        {
            _durationLabel.text = [[NSString alloc] initWithFormat:@"-%d:%02d:%02d", durationLabelValue / (60 * 60), (durationLabelValue % (60 * 60)) / 60, durationLabelValue % 60];
        }
        else
        {
            _durationLabel.text = [[NSString alloc] initWithFormat:@"-%d:%02d", durationLabelValue / 60, durationLabelValue % 60];
        }
        [_durationLabel sizeToFit];
    }
    _durationLabel.frame = CGRectMake(padding + side - _durationLabel.frame.size.width, trackY + 12.0f, _durationLabel.frame.size.width, _durationLabel.frame.size.height);
    
    CGFloat center = padding + side / 2.0f;
    CGFloat bitrateWidth = MAX(0.0f, 2.0f * MIN(center - CGRectGetMaxX(_positionLabel.frame) - 6.0f, CGRectGetMinX(_durationLabel.frame) - center - 6.0f));
    _bitrateView.frame = CGRectMake(CGFloor(center - bitrateWidth / 2.0f), _durationLabel.frame.origin.y, bitrateWidth, _durationLabel.frame.size.height);
}

- (void)layoutControls
{
    CGFloat width = _containerView.bounds.size.width;
    CGFloat height = self.frame.size.height;
    if (width < FLT_EPSILON || height < FLT_EPSILON)
        return;
    CGFloat progress = _coverExpandProgress;
    CGFloat margin = TGMusicPlayerFullMargin;
    CGFloat small = TGMusicPlayerFullSmallCover;
    
    CGFloat bottom = height - _safeAreaInset.bottom - 4.0f;
    CGFloat modeHeight = 40.0f;
    CGFloat playSize = 60.0f;
    CGFloat skipSize = 52.0f;
    CGFloat scrubberHeight = 30.0f;
    CGFloat transportTop = bottom - modeHeight - 2.0f - playSize;
    CGFloat controlsTop = transportTop - 6.0f - scrubberHeight;
    _controlsView.frame = CGRectMake(0.0f, controlsTop, width, bottom - controlsTop);
    
    CGFloat progressHeight = [self progressHeight];
    CGFloat trackY = 6.0f;
    _scrubbingBackground.frame = CGRectMake(margin, trackY, width - margin * 2.0f, progressHeight);
    _scrubbingArea.frame = CGRectMake(0.0f, trackY + progressHeight / 2.0f - 20.0f, width, 40.0f);
    
    CGFloat buttonsY = transportTop - controlsTop;
    CGFloat spread = MIN(110.0f, (width - playSize) / 2.0f - skipSize / 2.0f - 8.0f);
    _controlPauseButton.frame = _controlPlayButton.frame = CGRectMake(CGFloor((width - playSize) / 2.0f), buttonsY, playSize, playSize);
    CGFloat skipY = buttonsY + (playSize - skipSize) / 2.0f;
    _controlBackButton.frame = CGRectMake(CGFloor(width / 2.0f - spread - skipSize / 2.0f), skipY, skipSize, skipSize);
    _controlForwardButton.frame = CGRectMake(CGFloor(width / 2.0f + spread - skipSize / 2.0f), skipY, skipSize, skipSize);
    
    CGFloat modeY = _controlsView.bounds.size.height - modeHeight;
    NSArray *modeButtons = @[_controlShuffleButton, _lyricsButton, _queueButton, _controlRepeatButton];
    CGFloat modeSpan = width - margin * 2.0f;
    for (NSUInteger i = 0; i < modeButtons.count; i++)
    {
        CGFloat center = margin + modeSpan * i / (modeButtons.count - 1);
        center = MAX(22.0f, MIN(width - 22.0f, center));
        [modeButtons[i] setFrame:CGRectMake(CGFloor(center - 22.0f), modeY, 44.0f, modeHeight)];
    }
    
    CGFloat topBar = _safeAreaInset.top;
    _arrowView.frame = CGRectMake(CGFloor((width - _arrowView.frame.size.width) / 2.0f), topBar, _arrowView.frame.size.width, _arrowView.frame.size.height);
    CGFloat actionSide = 32.0f;
    CGFloat actionsTop = topBar + 16.0f;
    _shareButton.frame = CGRectMake(width - 16.0f - actionSide, actionsTop, actionSide, actionSide);
    CGFloat buttonsLeft = CGRectGetMinX(_shareButton.frame);
    for (UIButton *button in @[_searchButton, _downloadButton, _likeButton])
    {
        if (button.hidden) {
            button.frame = CGRectZero;
            continue;
        }
        buttonsLeft -= actionSide + 10;
        button.frame = CGRectMake(buttonsLeft, actionsTop, actionSide, actionSide);
    }
    CGFloat formatWidth = MIN(150.0f, MAX(0.0f, buttonsLeft - 26.0f));
    _formatButton.frame = CGRectMake(16, actionsTop, MIN(formatWidth, CGCeil([_formatButton sizeThatFits:CGSizeMake(200, actionSide)].width)), actionSide);
    for (NSArray *pair in @[@[_shareButton, _shareGlass ?: [NSNull null]], @[_searchButton, _searchGlass ?: [NSNull null]], @[_downloadButton, _downloadGlass ?: [NSNull null]], @[_likeButton, _likeGlass ?: [NSNull null]]])
    {
        if (pair[1] == [NSNull null])
            continue;
        OGCurrentGlassView *glass = pair[1];
        glass.frame = [pair[0] frame];
        glass.cornerRadius = actionSide / 2.0f;
        glass.hidden = [pair[0] isHidden];
    }
    
    CGSize titleSize = _titleLabel.frame.size;
    CGSize performerSize = _performerLabel.frame.size;
    if (_updateLabelsLayout || titleSize.height < FLT_EPSILON)
    {
        _updateLabelsLayout = false;
        titleSize = CGSizeMake(0.0f, CGCeil(OGPlatformFontLineHeight(_titleLabel.font)));
        performerSize = CGSizeMake(0.0f, CGCeil(OGPlatformFontLineHeight(_performerLabel.font)));
    }
    CGFloat textHeight = titleSize.height + 2.0f + performerSize.height;
    
    CGFloat actionsBottom = actionsTop + actionSide;
    CGFloat textTop = controlsTop - 10.0f - textHeight;
    CGFloat coverTop = topBar + 28.0f;
    CGFloat coverSpace = textTop - 14.0f - coverTop;
    CGFloat big = MAX(small, CGFloor(MIN(MIN(width, 414.0f) - margin * 2.0f, coverSpace)));
    CGFloat bigX = CGFloor((width - big) / 2.0f);
    CGFloat bigY = coverTop + MAX(0.0f, CGFloor((coverSpace - big) / 2.0f));
    if (((!_formatButton.hidden && bigX < CGRectGetMaxX(_formatButton.frame) + 8.0f) || bigX + big > buttonsLeft - 8.0f) && bigY < actionsBottom + 10.0f)
    {
        coverTop = actionsBottom + 10.0f;
        coverSpace = textTop - 14.0f - coverTop;
        big = MAX(small, CGFloor(MIN(MIN(width, 414.0f) - margin * 2.0f, coverSpace)));
        bigX = CGFloor((width - big) / 2.0f);
        bigY = coverTop + MAX(0.0f, CGFloor((coverSpace - big) / 2.0f));
    }
    
    CGFloat headerTop = actionsBottom + 8.0f;
    CGFloat coverSide = small + (big - small) * progress;
    CGFloat coverX = margin + (bigX - margin) * progress;
    CGFloat coverY = headerTop + (bigY - headerTop) * progress;
    CGPoint coverCenter = CGPointMake(coverX + coverSide / 2.0f, coverY + coverSide / 2.0f);
    CGFloat restingHalfWidth = big * 0.5f * (1.0f - TGMusicPlayerFullFlowShrink) * (CGFloat)cos(TGMusicPlayerFullFlowAngle * M_PI / 180.0);
    _flowDistance = CGFloor(MAX(big * 0.5f + restingHalfWidth + 12.0f, width / 2.0f - TGMusicPlayerFullFlowPeek + restingHalfWidth));
    CGFloat swipe = progress > 1.0f - FLT_EPSILON ? _swipeOffset : 0.0f;
    CGRect coverBounds = CGRectMake(0.0f, 0.0f, coverSide, coverSide);
    _coverView.bounds = coverBounds;
    _coverView.center = CGPointMake(coverCenter.x + swipe, coverCenter.y);
    _coverView.layer.cornerRadius = 6.0f + 4.0f * progress;
    _coverShadow.bounds = coverBounds;
    _coverShadow.center = _coverView.center;
    _coverShadow.layer.cornerRadius = _coverView.layer.cornerRadius;
    _coverShadow.alpha = progress;
    CGFloat position = swipe / MAX(1.0f, _flowDistance);
    NSArray *flow = @[@[_previousCoverView, @(-1.0f), _previousItem ?: [NSNull null]], @[_nextCoverView, @(1.0f), _nextItem ?: [NSNull null]]];
    for (NSArray *entry in flow)
    {
        TGMusicPlayerCoverView *view = entry[0];
        CGFloat slot = position + [entry[1] floatValue];
        view.bounds = coverBounds;
        view.center = CGPointMake(coverCenter.x + slot * _flowDistance, coverCenter.y);
        bool present = entry[2] != [NSNull null];
        CGFloat visibility = 1.0f - (1.0f - TGMusicPlayerFullFlowAlpha) * MIN(1.0f, (CGFloat)fabs(slot));
        view.alpha = present ? visibility * progress : 0.0f;
    }
    _coverView.alpha = 1.0f - (1.0f - TGMusicPlayerFullFlowAlpha) * MIN(1.0f, (CGFloat)fabs(position));
    [self applyCoverTransforms];
    NSArray *incomingPalette = position < 0.0f ? _nextPalette : (position > 0.0f ? _previousPalette : nil);
    if (incomingPalette != nil && incomingPalette != _swipeBackgroundPalette)
    {
        _swipeBackgroundPalette = incomingPalette;
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        ((CAGradientLayer *)_swipeBackgroundView.layer).colors = TGMusicPlayerFullGradientColors(incomingPalette);
        [CATransaction commit];
    }
    _swipeBackgroundView.alpha = incomingPalette != nil ? MIN(1.0f, (CGFloat)fabs(position)) : 0.0f;
    
    CGFloat queueTextX = margin + small + 14.0f;
    CGFloat textX = queueTextX + (bigX - queueTextX) * progress;
    CGFloat textY = (headerTop + CGFloor((small - textHeight) / 2.0f)) * (1.0f - progress) + textTop * progress;
    CGFloat textRight = (width - margin) * (1.0f - progress) + (bigX + big) * progress;
    CGFloat textWidth = MAX(0.0f, textRight - textX);
    _titleLabel.frame = CGRectMake(textX, textY, textWidth, titleSize.height);
    _performerLabel.frame = CGRectMake(textX, textY + titleSize.height + 2.0f, textWidth, performerSize.height);
    
    if (_pluginLyricsContainer != nil)
    {
        _pluginLyricsContainer.hidden = progress < 0.7f;
        _pluginLyricsContainer.frame = CGRectMake(coverX + 8.0f, coverY + coverSide - 72.0f, MAX(0.0f, coverSide - 16.0f), 64.0f);
        _pluginLyricsScene.frame = _pluginLyricsContainer.bounds;
        _pluginLyricsLabel.frame = _pluginLyricsContainer.bounds;
    }
    
    CGFloat queueHeaderHeight = headerTop + small + 12.0f;
    CGFloat panelHeight = MAX(queueHeaderHeight, CGRectGetMaxY(_performerLabel.frame) + 8.0f);
    _panelView.frame = CGRectMake(0.0f, 0.0f, width, panelHeight);
    _separator.frame = CGRectMake(0.0f, queueHeaderHeight - TGScreenPixel, width, TGScreenPixel);
    
    CGRect contentFrame = CGRectMake(0.0f, queueHeaderHeight, width, MAX(0.0f, controlsTop - 4.0f - queueHeaderHeight));
    if (!CGRectEqualToRect(_collectionView.frame, contentFrame))
        _collectionView.frame = contentFrame;
    if (!CGRectEqualToRect(_lyricsView.frame, contentFrame))
        _lyricsView.frame = contentFrame;
    CGFloat contentAlpha = 1.0f - progress;
    _collectionView.alpha = _lyricsShown ? 0.0f : contentAlpha;
    _lyricsView.alpha = _lyricsShown ? contentAlpha : 0.0f;
    if (fabs(_collectionView.contentInset.bottom) > FLT_EPSILON)
        _collectionView.contentInset = UIEdgeInsetsZero;
    
    [self setSeparatorHidden:progress > FLT_EPSILON || _lyricsShown || _collectionView.contentOffset.y < -_collectionView.contentInset.top + FLT_EPSILON animated:true];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    if (!TGIsPad() && self.frame.size.width > self.frame.size.height && _coverExpandProgress > FLT_EPSILON)
        [self showNowPlaying:false lyrics:_lyricsShown animated:false];
    
    _dimView.frame = self.bounds;
    
    CGFloat screenWidth = TGIsPad() ? 414.0f : (self.frame.size.width - _safeAreaInset.left - _safeAreaInset.right);
    _containerView.frame = CGRectMake(floor((self.frame.size.width - screenWidth) / 2.0f), _containerView.frame.origin.y, screenWidth, self.frame.size.height + TGMusicPlayerFullSheetRadius);
    _backgroundLayer.frame = _containerView.bounds;
    _swipeBackgroundView.frame = _containerView.bounds;
    
    CGFloat collectonViewWidth = _collectionView.frame.size.width;
    [self layoutControls];
    
    if (fabs(collectonViewWidth - _collectionView.frame.size.width) > FLT_EPSILON)
        [_collectionView.collectionViewLayout invalidateLayout];
    
    [self layoutScrubbingIndicator];
}

- (UIButton *)shareButton
{
    return _shareButton;
}

@end


@implementation TGMusicPlayerCollectionView

- (void)setContentOffset:(CGPoint)contentOffset animated:(BOOL)animated
{
    [super setContentOffset:contentOffset animated:animated];
}

- (BOOL)touchesShouldCancelInContentView:(UIView *)__unused view
{
    return true;
}

@end
