#import "OGTorrentAlbum.h"
#import "TGMaterialMusicPlayerView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGAppDelegate.h"
#import "TGDatabase.h"
#import "TGMaterialBundle.h"
#import "TGMaterialMusicPlayerMiniView.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGRootController.h"
#import "TGTelegraph.h"

static const CGFloat TGMaterialMusicPlayerDimAlpha = 51.0f / 255.0f;
static const CGFloat TGMaterialMusicPlayerCornerRadius = 28.0f;
static const CGFloat TGMaterialMusicPlayerCornerDistance = 56.0f;
static const CGFloat TGMaterialMusicPlayerDismissVelocity = 1166.0f;
static const NSTimeInterval TGMaterialMusicPlayerOpenDuration = 0.4;
static const NSTimeInterval TGMaterialMusicPlayerCloseDuration = 0.25;
static const NSTimeInterval TGMaterialMusicPlayerReturnDuration = 0.2;
static const NSTimeInterval TGMaterialMusicPlayerMorphOpenDuration = 0.42;
static const NSTimeInterval TGMaterialMusicPlayerMorphCloseDuration = 0.38;
static const NSTimeInterval TGMaterialMusicPlayerFrameWaitLimit = 0.5;
static const NSTimeInterval TGMaterialMusicPlayerPreparationDelay = 1.0;
static const unsigned long long TGMaterialMusicPlayerPreparationMemory = 384ull * 1024ull * 1024ull;

@interface TGMaterialMusicPlayerView () <OGMaterialPlayerDelegate, UIGestureRecognizerDelegate>
{
    TGPresentation *_presentation;
    UIView *_dimView;
    UIView *_sheetContainer;
    UIView<OGMaterialPlayer> *_sheetView;
    UIView *_morphOverlay;
    UIPanGestureRecognizer *_panRecognizer;

    SMetaDisposable *_statusDisposable;
    SMetaDisposable *_playlistDisposable;
    SMetaDisposable *_artworkDisposable;

    TGMusicPlayerStatus *_status;
    CGFloat _sheetOffset;
    bool _presented;
    bool _transitionStarted;
    bool _dismissing;
}

@end

@implementation TGMaterialMusicPlayerView

static UIView<OGMaterialPlayer> *TGMaterialMusicPlayerSharedSheetView = nil;
static id<NSObject, NSCopying> TGMaterialMusicPlayerSharedCoverKey = nil;
static bool TGMaterialMusicPlayerPreparing = false;

+ (bool)enabled
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingPlayerMaterial] && [TGMaterialBundle available];
}

+ (void)preload
{
    if ([self enabled])
        [TGMaterialBundle loadInBackground:nil];
}

+ (void)prepareForPresentation
{
    if (TGMaterialMusicPlayerPreparing || TGMaterialMusicPlayerSharedSheetView != nil || ![self enabled])
        return;
    if ([NSProcessInfo processInfo].physicalMemory < TGMaterialMusicPlayerPreparationMemory)
        return;
    TGMaterialMusicPlayerPreparing = true;
    [TGMaterialBundle loadInBackground:^
    {
        [self performSelector:@selector(prepareInterface) withObject:nil afterDelay:TGMaterialMusicPlayerPreparationDelay];
    }];
}

+ (void)prepareInterface
{
    Class<OGMaterialRuntime> runtime = [TGMaterialBundle loadedRuntime];
    if (runtime == nil || TGMaterialMusicPlayerSharedSheetView != nil)
    {
        TGMaterialMusicPlayerPreparing = false;
        return;
    }
    [runtime preparePlayerWithCompletion:^
    {
        [self performSelector:@selector(prepareSheetView) withObject:nil afterDelay:0.0];
    }];
}

+ (void)prepareSheetView
{
    TGMaterialMusicPlayerPreparing = false;
    UIView *rootView = TGAppDelegateInstance.rootController.view;
    UIWindow *window = rootView.window;
    if (TGMaterialMusicPlayerSharedSheetView != nil || window == nil || [UIApplication sharedApplication].applicationState != UIApplicationStateActive)
        return;
    UIView<OGMaterialPlayer> *sheetView = [self sharedSheetViewWithFrame:rootView.bounds];
    sheetView.userInteractionEnabled = false;
    [window insertSubview:sheetView atIndex:0];
    [sheetView performAfterNextFrame:^
    {
        if (sheetView.superview == window)
            [sheetView removeFromSuperview];
    }];
}

+ (UIView<OGMaterialPlayer> *)sharedSheetViewWithFrame:(CGRect)frame
{
    if (TGMaterialMusicPlayerSharedSheetView == nil)
        TGMaterialMusicPlayerSharedSheetView = [[TGMaterialBundle runtime] playerViewWithFrame:frame];
    [TGMaterialMusicPlayerSharedSheetView removeFromSuperview];
    TGMaterialMusicPlayerSharedSheetView.frame = frame;
    return TGMaterialMusicPlayerSharedSheetView;
}

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _presentation = presentation;

        _dimView = [[UIView alloc] initWithFrame:self.bounds];
        _dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dimView.backgroundColor = [UIColor blackColor];
        _dimView.alpha = 0.0f;
        [self addSubview:_dimView];

        _sheetContainer = [[UIView alloc] initWithFrame:self.bounds];
        _sheetContainer.hidden = true;
        [self addSubview:_sheetContainer];

        _sheetView = [TGMaterialMusicPlayerView sharedSheetViewWithFrame:_sheetContainer.bounds];
        _sheetView.delegate = self;
        [_sheetView setStateValue:@false forKey:OGMaterialPlayerStatePresented];
        _sheetView.userInteractionEnabled = true;
        _sheetView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_sheetContainer addSubview:_sheetView];

        _morphOverlay = [[UIView alloc] initWithFrame:_sheetContainer.bounds];
        _morphOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _morphOverlay.userInteractionEnabled = false;
        _morphOverlay.hidden = true;
        [_sheetContainer addSubview:_morphOverlay];

        [self applyStaticState];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateDownload) name:OGTorrentAlbumSavesChanged object:nil];

        _panRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        _panRecognizer.delegate = self;
        [self addGestureRecognizer:_panRecognizer];

        __weak TGMaterialMusicPlayerView *weakSelf = self;
        _statusDisposable = [[SMetaDisposable alloc] init];
        [_statusDisposable setDisposable:[[[TGTelegraphInstance.musicPlayer playingStatus] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
        {
            __strong TGMaterialMusicPlayerView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setStatus:status];
        }]];

        _playlistDisposable = [[SMetaDisposable alloc] init];
        [_playlistDisposable setDisposable:[[[TGTelegraphInstance.musicPlayer playlist] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerPlaylist *playlist)
        {
            __strong TGMaterialMusicPlayerView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setPlaylist:playlist];
        }]];

        _artworkDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_sheetView.delegate == self)
        _sheetView.delegate = nil;
    [_statusDisposable dispose];
    [_playlistDisposable dispose];
    [_artworkDisposable dispose];
}

- (void)applyStaticState
{
    [_sheetView setStateValue:@(_presentation.pallete.isDark) forKey:OGMaterialPlayerStateDark];
    UIColor *accentColor = _presentation.pallete.accentColor;
    if (accentColor != nil)
        [_sheetView setStateValue:accentColor forKey:OGMaterialPlayerStateFallbackSeed];
    [self applyInsets];
}

- (void)applyInsets
{
    [_sheetView setStateValue:@(_safeAreaInset.top) forKey:OGMaterialPlayerStateInsetTop];
    [_sheetView setStateValue:@(_safeAreaInset.bottom) forKey:OGMaterialPlayerStateInsetBottom];
    [_sheetView setStateValue:@(_safeAreaInset.left) forKey:OGMaterialPlayerStateInsetLeft];
    [_sheetView setStateValue:@(_safeAreaInset.right) forKey:OGMaterialPlayerStateInsetRight];
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    [self applyInsets];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGAffineTransform transform = _sheetContainer.transform;
    _sheetContainer.transform = CGAffineTransformIdentity;
    _sheetContainer.frame = self.bounds;
    _sheetContainer.transform = transform;
}

- (CGRect)actionsSourceRect
{
    CGFloat width = self.bounds.size.width;
    return CGRectMake(width - _safeAreaInset.right - 12.0f - 48.0f, _safeAreaInset.top + 4.0f, 48.0f, 48.0f);
}

- (NSString *)sourceTitleForItem:(TGMusicPlayerItem *)item
{
    int64_t peerId = item.conversationId;
    if (peerId == 0)
        return nil;
    if (peerId == TGTelegraphInstance.clientUserId)
        return TGLocalized(@"DialogList.SavedMessages");
    if (TGPeerIdIsUser(peerId))
        return [TGDatabaseInstance() loadUser:peerId].displayName;
    return [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle;
}

- (void)updateDownload
{
    if (_sheetView.delegate != self) return;
    OGTorrentTrack *track = [TGMusicPlayer manualDownloadForItem:_status.item];
    [_sheetView setStateValue:track ? (track.saveProgress ? @"saving" : @"available") : @"" forKey:OGMaterialPlayerStateDownload];
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerStatus *previousStatus = _status;
    _status = status;
    if (status.item != previousStatus.item) [self updateDownload];

    if (status == nil)
        return;

    bool itemChanged = !TGObjectCompare(status.item.key, previousStatus.item.key);
    bool itemDownloaded = !itemChanged && status.downloadedStatus.downloaded && !previousStatus.downloadedStatus.downloaded;

    if (itemChanged)
    {
        NSString *title = status.item.title.length != 0 ? status.item.title : TGLocalized(@"OnegramPlayer.UnknownTrack");
        NSString *performer = status.item.performer.length != 0 ? status.item.performer : TGLocalized(@"OnegramPlayer.UnknownArtist");
        NSString *sourceTitle = [self sourceTitleForItem:status.item];
        [_sheetView setStateValue:title forKey:OGMaterialPlayerStateTitle];
        [_sheetView setStateValue:performer forKey:OGMaterialPlayerStatePerformer];
        [_sheetView setStateValue:sourceTitle.length != 0 ? TGLocalized(@"OnegramPlayer.FromChat") : @"" forKey:OGMaterialPlayerStateSourceLabel];
        [_sheetView setStateValue:sourceTitle ?: @"" forKey:OGMaterialPlayerStateSourceTitle];
    }

    if (itemChanged || status.duration != previousStatus.duration)
        [_sheetView setStateValue:[TGMusicPlayer formatForStatus:status] ?: @"" forKey:OGMaterialPlayerStateFormat];

    if (itemChanged || itemDownloaded)
    {
        bool coverLoaded = TGObjectCompare(TGMaterialMusicPlayerSharedCoverKey, status.item.key);
        if (previousStatus == nil && !coverLoaded)
        {
            TGMaterialMusicPlayerSharedCoverKey = nil;
            [_sheetView setCoverImage:nil];
        }
        if (itemDownloaded || !coverLoaded)
            [self loadArtworkForItem:status.item];
    }

    NSTimeInterval epochNow = [[NSDate date] timeIntervalSince1970];
    NSTimeInterval stamp = status.timestamp > 0 ? epochNow - (CACurrentMediaTime() - status.timestamp) : epochNow;

    [_sheetView setStateValue:@(status.duration) forKey:OGMaterialPlayerStateDuration];
    [_sheetView setStateValue:@(status.offset * status.duration) forKey:OGMaterialPlayerStatePosition];
    [_sheetView setStateValue:@(stamp) forKey:OGMaterialPlayerStatePositionTimestamp];
    [_sheetView setStateValue:@(MAX(0.1f, status.rate)) forKey:OGMaterialPlayerStateRate];
    [_sheetView setStateValue:@(!status.paused) forKey:OGMaterialPlayerStatePlaying];
    [_sheetView setStateValue:@(status.orderType == TGMusicPlayerOrderTypeShuffle) forKey:OGMaterialPlayerStateShuffle];
    [_sheetView setStateValue:@(status.orderType == TGMusicPlayerOrderTypeOldestFirst) forKey:OGMaterialPlayerStateReversed];
    [_sheetView setStateValue:@(status.repeatType == TGMusicPlayerRepeatTypeAll) forKey:OGMaterialPlayerStateRepeat];
    [_sheetView setStateValue:@(status.repeatType == TGMusicPlayerRepeatTypeOne) forKey:OGMaterialPlayerStateRepeatOne];
}

- (void)loadArtworkForItem:(TGMusicPlayerItem *)item
{
    __weak TGMaterialMusicPlayerView *weakSelf = self;
    id<NSObject, NSCopying> itemKey = item.key;
    SSignal *artwork = [[[TGMusicPlayerItemSignals albumArtForItem:item thumbnail:false] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:nil];
    }] deliverOn:[SQueue mainQueue]];
    [_artworkDisposable setDisposable:[artwork startWithNext:^(id image)
    {
        __strong TGMaterialMusicPlayerView *strongSelf = weakSelf;
        if (strongSelf == nil || !TGObjectCompare(strongSelf->_status.item.key, itemKey))
            return;
        UIImage *cover = [image isKindOfClass:[UIImage class]] ? image : nil;
        TGMaterialMusicPlayerSharedCoverKey = cover != nil ? itemKey : nil;
        [strongSelf->_sheetView setCoverImage:cover];
    }]];
}

- (void)setPlaylist:(TGMusicPlayerPlaylist *)playlist
{
    if (playlist.voice)
    {
        [self dismissAnimated:true completion:nil];
        return;
    }

    if (!_presented && !_dismissing)
    {
        _presented = true;
        __weak TGMaterialMusicPlayerView *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [weakSelf presentSheet];
        });
    }
}

- (CGFloat)cornerRadiusForOffset:(CGFloat)offset
{
    return TGMaterialMusicPlayerCornerRadius * MAX(0.0f, MIN(1.0f, offset / TGMaterialMusicPlayerCornerDistance));
}

- (CGFloat)dimAlphaForOffset:(CGFloat)offset
{
    CGFloat height = MAX(1.0f, self.bounds.size.height);
    return TGMaterialMusicPlayerDimAlpha * MAX(0.0f, MIN(1.0f, 1.0f - offset / height));
}

- (void)setSheetOffset:(CGFloat)offset
{
    _sheetOffset = offset;
    _sheetContainer.transform = CGAffineTransformMakeTranslation(0.0f, offset);
    _dimView.alpha = [self dimAlphaForOffset:offset];
    CGFloat radius = [self cornerRadiusForOffset:offset];
    _sheetContainer.layer.cornerRadius = radius;
    _sheetContainer.layer.masksToBounds = radius > 0.0f;
}

- (void)animateSheetFrom:(CGFloat)fromOffset to:(CGFloat)toOffset duration:(NSTimeInterval)duration timing:(CAMediaTimingFunction *)timing completion:(void (^)(void))completion
{
    CGFloat fromRadius = [self cornerRadiusForOffset:fromOffset];
    CGFloat fromDim = [self dimAlphaForOffset:fromOffset];

    [self setSheetOffset:toOffset];
    CALayer *sheetLayer = _sheetContainer.layer;
    sheetLayer.masksToBounds = fromRadius > 0.0f || sheetLayer.cornerRadius > 0.0f;

    [CATransaction begin];
    [CATransaction setCompletionBlock:^
    {
        sheetLayer.masksToBounds = sheetLayer.cornerRadius > 0.0f;
        if (completion != nil)
            completion();
    }];

    CABasicAnimation *position = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    position.fromValue = @(fromOffset);
    position.toValue = @(toOffset);
    position.duration = duration;
    position.timingFunction = timing;
    [sheetLayer addAnimation:position forKey:@"sheetOffset"];

    CABasicAnimation *corner = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
    corner.fromValue = @(fromRadius);
    corner.toValue = @(sheetLayer.cornerRadius);
    corner.duration = duration;
    corner.timingFunction = timing;
    [sheetLayer addAnimation:corner forKey:@"sheetCorner"];

    [self animateDimFrom:fromDim duration:duration timing:timing];

    [CATransaction commit];
}

- (void)animateDimFrom:(CGFloat)fromDim duration:(NSTimeInterval)duration timing:(CAMediaTimingFunction *)timing
{
    CABasicAnimation *dim = [CABasicAnimation animationWithKeyPath:@"opacity"];
    dim.fromValue = @(fromDim);
    dim.toValue = @(_dimView.alpha);
    dim.duration = duration;
    dim.timingFunction = timing;
    [_dimView.layer addAnimation:dim forKey:@"sheetDim"];
}

- (bool)transitionSourceAvailable
{
    TGMaterialMusicPlayerMiniView *source = _transitionSource;
    return source != nil && source.window == self.window && source.visible && !source.hidden;
}

- (CGRect)transitionSourceRect
{
    TGMaterialMusicPlayerMiniView *source = _transitionSource;
    return [source convertRect:source.cardFrame toView:self];
}

- (void)morphFromRect:(CGRect)fromRect fromRadius:(CGFloat)fromRadius toRect:(CGRect)toRect toRadius:(CGFloat)toRadius overlayFrom:(CGFloat)overlayFrom overlayTo:(CGFloat)overlayTo dimFrom:(CGFloat)dimFrom duration:(NSTimeInterval)duration completion:(void (^)(void))completion
{
    CAMediaTimingFunction *timing = [CAMediaTimingFunction functionWithControlPoints:0.2f :0.0f :0.0f :1.0f];
    TGMaterialMusicPlayerMiniView *source = _transitionSource;

    _sheetContainer.transform = CGAffineTransformIdentity;
    _sheetContainer.layer.cornerRadius = 0.0f;
    _sheetContainer.layer.masksToBounds = false;

    CAShapeLayer *mask = [CAShapeLayer layer];
    mask.frame = _sheetContainer.bounds;
    CGPathRef fromPath = [UIBezierPath bezierPathWithRoundedRect:fromRect cornerRadius:fromRadius].CGPath;
    CGPathRef toPath = [UIBezierPath bezierPathWithRoundedRect:toRect cornerRadius:toRadius].CGPath;
    mask.path = toPath;
    _sheetContainer.layer.mask = mask;

    _morphOverlay.backgroundColor = source.cardColor;
    _morphOverlay.hidden = false;
    _morphOverlay.alpha = overlayTo;

    __weak TGMaterialMusicPlayerView *weakSelf = self;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^
    {
        __strong TGMaterialMusicPlayerView *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_sheetContainer.layer.mask = nil;
            strongSelf->_morphOverlay.hidden = true;
        }
        if (completion != nil)
            completion();
    }];

    CABasicAnimation *pathAnimation = [CABasicAnimation animationWithKeyPath:@"path"];
    pathAnimation.fromValue = (__bridge id)fromPath;
    pathAnimation.toValue = (__bridge id)toPath;
    pathAnimation.duration = duration;
    pathAnimation.timingFunction = timing;
    [mask addAnimation:pathAnimation forKey:@"morph"];

    CAKeyframeAnimation *overlay = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    overlay.values = overlayFrom > overlayTo ? @[@(overlayFrom), @(overlayTo), @(overlayTo)] : @[@(overlayFrom), @(overlayFrom), @(overlayTo)];
    overlay.keyTimes = @[@0.0, @0.5, @1.0];
    overlay.duration = duration;
    [_morphOverlay.layer addAnimation:overlay forKey:@"morph"];

    [self animateDimFrom:dimFrom duration:duration timing:timing];

    [CATransaction commit];
}

- (void)presentSheet
{
    if (_dismissing)
        return;
    [_sheetView setStateValue:@true forKey:OGMaterialPlayerStatePresented];
    [self applyTransitionStart];
    _sheetContainer.hidden = false;
    __weak TGMaterialMusicPlayerView *weakSelf = self;
    [_sheetView performAfterNextFrame:^
    {
        [weakSelf startTransition];
    }];
    [self performSelector:@selector(startTransition) withObject:nil afterDelay:TGMaterialMusicPlayerFrameWaitLimit inModes:@[NSRunLoopCommonModes]];
}

- (void)applyTransitionStart
{
    if (![self transitionSourceAvailable])
    {
        [self setSheetOffset:self.bounds.size.height];
        return;
    }
    CAShapeLayer *mask = [CAShapeLayer layer];
    mask.frame = _sheetContainer.bounds;
    mask.path = [UIBezierPath bezierPathWithRoundedRect:[self transitionSourceRect] cornerRadius:_transitionSource.cardRadius].CGPath;
    _sheetContainer.layer.mask = mask;
    _morphOverlay.backgroundColor = _transitionSource.cardColor;
    _morphOverlay.alpha = 1.0f;
    _morphOverlay.hidden = false;
}

- (void)startTransition
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(startTransition) object:nil];
    if (_transitionStarted || _dismissing)
        return;
    _transitionStarted = true;
    if ([self transitionSourceAvailable])
    {
        CGRect cardRect = [self transitionSourceRect];
        [_transitionSource setTransitionHidden:true];
        [self setSheetOffset:0.0f];
        [self morphFromRect:cardRect fromRadius:_transitionSource.cardRadius toRect:self.bounds toRadius:0.0f overlayFrom:1.0f overlayTo:0.0f dimFrom:0.0f duration:TGMaterialMusicPlayerMorphOpenDuration completion:nil];
        return;
    }
    _sheetContainer.layer.mask = nil;
    _morphOverlay.hidden = true;
    [self animateSheetFrom:self.bounds.size.height to:0.0f duration:TGMaterialMusicPlayerOpenDuration timing:[CAMediaTimingFunction functionWithControlPoints:0.23f :1.0f :0.32f :1.0f] completion:nil];
}

- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion
{
    if (_dismissing)
        return;
    _dismissing = true;

    __weak TGMaterialMusicPlayerView *weakSelf = self;
    void (^finish)(void) = ^
    {
        __strong TGMaterialMusicPlayerView *strongSelf = weakSelf;
        [strongSelf->_transitionSource setTransitionHidden:false];
        if (strongSelf.dismissed != nil)
            strongSelf.dismissed();
        if (completion != nil)
            completion();
    };

    if (!animated || !_transitionStarted)
    {
        finish();
        return;
    }

    if ([self transitionSourceAvailable])
    {
        CGRect fromRect = CGRectOffset(self.bounds, 0.0f, _sheetOffset);
        CGFloat fromRadius = [self cornerRadiusForOffset:_sheetOffset];
        CGFloat fromDim = _dimView.alpha;
        [_sheetContainer.layer removeAllAnimations];
        [_dimView.layer removeAllAnimations];
        _dimView.alpha = 0.0f;
        _sheetContainer.transform = CGAffineTransformIdentity;
        _sheetOffset = 0.0f;
        [self morphFromRect:fromRect fromRadius:fromRadius toRect:[self transitionSourceRect] toRadius:_transitionSource.cardRadius overlayFrom:0.0f overlayTo:1.0f dimFrom:fromDim duration:TGMaterialMusicPlayerMorphCloseDuration completion:^
        {
            __strong TGMaterialMusicPlayerView *strongSelf = weakSelf;
            strongSelf->_sheetContainer.hidden = true;
            finish();
        }];
        return;
    }

    [self animateSheetFrom:_sheetOffset to:self.bounds.size.height duration:TGMaterialMusicPlayerCloseDuration timing:[CAMediaTimingFunction functionWithControlPoints:0.25f :0.1f :0.25f :1.0f] completion:finish];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    if (gestureRecognizer != _panRecognizer)
        return true;
    if (_dismissing || !_transitionStarted || _sheetContainer.hidden || _sheetContainer.layer.mask != nil)
        return false;
    CGPoint velocity = [_panRecognizer velocityInView:self];
    if (velocity.y <= 0.0f || fabs(velocity.y) < fabs(velocity.x))
        return false;
    return [_sheetView allowsSheetDragAtPoint:[_panRecognizer locationInView:_sheetView]];
}

- (void)handlePan:(UIPanGestureRecognizer *)recognizer
{
    switch (recognizer.state)
    {
        case UIGestureRecognizerStateBegan:
            [_sheetContainer.layer removeAnimationForKey:@"sheetOffset"];
            [_sheetContainer.layer removeAnimationForKey:@"sheetCorner"];
            [_dimView.layer removeAnimationForKey:@"sheetDim"];
            break;
        case UIGestureRecognizerStateChanged:
            [self setSheetOffset:MAX(0.0f, [recognizer translationInView:self].y)];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        {
            CGFloat velocity = [recognizer velocityInView:self].y;
            bool dismiss = recognizer.state == UIGestureRecognizerStateEnded && (velocity >= TGMaterialMusicPlayerDismissVelocity || _sheetOffset >= self.bounds.size.height / 3.0f);
            if (dismiss)
                [self dismissAnimated:true completion:nil];
            else
                [self animateSheetFrom:_sheetOffset to:0.0f duration:TGMaterialMusicPlayerReturnDuration timing:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut] completion:nil];
            break;
        }
        default:
            break;
    }
}

- (void)materialPlayer:(UIView<OGMaterialPlayer> *)__unused player performAction:(NSString *)action payload:(NSDictionary *)payload
{
    TGMusicPlayer *musicPlayer = TGTelegraphInstance.musicPlayer;
    if ([action isEqualToString:OGMaterialPlayerActionClose])
        [self dismissAnimated:true completion:nil];
    else if ([action isEqualToString:OGMaterialPlayerActionPlayPause])
        [musicPlayer controlPlayPause];
    else if ([action isEqualToString:OGMaterialPlayerActionNext])
        [musicPlayer controlNext];
    else if ([action isEqualToString:OGMaterialPlayerActionPrevious])
        [musicPlayer controlPrevious];
    else if ([action isEqualToString:OGMaterialPlayerActionSeek])
        [musicPlayer controlSeekToPosition:(CGFloat)[[payload objectForKey:@"progress"] doubleValue]];
    else if ([action isEqualToString:OGMaterialPlayerActionShuffle])
        [musicPlayer controlOrder];
    else if ([action isEqualToString:OGMaterialPlayerActionRepeat])
        [musicPlayer controlRepeat];
    else if ([action isEqualToString:OGMaterialPlayerActionDownload])
        [TGMusicPlayer toggleDownloadForItem:_status.item];
    else if ([action isEqualToString:OGMaterialPlayerActionVersions] && self.versionsPressed)
        self.versionsPressed(_sheetView, CGRectMake([payload[@"x"] floatValue], [payload[@"y"] floatValue], [payload[@"width"] floatValue], [payload[@"height"] floatValue]));
    else if ([action isEqualToString:OGMaterialPlayerActionMore] && self.actionsPressed != nil)
        self.actionsPressed();
}

@end
