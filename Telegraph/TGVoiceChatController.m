#import "TGVoiceChatController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressSpinnerView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetItemView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetButtonItemView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetTitleItemView.h"

#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGLegacyComponentsContext.h"
#import "TGCustomAlertView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "TGShareMenu.h"
#import "TGSendMessageSignals.h"
#import "TGChannelManagementSignals.h"

#import "TGAppConfiguration.h"
#import "TGGroupCallContext.h"
#import "TGCallVideoView.h"
#import "../OnegramRuntime/OGDeviceTier.h"
#import "TGGroupCallSession.h"
#import "TGGroupCallSignals.h"
#import "TGVoiceChatActionButton.h"
#import "TGVoiceChatParticipantCell.h"
#import "TGPresentation.h"

static const CGFloat TGVoiceChatTopPanelHeight = 63.0f;
static const CGFloat TGVoiceChatBottomAreaHeight = 206.0f;
static const CGFloat TGVoiceChatBottomGradientHeight = 70.0f;
static const CGFloat TGVoiceChatSideInset = 14.0f;
static const CGFloat TGVoiceChatSideButtonSize = 56.0f;
static const CGFloat TGVoiceChatRowHeight = 56.0f;
static const CGFloat TGVoiceChatInviteRowHeight = 46.0f;
static const CGFloat TGVoiceChatCornerRadius = 12.0f;

typedef NS_ENUM(int32_t, TGVoiceChatSideButtonIcon) {
    TGVoiceChatSideButtonIconSpeaker = 0,
    TGVoiceChatSideButtonIconHeadphones = 1,
    TGVoiceChatSideButtonIconCancel = 2,
    TGVoiceChatSideButtonIconShare = 3
};

static UIImage *TGVoiceChatSideButtonImage(TGVoiceChatSideButtonIcon icon)
{
    CGSize size = CGSizeMake(TGVoiceChatSideButtonSize, TGVoiceChatSideButtonSize);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    switch (icon)
    {
        case TGVoiceChatSideButtonIconSpeaker:
        {
            CGContextBeginPath(context);
            CGContextMoveToPoint(context, 15.0f, 23.5f);
            CGContextAddLineToPoint(context, 20.5f, 23.5f);
            CGContextAddLineToPoint(context, 27.0f, 17.5f);
            CGContextAddLineToPoint(context, 27.0f, 38.5f);
            CGContextAddLineToPoint(context, 20.5f, 32.5f);
            CGContextAddLineToPoint(context, 15.0f, 32.5f);
            CGContextClosePath(context);
            CGContextFillPath(context);
            CGContextSetLineWidth(context, 2.0f);
            CGContextBeginPath(context);
            CGContextAddArc(context, 28.0f, 28.0f, 6.0f, (CGFloat)(-M_PI / 4.0), (CGFloat)(M_PI / 4.0), false);
            CGContextStrokePath(context);
            CGContextBeginPath(context);
            CGContextAddArc(context, 28.0f, 28.0f, 11.0f, (CGFloat)(-M_PI / 3.6), (CGFloat)(M_PI / 3.6), false);
            CGContextStrokePath(context);
            break;
        }
        case TGVoiceChatSideButtonIconHeadphones:
        {
            CGContextSetLineWidth(context, 2.0f);
            CGContextBeginPath(context);
            CGContextAddArc(context, 28.0f, 30.0f, 11.0f, (CGFloat)M_PI, (CGFloat)(M_PI * 2.0), false);
            CGContextStrokePath(context);
            CGContextFillRect(context, CGRectMake(16.0f, 29.0f, 5.0f, 10.0f));
            CGContextFillRect(context, CGRectMake(35.0f, 29.0f, 5.0f, 10.0f));
            break;
        }
        case TGVoiceChatSideButtonIconCancel:
        {
            CGContextSetLineWidth(context, 2.5f);
            CGContextMoveToPoint(context, 20.0f, 20.0f);
            CGContextAddLineToPoint(context, 36.0f, 36.0f);
            CGContextMoveToPoint(context, 36.0f, 20.0f);
            CGContextAddLineToPoint(context, 20.0f, 36.0f);
            CGContextStrokePath(context);
            break;
        }
        case TGVoiceChatSideButtonIconShare:
        {
            CGContextSetLineWidth(context, 2.0f);
            CGContextMoveToPoint(context, 28.0f, 17.0f);
            CGContextAddLineToPoint(context, 28.0f, 32.0f);
            CGContextMoveToPoint(context, 23.0f, 22.0f);
            CGContextAddLineToPoint(context, 28.0f, 17.0f);
            CGContextAddLineToPoint(context, 33.0f, 22.0f);
            CGContextMoveToPoint(context, 23.0f, 27.0f);
            CGContextAddLineToPoint(context, 20.0f, 27.0f);
            CGContextAddLineToPoint(context, 20.0f, 39.0f);
            CGContextAddLineToPoint(context, 36.0f, 39.0f);
            CGContextAddLineToPoint(context, 36.0f, 27.0f);
            CGContextAddLineToPoint(context, 33.0f, 27.0f);
            CGContextStrokePath(context);
            break;
        }
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGVoiceChatHeaderButtonImage(bool close)
{
    CGSize size = CGSizeMake(28.0f, 28.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat pixel = TGScreenPixel;
    CGContextSetFillColorWithColor(context, UIColorRGB(0x2c2c2e).CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height));
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    if (close)
    {
        CGContextSetLineWidth(context, 2.0f);
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextMoveToPoint(context, 7.0f + pixel, 11.0f + pixel);
        CGContextAddLineToPoint(context, 14.0f, 17.0f);
        CGContextAddLineToPoint(context, 21.0f - pixel, 11.0f + pixel);
        CGContextStrokePath(context);
    }
    else
    {
        for (int i = 0; i < 3; i++)
            CGContextFillEllipseInRect(context, CGRectMake(7.0f + (CGFloat)i * 5.5f, 12.0f, 3.5f, 3.5f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGVoiceChatCornersImage(bool top, UIColor *color)
{
    CGFloat radius = TGVoiceChatCornerRadius;
    CGSize size = CGSizeMake(radius * 2.0f + 1.0f, radius);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height));
    CGContextSetBlendMode(context, kCGBlendModeClear);
    CGRect ellipseRect = top ? CGRectMake(0.0f, 0.0f, size.width, radius * 2.0f) : CGRectMake(0.0f, -radius, size.width, radius * 2.0f);
    CGContextFillRect(context, CGRectMake(radius, 0.0f, 1.0f, radius));
    CGContextFillEllipseInRect(context, CGRectMake(ellipseRect.origin.x, ellipseRect.origin.y, radius * 2.0f, radius * 2.0f));
    CGContextFillEllipseInRect(context, CGRectMake(ellipseRect.origin.x + 1.0f, ellipseRect.origin.y, radius * 2.0f, radius * 2.0f));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image stretchableImageWithLeftCapWidth:(NSInteger)radius topCapHeight:0];
}

static UIImage *TGVoiceChatTopPanelBackgroundImage(void)
{
    CGFloat radius = TGVoiceChatCornerRadius;
    CGSize size = CGSizeMake(radius * 2.0f + 1.0f, radius * 2.0f + 1.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, UIColorRGB(0x1c1c1e).CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, radius * 2.0f, radius * 2.0f));
    CGContextFillEllipseInRect(context, CGRectMake(1.0f, 0.0f, radius * 2.0f, radius * 2.0f));
    CGContextFillRect(context, CGRectMake(radius, 0.0f, 1.0f, radius));
    CGContextFillRect(context, CGRectMake(0.0f, radius, size.width, size.height - radius));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image stretchableImageWithLeftCapWidth:(NSInteger)radius topCapHeight:(NSInteger)radius];
}

static UIImage *TGVoiceChatBottomGradientImage(void)
{
    CGSize size = CGSizeMake(1.0f, TGVoiceChatBottomGradientHeight);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    UIColor *color = UIColorRGB(0x1c1c1e);
    NSArray *colors = @[(__bridge id)[color colorWithAlphaComponent:0.0f].CGColor, (__bridge id)color.CGColor];
    CGFloat locations[2] = {0.0f, 1.0f};
    CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, (__bridge CFArrayRef)colors, locations);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, size.height), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colorSpace);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image stretchableImageWithLeftCapWidth:0 topCapHeight:0];
}

@interface TGVoiceChatSideButton : UIButton
{
    CAShapeLayer *_circleLayer;
    UIImageView *_iconView;
    UILabel *_textLabel;
    TGVoiceChatSideButtonIcon _icon;
    bool _hasIcon;
}

- (void)setFillColor:(UIColor *)color icon:(TGVoiceChatSideButtonIcon)icon text:(NSString *)text animated:(bool)animated;

@end

@implementation TGVoiceChatSideButton

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _circleLayer = [[CAShapeLayer alloc] init];
        CGMutablePathRef path = CGPathCreateMutable();
        CGPathAddEllipseInRect(path, NULL, CGRectMake(0.0f, 0.0f, TGVoiceChatSideButtonSize, TGVoiceChatSideButtonSize));
        _circleLayer.path = path;
        CGPathRelease(path);
        _circleLayer.fillColor = UIColorRGB(0x2c2c2e).CGColor;
        [self.layer addSublayer:_circleLayer];

        _iconView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGVoiceChatSideButtonSize, TGVoiceChatSideButtonSize)];
        [self addSubview:_iconView];

        _textLabel = [[UILabel alloc] init];
        _textLabel.backgroundColor = [UIColor clearColor];
        _textLabel.textColor = [UIColor whiteColor];
        _textLabel.font = TGSystemFontOfSize(13.0f);
        _textLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_textLabel];
    }
    return self;
}

- (void)setFillColor:(UIColor *)color icon:(TGVoiceChatSideButtonIcon)icon text:(NSString *)text animated:(bool)animated
{
    CGColorRef previous = _circleLayer.fillColor;
    if (animated && previous != NULL && !CGColorEqualToColor(previous, color.CGColor))
    {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"fillColor"];
        animation.fromValue = (__bridge id)previous;
        animation.toValue = (__bridge id)color.CGColor;
        animation.duration = 0.3;
        [_circleLayer addAnimation:animation forKey:@"fillColor"];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _circleLayer.fillColor = color.CGColor;
    [CATransaction commit];
    if (!_hasIcon || _icon != icon)
    {
        _hasIcon = true;
        _icon = icon;
        _iconView.image = TGVoiceChatSideButtonImage(icon);
    }
    _textLabel.text = text;
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6f : 1.0f;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (!self.userInteractionEnabled || self.hidden || self.alpha < 0.01f)
        return nil;
    if (CGRectContainsPoint(CGRectInset(self.bounds, -8.0f, -8.0f), point))
        return self;
    return [super hitTest:point withEvent:event];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize textSize = [_textLabel sizeThatFits:CGSizeMake(150.0f, 100.0f)];
    _textLabel.frame = CGRectMake(CGFloor((TGVoiceChatSideButtonSize - textSize.width) / 2.0f), TGVoiceChatSideButtonSize + 8.0f, CGCeil(textSize.width), CGCeil(textSize.height));
}

@end

@interface TGVoiceVolumeSlider : UISlider
@property (nonatomic, assign) bool draggingVolume;
@end

@implementation TGVoiceVolumeSlider

- (void)updateTouch:(UITouch *)touch
{
    CGFloat width = self.bounds.size.width;
    if (width <= 0) return;
    CGFloat x = [touch locationInView:self].x;
    self.value = roundf(self.maximumValue * MAX(0, MIN(1, x / width)));
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    _draggingVolume = true;
    [self updateTouch:touch];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    [self updateTouch:touch];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    if (touch) [self updateTouch:touch];
    _draggingVolume = false;
}

- (void)cancelTrackingWithEvent:(UIEvent *)event
{
    _draggingVolume = false;
    [super cancelTrackingWithEvent:event];
}

@end

@interface TGVoiceVolumeItem : TGMenuSheetItemView
{
    UIView *_track;
    UIView *_fill;
    UIImageView *_speaker;
    UILabel *_percent;
    UISlider *_slider;
    int32_t _initial;
}
@property (nonatomic, copy) void (^changed)(int32_t, bool);
@end

@implementation TGVoiceVolumeItem

- (instancetype)initWithVolume:(int32_t)volume
{
    self = [super initWithType:TGMenuSheetItemTypeDefault];
    if (self) {
        _initial = MAX(0, MIN(volume, 20000));
        _track = [[UIView alloc] init];
        _track.backgroundColor = UIColorRGB(0x202932);
        _track.layer.cornerRadius = 10;
        _track.clipsToBounds = true;
        [self addSubview:_track];
        _fill = [[UIView alloc] init];
        _fill.backgroundColor = UIColorRGB(0x46b76a);
        _fill.layer.cornerRadius = 8;
        [_track addSubview:_fill];
        _speaker = [[UIImageView alloc] initWithImage:TGVoiceChatSideButtonImage(TGVoiceChatSideButtonIconSpeaker)];
        [_track addSubview:_speaker];
        _percent = [[UILabel alloc] init];
        _percent.font = TGMediumSystemFontOfSize(17);
        _percent.textColor = [UIColor whiteColor];
        _percent.backgroundColor = [UIColor clearColor];
        _percent.isAccessibilityElement = false;
        [_track addSubview:_percent];
        _slider = [[TGVoiceVolumeSlider alloc] init];
        _slider.maximumValue = 200;
        _slider.value = _initial / 100.0f;
        _slider.continuous = true;
        _slider.accessibilityLabel = [NSString stringWithFormat:TGLocalized(@"OnegramVoiceChat.VolumeFormat"), @""];
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(2, 2), false, 0);
        UIImage *clear = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        [_slider setMinimumTrackImage:clear forState:UIControlStateNormal];
        [_slider setMaximumTrackImage:clear forState:UIControlStateNormal];
        [_slider setThumbImage:clear forState:UIControlStateNormal];
        [_slider setThumbImage:clear forState:UIControlStateHighlighted];
        [_slider addTarget:self action:@selector(slid) forControlEvents:UIControlEventValueChanged];
        [_slider addTarget:self action:@selector(commitVolume) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
        [_slider addTarget:self action:@selector(cancelVolume) forControlEvents:UIControlEventTouchCancel];
        [_track addSubview:_slider];
        [self refreshVolume];
    }
    return self;
}

- (CGFloat)preferredHeightForWidth:(CGFloat)width screenHeight:(CGFloat)screenHeight
{
    return 62;
}

- (void)refreshVolume
{
    _percent.text = [NSString stringWithFormat:@"%d%%", (int)roundf(_slider.value)];
    _slider.accessibilityValue = _percent.text;
    [self setNeedsLayout];
}

- (void)slid
{
    [self refreshVolume];
    if (!((TGVoiceVolumeSlider *)_slider).draggingVolume) [self commitVolume];
    else if (_changed) _changed((int32_t)roundf(_slider.value) * 100, false);
}

- (void)commitVolume
{
    int32_t value = (int32_t)roundf(_slider.value) * 100;
    bool save = value != _initial;
    _initial = value;
    if (_changed) _changed(value, save);
}

- (void)cancelVolume
{
    _slider.value = _initial / 100.0f;
    [self refreshVolume];
    if (_changed) _changed(_initial, false);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _track.frame = CGRectMake(10, 7, MAX(0, self.bounds.size.width - 20), MAX(0, self.bounds.size.height - 14));
    CGFloat width = _track.bounds.size.width;
    CGFloat height = _track.bounds.size.height;
    CGFloat fill = roundf(width * _slider.value / 200.0f);
    _fill.frame = CGRectMake(0, 0, fill, height);
    CGFloat x = MAX(4, (fill - 98) / 2);
    _speaker.frame = CGRectMake(x, (height - 42) / 2, 42, 42);
    _percent.frame = CGRectMake(x + 42, 0, 58, height);
    _slider.frame = _track.bounds;
}

@end

@interface TGVoiceChatTableView : UITableView

@end

@implementation TGVoiceChatTableView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (point.y < 0.0f)
        return nil;
    return [super hitTest:point withEvent:event];
}

@end

@interface TGVoiceChatPassthroughView : UIView

@end

@implementation TGVoiceChatPassthroughView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *result = [super hitTest:point withEvent:event];
    return result == self ? nil : result;
}

@end

@interface TGVoiceChatControllerView : UIView

@property (nonatomic, copy) void (^layoutBlock)(void);

@end

@implementation TGVoiceChatControllerView

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (_layoutBlock != nil)
        _layoutBlock();
}

@end

@implementation TGVoiceChatControllerWindow

- (instancetype)initWithManager:(id<LegacyComponentsOverlayWindowManager>)manager parentController:(TGViewController *)parentController contentController:(TGOverlayController *)contentController
{
    self = [super initWithManager:manager parentController:parentController contentController:contentController];
    if (self != nil)
        self.windowLevel = UIWindowLevelStatusBar - 0.0001f;
    return self;
}

@end

@interface TGVoiceChatController () <UITableViewDataSource, UITableViewDelegate, UIScrollViewDelegate, UITextFieldDelegate>
{
    UIView *_liveHeader;
    UIView *_videoTile;
    TGCallVideoView *_remoteVideo;
    UIButton *_videoName;
    UIButton *_nextFeed;
    UIButton *_rotateFeed;
    UIButton *_retryFeed;
    TGActivityIndicatorView *_videoSpinner;
    NSArray *_feeds;
    NSString *_endpoint;
    bool _expanded;
    UIButton *_chatButton;
    UILabel *_messagesLabel;
    UITextField *_composer;
    SMetaDisposable *_messageDisposable;
    CGFloat _keyboardHeight;
    __weak UIWindow *_previousKeyWindow;
    TGGroupCallSessionState *_state;
    NSArray *_items;
    NSMutableDictionary *_peerCache;
    NSMutableSet *_invitedPeerIds;
    NSDictionary *_audioLevels;
    UIColor *_normalButtonColor;
    UIColor *_activeButtonColor;
    bool _pushingToTalk;
    NSTimer *_pressTimer;
    CFAbsoluteTime _pressTimestamp;
    bool _appeared;
    bool _animatingOut;
    bool _hadState;
    NSArray *_joinAsPeerIds;

    UIView *_dimView;
    UIView *_contentView;
    UIView *_backgroundView;
    UIImageView *_topPanelView;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UIButton *_optionsButton;
    UIButton *_closeButton;
    TGVoiceChatTableView *_tableView;
    UIImageView *_listTopCornersView;
    UIImageView *_listBottomCornersView;
    UIImageView *_bottomGradientView;
    UIView *_bottomPanelView;
    TGVoiceChatSideButton *_audioButton;
    TGVoiceChatSideButton *_leaveButton;
    TGVoiceChatActionButton *_actionButton;
    UIView *_toastView;

    CGFloat _listInitialInset;
    CGFloat _layoutTopInset;
    CGFloat _horizontalInset;
    CGFloat _listTopY;

    SMetaDisposable *_stateDisposable;
    SMetaDisposable *_levelsDisposable;
    SMetaDisposable *_actionDisposable;
    SMetaDisposable *_joinAsDisposable;
}

@end

@implementation TGVoiceChatController

- (instancetype)initWithSession:(TGGroupCallSession *)session
{
    self = [super init];
    if (self != nil)
    {
        _session = session;
        _peerCache = [[NSMutableDictionary alloc] init];
        _invitedPeerIds = [[NSMutableSet alloc] init];
        _items = @[];
        _stateDisposable = [[SMetaDisposable alloc] init];
        _levelsDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        _joinAsDisposable = [[SMetaDisposable alloc] init];
        self.isImportant = true;
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _composer.delegate = nil;
    [_messageDisposable dispose];
    if (_endpoint != nil)
    {
        [_session setVideoView:nil forEndpointId:_endpoint];
        [_session setRequestedVideoEndpoints:@{}];
    }
    [_stateDisposable dispose];
    [_levelsDisposable dispose];
    [_actionDisposable dispose];
    [_joinAsDisposable dispose];
    [_pressTimer invalidate];
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return UIStatusBarStyleLightContent;
}

- (BOOL)shouldAutorotate
{
    if (!_expanded && !TGIsPad() && !self.overlayWindow.hidden && UIInterfaceOrientationIsPortrait(self.interfaceOrientation))
        return false;
    return [super shouldAutorotate];
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation
{
    if (!_expanded && !TGIsPad() && !self.overlayWindow.hidden && UIInterfaceOrientationIsLandscape(orientation))
        return false;
    return [super shouldAutorotateToInterfaceOrientation:orientation];
}

- (BOOL)prefersStatusBarHidden
{
    return _expanded || [super prefersStatusBarHidden];
}

- (void)loadView
{
    TGVoiceChatControllerView *view = [[TGVoiceChatControllerView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    view.backgroundColor = [UIColor clearColor];
    __weak TGVoiceChatController *weakSelf = self;
    view.layoutBlock = ^
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf layoutViews];
    };
    self.view = view;

    _dimView = [[UIView alloc] init];
    _dimView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.5f];
    [_dimView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)]];
    [view addSubview:_dimView];

    _contentView = [[TGVoiceChatPassthroughView alloc] init];
    [view addSubview:_contentView];

    _backgroundView = [[UIView alloc] init];
    _backgroundView.backgroundColor = UIColorRGB(0x1c1c1e);
    _backgroundView.userInteractionEnabled = false;
    [_contentView addSubview:_backgroundView];

    _tableView = [[TGVoiceChatTableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.showsVerticalScrollIndicator = false;
    _tableView.delegate = self;
    _tableView.dataSource = self;
    _tableView.rowHeight = TGVoiceChatRowHeight;
    if ([_tableView respondsToSelector:@selector(setBackgroundView:)])
        _tableView.backgroundView = nil;
    [_contentView addSubview:_tableView];

    _listBottomCornersView = [[UIImageView alloc] initWithImage:TGVoiceChatCornersImage(false, UIColorRGB(0x1c1c1e))];
    _listBottomCornersView.userInteractionEnabled = false;
    [_tableView addSubview:_listBottomCornersView];

    _listTopCornersView = [[UIImageView alloc] initWithImage:TGVoiceChatCornersImage(true, UIColorRGB(0x1c1c1e))];
    _listTopCornersView.userInteractionEnabled = false;
    [_contentView addSubview:_listTopCornersView];

    _topPanelView = [[UIImageView alloc] initWithImage:TGVoiceChatTopPanelBackgroundImage()];
    _topPanelView.userInteractionEnabled = true;
    [_contentView addSubview:_topPanelView];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.backgroundColor = [UIColor clearColor];
    _titleLabel.textColor = [UIColor whiteColor];
    _titleLabel.font = TGMediumSystemFontOfSize(17.0f);
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    [_topPanelView addSubview:_titleLabel];

    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.backgroundColor = [UIColor clearColor];
    _subtitleLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.5f];
    _subtitleLabel.font = TGSystemFontOfSize(13.0f);
    _subtitleLabel.textAlignment = NSTextAlignmentCenter;
    [_topPanelView addSubview:_subtitleLabel];

    _optionsButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_optionsButton setImage:TGVoiceChatHeaderButtonImage(false) forState:UIControlStateNormal];
    [_optionsButton addTarget:self action:@selector(optionsPressed) forControlEvents:UIControlEventTouchUpInside];
    [_topPanelView addSubview:_optionsButton];

    _closeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_closeButton setImage:TGVoiceChatHeaderButtonImage(true) forState:UIControlStateNormal];
    [_closeButton addTarget:self action:@selector(closePressed) forControlEvents:UIControlEventTouchUpInside];
    [_topPanelView addSubview:_closeButton];

    _bottomGradientView = [[UIImageView alloc] initWithImage:TGVoiceChatBottomGradientImage()];
    _bottomGradientView.userInteractionEnabled = false;
    [_contentView addSubview:_bottomGradientView];

    _bottomPanelView = [[UIView alloc] init];
    _bottomPanelView.backgroundColor = UIColorRGB(0x1c1c1e);
    [_contentView addSubview:_bottomPanelView];

    _audioButton = [[TGVoiceChatSideButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGVoiceChatSideButtonSize, TGVoiceChatSideButtonSize)];
    [_audioButton addTarget:self action:@selector(audioPressed) forControlEvents:UIControlEventTouchUpInside];
    [_bottomPanelView addSubview:_audioButton];

    _leaveButton = [[TGVoiceChatSideButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGVoiceChatSideButtonSize, TGVoiceChatSideButtonSize)];
    [_leaveButton setFillColor:[UIColorRGB(0xff3b30) colorWithAlphaComponent:0.3f] icon:TGVoiceChatSideButtonIconCancel text:TGLocalized(@"VoiceChat.Leave") animated:false];
    [_leaveButton addTarget:self action:@selector(leavePressed) forControlEvents:UIControlEventTouchUpInside];
    [_bottomPanelView addSubview:_leaveButton];

    _actionButton = [[TGVoiceChatActionButton alloc] init];
    _actionButton.colorsUpdated = ^(UIColor *outerColor, UIColor *activeColor)
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_normalButtonColor = outerColor;
            strongSelf->_activeButtonColor = activeColor;
            [strongSelf updateButtonsAnimated:true];
        }
    };
    UILongPressGestureRecognizer *pressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(actionButtonPress:)];
    pressRecognizer.minimumPressDuration = 0.001;
    [_actionButton addGestureRecognizer:pressRecognizer];
    [_contentView addSubview:_actionButton];

    [_actionButton setState:TGVoiceChatActionButtonStateConnecting title:TGLocalized(@"VoiceChat.Connecting") subtitle:@"" animated:false];
    [self updateButtonsAnimated:false];

    _liveHeader = [[UIView alloc] init];
    _chatButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _chatButton.hidden = true;
    _chatButton.backgroundColor = UIColorRGB(0x2c2c2e);
    _chatButton.titleLabel.font = TGMediumSystemFontOfSize(15.0f);
    [_chatButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_chatButton addTarget:self action:@selector(openComposer) forControlEvents:UIControlEventTouchUpInside];
    [_liveHeader addSubview:_chatButton];
    _messagesLabel = [[UILabel alloc] init];
    _messagesLabel.font = TGSystemFontOfSize(14.0f);
    _messagesLabel.textColor = [UIColor whiteColor];
    _messagesLabel.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.78f];
    _messagesLabel.numberOfLines = 4;
    _messagesLabel.layer.cornerRadius = 10.0f;
    _messagesLabel.clipsToBounds = true;
    _messagesLabel.hidden = true;
    [_contentView addSubview:_messagesLabel];
    _messageDisposable = [[SMetaDisposable alloc] init];
    _composer = [[UITextField alloc] init];
    _composer.borderStyle = UITextBorderStyleNone;
    _composer.layer.cornerRadius = 14;
    _composer.clipsToBounds = true;
    _composer.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 44)];
    _composer.leftViewMode = UITextFieldViewModeAlways;
    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeCustom];
    cancel.frame = CGRectMake(0, 0, 44, 44);
    [cancel setTitle:@"×" forState:UIControlStateNormal];
    [cancel setTitleColor:[UIColor darkGrayColor] forState:UIControlStateNormal];
    cancel.titleLabel.font = TGSystemFontOfSize(24);
    cancel.accessibilityLabel = TGLocalized(@"Common.Cancel");
    [cancel addTarget:_composer action:@selector(resignFirstResponder) forControlEvents:UIControlEventTouchUpInside];
    _composer.rightView = cancel;
    _composer.rightViewMode = UITextFieldViewModeAlways;
    _composer.font = TGSystemFontOfSize(16.0f);
    _composer.textColor = [UIColor blackColor];
    _composer.backgroundColor = [UIColor whiteColor];
    _composer.keyboardAppearance = UIKeyboardAppearanceAlert;
    _composer.returnKeyType = UIReturnKeySend;
    _composer.enablesReturnKeyAutomatically = true;
    _composer.delegate = self;
    _composer.placeholder = TGLocalized(@"VoiceChat.Message");
    _composer.hidden = true;
    [_contentView addSubview:_composer];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(messagesChanged:) name:@"TGGroupCallMessagesChanged" object:_session];
    [center addObserver:self selector:@selector(keyboardChanged:) name:UIKeyboardWillShowNotification object:nil];
    [center addObserver:self selector:@selector(keyboardChanged:) name:UIKeyboardWillHideNotification object:nil];

    [_stateDisposable setDisposable:[[[_session state] deliverOn:[SQueue mainQueue]] startWithNext:^(TGGroupCallSessionState *state)
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyState:state];
    }]];
    [_levelsDisposable setDisposable:[[[_session audioLevels] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *levels)
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyAudioLevels:levels];
    }]];
    [_joinAsDisposable setDisposable:[[[TGGroupCallSignals joinAsPeerIdsForPeerId:_session.peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *peerIds)
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_joinAsPeerIds = peerIds;
    }]];
}

#pragma mark - Layout

- (CGFloat)contentWidthForSize:(CGSize)size
{
    if (TGIsPad())
        return MIN(size.width, 375.0f);
    return MAX(0.0f, size.width - _horizontalInset * 2.0f);
}

- (void)layoutViews
{
    CGRect bounds = self.view.bounds;
    CGSize size = bounds.size;
    bool landscape = size.width > size.height;
    UIEdgeInsets safeInsets = iosMajorVersion() >= 11 ? [[TGLegacyComponentsContext shared] safeAreaInset] : [TGViewController safeAreaInsetForOrientation:landscape ? UIInterfaceOrientationLandscapeLeft : UIInterfaceOrientationPortrait];
    _horizontalInset = MAX(safeInsets.left, safeInsets.right);
    _layoutTopInset = MAX(20.0f, safeInsets.top);
    CGFloat bottomInset = safeInsets.bottom;
    CGFloat contentWidth = [self contentWidthForSize:size];
    CGFloat contentX = CGFloor((size.width - contentWidth) / 2.0f);

    _dimView.frame = bounds;
    _contentView.bounds = bounds;
    _contentView.center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));

    bool compact = landscape && size.height < 480.0f;
    CGFloat controlsHeight = compact ? 120.0f : TGVoiceChatBottomAreaHeight;
    CGFloat bottomPanelHeight = controlsHeight + bottomInset;
    CGFloat bottomPanelY = size.height - bottomPanelHeight;
    _listTopY = _layoutTopInset + TGVoiceChatTopPanelHeight;
    CGFloat listHeight = bottomPanelY - _listTopY;
    CGFloat liveHeight = [self layoutLiveHeaderForWidth:MAX(0.0f, contentWidth - TGVoiceChatSideInset * 2.0f) availableHeight:listHeight safeInsets:safeInsets];
    _listInitialInset = MAX(0.0f, listHeight - liveHeight + TGVoiceChatBottomGradientHeight - TGVoiceChatInviteRowHeight - CGFloor(TGVoiceChatRowHeight * 3.5f));

    CGRect tableFrame = CGRectMake(contentX + TGVoiceChatSideInset, _layoutTopInset, contentWidth - TGVoiceChatSideInset * 2.0f, bottomPanelY - _layoutTopInset);
    if (!CGRectEqualToRect(_tableView.frame, tableFrame) || fabs(_tableView.contentInset.top - _listInitialInset - TGVoiceChatTopPanelHeight) > 0.5f)
    {
        _tableView.frame = tableFrame;
        UIEdgeInsets insets = UIEdgeInsetsMake(_listInitialInset + TGVoiceChatTopPanelHeight, 0.0f, TGVoiceChatBottomGradientHeight * 0.5f, 0.0f);
        bool wasAtRest = _tableView.contentOffset.y <= -_tableView.contentInset.top + 1.0f;
        _tableView.contentInset = insets;
        if (wasAtRest)
            _tableView.contentOffset = CGPointMake(0.0f, -insets.top);
    }

    CGFloat inputY = size.height - MAX(bottomInset, _keyboardHeight) - 52.0f;
    _composer.frame = CGRectMake(contentX + 12, inputY, contentWidth - 24, 44);
    CGFloat messageWidth = _expanded ? MIN(_videoTile.bounds.size.width - 40, 375.0f) : contentWidth - 40;
    CGFloat messageHeight = MIN(88.0f, CGCeil([_messagesLabel sizeThatFits:CGSizeMake(messageWidth, 88)].height) + 10);
    CGFloat messageBottom = _expanded ? CGRectGetMinY(_videoName.frame) - 6 : (_composer.hidden ? bottomPanelY : inputY) - 6;
    CGFloat messageCenter = _expanded ? CGRectGetMidX(_videoTile.bounds) : CGRectGetMidX(bounds);
    _messagesLabel.frame = CGRectMake(CGFloor(messageCenter - messageWidth / 2), MAX(_layoutTopInset, messageBottom - messageHeight), messageWidth, messageHeight);
    _bottomPanelView.frame = CGRectMake(0.0f, bottomPanelY, size.width, bottomPanelHeight + 200.0f);
    _bottomGradientView.frame = CGRectMake(contentX, bottomPanelY - TGVoiceChatBottomGradientHeight, contentWidth, TGVoiceChatBottomGradientHeight);

    CGFloat sideOffset = MIN(42.0f, CGFloor((((contentWidth - 112.0f) / 2.0f) - TGVoiceChatSideButtonSize) / 2.0f));
    CGFloat sideOrigin = MAX(16.0f, CGFloor((contentWidth - 112.0f) / 2.0f) - sideOffset - TGVoiceChatSideButtonSize);
    CGFloat controlsCenter = CGFloor(controlsHeight / 2.0f) - (compact ? 10.0f : 0.0f);
    CGFloat sideY = controlsCenter - TGVoiceChatSideButtonSize / 2.0f;
    _audioButton.frame = CGRectMake(contentX + sideOrigin, sideY, TGVoiceChatSideButtonSize, TGVoiceChatSideButtonSize);
    _leaveButton.frame = CGRectMake(contentX + contentWidth - sideOrigin - TGVoiceChatSideButtonSize, sideY, TGVoiceChatSideButtonSize, TGVoiceChatSideButtonSize);

    CGFloat actionSide = MIN(contentWidth, size.height) - 32.0f;
    _actionButton.bounds = CGRectMake(0, 0, actionSide, actionSide);
    _actionButton.center = CGPointMake(CGRectGetMidX(bounds), bottomPanelY + controlsCenter - 3.0f);
    _actionButton.transform = compact ? CGAffineTransformMakeScale(0.65f, 0.65f) : CGAffineTransformIdentity;

    [self layoutDecorations];
}

- (void)layoutDecorations
{
    CGSize size = self.view.bounds.size;
    CGFloat contentWidth = [self contentWidthForSize:size];
    CGFloat contentX = CGFloor((size.width - contentWidth) / 2.0f);
    CGFloat contentTop = _tableView.frame.origin.y - _tableView.contentOffset.y - TGVoiceChatTopPanelHeight;
    CGFloat panelY = MAX(_layoutTopInset, contentTop);

    _topPanelView.frame = CGRectMake(contentX, panelY, contentWidth, TGVoiceChatTopPanelHeight + TGVoiceChatCornerRadius);
    _backgroundView.frame = CGRectMake(contentX, panelY + TGVoiceChatTopPanelHeight, contentWidth, MAX(0.0f, size.height - panelY - TGVoiceChatTopPanelHeight));

    _listTopCornersView.frame = CGRectMake(contentX + TGVoiceChatSideInset, panelY + TGVoiceChatTopPanelHeight, contentWidth - TGVoiceChatSideInset * 2.0f, TGVoiceChatCornerRadius);
    _listBottomCornersView.frame = CGRectMake(0.0f, _tableView.contentSize.height - TGVoiceChatCornerRadius, _tableView.bounds.size.width, TGVoiceChatCornerRadius);
    [_tableView bringSubviewToFront:_listBottomCornersView];

    CGFloat headerWidth = contentWidth;
    [self layoutTitle];
    _optionsButton.frame = CGRectMake(20.0f - 8.0f, 18.0f - 8.0f, 44.0f, 44.0f);
    _closeButton.frame = CGRectMake(headerWidth - 20.0f - 28.0f - 8.0f, 18.0f - 8.0f, 44.0f, 44.0f);
}

- (void)layoutTitle
{
    CGFloat width = _topPanelView.bounds.size.width - 140.0f;
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    CGSize subtitleSize = [_subtitleLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    CGFloat titleHeight = CGCeil(titleSize.height);
    CGFloat subtitleHeight = _subtitleLabel.text.length != 0 ? CGCeil(subtitleSize.height) : 0.0f;
    CGFloat combined = titleHeight + subtitleHeight;
    CGFloat y = 10.0f + CGFloor((44.0f - combined) / 2.0f);
    _titleLabel.frame = CGRectMake(70.0f, y, width, titleHeight);
    _subtitleLabel.frame = CGRectMake(70.0f, y + titleHeight, width, subtitleHeight);
}

- (void)scrollViewDidScroll:(UIScrollView *)__unused scrollView
{
    [self layoutDecorations];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)__unused decelerate
{
    if (scrollView.contentOffset.y < -scrollView.contentInset.top - 80.0f)
        [self minimize];
}

#pragma mark - Presentation

- (void)presentController
{
    if (_appeared && !self.overlayWindow.hidden)
        return;
    _appeared = true;
    self.overlayWindow.hidden = false;
    _animatingOut = false;
    [self.view setNeedsLayout];
    [self updateLiveHeader];
    [self messagesChanged:nil];
    [self.view layoutIfNeeded];
    self.view.userInteractionEnabled = true;
    _dimView.alpha = 0.0f;
    _contentView.transform = CGAffineTransformMakeTranslation(0.0f, self.view.bounds.size.height);
    [UIView animateWithDuration:0.4 delay:0.0 options:7 << 16 animations:^
    {
        _dimView.alpha = 1.0f;
        _contentView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)minimize
{
    [self animateOutWithCompletion:nil];
}

- (void)animateOutWithCompletion:(void (^)(void))completion
{
    if (_animatingOut || self.overlayWindow.hidden)
    {
        if (completion != nil)
            completion();
        return;
    }
    [_composer resignFirstResponder];
    [self detachVideo];
    _animatingOut = true;
    self.view.userInteractionEnabled = false;
    CGFloat offset = self.view.bounds.size.height - _topPanelView.frame.origin.y;
    [UIView animateWithDuration:0.3 delay:0.0 options:UIViewAnimationOptionCurveEaseInOut animations:^
    {
        _dimView.alpha = 0.0f;
        _contentView.transform = CGAffineTransformMakeTranslation(0.0f, offset);
    } completion:^(__unused BOOL finished)
    {
        self.overlayWindow.hidden = true;
        _contentView.transform = CGAffineTransformIdentity;
        self.view.userInteractionEnabled = true;
        _animatingOut = false;
        if (completion != nil)
            completion();
    }];
}

- (void)dismissWithLeave
{
    __weak TGVoiceChatController *weakSelf = self;
    [self animateOutWithCompletion:^
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        [strongSelf dismiss];
    }];
}

- (void)dimTapped
{
    [self minimize];
}

- (void)closePressed
{
    [self minimize];
}

#pragma mark - State

- (NSDictionary *)peerInfoForPeerId:(int64_t)peerId
{
    NSNumber *key = @(peerId);
    NSDictionary *info = _peerCache[key];
    if (info != nil)
        return info;
    if (TGPeerIdIsUser(peerId))
    {
        TGUser *user = [TGDatabaseInstance() loadUser:peerId];
        if (user == nil)
            return nil;
        info = @{@"title": user.displayName ?: @"", @"firstName": user.firstName ?: @"", @"lastName": user.lastName ?: @"", @"avatar": user.photoUrlSmall ?: @"", @"isUser": @true};
    }
    else
    {
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        if (conversation == nil)
            return nil;
        info = @{@"title": conversation.chatTitle ?: @"", @"avatar": conversation.chatPhotoSmall ?: @"", @"isUser": @false};
    }
    _peerCache[key] = info;
    return info;
}

- (void)detachVideo
{
    if (_endpoint != nil)
    {
        [_session setVideoView:nil forEndpointId:_endpoint];
        [_session setRequestedVideoEndpoints:@{}];
    }
    _endpoint = nil;
    if (_expanded)
    {
        _expanded = false;
        [_contentView insertSubview:_messagesLabel belowSubview:_composer];
        [self setNeedsStatusBarAppearanceUpdate];
    }
    [_videoTile removeFromSuperview];
    _videoTile = nil;
    _remoteVideo = nil;
    _retryFeed = nil;
    _videoSpinner = nil;
    _videoName = nil;
    _nextFeed = nil;
    _rotateFeed = nil;
}

- (void)requestCurrentFeed
{
    if (_endpoint == nil) return;
    TGGroupCallVideoQuality quality = OGDeviceTierCurrent() == OGDeviceTierLow ? TGGroupCallVideoQualityThumbnail :
        (_expanded && OGDeviceTierCurrent() == OGDeviceTierHigh ? TGGroupCallVideoQualityFull : TGGroupCallVideoQualityMedium);
    [_session setRequestedVideoEndpoints:@{_endpoint: @(quality)}];
}

- (void)expandVideo
{
    if (_videoTile == nil || _animatingOut)
        return;
    [_composer resignFirstResponder];
    _expanded = !_expanded;
    _rotateFeed.selected = false;
    [(_expanded ? _contentView : _liveHeader) addSubview:_videoTile];
    if (_expanded)
        [_videoTile addSubview:_messagesLabel];
    else
        [_contentView insertSubview:_messagesLabel belowSubview:_composer];
    [self requestCurrentFeed];
    [self layoutViews];
    [self setNeedsStatusBarAppearanceUpdate];
    [TGViewController attemptAutorotation];
}

- (void)rotateFeed
{
    if (!_expanded || _rotateFeed.hidden)
        return;
    _rotateFeed.selected = !_rotateFeed.selected;
    [self layoutViews];
}

- (void)showFeed:(NSDictionary *)feed
{
    NSString *endpoint = feed[@"endpoint"];
    if (![_endpoint isEqualToString:endpoint])
    {
        if (_endpoint != nil) [_session setVideoView:nil forEndpointId:_endpoint];
        _endpoint = endpoint;
        if (_videoTile == nil)
        {
            _videoTile = [[UIView alloc] init];
            _videoTile.backgroundColor = [UIColor blackColor];
            _videoTile.clipsToBounds = true;
            [_liveHeader addSubview:_videoTile];
            _videoSpinner = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
            [_videoTile addSubview:_videoSpinner];
            _retryFeed = [UIButton buttonWithType:UIButtonTypeCustom];
            _retryFeed.titleLabel.font = TGMediumSystemFontOfSize(14);
            [_retryFeed setTitle:TGLocalized(@"VoiceChat.RetryVideo") forState:UIControlStateNormal];
            [_retryFeed addTarget:self action:@selector(retryVideo) forControlEvents:UIControlEventTouchUpInside];
            [_videoTile addSubview:_retryFeed];
            _videoName = [UIButton buttonWithType:UIButtonTypeCustom];
            _videoName.titleLabel.font = TGMediumSystemFontOfSize(14);
            _videoName.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
            _videoName.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65f];
            [_videoName addTarget:self action:@selector(expandVideo) forControlEvents:UIControlEventTouchUpInside];
            [_videoTile addSubview:_videoName];
            _nextFeed = [UIButton buttonWithType:UIButtonTypeCustom];
            _nextFeed.backgroundColor = _videoName.backgroundColor;
            _nextFeed.titleLabel.font = TGMediumSystemFontOfSize(14);
            [_nextFeed addTarget:self action:@selector(nextFeed) forControlEvents:UIControlEventTouchUpInside];
            [_videoTile addSubview:_nextFeed];
            _rotateFeed = [UIButton buttonWithType:UIButtonTypeCustom];
            _rotateFeed.backgroundColor = _videoName.backgroundColor;
            UIImage *rotateIcon = TGComponentsImageNamed(@"PhotoEditorRotateIcon");
            if (rotateIcon != nil)
                [_rotateFeed setImage:rotateIcon forState:UIControlStateNormal];
            else
                [_rotateFeed setTitle:@"↺" forState:UIControlStateNormal];
            _rotateFeed.accessibilityLabel = TGLocalized(@"VoiceChat.RotateVideo");
            [_rotateFeed addTarget:self action:@selector(rotateFeed) forControlEvents:UIControlEventTouchUpInside];
            [_videoTile addSubview:_rotateFeed];
        }
        [_remoteVideo removeFromSuperview];
        _remoteVideo = [[TGCallVideoView alloc] initWithFrame:_videoTile.bounds];
        _remoteVideo.fillsBounds = false;
        _remoteVideo.userInteractionEnabled = true;
        [_remoteVideo addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(expandVideo)]];
        [_videoTile insertSubview:_remoteVideo atIndex:0];
        _retryFeed.hidden = true;
        [_videoSpinner startAnimating];
        __weak TGVoiceChatController *weakSelf = self;
        __weak TGCallVideoView *weakVideo = _remoteVideo;
        _remoteVideo.firstFrameRendered = ^
        {
            TGVoiceChatController *controller = weakSelf;
            if (controller && controller->_remoteVideo == weakVideo && [controller->_endpoint isEqualToString:endpoint])
            {
                [controller->_videoSpinner stopAnimating];
                controller->_retryFeed.hidden = true;
            }
        };
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * (int64_t)NSEC_PER_SEC), dispatch_get_main_queue(), ^
        {
            TGVoiceChatController *controller = weakSelf;
            if (controller && weakVideo && controller->_remoteVideo == weakVideo && controller->_videoSpinner.isAnimating)
            {
                [controller->_videoSpinner stopAnimating];
                controller->_retryFeed.hidden = false;
            }
        });
        [_session setVideoView:_remoteVideo forEndpointId:endpoint];
        [self requestCurrentFeed];
    }
    [_videoName setTitle:feed[@"title"] forState:UIControlStateNormal];
    _nextFeed.hidden = _feeds.count < 2;
    [_nextFeed setTitle:[NSString stringWithFormat:@"%lu/%lu  ›", (unsigned long)[_feeds indexOfObject:feed] + 1, (unsigned long)_feeds.count] forState:UIControlStateNormal];
    _nextFeed.accessibilityLabel = TGLocalized(@"VoiceChat.NextFeed");
    [self.view setNeedsLayout];
}

- (void)retryVideo
{
    for (NSDictionary *feed in _feeds)
    {
        if (![feed[@"endpoint"] isEqualToString:_endpoint]) continue;
        [_session setVideoView:nil forEndpointId:_endpoint];
        [_session setRequestedVideoEndpoints:@{}];
        _endpoint = nil;
        [self showFeed:feed];
        return;
    }
}

- (void)nextFeed
{
    if (!_feeds.count) return;
    NSUInteger index = 0;
    for (NSDictionary *feed in _feeds)
    {
        index++;
        if ([feed[@"endpoint"] isEqualToString:_endpoint]) break;
    }
    [self showFeed:_feeds[index % _feeds.count]];
}

- (void)updateLiveHeader
{
    bool joined = _state.joinState == TGGroupCallSessionJoinStateJoined && !_state.isScheduled;
    bool chat = joined && _state.info.messagesEnabled;
    BOOL hideChat = !chat;
    if (_chatButton.hidden != hideChat) [self.view setNeedsLayout];
    _chatButton.hidden = hideChat;
    _chatButton.enabled = !_state.info.paidMessagesOnly || _state.info.isCreator;
    [_chatButton setTitle:TGLocalized(_chatButton.enabled ? @"VoiceChat.Message" : @"VoiceChat.ReadOnly") forState:UIControlStateNormal];
    if (!chat || !_chatButton.enabled) [_composer resignFirstResponder];
    if (!chat) _messagesLabel.hidden = true;
    if (!_appeared || self.overlayWindow.hidden || _animatingOut) return;
    NSMutableArray *feeds = [[NSMutableArray alloc] init];
    if (joined && !_state.isBroadcast && [TGGroupCallContext supportsVideo])
    {
        for (int pass = 0; pass < 2; pass++)
        {
            for (TGGroupCallParticipant *participant in _state.participants.participants)
            {
                if (participant.left || participant.isSelf || participant.peerId == _state.myPeerId) continue;
                TGGroupCallVideoDescription *source = pass == 0 ? participant.presentation : participant.video;
                if (!source.endpointId.length || source.isPaused || !source.sourceGroups.count) continue;
                NSString *name = [self peerInfoForPeerId:participant.peerId][@"title"] ?: @"";
                NSString *kind = TGLocalized(pass == 0 ? @"VoiceChat.ScreenFeed" : @"VoiceChat.CameraFeed");
                [feeds addObject:@{@"endpoint": source.endpointId, @"title": [NSString stringWithFormat:@"%@ · %@", name, kind]}];
            }
        }
    }
    if ([_feeds isEqualToArray:feeds] && (_endpoint != nil || feeds.count == 0)) return;
    _feeds = feeds;
    if (!feeds.count)
    {
        bool wasExpanded = _expanded;
        [self detachVideo];
        [self.view setNeedsLayout];
        if (wasExpanded)
            [TGViewController attemptAutorotation];
        return;
    }
    NSDictionary *selected = feeds[0];
    for (NSDictionary *feed in feeds)
        if ([feed[@"endpoint"] isEqualToString:_endpoint]) selected = feed;
    [self showFeed:selected];
}

- (CGFloat)layoutLiveHeaderForWidth:(CGFloat)width availableHeight:(CGFloat)height safeInsets:(UIEdgeInsets)safeInsets
{
    CGFloat videoHeight = _videoTile ? MIN(CGFloor(width * 9 / 16), MAX(90, height - 74)) : 0;
    CGFloat chatY = videoHeight ? videoHeight + 6 : 0;
    CGFloat total = chatY + (_chatButton.hidden ? 0 : 48);
    CGRect frame = CGRectMake(0, 0, width, total);
    if (total == 0)
    {
        if (_tableView.tableHeaderView) _tableView.tableHeaderView = nil;
    }
    else if (_tableView.tableHeaderView != _liveHeader || !CGSizeEqualToSize(_liveHeader.frame.size, frame.size))
    {
        _liveHeader.frame = frame;
        _tableView.tableHeaderView = _liveHeader;
    }
    _chatButton.frame = CGRectMake(0, chatY, width, 44);
    if (_videoTile)
    {
        CGSize size = _expanded ? _contentView.bounds.size : CGSizeMake(width, videoHeight);
        _rotateFeed.hidden = !_expanded || size.width >= size.height;
        if (_rotateFeed.hidden)
            _rotateFeed.selected = false;
        bool rotated = _rotateFeed.selected;
        _videoTile.bounds = CGRectMake(0, 0, rotated ? size.height : size.width, rotated ? size.width : size.height);
        _videoTile.center = CGPointMake(size.width / 2, size.height / 2);
        _videoTile.transform = rotated ? CGAffineTransformMakeRotation(-(CGFloat)M_PI_2) : CGAffineTransformIdentity;
        _videoTile.layer.cornerRadius = _expanded ? 0 : 12;
        CGRect bounds = _videoTile.bounds;
        _remoteVideo.frame = bounds;
        _videoSpinner.center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
        CGFloat left = _expanded ? (rotated ? safeInsets.bottom : safeInsets.left) : 0;
        CGFloat right = _expanded ? (rotated ? safeInsets.top : safeInsets.right) : 0;
        CGFloat bottom = _expanded ? (rotated ? safeInsets.right : safeInsets.bottom) : 0;
        CGFloat buttonsY = bounds.size.height - 44 - bottom;
        CGFloat nextWidth = _nextFeed.hidden ? 0 : 76;
        CGFloat rotateWidth = _rotateFeed.hidden ? 0 : 44;
        CGFloat nextX = bounds.size.width - right - nextWidth;
        _retryFeed.frame = CGRectMake(left, MAX(0, (buttonsY - 44) / 2), bounds.size.width - left - right, 44);
        _videoName.frame = CGRectMake(left, buttonsY, MAX(0, nextX - left - rotateWidth), 44);
        _rotateFeed.frame = CGRectMake(nextX - rotateWidth, buttonsY, rotateWidth, 44);
        _nextFeed.frame = CGRectMake(nextX, buttonsY, nextWidth, 44);
    }
    return total;
}

- (void)messagesChanged:(NSNotification *)__unused notification
{
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    for (NSDictionary *entry in [_session.liveMessages reverseObjectEnumerator])
    {
        NSString *name = [self peerInfoForPeerId:[entry[@"peer"] longLongValue]][@"title"];
        NSString *text = [entry[@"text"] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        [lines addObject:[NSString stringWithFormat:@"  %@   %@", name ?: @"", text]];
        if (lines.count == 3) break;
    }
    _messagesLabel.text = [lines componentsJoinedByString:@"\n"];
    _messagesLabel.hidden = !lines.count || _chatButton.hidden;
    [self.view setNeedsLayout];
}

- (void)openComposer
{
    if (_chatButton.hidden || !_chatButton.enabled) return;
    _composer.hidden = false;
    [self layoutViews];
    if (!self.view.window.isKeyWindow)
    {
        _previousKeyWindow = [UIApplication sharedApplication].keyWindow;
        [self.view.window makeKeyWindow];
    }
    if (![_composer becomeFirstResponder]) [self textFieldDidEndEditing:_composer];
}

- (void)keyboardChanged:(NSNotification *)notification
{
    if (_composer.hidden) return;
    NSValue *value = notification.userInfo[@"UIKeyboardFrameEndUserInfoKey"];
    if ([notification.name isEqualToString:UIKeyboardWillHideNotification])
        _keyboardHeight = 0;
    else if (value)
        _keyboardHeight = MAX(0, self.view.bounds.size.height - [self.view convertRect:value.CGRectValue fromView:nil].origin.y);
    else
        _keyboardHeight = [notification.userInfo[@"UIKeyboardBoundsUserInfoKey"] CGRectValue].size.height;
    [self.view setNeedsLayout];
}

- (void)textFieldDidEndEditing:(UITextField *)field
{
    field.hidden = true;
    _keyboardHeight = 0;
    if (_previousKeyWindow && !_previousKeyWindow.hidden && self.view.window.isKeyWindow) [_previousKeyWindow makeKeyWindow];
    _previousKeyWindow = nil;
    [self.view setNeedsLayout];
}

- (BOOL)textFieldShouldReturn:(UITextField *)field
{
    NSString *text = [field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!text.length || _chatButton.hidden || !_chatButton.enabled) return NO;
    NSUInteger count = 0;
    for (NSUInteger i = 0; i < text.length; i++)
    {
        unichar character = [text characterAtIndex:i];
        if (character < 0xdc00 || character > 0xdfff) count++;
    }
    NSInteger limit = MAX(1, (NSInteger)TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"group_call_message_length_limit", 128));
    if (count > (NSUInteger)limit)
    {
        [self presentToastWithText:[NSString stringWithFormat:TGLocalized(@"VoiceChat.TooLong"), (long)limit]];
        return NO;
    }
    [field resignFirstResponder];
    _chatButton.userInteractionEnabled = false;
    __weak TGVoiceChatController *weakSelf = self;
    [_messageDisposable setDisposable:[[[TGGroupCallSignals sendMessage:text inCall:_session.reference] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        TGVoiceChatController *controller = weakSelf;
        if (!controller) return;
        controller->_chatButton.userInteractionEnabled = true;
        [controller presentToastWithText:TGLocalized(@"VoiceChat.SendFailed")];
    } completed:^
    {
        TGVoiceChatController *controller = weakSelf;
        if (!controller) return;
        controller->_composer.text = @"";
        controller->_chatButton.userInteractionEnabled = true;
    }]];
    return NO;
}

- (NSString *)membersStringForCount:(int32_t)count
{
    return [effectiveLocalization() getPluralized:@"VoiceChat.Panel.Members" count:MAX(0, count)];
}

- (void)applyState:(TGGroupCallSessionState *)state
{
    TGGroupCallSessionState *previous = _state;
    _state = state;
    [self updateLiveHeader];
    if (previous.info.messagesEnabled != state.info.messagesEnabled || previous.joinState != state.joinState)
        [self messagesChanged:nil];

    _titleLabel.text = state.info.title.length != 0 ? state.info.title : TGLocalized(@"VoiceChat.Title");
    if (state.isScheduled)
        _subtitleLabel.text = state.canManageCall ? TGLocalized(@"VoiceChat.TapToEditTitle") : TGLocalized(@"VoiceChat.Scheduled");
    else
        _subtitleLabel.text = [self membersStringForCount:MAX(state.participants.totalCount, state.info.participantsCount)];
    [self layoutTitle];

    TGVoiceChatActionButtonState buttonState = TGVoiceChatActionButtonStateConnecting;
    NSString *buttonTitle = TGLocalized(@"VoiceChat.Connecting");
    NSString *buttonSubtitle = @"";
    if (state.isScheduled)
    {
        if (state.canManageCall)
        {
            buttonState = TGVoiceChatActionButtonStateScheduledStart;
            buttonTitle = TGLocalized(@"VoiceChat.StartNow");
        }
        else if (state.info.scheduleStartSubscribed)
        {
            buttonState = TGVoiceChatActionButtonStateScheduledUnsubscribe;
            buttonTitle = TGLocalized(@"VoiceChat.CancelReminder");
        }
        else
        {
            buttonState = TGVoiceChatActionButtonStateScheduledSubscribe;
            buttonTitle = TGLocalized(@"VoiceChat.SetReminder");
        }
    }
    else if (state.joinState == TGGroupCallSessionJoinStateJoined && state.networkState == TGGroupCallSessionNetworkStateConnected)
    {
        if (state.isMuted && !_pushingToTalk)
        {
            if (state.canUnmute)
            {
                buttonState = TGVoiceChatActionButtonStateMuted;
                buttonTitle = TGLocalized(@"VoiceChat.Unmute");
            }
            else
            {
                buttonState = TGVoiceChatActionButtonStateCantSpeak;
                buttonTitle = TGLocalized(state.raisedHand ? @"VoiceChat.AskedToSpeak" : @"VoiceChat.MutedByAdmin");
                buttonSubtitle = TGLocalized(state.raisedHand ? @"VoiceChat.AskedToSpeakHelp" : @"VoiceChat.MutedByAdminHelp");
            }
        }
        else
        {
            buttonState = TGVoiceChatActionButtonStateOn;
            buttonTitle = TGLocalized(_pushingToTalk ? @"VoiceChat.Live" : @"VoiceChat.Mute");
        }
    }
    [_actionButton setState:buttonState title:buttonTitle subtitle:buttonSubtitle animated:_hadState];

    if (_hadState && previous != nil && !previous.canUnmute && state.canUnmute && previous.raisedHand)
        [self presentToastWithText:TGLocalized(@"VoiceChat.YouCanNowSpeak")];
    _hadState = true;

    [self updateButtonsAnimated:true];
    bool inviteConditionsChanged = previous.isScheduled != state.isScheduled || previous.canManageCall != state.canManageCall || previous.info.isStream != state.info.isStream;
    [self updateItemsReloadingTable:inviteConditionsChanged];
}

- (void)presentToastWithText:(NSString *)text
{
    [_toastView removeFromSuperview];
    UIView *toastView = [[UIView alloc] init];
    toastView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.8f];
    toastView.layer.cornerRadius = 9.0f;
    toastView.userInteractionEnabled = false;
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [UIColor whiteColor];
    label.font = TGSystemFontOfSize(14.0f);
    label.numberOfLines = 0;
    label.text = text;
    CGFloat contentWidth = [self contentWidthForSize:self.view.bounds.size];
    CGFloat maxWidth = contentWidth - 24.0f - 24.0f;
    CGSize labelSize = [label sizeThatFits:CGSizeMake(maxWidth, CGFLOAT_MAX)];
    labelSize = CGSizeMake(MIN(maxWidth, CGCeil(labelSize.width)), CGCeil(labelSize.height));
    label.frame = CGRectMake(12.0f, 12.0f, labelSize.width, labelSize.height);
    [toastView addSubview:label];
    CGSize toastSize = CGSizeMake(labelSize.width + 24.0f, labelSize.height + 24.0f);
    toastView.frame = CGRectMake(CGFloor((self.view.bounds.size.width - toastSize.width) / 2.0f), _bottomPanelView.frame.origin.y - TGVoiceChatBottomGradientHeight - toastSize.height, toastSize.width, toastSize.height);
    toastView.alpha = 0.0f;
    [_contentView addSubview:toastView];
    _toastView = toastView;
    [UIView animateWithDuration:0.2 animations:^
    {
        toastView.alpha = 1.0f;
    }];
    TGDispatchAfter(3.0, dispatch_get_main_queue(), ^
    {
        [UIView animateWithDuration:0.2 animations:^
        {
            toastView.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            [toastView removeFromSuperview];
        }];
    });
}

- (void)updateButtonsAnimated:(bool)animated
{
    UIColor *normal = _normalButtonColor ?: UIColorRGB(0x2c2c2e);
    UIColor *active = _activeButtonColor ?: UIColorRGB(0x2c2c2e);
    if (_state.isScheduled)
    {
        [_audioButton setFillColor:normal icon:TGVoiceChatSideButtonIconShare text:TGLocalized(@"VoiceChat.ShareShort") animated:animated];
        return;
    }
    bool speaker = _state != nil ? _state.speakerEnabled : true;
    [_audioButton setFillColor:speaker ? active : normal icon:TGVoiceChatSideButtonIconSpeaker text:TGLocalized(@"Call.Speaker") animated:animated];
}

- (TGVoiceChatParticipantItem *)itemForParticipant:(TGGroupCallParticipant *)participant state:(TGGroupCallSessionState *)state
{
    NSDictionary *peerInfo = [self peerInfoForPeerId:participant.peerId];
    TGVoiceChatParticipantItem *item = [[TGVoiceChatParticipantItem alloc] init];
    item.peerId = participant.peerId;
    item.title = peerInfo[@"title"] ?: @"";
    item.firstName = peerInfo[@"firstName"];
    item.lastName = peerInfo[@"lastName"];
    item.avatarUrl = [peerInfo[@"avatar"] length] != 0 ? peerInfo[@"avatar"] : nil;
    item.isUser = [peerInfo[@"isUser"] boolValue];
    item.wavesColor = UIColorRGB(0x34c759);

    bool isMe = participant.peerId == state.myPeerId;
    bool muted = isMe ? state.isMuted : participant.muted;
    bool speaking = [state.speakingPeerIds containsObject:@(participant.peerId)];
    if (speaking && (participant.mutedByYou || [participant isMutedByAdmin]))
        speaking = false;
    bool raisedHand = isMe ? state.raisedHand : [participant hasRaisedHand];
    bool canUnmute = isMe ? state.canUnmute : (!participant.muted || participant.canSelfUnmute);

    UIColor *genericColor = UIColorRGB(0x98989e);
    UIColor *accentColor = TGPresentation.current.pallete.accentColor;
    UIColor *constructiveColor = UIColorRGB(0x34c759);
    UIColor *destructiveColor = UIColorRGB(0xff3b30);

    if (raisedHand && muted && !canUnmute)
    {
        item.status = isMe || participant.about.length == 0 ? TGLocalized(@"VoiceChat.StatusWantsToSpeak") : participant.about;
        item.statusColor = isMe || participant.about.length == 0 ? accentColor : genericColor;
        item.icon = TGVoiceChatParticipantIconWantsToSpeak;
        item.wavesColor = accentColor;
    }
    else if (speaking)
    {
        int32_t volume = participant.volume / 100;
        item.status = volume != 100 && !isMe ? [[NSString alloc] initWithFormat:TGLocalized(@"VoiceChat.StatusSpeakingVolume"), [NSString stringWithFormat:@"%d%%", volume]] : TGLocalized(@"VoiceChat.StatusSpeaking");
        item.statusColor = constructiveColor;
        item.icon = TGVoiceChatParticipantIconMicrophone;
        item.microphoneMuted = false;
        item.microphoneColor = constructiveColor;
    }
    else
    {
        if (isMe)
        {
            item.status = TGLocalized(@"VoiceChat.You");
            item.statusColor = accentColor;
        }
        else if (participant.mutedByYou)
        {
            item.status = TGLocalized(@"VoiceChat.StatusMutedForYou");
            item.statusColor = destructiveColor;
        }
        else if (participant.about.length != 0)
        {
            item.status = participant.about;
            item.statusColor = genericColor;
        }
        else
        {
            item.status = TGLocalized(@"VoiceChat.StatusListening");
            item.statusColor = genericColor;
        }
        item.icon = TGVoiceChatParticipantIconMicrophone;
        item.microphoneMuted = muted || participant.mutedByYou;
        item.microphoneColor = (!canUnmute || participant.mutedByYou) ? destructiveColor : UIColorRGB(0x979797);
        if (participant.mutedByYou)
            item.wavesColor = destructiveColor;
    }
    return item;
}

- (void)updateItemsReloadingTable:(bool)reloadTable
{
    TGGroupCallSessionState *state = _state;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    NSMutableSet *presentPeerIds = [[NSMutableSet alloc] init];
    if (!state.info.isStream)
    {
        for (TGGroupCallParticipant *participant in state.participants.participants)
        {
            if (participant.left)
                continue;
            [presentPeerIds addObject:@(participant.peerId)];
            [items addObject:[self itemForParticipant:participant state:state]];
        }
    }
    for (NSNumber *peerId in [_invitedPeerIds allObjects])
    {
        if ([presentPeerIds containsObject:peerId])
        {
            [_invitedPeerIds removeObject:peerId];
            continue;
        }
        NSDictionary *peerInfo = [self peerInfoForPeerId:[peerId longLongValue]];
        TGVoiceChatParticipantItem *item = [[TGVoiceChatParticipantItem alloc] init];
        item.peerId = [peerId longLongValue];
        item.title = peerInfo[@"title"] ?: @"";
        item.firstName = peerInfo[@"firstName"];
        item.lastName = peerInfo[@"lastName"];
        item.avatarUrl = [peerInfo[@"avatar"] length] != 0 ? peerInfo[@"avatar"] : nil;
        item.isUser = true;
        item.status = TGLocalized(@"VoiceChat.StatusInvited");
        item.statusColor = UIColorRGB(0x98989e);
        item.icon = TGVoiceChatParticipantIconInvited;
        item.wavesColor = UIColorRGB(0x34c759);
        [items addObject:item];
    }

    NSArray *previous = _items;
    _items = items;
    bool sameOrder = previous.count == items.count;
    for (NSUInteger i = 0; sameOrder && i < items.count; i++)
    {
        if (((TGVoiceChatParticipantItem *)previous[i]).peerId != ((TGVoiceChatParticipantItem *)items[i]).peerId)
            sameOrder = false;
    }
    if (sameOrder && !reloadTable)
    {
        for (NSIndexPath *indexPath in [_tableView indexPathsForVisibleRows])
        {
            if (indexPath.section != 1 || indexPath.row >= (NSInteger)items.count)
                continue;
            TGVoiceChatParticipantCell *cell = (TGVoiceChatParticipantCell *)[_tableView cellForRowAtIndexPath:indexPath];
            if ([cell isKindOfClass:[TGVoiceChatParticipantCell class]])
            {
                [cell setItem:items[indexPath.row] animated:true];
                cell.showsSeparator = indexPath.row != (NSInteger)items.count - 1;
            }
        }
    }
    else
        [_tableView reloadData];
    [self layoutDecorations];

    if (state.participants.hasMore && items.count < 30)
        [_session loadMoreParticipants];
}

- (void)applyAudioLevels:(NSDictionary *)levels
{
    _audioLevels = levels;
    [_actionButton updateLevel:(CGFloat)[levels[@(_state.myPeerId)] doubleValue]];
    for (NSIndexPath *indexPath in [_tableView indexPathsForVisibleRows])
    {
        if (indexPath.section != 1 || indexPath.row >= (NSInteger)_items.count)
            continue;
        TGVoiceChatParticipantCell *cell = (TGVoiceChatParticipantCell *)[_tableView cellForRowAtIndexPath:indexPath];
        if (![cell isKindOfClass:[TGVoiceChatParticipantCell class]])
            continue;
        NSNumber *level = levels[@(cell.item.peerId)];
        [cell updateAudioLevel:(CGFloat)[level doubleValue]];
    }
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)__unused tableView
{
    return 2;
}

- (bool)canInvite
{
    if (_state.isScheduled || _state.info.isStream)
        return false;
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:_session.peerId];
    return conversation.username.length != 0 || _state.canManageCall || conversation.channelAdminRights.canInviteUsers || conversation.everybodyCanAddMembers;
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)section
{
    if (section == 0)
        return [self canInvite] ? 1 : 0;
    return (NSInteger)_items.count;
}

- (CGFloat)tableView:(UITableView *)__unused tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    return indexPath.section == 0 ? TGVoiceChatInviteRowHeight : TGVoiceChatRowHeight;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == 0)
    {
        TGVoiceChatInviteCell *cell = [tableView dequeueReusableCellWithIdentifier:@"invite"];
        if (cell == nil)
            cell = [[TGVoiceChatInviteCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"invite"];
        return cell;
    }
    TGVoiceChatParticipantCell *cell = [tableView dequeueReusableCellWithIdentifier:@"participant"];
    if (cell == nil)
        cell = [[TGVoiceChatParticipantCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"participant"];
    TGVoiceChatParticipantItem *item = _items[indexPath.row];
    [cell setItem:item animated:false];
    cell.showsSeparator = indexPath.row != (NSInteger)_items.count - 1;
    NSNumber *level = _audioLevels[@(item.peerId)];
    if (level != nil)
        [cell updateAudioLevel:(CGFloat)[level doubleValue]];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:true];
    if (indexPath.section == 0)
    {
        [self shareInviteLink];
        return;
    }
    if (indexPath.row < (NSInteger)_items.count)
        [self presentActionsForPeerId:((TGVoiceChatParticipantItem *)_items[indexPath.row]).peerId sourceView:[tableView cellForRowAtIndexPath:indexPath]];
}

#pragma mark - Actions

- (TGMenuSheetController *)presentMenuWithTitle:(NSString *)title actions:(NSArray *)actions sourceView:(UIView *)sourceView
{
    return [self presentMenuWithTitle:title actions:actions sourceView:sourceView volumeItem:nil];
}

- (TGMenuSheetController *)presentMenuWithTitle:(NSString *)title actions:(NSArray *)actions sourceView:(UIView *)sourceView volumeItem:(TGVoiceVolumeItem *)volumeItem
{
    TGMenuSheetController *controller = [[TGMenuSheetController alloc] initWithContext:[TGLegacyComponentsContext shared] dark:true];
    controller.dismissesByOutsideTap = true;
    controller.hasSwipeGesture = volumeItem == nil;
    __weak TGMenuSheetController *weakController = controller;
    NSMutableArray *itemViews = [[NSMutableArray alloc] init];
    if (title.length != 0)
        [itemViews addObject:[[TGMenuSheetTitleItemView alloc] initWithTitle:nil subtitle:title]];
    if (volumeItem) [itemViews addObject:volumeItem];
    for (NSArray *action in actions)
    {
        void (^block)(void) = action[2];
        TGMenuSheetButtonItemView *button = [[TGMenuSheetButtonItemView alloc] initWithTitle:action[0] type:(TGMenuSheetButtonType)[action[1] intValue] action:^
        {
            __strong TGMenuSheetController *strongController = weakController;
            if (action.count > 3 && [action[3] boolValue]) {
                strongController.didDismiss = ^(bool __unused manual) {
                    dispatch_async(dispatch_get_main_queue(), block);
                };
                [strongController dismissAnimated:true];
            } else {
                [strongController dismissAnimated:true];
                block();
            }
        }];
        [itemViews addObject:button];
    }
    TGMenuSheetButtonItemView *cancelButton = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Cancel") type:TGMenuSheetButtonTypeCancel action:^
    {
        __strong TGMenuSheetController *strongController = weakController;
        [strongController dismissAnimated:true];
    }];
    [itemViews addObject:cancelButton];
    [controller setItemViews:itemViews];
    [controller presentInViewController:self sourceView:sourceView ?: self.view animated:true];
    return controller;
}

- (NSArray *)action:(NSString *)title type:(TGMenuSheetButtonType)type block:(void (^)(void))block
{
    return @[title, @(type), [block copy]];
}

- (void)audioPressed
{
    if (_state.isScheduled)
    {
        [self shareInviteLink];
        return;
    }
    [_session toggleSpeaker];
}

- (void)leavePressed
{
    __weak TGVoiceChatController *weakSelf = self;
    if (_state.canManageCall)
    {
        NSArray *actions = @[
            [self endVoiceChatAction],
            [self action:TGLocalized(@"VoiceChat.LeaveVoiceChat") type:TGMenuSheetButtonTypeDefault block:^
            {
                __strong TGVoiceChatController *strongSelf = weakSelf;
                [strongSelf leave];
            }]
        ];
        [self presentMenuWithTitle:nil actions:actions sourceView:_leaveButton];
    }
    else
        [self leave];
}

- (void)leave
{
    [_session leave];
    [self dismissWithLeave];
}

- (NSArray *)endVoiceChatAction
{
    __weak TGVoiceChatController *weakSelf = self;
    NSArray *action = [self action:TGLocalized(@"VoiceChat.EndVoiceChat") type:TGMenuSheetButtonTypeDestructive block:^{
        [weakSelf confirmEndVoiceChat];
    }];
    return [action arrayByAddingObject:@(true)];
}

- (void)confirmEndVoiceChat
{
    if (!_state.canManageCall || !self.view.window) return;
    __weak TGVoiceChatController *weakSelf = self;
    NSArray *end = [self action:TGLocalized(@"VoiceChat.EndConfirmationEnd") type:TGMenuSheetButtonTypeDestructive block:^{
        __strong TGVoiceChatController *strongSelf = weakSelf;
        if (!strongSelf || !strongSelf->_state.canManageCall) return;
        [strongSelf->_session endForAll];
        [strongSelf dismissWithLeave];
    }];
    [self presentMenuWithTitle:TGLocalized(@"VoiceChat.EndConfirmationText") actions:@[end] sourceView:_leaveButton];
}

- (void)optionsPressed
{
    __weak TGVoiceChatController *weakSelf = self;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (_state.info.canChangeMessagesEnabled && !_state.isScheduled)
    {
        bool enable = !_state.info.messagesEnabled;
        [actions addObject:[self action:TGLocalized(enable ? @"VoiceChat.EnableMessages" : @"VoiceChat.DisableMessages") type:TGMenuSheetButtonTypeDefault block:^
        {
            TGVoiceChatController *controller = weakSelf;
            if (!controller || !controller->_state.info.canChangeMessagesEnabled) return;
            [[[TGGroupCallSignals setMessagesEnabled:enable inCall:controller.session.reference] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
            {
                [weakSelf presentToastWithText:TGLocalized(@"VoiceChat.SettingsFailed")];
            } completed:nil];
        }]];
    }
    if (_joinAsPeerIds.count > 1 && !_state.isScheduled)
    {
        [actions addObject:[self action:TGLocalized(@"VoiceChat.DisplayAs") type:TGMenuSheetButtonTypeDefault block:^
        {
            __strong TGVoiceChatController *strongSelf = weakSelf;
            [strongSelf presentJoinAsOptions];
        }]];
    }
    if (_state.canManageCall)
    {
        [actions addObject:[self action:TGLocalized(@"VoiceChat.EditTitle") type:TGMenuSheetButtonTypeDefault block:^
        {
            __strong TGVoiceChatController *strongSelf = weakSelf;
            [strongSelf editTitle];
        }]];
        if (_state.info.canChangeJoinMuted && !_state.isScheduled)
        {
            bool joinMuted = _state.info.joinMuted;
            [actions addObject:[self action:TGLocalized(joinMuted ? @"VoiceChat.SpeakPermissionEveryone" : @"VoiceChat.SpeakPermissionAdmin") type:TGMenuSheetButtonTypeDefault block:^
            {
                __strong TGVoiceChatController *strongSelf = weakSelf;
                [strongSelf->_session setJoinMuted:!joinMuted];
            }]];
        }
    }
    [actions addObject:[self action:TGLocalized(@"VoiceChat.Share") type:TGMenuSheetButtonTypeDefault block:^
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        [strongSelf shareInviteLink];
    }]];
    if (_state.canManageCall)
    {
        [actions addObject:[self endVoiceChatAction]];
    }
    [self presentMenuWithTitle:nil actions:actions sourceView:_optionsButton];
}

- (void)presentJoinAsOptions
{
    __weak TGVoiceChatController *weakSelf = self;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSNumber *peerId in _joinAsPeerIds)
    {
        NSDictionary *info = [self peerInfoForPeerId:[peerId longLongValue]];
        NSString *title = info[@"title"] ?: @"";
        if ([peerId longLongValue] == _state.myPeerId)
            title = [title stringByAppendingString:@" ✓"];
        int64_t targetPeerId = [peerId longLongValue];
        [actions addObject:[self action:title type:TGMenuSheetButtonTypeDefault block:^
        {
            __strong TGVoiceChatController *strongSelf = weakSelf;
            if (strongSelf == nil || targetPeerId == strongSelf->_state.myPeerId)
                return;
            [strongSelf->_session rejoinAsPeerId:targetPeerId];
        }]];
    }
    [self presentMenuWithTitle:TGLocalized(@"VoiceChat.DisplayAsInfo") actions:actions sourceView:_optionsButton];
}

- (void)editTitle
{
    __weak TGVoiceChatController *weakSelf = self;
    [TGCustomAlertView presentTextInputAlertWithTitle:TGLocalized(@"VoiceChat.EditTitle") message:TGLocalized(@"VoiceChat.EditTitleText") placeholder:TGLocalized(@"VoiceChat.Title") text:_state.info.title keyboardType:UIKeyboardTypeDefault cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.Done") completionBlock:^(NSString *text)
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        if (strongSelf != nil && text != nil)
            [strongSelf->_session editTitle:[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
    }];
}

- (void)shareInviteLink
{
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:_session.peerId];
    __weak TGVoiceChatController *weakSelf = self;
    SSignal *linkSignal = nil;
    if (conversation.username.length != 0)
        linkSignal = [SSignal single:[NSString stringWithFormat:@"https://t.me/%@?voicechat", conversation.username]];
    else
        linkSignal = [TGGroupCallSignals exportInviteLinkWithReference:_session.reference canSelfUnmute:false];
    [_actionDisposable setDisposable:[[linkSignal deliverOn:[SQueue mainQueue]] startWithNext:^(NSString *link)
    {
        __strong TGVoiceChatController *strongSelf = weakSelf;
        if (strongSelf == nil || link.length == 0)
            return;
        [TGShareMenu presentInParentController:strongSelf menuController:nil buttonTitle:TGLocalized(@"VoiceChat.CopyInviteLink") buttonAction:^
        {
            [[UIPasteboard generalPasteboard] setString:link];
            [[[TGProgressWindow alloc] init] dismissWithSuccess];
        } shareAction:^(NSArray *peerIds, NSString *caption)
        {
            [[TGShareSignals shareText:link toPeerIds:peerIds caption:caption] startWithNext:nil];
        } externalShareItemSignal:[SSignal single:[NSURL URLWithString:link]] sourceView:strongSelf.view sourceRect:nil barButtonItem:nil];
    } error:^(__unused id error)
    {
        [weakSelf presentToastWithText:TGLocalized(@"VoiceChat.InviteLinkFailed")];
    } completed:nil]];
}

- (void)presentActionsForPeerId:(int64_t)peerId sourceView:(UIView *)sourceView
{
    TGGroupCallParticipant *participant = [_state.participants participantWithPeerId:peerId];
    __weak TGVoiceChatController *weakSelf = self;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    NSDictionary *info = [self peerInfoForPeerId:peerId];
    TGVoiceVolumeItem *volumeItem = nil;
    bool isMe = peerId == _state.myPeerId;

    if (!isMe)
    {
        [actions addObject:[self action:TGLocalized(TGPeerIdIsChannel(peerId) ? @"VoiceChat.OpenChannel" : @"VoiceChat.OpenChat") type:TGMenuSheetButtonTypeDefault block:^
        {
            __strong TGVoiceChatController *strongSelf = weakSelf;
            [strongSelf openChatWithPeerId:peerId];
        }]];
    }

    if (participant != nil && !isMe)
    {
        if (_state.canManageCall)
        {
            if ([participant isMutedByAdmin])
            {
                [actions addObject:[self action:TGLocalized(@"VoiceChat.UnmutePeer") type:TGMenuSheetButtonTypeDefault block:^
                {
                    __strong TGVoiceChatController *strongSelf = weakSelf;
                    [strongSelf->_session setParticipantMuted:false peerId:peerId];
                }]];
            }
            else
            {
                [actions addObject:[self action:TGLocalized(@"VoiceChat.MutePeer") type:TGMenuSheetButtonTypeDefault block:^
                {
                    __strong TGVoiceChatController *strongSelf = weakSelf;
                    [strongSelf->_session setParticipantMuted:true peerId:peerId];
                }]];
            }
        }
        else
        {
            bool mutedByYou = participant.mutedByYou;
            [actions addObject:[self action:TGLocalized(mutedByYou ? @"VoiceChat.UnmuteForMe" : @"VoiceChat.MuteForMe") type:TGMenuSheetButtonTypeDefault block:^
            {
                __strong TGVoiceChatController *strongSelf = weakSelf;
                [strongSelf->_session setParticipantMuted:!mutedByYou peerId:peerId];
            }]];
        }

        volumeItem = [[TGVoiceVolumeItem alloc] initWithVolume:participant.volume];
        __weak TGGroupCallSession *session = _session;
        volumeItem.changed = ^(int32_t value, bool save) {
            if (save) [session setVolume:value forPeerId:peerId];
            else [session previewVolume:value forPeerId:peerId];
        };

        if (_state.canManageCall && TGPeerIdIsChannel(_session.peerId) && TGPeerIdIsUser(peerId))
        {
            [actions addObject:[self action:TGLocalized(@"VoiceChat.RemovePeer") type:TGMenuSheetButtonTypeDestructive block:^
            {
                __strong TGVoiceChatController *strongSelf = weakSelf;
                [strongSelf confirmRemovePeerId:peerId];
            }]];
        }
    }
    else if (isMe && _state.raisedHand)
    {
        [actions addObject:[self action:TGLocalized(@"VoiceChat.CancelSpeakRequest") type:TGMenuSheetButtonTypeDefault block:^
        {
            __strong TGVoiceChatController *strongSelf = weakSelf;
            [strongSelf->_session lowerHand];
        }]];
    }

    if (actions.count == 0)
        return;
    [self presentMenuWithTitle:info[@"title"] actions:actions sourceView:sourceView volumeItem:volumeItem];
}

- (void)confirmRemovePeerId:(int64_t)peerId
{
    TGUser *user = [TGDatabaseInstance() loadUser:peerId];
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:_session.peerId];
    if (user == nil || conversation == nil)
        return;
    NSString *format = TGLocalized(conversation.isChannelGroup ? @"VoiceChat.RemovePeerConfirmation" : @"VoiceChat.RemovePeerConfirmationChannel");
    [TGCustomAlertView presentAlertWithTitle:nil message:[[NSString alloc] initWithFormat:format, user.displayName] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"VoiceChat.RemovePeerRemove") destructive:true completionBlock:^(bool okButtonPressed)
    {
        if (!okButtonPressed)
            return;
        TGChannelBannedRights *rights = [[TGChannelBannedRights alloc] initWithBanReadMessages:true banSendMessages:true banSendMedia:true banSendStickers:true banSendGifs:true banSendGames:true banSendInline:true banEmbedLinks:true timeout:INT32_MAX];
        [[TGChannelManagementSignals updateChannelBannedRightsAndGetMembership:conversation.conversationId accessHash:conversation.accessHash user:user rights:rights] startWithNext:nil];
    } disableKeyboardWorkaround:false];
}

- (void)openChatWithPeerId:(int64_t)peerId
{
    [self animateOutWithCompletion:^
    {
        TGConversation *conversation = TGPeerIdIsUser(peerId) ? nil : [TGDatabaseInstance() loadConversationWithId:peerId];
        [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:conversation];
    }];
}

#pragma mark - Action button

- (void)actionButtonPress:(UILongPressGestureRecognizer *)recognizer
{
    TGGroupCallSessionState *state = _state;
    if (state == nil)
        return;
    bool ended = recognizer.state == UIGestureRecognizerStateEnded || recognizer.state == UIGestureRecognizerStateCancelled;
    bool inside = [_actionButton isPointInsideButton:[recognizer locationInView:_actionButton]];

    if (state.isScheduled)
    {
        if (recognizer.state == UIGestureRecognizerStateBegan)
            _actionButton.pressing = true;
        else if (ended)
        {
            _actionButton.pressing = false;
            if (inside && recognizer.state == UIGestureRecognizerStateEnded)
            {
                if (state.canManageCall)
                    [_session startScheduledCall];
                else
                {
                    if (!state.info.scheduleStartSubscribed)
                        [self presentToastWithText:TGLocalized(@"VoiceChat.ReminderNotify")];
                    [_session toggleScheduledSubscription];
                }
            }
        }
        return;
    }

    bool connected = state.joinState == TGGroupCallSessionJoinStateJoined && state.networkState == TGGroupCallSessionNetworkStateConnected;
    bool mutedByAdmin = state.isMuted && !state.canUnmute;
    if (ended && (_pressTimer != nil || _pushingToTalk) && (!connected || mutedByAdmin))
    {
        [self cancelPress];
        return;
    }

    if (!connected)
    {
        if (ended)
            _actionButton.pressing = false;
        return;
    }

    if (mutedByAdmin)
    {
        if (recognizer.state == UIGestureRecognizerStateBegan)
            _actionButton.pressing = true;
        else if (ended)
        {
            _actionButton.pressing = false;
            if (inside && recognizer.state == UIGestureRecognizerStateEnded)
            {
                [_session raiseHand];
                [_actionButton playRandomHandAnimation];
            }
        }
        return;
    }

    if (recognizer.state == UIGestureRecognizerStateBegan)
    {
        _actionButton.pressing = true;
        _pressTimestamp = 0.0;
        [_pressTimer invalidate];
        _pressTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(pressTimerFired) interval:0.185 repeat:false];
    }
    else if (ended)
    {
        if (_pressTimer != nil)
        {
            [_pressTimer invalidate];
            _pressTimer = nil;
            _pushingToTalk = false;
            _actionButton.pressing = false;
            if (recognizer.state == UIGestureRecognizerStateEnded)
                [_session toggleMute];
        }
        else if (_pushingToTalk && _pressTimestamp > DBL_EPSILON && CFAbsoluteTimeGetCurrent() < _pressTimestamp + 0.5)
        {
            _pushingToTalk = false;
            _actionButton.pressing = false;
            [_session setMuted:false];
        }
        else
        {
            _pushingToTalk = false;
            _actionButton.pressing = false;
            [_session setMuted:true];
        }
        [self applyState:_session.currentState];
    }
}

- (void)cancelPress
{
    [_pressTimer invalidate];
    _pressTimer = nil;
    _actionButton.pressing = false;
    if (_pushingToTalk)
    {
        _pushingToTalk = false;
        [_session setMuted:true];
    }
    [self applyState:_session.currentState];
}

- (void)pressTimerFired
{
    _pressTimer = nil;
    _pressTimestamp = CFAbsoluteTimeGetCurrent();
    if (_state.isMuted)
    {
        _pushingToTalk = true;
        [_session setMuted:false];
    }
    [self applyState:_session.currentState];
}

@end
