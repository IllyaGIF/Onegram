#import "TGPeerWalletController.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGOverlayControllerWindow.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGUser.h"

#import <QuartzCore/QuartzCore.h>

#import "TGLegacyComponentsContext.h"
#import "TGAppDelegate.h"
#import "TGPresentation.h"
#import "TGWalletCard.h"
#import "TGWalletCardView.h"
#import "TGWalletReceiveView.h"
#import "TGWalletInfoView.h"
#import "TGOnegramCardOverlay.h"

static const CGFloat TGPeerWalletButtonHeight = 52.0f;
static const double TGPeerWalletOpenDuration = 0.65;
static const double TGPeerWalletCloseDuration = 0.38;
static const double TGPeerWalletGyroscopeDuration = 0.32;
static const CGFloat TGPeerWalletFlightCameraDistance = 4800.0f;

static double TGPeerWalletClamp01(double value)
{
    return MAX(0.0, MIN(1.0, value));
}

static double TGPeerWalletLerp(double a, double b, double t)
{
    return a + (b - a) * t;
}

static double TGPeerWalletCubicBezier(double x1, double y1, double x2, double y2, double progress)
{
    if (progress <= 0.0)
        return 0.0;
    if (progress >= 1.0)
        return 1.0;
    double t = progress;
    for (int index = 0; index < 8; index++)
    {
        double inverse = 1.0 - t;
        double x = 3.0 * inverse * inverse * t * x1 + 3.0 * inverse * t * t * x2 + t * t * t - progress;
        double derivative = 3.0 * inverse * inverse * x1 + 6.0 * inverse * t * (x2 - x1) + 3.0 * t * t * (1.0 - x2);
        if (fabs(x) < 1e-6 || fabs(derivative) < 1e-6)
            break;
        t = TGPeerWalletClamp01(t - x / derivative);
    }
    double inverse = 1.0 - t;
    return 3.0 * inverse * inverse * t * y1 + 3.0 * inverse * t * t * y2 + t * t * t;
}

static double TGPeerWalletSpring(double t)
{
    double damping = 0.75;
    double omega = 10.0;
    double omegaD = omega * sqrt(1.0 - damping * damping);
    double envelope = exp(-damping * omega * t);
    return 1.0 - envelope * (cos(omegaD * t) + damping * omega / omegaD * sin(omegaD * t));
}

@protocol TGPeerWalletDisplayLinkClient <NSObject>

- (void)displayLinkTick:(CFTimeInterval)timestamp;

@end

@interface TGPeerWalletDisplayLinkTarget : NSObject

@property (nonatomic, weak) id<TGPeerWalletDisplayLinkClient> target;

- (void)displayLinkFired:(CADisplayLink *)displayLink;

@end

@implementation TGPeerWalletDisplayLinkTarget

- (void)displayLinkFired:(CADisplayLink *)displayLink
{
    id<TGPeerWalletDisplayLinkClient> target = _target;
    [target displayLinkTick:displayLink.timestamp];
}

@end

@interface TGPeerWalletPassthroughView : UIView

@end

@implementation TGPeerWalletPassthroughView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *result = [super hitTest:point withEvent:event];
    return result == self ? nil : result;
}

@end

@interface TGPeerWalletRootView : UIView

@property (nonatomic, copy) void (^layoutBlock)(void);

@end

@implementation TGPeerWalletRootView

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (_layoutBlock != nil)
        _layoutBlock();
}

@end

@interface TGPeerWalletController () <TGPeerWalletDisplayLinkClient>
{
    TGUser *_user;
    TGWalletCard *_walletCard;
    bool _isSelf;
    bool _dark;
    CGRect _sourceRect;
    bool _hasSourceRect;

    UIView *_backgroundView;
    UIButton *_dimView;
    UILabel *_noticeLabel;
    TGWalletCardView *_cardView;
    TGModernButton *_actionButton;

    SMetaDisposable *_rateDisposable;
    NSNumber *_gramUsdRate;
    bool _presented;
    bool _dismissing;
    CGRect _cardFrame;

    TGPeerWalletPassthroughView *_cardClipView;
    CADisplayLink *_displayLink;
    double _progress;
    double _progressFrom;
    double _progressTo;
    double _progressStart;
    double _progressDuration;
    bool _progressAnimating;
    bool _springy;
    double _gyroscope;
    double _gyroscopeFrom;
    double _gyroscopeStart;
    bool _gyroscopeAnimating;
    void (^_progressCompletion)(void);

    double _perfAnimationStart;
    double _perfLastTimestamp;
    int _perfFrames;
    int _perfLong20;
    int _perfLong34;
    double _perfIntervalMax;
    double _perfIntervalTotal;
    double _perfUpdateMax;
    double _perfUpdateTotal;
    int _perfUpdates;
}

@end

@implementation TGPeerWalletController

+ (TGPeerWalletController *)presentWithUser:(TGUser *)user walletCard:(TGWalletCard *)walletCard isSelf:(bool)isSelf sourceView:(UIView *)sourceView parentController:(UIViewController *)parentController
{
    if (walletCard == nil)
        return nil;
    TGViewController *parent = [parentController isKindOfClass:[TGViewController class]] ? (TGViewController *)parentController : TGAppDelegateInstance.rootController;
    TGPeerWalletController *controller = [[TGPeerWalletController alloc] initWithUser:user walletCard:walletCard isSelf:isSelf];
    if (sourceView.window != nil)
    {
        controller->_sourceRect = [sourceView convertRect:sourceView.bounds toView:nil];
        controller->_hasSourceRect = !CGRectIsEmpty(controller->_sourceRect);
    }
    TGOverlayControllerWindow *window = [[TGOverlayControllerWindow alloc] initWithManager:[[TGLegacyComponentsContext shared] makeOverlayWindowManager] parentController:parent contentController:controller];
    window.hidden = false;
    return controller;
}

- (instancetype)initWithUser:(TGUser *)user walletCard:(TGWalletCard *)walletCard isSelf:(bool)isSelf
{
    self = [super init];
    if (self != nil)
    {
        _user = user;
        _walletCard = walletCard;
        _isSelf = isSelf;
        _dark = [TGPresentation current].pallete.isDark;
        _rateDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_displayLink invalidate];
    [_rateDisposable dispose];
}

- (NSString *)noticeText
{
    if (_isSelf)
        return TGLocalized(@"OnegramWallet.PublicBalanceNotice");
    NSString *name = _user.firstName.length != 0 ? _user.firstName : [_user displayName];
    if (name.length == 0)
        return nil;
    if (_walletCard.balance == 0)
        return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramWallet.PeerNoBalanceNotice"), name];
    NSString *amount = [TGWalletFormatGramAmountWithCurrency(_walletCard.balance) stringByReplacingOccurrencesOfString:@" " withString:@" "];
    return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramWallet.PeerBalanceNotice"), name, amount];
}

- (void)loadView
{
    TGPeerWalletRootView *rootView = [[TGPeerWalletRootView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    rootView.backgroundColor = [UIColor clearColor];
    __weak TGPeerWalletController *weakSelf = self;
    rootView.layoutBlock = ^
    {
        __strong TGPeerWalletController *strongSelf = weakSelf;
        [strongSelf layoutContent];
    };
    self.view = rootView;

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    Class blurClass = NSClassFromString(@"UIBlurEffect");
    Class visualEffectClass = NSClassFromString(@"UIVisualEffectView");
    if (iosMajorVersion() >= 8 && blurClass != nil && visualEffectClass != nil)
    {
        id effect = [(id)blurClass effectWithStyle:_dark ? 2 : 1];
        _backgroundView = [[(id)visualEffectClass alloc] initWithEffect:effect];
    }
#endif
    OGPlatformDiagnosticLog(@"[WalletPerf] controller loadView ios=%@ blur=%@ dark=%d", [UIDevice currentDevice].systemVersion, _backgroundView != nil ? NSStringFromClass([_backgroundView class]) : @"dim", (int)_dark);
    if (_backgroundView == nil)
    {
        _backgroundView = [[UIView alloc] init];
        _backgroundView.backgroundColor = _dark ? [UIColor colorWithWhite:0.0f alpha:0.78f] : [UIColor colorWithWhite:1.0f alpha:0.86f];
    }
    _backgroundView.userInteractionEnabled = false;
    _backgroundView.alpha = 0.0f;
    _backgroundView.frame = rootView.bounds;
    _backgroundView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [rootView addSubview:_backgroundView];

    _dimView = [[UIButton alloc] initWithFrame:rootView.bounds];
    _dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dimView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:_dark ? 0.2f : 0.1f];
    _dimView.alpha = 0.0f;
    _dimView.exclusiveTouch = true;
    _dimView.accessibilityLabel = TGLocalized(@"Common.Close");
    [_dimView addTarget:self action:@selector(dimPressed) forControlEvents:UIControlEventTouchUpInside];
    [rootView addSubview:_dimView];

    NSString *notice = [self noticeText];
    if (notice.length != 0)
    {
        _noticeLabel = [[UILabel alloc] init];
        _noticeLabel.backgroundColor = [UIColor clearColor];
        _noticeLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        _noticeLabel.textColor = _dark ? [UIColor colorWithWhite:1.0f alpha:0.41f] : [UIColor colorWithWhite:0.0f alpha:0.41f];
        _noticeLabel.textAlignment = NSTextAlignmentCenter;
        _noticeLabel.numberOfLines = 0;
        _noticeLabel.text = notice;
        _noticeLabel.alpha = 0.0f;
        _noticeLabel.userInteractionEnabled = false;
        [rootView addSubview:_noticeLabel];
    }

    _cardClipView = [[TGPeerWalletPassthroughView alloc] initWithFrame:rootView.bounds];
    _cardClipView.backgroundColor = [UIColor clearColor];
    _cardClipView.clipsToBounds = true;
    [rootView addSubview:_cardClipView];

    _cardView = [[TGWalletCardView alloc] initWithFrame:CGRectZero];
    _cardView.alpha = 0.0f;
    _cardView.cardPressed = ^
    {
        __strong TGPeerWalletController *strongSelf = weakSelf;
        [strongSelf presentReceive];
    };
    _cardView.qrPressed = _cardView.cardPressed;
    [_cardClipView addSubview:_cardView];
    [self updateCardContent];

    if (!_isSelf)
    {
        _actionButton = [[TGModernButton alloc] init];
        _actionButton.backgroundColor = UIColorRGB(0x008aff);
        _actionButton.layer.cornerRadius = TGPeerWalletButtonHeight / 2.0f;
        _actionButton.titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        [_actionButton setTitleColor:[UIColor whiteColor]];
        [_actionButton setTitle:TGLocalized(@"OnegramWallet.HowDoesItWork") forState:UIControlStateNormal];
        [_actionButton addTarget:self action:@selector(actionPressed) forControlEvents:UIControlEventTouchUpInside];
        _actionButton.alpha = 0.0f;
        [rootView addSubview:_actionButton];
    }

    [_rateDisposable setDisposable:[[[TGWalletSignals gramUsdRate] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *rate)
    {
        __strong TGPeerWalletController *strongSelf = weakSelf;
        if (strongSelf == nil || TGObjectCompare(strongSelf->_gramUsdRate, rate))
            return;
        strongSelf->_gramUsdRate = rate;
        [strongSelf updateCardContent];
    }]];
}

- (void)updateCardContent
{
    NSString *fiatText = nil;
    if (_gramUsdRate != nil)
        fiatText = TGWalletFormatFiatAmount(_walletCard.balance, [_gramUsdRate doubleValue], @"$", 2);
    NSString *name = [[_user displayName] uppercaseString];
    [_cardView setBalance:_walletCard.balance hasBalance:true fiatText:fiatText name:name address:_walletCard.address];
    [_cardView setStickers:_walletCard.stickers backgroundGift:_walletCard.backgroundGift];
    _cardView.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@, %@ GRAM", name ?: @"", TGWalletFormatGramAmount(_walletCard.balance, 2)];
}

- (UIEdgeInsets)contentInsets
{
    UIEdgeInsets insets = self.controllerSafeAreaInset;
    insets.top = MAX(insets.top, 20.0f);
    return insets;
}

- (void)layoutContent
{
    CGRect bounds = self.view.bounds;
    if (bounds.size.width < 1.0f || bounds.size.height < 1.0f)
        return;
    UIEdgeInsets insets = [self contentInsets];
    CGFloat contentWidth = MAX(1.0f, bounds.size.width - insets.left - insets.right);
    CGFloat centerX = insets.left + contentWidth * 0.5f;
    CGFloat buttonTop = bounds.size.height - MAX(30.0f, insets.bottom + 16.0f) - TGPeerWalletButtonHeight;
    CGFloat cardTopLimit = insets.top + 16.0f;

    if (_noticeLabel != nil)
    {
        CGFloat noticeWidth = MAX(1.0f, contentWidth - 64.0f);
        CGSize noticeSize = [_noticeLabel sizeThatFits:CGSizeMake(noticeWidth, CGFLOAT_MAX)];
        noticeSize.width = MIN(noticeWidth, CGCeil(noticeSize.width));
        noticeSize.height = CGCeil(noticeSize.height);
        CGRect noticeFrame = CGRectMake(CGFloor(centerX - noticeSize.width * 0.5f), cardTopLimit + 24.0f, noticeSize.width, noticeSize.height);
        [self setFrame:noticeFrame forView:_noticeLabel];
        cardTopLimit = CGRectGetMaxY(noticeFrame) + 24.0f;
    }

    CGFloat cardHeightLimit = MAX(1.0f, buttonTop - 24.0f - cardTopLimit);
    CGFloat cardWidth = MIN(430.0f, MIN(MAX(1.0f, contentWidth - 44.0f), cardHeightLimit * 370.0f / 220.0f));
    CGSize cardSize = [TGWalletCardView sizeForWidth:CGFloor(cardWidth)];
    CGFloat cardCenterY = MAX(cardTopLimit + cardSize.height * 0.5f, MIN(bounds.size.height * 0.5f, buttonTop - 24.0f - cardSize.height * 0.5f));
    _cardFrame = CGRectMake(CGFloor(centerX - cardSize.width * 0.5f), CGFloor(cardCenterY - cardSize.height * 0.5f), cardSize.width, cardSize.height);
    _cardView.bounds = CGRectMake(0.0f, 0.0f, cardSize.width, cardSize.height);

    if (_actionButton != nil)
    {
        CGFloat buttonWidth = MAX(1.0f, MIN(430.0f, contentWidth - 60.0f));
        [self setFrame:CGRectMake(CGFloor(centerX - buttonWidth * 0.5f), buttonTop, buttonWidth, TGPeerWalletButtonHeight) forView:_actionButton];
    }
    [self updateProgress];
}

- (void)setFrame:(CGRect)frame forView:(UIView *)view
{
    CGAffineTransform transform = view.transform;
    view.transform = CGAffineTransformIdentity;
    view.frame = frame;
    view.transform = transform;
}

- (CGRect)flightSourceRect
{
    if (_hasSourceRect)
        return [self.view convertRect:_sourceRect fromView:nil];
    return CGRectMake(CGRectGetMidX(_cardFrame) - _cardFrame.size.height * 0.5f, CGRectGetMinY(_cardFrame) - 10.0f, _cardFrame.size.height, 20.0f);
}

- (void)updateProgress
{
    if (_cardFrame.size.width < 1.0f || _cardFrame.size.height < 1.0f)
        return;
    CGRect bounds = self.view.bounds;
    double progress = _progress;
    double slide = TGPeerWalletCubicBezier(0.0, 0.0, 0.58, 1.0, TGPeerWalletClamp01(progress / 0.4));
    double settleT = TGPeerWalletClamp01((progress - 0.3) / 0.7);
    double settle = TGPeerWalletCubicBezier(0.23, 1.0, 0.32, 1.0, settleT);
    double bounce = _springy ? TGPeerWalletSpring(settleT) : settle;

    CGRect source = [self flightSourceRect];
    double w = _cardFrame.size.width;
    double h = _cardFrame.size.height;
    double startScale = MAX(0.2, MIN(1.0, source.size.width / MAX(1.0, h)));
    double scale = TGPeerWalletLerp(startScale, 1.0, bounce);
    double clipY = CGRectGetMidY(source);
    double verticalHeight = w * startScale;
    double startCenterX = CGRectGetMidX(source);
    double startCenterY = clipY - verticalHeight / 2.0 + verticalHeight * slide;
    double endCenterX = CGRectGetMidX(_cardFrame);
    double endCenterY = CGRectGetMidY(_cardFrame);
    double centerX = TGPeerWalletLerp(startCenterX, endCenterX, bounce);
    double centerY = TGPeerWalletLerp(startCenterY, endCenterY, bounce);
    double rotation = -90.0 * (1.0 - bounce) * M_PI / 180.0;
    double cosRotation = cos(rotation);
    double sinRotation = sin(rotation);
    double slotDx = startCenterX - centerX;
    double slotDy = clipY - centerY;
    double slotPivotX = w / 2.0 + (cosRotation * slotDx + sinRotation * slotDy) / scale;
    double slotPivotY = h / 2.0 + (-sinRotation * slotDx + cosRotation * slotDy) / scale;
    double pivotOffsetX = TGPeerWalletLerp(slotPivotX, w / 2.0, settle) - w / 2.0;
    double pivotOffsetY = TGPeerWalletLerp(slotPivotY, h / 2.0, settle) - h / 2.0;
    double tilt = 35.0 * (1.0 - bounce) * M_PI / 180.0;

    CATransform3D perspective = CATransform3DIdentity;
    perspective.m34 = -1.0f / TGPeerWalletFlightCameraDistance;
    CATransform3D transform = CATransform3DMakeTranslation((CGFloat)-pivotOffsetX, (CGFloat)-pivotOffsetY, 0.0f);
    transform = CATransform3DConcat(transform, CATransform3DMakeRotation((CGFloat)tilt, 1.0f, 0.0f, 0.0f));
    transform = CATransform3DConcat(transform, perspective);
    transform = CATransform3DConcat(transform, CATransform3DMakeTranslation((CGFloat)pivotOffsetX, (CGFloat)pivotOffsetY, 0.0f));
    transform = CATransform3DConcat(transform, CATransform3DMakeScale((CGFloat)scale, (CGFloat)scale, 1.0f));
    transform = CATransform3DConcat(transform, CATransform3DMakeRotation((CGFloat)rotation, 0.0f, 0.0f, 1.0f));

    double clipTop = MAX(0.0, clipY * (1.0 - settle));

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _cardClipView.frame = CGRectMake(0.0f, (CGFloat)clipTop, bounds.size.width, MAX(0.0f, bounds.size.height - (CGFloat)clipTop));
    _cardView.center = CGPointMake((CGFloat)centerX, (CGFloat)(centerY - clipTop));
    _cardView.layer.transform = transform;
    _cardView.alpha = progress > 0.0 ? 1.0f : 0.0f;
    [CATransaction commit];

    [_cardView setMotionScale:(CGFloat)(_gyroscope * settle) duration:0.0];
    _backgroundView.alpha = (CGFloat)progress;
    _dimView.alpha = (CGFloat)progress;
    _noticeLabel.alpha = (CGFloat)settle;
    _noticeLabel.transform = CGAffineTransformMakeTranslation(0.0f, (CGFloat)(-8.0 * (1.0 - settle)));
    _actionButton.alpha = (CGFloat)settle;
    CGFloat buttonScale = (CGFloat)TGPeerWalletLerp(0.8, 1.0, settle);
    _actionButton.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0.0f, (CGFloat)(16.0 * (1.0 - settle))), buttonScale, buttonScale);
}

- (void)startDisplayLink
{
    if (_displayLink != nil)
        return;
    TGPeerWalletDisplayLinkTarget *target = [[TGPeerWalletDisplayLinkTarget alloc] init];
    target.target = self;
    _displayLink = [CADisplayLink displayLinkWithTarget:target selector:@selector(displayLinkFired:)];
    [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)stopDisplayLinkIfIdle
{
    if (_progressAnimating || _gyroscopeAnimating)
        return;
    [_displayLink invalidate];
    _displayLink = nil;
}

- (void)animateProgressTo:(double)target duration:(double)duration springy:(bool)springy completion:(void (^)(void))completion
{
    OGPlatformDiagnosticLog(@"[WalletPerf] flight start from=%.2f to=%.2f duration=%.2fs springy=%d", _progress, target, duration, (int)springy);
    _perfAnimationStart = CACurrentMediaTime();
    _perfLastTimestamp = 0.0;
    _perfFrames = 0;
    _perfLong20 = 0;
    _perfLong34 = 0;
    _perfIntervalMax = 0.0;
    _perfIntervalTotal = 0.0;
    _perfUpdateMax = 0.0;
    _perfUpdateTotal = 0.0;
    _perfUpdates = 0;
    _progressFrom = _progress;
    _progressTo = target;
    _progressStart = CACurrentMediaTime();
    _progressDuration = duration;
    _progressAnimating = true;
    _springy = springy;
    _progressCompletion = [completion copy];
    [self startDisplayLink];
}

- (void)startGyroscope
{
    _gyroscopeFrom = _gyroscope;
    _gyroscopeStart = CACurrentMediaTime();
    _gyroscopeAnimating = true;
    [self startDisplayLink];
}

- (void)displayLinkTick:(CFTimeInterval)timestamp
{
    double now = CACurrentMediaTime();
    if (_perfLastTimestamp > 0.0)
    {
        double interval = timestamp - _perfLastTimestamp;
        _perfIntervalTotal += interval;
        _perfIntervalMax = MAX(_perfIntervalMax, interval);
        if (interval > 0.020)
            _perfLong20++;
        if (interval > 0.034)
        {
            _perfLong34++;
            OGPlatformDiagnosticLog(@"[WalletPerf] flight long frame index=%d interval=%.1fms progress=%.3f", _perfFrames, interval * 1000.0, _progress);
        }
    }
    _perfLastTimestamp = timestamp;
    _perfFrames++;
    bool wasAnimating = _progressAnimating;
    if (_progressAnimating)
    {
        double t = TGPeerWalletClamp01((now - _progressStart) / MAX(0.001, _progressDuration));
        _progress = TGPeerWalletLerp(_progressFrom, _progressTo, t);
        if (t >= 1.0)
            _progressAnimating = false;
    }
    if (_gyroscopeAnimating && !_dismissing)
    {
        double t = TGPeerWalletClamp01((now - _gyroscopeStart) / TGPeerWalletGyroscopeDuration);
        _gyroscope = TGPeerWalletLerp(_gyroscopeFrom, 1.0, TGPeerWalletCubicBezier(0.0, 0.0, 0.58, 1.0, t));
        if (t >= 1.0)
            _gyroscopeAnimating = false;
    }
    double perfUpdateStart = CACurrentMediaTime();
    [self updateProgress];
    double perfUpdate = CACurrentMediaTime() - perfUpdateStart;
    _perfUpdateTotal += perfUpdate;
    _perfUpdateMax = MAX(_perfUpdateMax, perfUpdate);
    _perfUpdates++;
    if (wasAnimating && !_progressAnimating)
        OGPlatformDiagnosticLog(@"[WalletPerf] flight end progress=%.2f actual=%.3fs frames=%d interval avg=%.2fms max=%.2fms long>20ms=%d long>34ms=%d update avg=%.2fms max=%.2fms", _progress, now - _perfAnimationStart, _perfFrames, _perfFrames > 1 ? _perfIntervalTotal / (_perfFrames - 1) * 1000.0 : 0.0, _perfIntervalMax * 1000.0, _perfLong20, _perfLong34, _perfUpdates == 0 ? 0.0 : _perfUpdateTotal / _perfUpdates * 1000.0, _perfUpdateMax * 1000.0);
    if (!_progressAnimating && _progressCompletion != nil)
    {
        void (^completion)(void) = _progressCompletion;
        _progressCompletion = nil;
        completion();
    }
    [self stopDisplayLinkIfIdle];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_presented)
        return;
    _presented = true;
    double perfLayoutStart = CACurrentMediaTime();
    [self layoutContent];
    OGPlatformDiagnosticLog(@"[WalletPerf] controller viewDidAppear layout=%.2fms cardFrame=%@ source=%@ hasSource=%d", (CACurrentMediaTime() - perfLayoutStart) * 1000.0, NSStringFromCGRect(_cardFrame), NSStringFromCGRect(_sourceRect), (int)_hasSourceRect);
    __weak TGPeerWalletController *weakSelf = self;
    [self animateProgressTo:1.0 duration:TGPeerWalletOpenDuration springy:true completion:^
    {
        __strong TGPeerWalletController *strongSelf = weakSelf;
        if (strongSelf != nil && !strongSelf->_dismissing)
            [strongSelf startGyroscope];
    }];
}

- (void)dimPressed
{
    [self dismissAnimated:true completion:nil];
}

- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion
{
    if (_dismissing)
        return;
    _dismissing = true;
    _gyroscopeAnimating = false;
    self.view.userInteractionEnabled = false;
    [_rateDisposable dispose];

    void (^finish)(void) = ^
    {
        [_displayLink invalidate];
        _displayLink = nil;
        [self dismiss];
        if (completion != nil)
            completion();
    };
    if (!animated || !_presented)
    {
        finish();
        return;
    }
    [self animateProgressTo:0.0 duration:TGPeerWalletCloseDuration springy:false completion:finish];
}

- (void)presentReceive
{
    if (_dismissing || _walletCard.address.length == 0)
        return;
    double perfStart = CACurrentMediaTime();
    TGWalletReceiveView *receiveView = [[TGWalletReceiveView alloc] initWithAddress:_walletCard.address isOwnWallet:_isSelf];
    OGPlatformDiagnosticLog(@"[WalletPerf] receive sheet created in %.2fms", (CACurrentMediaTime() - perfStart) * 1000.0);
    [TGOnegramCardOverlay presentCardView:receiveView placement:TGOnegramCardPlacementSheet parentController:self];
}

- (void)actionPressed
{
    if (_dismissing)
        return;
    UIViewController *parentController = TGAppDelegateInstance.rootController;
    [self dismissAnimated:true completion:^
    {
        TGWalletInfoView *infoView = [[TGWalletInfoView alloc] init];
        [TGOnegramCardOverlay presentCardView:infoView placement:TGOnegramCardPlacementSheet parentController:parentController];
    }];
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return _dark ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault;
}

- (BOOL)prefersStatusBarHidden
{
    return [UIApplication sharedApplication].statusBarHidden;
}

@end
