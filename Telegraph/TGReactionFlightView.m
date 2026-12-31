#import "TGReactionFlightView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAnimatedStickerView.h"
#import "TGMessageReactionsLayout.h"
#import "TGOnegramPowerSaving.h"
#import "TGOnegramSettings.h"
#import "TGReactionAnimations.h"
#import "TGReactionCatalog.h"
#import "TGReactionItemView.h"

static const CGFloat TGReactionFlightElevation = 30.0f;
static const CGFloat TGReactionFlightLargeSide = 120.0f;
static const CGFloat TGReactionFlightLargeEffectOffset = 70.0f;
static const NSTimeInterval TGReactionFlightDuration = 0.2;
static const NSTimeInterval TGReactionFlightActivationDelay = 0.17;
static const NSTimeInterval TGReactionFlightEffectDelay = 0.15;
static const NSTimeInterval TGReactionFlightHandoffDelay = 0.1;
static const NSTimeInterval TGReactionFlightPlaybackDuration = 2.0;
static const NSTimeInterval TGReactionFlightShrinkDuration = 0.16;
static const NSTimeInterval TGReactionFlightTargetTimeout = 1.2;
static const NSTimeInterval TGReactionFlightArrivalTimeout = 10.0;
static const NSTimeInterval TGReactionFlightEffectStartTimeout = 1.5;
static const NSTimeInterval TGReactionFlightEffectTimeout = 8.0;
static const NSTimeInterval TGReactionFlightTrackingInterval = 1.0 / 60.0;

@implementation TGReactionFlightView
{
    NSString *_reaction;
    bool _large;
    TGReactionItemView *_itemView;
    CGFloat _itemScale;
    TGMessageReactionArrival *_arrival;
    UIView *_contentView;
    TGAnimatedStickerView *_centerView;
    TGAnimatedStickerView *_effectView;
    UIImpactFeedbackGenerator *_feedbackGenerator;
    NSTimer *_trackingTimer;
    NSUInteger _stage;
    bool _finished;
}

+ (instancetype)flightWithItemView:(TGReactionItemView *)itemView large:(bool)large hostView:(UIView *)hostView
{
    if (hostView == nil || itemView.window == nil)
        return nil;
    TGReactionFlightView *flight = [[TGReactionFlightView alloc] initWithReaction:itemView.reaction large:large hostView:hostView];
    [flight takeItemView:itemView];
    return flight;
}

+ (void)landReaction:(NSString *)reaction messageId:(int32_t)messageId peerId:(int64_t)peerId flight:(TGReactionFlightView *)flight hostView:(UIView *)hostView
{
    TGMessageReactionArrival *arrival = [TGMessageReactionArrival arrivalOfReaction:reaction messageId:messageId peerId:peerId];
    __weak TGMessageReactionArrival *weakArrival = arrival;
    __weak UIView *weakHostView = hostView;
    arrival.targetReady = ^
    {
        __strong TGMessageReactionArrival *strongArrival = weakArrival;
        __strong UIView *strongHostView = weakHostView;
        TGReactionFlightView *landingFlight = flight ?: [[TGReactionFlightView alloc] initWithReaction:reaction large:false hostView:strongHostView];
        if (landingFlight == nil || landingFlight->_finished)
            [strongArrival finish];
        else
            [landingFlight landWithArrival:strongArrival];
    };
    [flight performSelector:@selector(expireWithoutTarget) withObject:nil afterDelay:TGReactionFlightTargetTimeout];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TGReactionFlightArrivalTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
    {
        __strong TGMessageReactionArrival *strongArrival = weakArrival;
        if (strongArrival.targetReady != nil)
            [strongArrival finish];
    });
}

- (instancetype)initWithReaction:(NSString *)reaction large:(bool)large hostView:(UIView *)hostView
{
    if (hostView.window == nil)
        return nil;
    self = [super initWithFrame:hostView.bounds];
    if (self != nil)
    {
        _reaction = [reaction copy];
        _large = large;
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _contentView = [[UIView alloc] initWithFrame:CGRectZero];
        [self addSubview:_contentView];
        if (TGOnegramHapticsEnabled())
        {
            _feedbackGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [_feedbackGenerator prepare];
        }
        [hostView addSubview:self];
    }
    return self;
}

- (void)takeItemView:(TGReactionItemView *)itemView
{
    CGRect frame = [itemView convertRect:itemView.bounds toView:self];
    _itemScale = frame.size.width / itemView.side;
    _itemView = [[TGReactionItemView alloc] initWithReaction:itemView.reaction side:itemView.side renderScale:2.0f animatesAppearance:false];
    _itemView.transform = CGAffineTransformMakeScale(_itemScale, _itemScale);
    _contentView.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
    _itemView.center = CGPointZero;
    [_contentView addSubview:_itemView];
    itemView.hidden = true;
}

- (void)expireWithoutTarget
{
    if (_arrival == nil)
        [self finish];
}

#pragma mark - Landing

- (CGRect)targetFrame
{
    UIView *targetView = [_arrival targetView];
    if (targetView.window == nil || self.window == nil)
        return CGRectNull;
    return [targetView convertRect:[_arrival iconFrame] toView:self];
}

- (void)landWithArrival:(TGMessageReactionArrival *)arrival
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(expireWithoutTarget) object:nil];
    _arrival = arrival;
    _arrival.targetReady = nil;
    CGRect targetFrame = [self targetFrame];
    if (CGRectIsNull(targetFrame))
    {
        [self finish];
        return;
    }
    CGPoint origin = _contentView.center;
    CGPoint target = CGPointMake(CGRectGetMidX(targetFrame), CGRectGetMidY(targetFrame));
    _contentView.center = target;
    _trackingTimer = [NSTimer timerWithTimeInterval:TGReactionFlightTrackingInterval target:self selector:@selector(trackingTimerFired) userInfo:nil repeats:true];
    [[NSRunLoop mainRunLoop] addTimer:_trackingTimer forMode:NSRunLoopCommonModes];
    [self playActivationWithIconSide:targetFrame.size.width];
    if (_itemView == nil)
        return;
    CGFloat landedScale = [self landedSideWithIconSide:targetFrame.size.width] / _itemView.side;
    TGReactionAnimateParabola(_itemView.layer, CGPointMake(origin.x - target.x, origin.y - target.y), CGPointZero, TGReactionFlightElevation, TGReactionFlightDuration);
    CAMediaTimingFunction *linear = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    TGReactionAnimateCurve(_itemView.layer, @"transform.scale", @(_itemScale), @(landedScale), TGReactionFlightDuration, 0.0, linear);
    _itemView.transform = CGAffineTransformMakeScale(landedScale, landedScale);
    if (_centerView != nil)
    {
        TGReactionAnimateParabola(_centerView.layer, CGPointMake(origin.x - target.x, origin.y - target.y), CGPointZero, TGReactionFlightElevation, TGReactionFlightDuration);
        TGReactionAnimateCurve(_centerView.layer, @"transform.scale", @(_itemScale / landedScale), @1.0f, TGReactionFlightDuration, 0.0, linear);
    }
}

- (void)trackingTimerFired
{
    CGRect targetFrame = [self targetFrame];
    if (CGRectIsNull(targetFrame))
        [self finish];
    else
        _contentView.center = CGPointMake(CGRectGetMidX(targetFrame), CGRectGetMidY(targetFrame));
}

- (bool)isCustomReaction
{
    return [TGMessageReactionItem isCustomReaction:_reaction];
}

- (CGFloat)landedSideWithIconSide:(CGFloat)iconSide
{
    if ([self isCustomReaction])
        return iconSide;
    return _large ? TGReactionFlightLargeSide : iconSide * 2.0f;
}

- (TGAnimatedStickerView *)addStickerViewWithDocument:(TGDocumentMediaAttachment *)document side:(CGFloat)side
{
    if (document == nil)
        return nil;
    TGAnimatedStickerView *stickerView = [[TGAnimatedStickerView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, side, side)];
    stickerView.center = CGPointZero;
    stickerView.playing = false;
    stickerView.loops = false;
    stickerView.ignoresPlayingLimit = true;
    [stickerView setDocument:document placeholderUri:nil];
    [_contentView addSubview:stickerView];
    return stickerView;
}

- (void)playActivationWithIconSide:(CGFloat)iconSide
{
    TGReactionEntry *entry = [TGReactionCatalog entryForReaction:_reaction];
    CGFloat side = [self landedSideWithIconSide:iconSide];
    NSUInteger stage = ++_stage;
    if ([TGReactionCatalog animationsEnabled])
        _centerView = [self addStickerViewWithDocument:_large ? entry.activateAnimation : entry.centerAnimation side:side];
    if (_centerView != nil && _itemView != nil)
    {
        _centerView.hidden = true;
        __weak TGReactionFlightView *weakSelf = self;
        _centerView.readyBlock = ^
        {
            [weakSelf replaceItemWithCenter];
        };
        if (_centerView.contentReady)
            [self replaceItemWithCenter];
    }
    if (![TGOnegramPowerSaving restricts:TGOnegramPowerSavingOptionEffects])
    {
        CGFloat effectSide = _large ? side * 2.0f : side * 3.0f;
        _effectView = [self addStickerViewWithDocument:_large ? entry.effectAnimation : entry.aroundAnimation side:effectSide];
        _effectView.hidden = true;
        if (_large)
        {
            bool incoming = _contentView.center.x < self.bounds.size.width / 2.0f;
            _effectView.center = CGPointMake(incoming ? TGReactionFlightLargeEffectOffset : -TGReactionFlightLargeEffectOffset, 0.0f);
            if (incoming)
                _effectView.transform = CGAffineTransformMakeScale(-1.0f, 1.0f);
        }
    }
    [self performStage:stage afterDelay:TGReactionFlightActivationDelay selector:@selector(startCenterPlayback)];
    [self performStage:stage afterDelay:TGReactionFlightEffectDelay selector:@selector(startEffectPlayback)];
    [self performStage:stage afterDelay:TGReactionFlightDuration + TGReactionFlightHandoffDelay selector:@selector(reachTarget)];
}

- (void)performStage:(NSUInteger)stage afterDelay:(NSTimeInterval)delay selector:(SEL)selector
{
    __weak TGReactionFlightView *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
    {
        __strong TGReactionFlightView *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_finished || strongSelf->_stage != stage)
            return;
        [strongSelf performSelector:selector withObject:nil afterDelay:0.0 inModes:@[NSRunLoopCommonModes]];
    });
}

- (void)replaceItemWithCenter
{
    if (!_centerView.hidden)
        return;
    _centerView.hidden = false;
    _itemView.layer.opacity = 0.0f;
    TGReactionAnimateCurve(_itemView.layer, @"opacity", @1.0f, @0.0f, TGReactionFlightDuration, 0.0, nil);
}

- (void)startCenterPlayback
{
    [_centerView restart];
}

- (void)startEffectPlayback
{
    if (_effectView == nil)
        return;
    __weak TGReactionFlightView *weakSelf = self;
    _effectView.playbackFinished = ^
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [weakSelf removeEffect];
        });
    };
    _effectView.hidden = false;
    [_effectView restart];
    [self performStage:_stage afterDelay:TGReactionFlightEffectStartTimeout selector:@selector(removeStalledEffect)];
    [self performStage:_stage afterDelay:TGReactionFlightEffectTimeout selector:@selector(removeEffect)];
}

- (void)removeStalledEffect
{
    if (!_effectView.playbackAdvanced)
        [self removeEffect];
}

- (void)removeEffect
{
    [_effectView removeFromSuperview];
    _effectView = nil;
    [self finishIfIdle];
}

- (void)reachTarget
{
    [_feedbackGenerator impactOccurred];
    [_itemView removeFromSuperview];
    _itemView = nil;
    if (_centerView.contentReady)
        [self performStage:_stage afterDelay:TGReactionFlightPlaybackDuration - TGReactionFlightDuration - TGReactionFlightHandoffDelay selector:@selector(completeCenterPlayback)];
    else
        [self revealIcon];
}

- (void)completeCenterPlayback
{
    if (!_large)
    {
        [self revealIcon];
        return;
    }
    CGFloat iconSide = [_arrival iconFrame].size.width;
    TGReactionAnimateCurve(_centerView.layer, @"transform.scale", @1.0f, @(iconSide / _centerView.bounds.size.width), TGReactionFlightShrinkDuration, 0.0, nil);
    _centerView.transform = CGAffineTransformMakeScale(iconSide / _centerView.bounds.size.width, iconSide / _centerView.bounds.size.width);
    [self performStage:_stage afterDelay:TGReactionFlightShrinkDuration selector:@selector(repeatAsSmall)];
}

- (void)repeatAsSmall
{
    [_centerView removeFromSuperview];
    _centerView = nil;
    [_effectView removeFromSuperview];
    _effectView = nil;
    _large = false;
    [self playActivationWithIconSide:[_arrival iconFrame].size.width];
}

- (void)revealIcon
{
    [_centerView removeFromSuperview];
    _centerView = nil;
    _arrival.iconHidden = false;
    [self finishIfIdle];
}

- (void)finishIfIdle
{
    if (_centerView == nil && _effectView == nil && _itemView == nil)
        [self finish];
}

- (void)finish
{
    if (_finished)
        return;
    _finished = true;
    [_trackingTimer invalidate];
    _trackingTimer = nil;
    [_arrival finish];
    if (_itemView == nil || self.window == nil)
    {
        [self removeFromSuperview];
        return;
    }
    [UIView animateWithDuration:TGReactionFlightDuration animations:^
    {
        self.alpha = 0.0f;
    } completion:^(__unused BOOL finished)
    {
        [self removeFromSuperview];
    }];
}

@end
