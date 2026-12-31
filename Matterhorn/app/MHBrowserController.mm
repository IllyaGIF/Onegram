#import "MHBrowserController.h"

#import "MHSystemSupport.h"

#import "MHDeviceCenter.h"
#import "MHFormArea.h"
#import "MHNotificationPresenter.h"
#import "MHLayerTree.h"
#import "MHRefreshLink.h"

#import <QuartzCore/QuartzCore.h>

#include <mach/mach.h>

#include "platform/browser_identity.h"
#include "platform/trace.h"

namespace {

constexpr int kTileSize = 256;
constexpr CGFloat kBarHeight = 44;
constexpr NSUInteger kMaximumChosenScales = 32;
constexpr CGFloat kToolbarButtonWidth = 64;
constexpr CGFloat kToolbarGlyphSide = 24;
constexpr CGFloat kToolbarHighlightedAlpha = 0.4f;
constexpr CGFloat kToolbarDisabledAlpha = 0.3f;
constexpr CGFloat kMainButtonHeight = 44;
constexpr CGFloat kMainButtonSideInset = 8;
constexpr CGFloat kMainButtonVerticalInset = 6;
constexpr float kCompactScreenWidth = 320;
constexpr float kCompactMiniAppWidth = 376;
constexpr CGFloat kScaleRoundingTolerance = 0.01f;
constexpr float kLayerPrefetchMargin = 0.5f;
constexpr float kLayerRetentionMargin = 1.5f;
constexpr mh::usize kMaximumLanguages = 4;
constexpr float kPanMaximumVelocity = 4;
constexpr float kPanMinimumFlingVelocity = 0.15f;
constexpr float kPanRestVelocity = 0.02f;
constexpr CFTimeInterval kPanSelectionHold = 0.4;
constexpr CFTimeInterval kPanAnswerTime = 0.1;
constexpr NSTimeInterval kRetainedMiniAppActiveInterval = 10;
constexpr NSTimeInterval kRetainedMiniAppLifetime = 600;
constexpr unsigned long long kRetainedMiniAppMemoryShare = 2;
constexpr NSTimeInterval kPreparedMiniAppActiveInterval = 45;
constexpr unsigned long long kPreparedMiniAppMemoryShare = 3;
constexpr CFTimeInterval kMiniAppTouchInterval = 10;
constexpr CGFloat kLightHeaderLuminance = 0.705f;
constexpr NSUInteger kDeviceStorageCapacity = 5 * 1024 * 1024;
constexpr NSInteger kPromptFieldTag = 1;
constexpr CGFloat kPromptFieldHeight = 31;
constexpr CGFloat kPromptFieldSideInset = 12;
constexpr CGFloat kPromptFieldBottomInset = 68;

UINavigationController* retainedMiniAppNavigation = nil;
MHBrowserController* retainedMiniAppBrowser = nil;
NSTimer* retainedMiniAppSuspendTimer = nil;
NSTimer* retainedMiniAppExpirationTimer = nil;
bool tracingRequested = false;
MHJsonReader fallbackJsonReader = NULL;
MHJsonWriter fallbackJsonWriter = NULL;

id jsonObjectFromData(NSData* data)
{
    if (![data length])
        return nil;
    if ([NSJSONSerialization class])
        return [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingAllowFragments error:NULL];
    return fallbackJsonReader ? fallbackJsonReader(data, NULL) : nil;
}

NSData* dataFromJsonContainer(id container)
{
    if (![container isKindOfClass:[NSDictionary class]] && ![container isKindOfClass:[NSArray class]])
        return nil;
    if (![NSJSONSerialization class])
        return fallbackJsonWriter ? fallbackJsonWriter(container, NULL) : nil;
    return [NSJSONSerialization isValidJSONObject:container] ? [NSJSONSerialization dataWithJSONObject:container options:0 error:NULL] : nil;
}

NSString* keyboardFrameNotification()
{
#if __IPHONE_OS_VERSION_MIN_REQUIRED < 50000
    if (&UIKeyboardWillChangeFrameNotification == NULL)
        return UIKeyboardWillShowNotification;
#endif
    return UIKeyboardWillChangeFrameNotification;
}

void disableScrollGestures(UIScrollView* scrollView)
{
    if ([scrollView respondsToSelector:@selector(panGestureRecognizer)]) {
        scrollView.panGestureRecognizer.enabled = NO;
        scrollView.pinchGestureRecognizer.enabled = NO;
        return;
    }
    if (![scrollView respondsToSelector:@selector(gestureRecognizers)]) {
        scrollView.scrollEnabled = NO;
        scrollView.canCancelContentTouches = NO;
        return;
    }
    for (UIGestureRecognizer* recognizer in scrollView.gestureRecognizers) {
        if ([recognizer isKindOfClass:[UIPanGestureRecognizer class]] || [recognizer isKindOfClass:[UIPinchGestureRecognizer class]])
            recognizer.enabled = NO;
    }
}

void dismissFromPresenter(UIViewController* controller)
{
#if __IPHONE_OS_VERSION_MIN_REQUIRED < 50000
    if (![controller respondsToSelector:@selector(presentingViewController)]) {
        [controller dismissModalViewControllerAnimated:YES];
        return;
    }
#endif
    UIViewController* navigation = controller.navigationController;
    UIViewController* presenter = navigation.presentingViewController ? navigation.presentingViewController : controller.presentingViewController;
    [presenter dismissViewControllerAnimated:YES completion:nil];
}

UITextField* addPromptField(UIAlertView* alertView)
{
    if ([alertView respondsToSelector:@selector(setAlertViewStyle:)]) {
        alertView.alertViewStyle = UIAlertViewStylePlainTextInput;
        return [alertView textFieldAtIndex:0];
    }
    alertView.message = [alertView.message stringByAppendingString:@"\n\n"];
    UITextField* field = [[[UITextField alloc] initWithFrame:CGRectZero] autorelease];
    field.tag = kPromptFieldTag;
    field.borderStyle = UITextBorderStyleRoundedRect;
    field.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    [alertView addSubview:field];
    return field;
}

UITextField* promptField(UIAlertView* alertView)
{
    if ([alertView respondsToSelector:@selector(textFieldAtIndex:)])
        return [alertView textFieldAtIndex:0];
    return (UITextField*)[alertView viewWithTag:kPromptFieldTag];
}

mh::app::TileViewport tileViewport(CGRect area, CGFloat tilePoints, int columns, int rows)
{
    if (CGRectIsEmpty(area))
        return {};
    return {
        MAX(0, static_cast<int>(floorf(CGRectGetMinX(area) / tilePoints))),
        MAX(0, static_cast<int>(floorf(CGRectGetMinY(area) / tilePoints))),
        MIN(columns - 1, static_cast<int>(ceilf(CGRectGetMaxX(area) / tilePoints)) - 1),
        MIN(rows - 1, static_cast<int>(ceilf(CGRectGetMaxY(area) / tilePoints)) - 1)
    };
}

enum class ToolbarGlyph {
    Back,
    Forward,
    Reload,
    Stop,
};

void drawReloadGlyph(CGContextRef context)
{
    constexpr CGFloat center = kToolbarGlyphSide / 2;
    constexpr CGFloat radius = 8;
    constexpr CGFloat startAngle = 0.6f;
    constexpr CGFloat endAngle = 5.6f;
    constexpr CGFloat arrowLength = 5;
    constexpr CGFloat arrowHalfWidth = 4;
    const CGFloat outwardX = cosf(endAngle);
    const CGFloat outwardY = sinf(endAngle);
    const CGFloat endX = center + radius * outwardX;
    const CGFloat endY = center + radius * outwardY;
    CGContextAddArc(context, center, center, radius, startAngle, endAngle, 0);
    CGContextStrokePath(context);
    CGContextMoveToPoint(context, endX - arrowLength * outwardY, endY + arrowLength * outwardX);
    CGContextAddLineToPoint(context, endX + arrowHalfWidth * outwardX, endY + arrowHalfWidth * outwardY);
    CGContextAddLineToPoint(context, endX - arrowHalfWidth * outwardX, endY - arrowHalfWidth * outwardY);
    CGContextClosePath(context);
    CGContextFillPath(context);
}

UIImage* toolbarGlyphImage(ToolbarGlyph glyph, UIColor* color, CGFloat alpha)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(kToolbarGlyphSide, kToolbarGlyphSide), NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetAlpha(context, alpha);
    CGContextBeginTransparencyLayer(context, NULL);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 2);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    switch (glyph) {
    case ToolbarGlyph::Back:
        CGContextMoveToPoint(context, 15.5f, 3.5f);
        CGContextAddLineToPoint(context, 7, 12);
        CGContextAddLineToPoint(context, 15.5f, 20.5f);
        CGContextStrokePath(context);
        break;
    case ToolbarGlyph::Forward:
        CGContextMoveToPoint(context, 8.5f, 3.5f);
        CGContextAddLineToPoint(context, 17, 12);
        CGContextAddLineToPoint(context, 8.5f, 20.5f);
        CGContextStrokePath(context);
        break;
    case ToolbarGlyph::Reload:
        drawReloadGlyph(context);
        break;
    case ToolbarGlyph::Stop:
        CGContextMoveToPoint(context, 5, 5);
        CGContextAddLineToPoint(context, 19, 19);
        CGContextMoveToPoint(context, 19, 5);
        CGContextAddLineToPoint(context, 5, 19);
        CGContextStrokePath(context);
        break;
    }
    CGContextEndTransparencyLayer(context);
    UIImage* image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

dispatch_queue_t engineClosingQueue()
{
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("matterhorn.engine.closing", NULL);
    });
    return queue;
}

NSString* libraryDirectory(NSString* miniAppStorageKey)
{
    NSString* library = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) objectAtIndex:0] stringByAppendingPathComponent:@"Matterhorn"];
    return miniAppStorageKey ? [[library stringByAppendingPathComponent:@"MiniApps"] stringByAppendingPathComponent:miniAppStorageKey] : library;
}

bool fitsMemoryShare(unsigned long long share)
{
    task_basic_info_data_t info;
    mach_msg_type_number_t count = TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_BASIC_INFO, reinterpret_cast<task_info_t>(&info), &count) != KERN_SUCCESS)
        return false;
    const unsigned long long budget = [NSProcessInfo processInfo].physicalMemory / share;
    const bool fits = info.resident_size <= budget;
    if (!fits)
        mh::platform::trace::event("mini_app.retain.skip", mh::platform::trace::navigation(), "resident=%llu budget=%llu",
            static_cast<unsigned long long>(info.resident_size), budget);
    return fits;
}

void performMessages(void* info);

bool isClipboardDialog(mh::script::DialogKind kind)
{
    return kind == mh::script::DialogKind::Copy || kind == mh::script::DialogKind::Paste || kind == mh::script::DialogKind::OfferCopy;
}

NSString* stringFromText(const mh::Vector<char>& text)
{
    NSString* result = [[NSString alloc] initWithBytes:text.data() length:text.size() encoding:NSUTF8StringEncoding];
    if (!result)
        result = [[NSString alloc] initWithBytes:text.data() length:text.size() encoding:NSISOLatin1StringEncoding];
    return [result autorelease];
}

UIColor* colorFromRgba(uint32_t rgba)
{
    return [UIColor colorWithRed:((rgba >> 24) & 0xff) / 255.0f green:((rgba >> 16) & 0xff) / 255.0f blue:((rgba >> 8) & 0xff) / 255.0f alpha:(rgba & 0xff) / 255.0f];
}

UIColor* colorFromHexString(id value)
{
    if (![value isKindOfClass:[NSString class]] || [value length] != 7 || ![value hasPrefix:@"#"])
        return nil;
    NSScanner* scanner = [NSScanner scannerWithString:[value substringFromIndex:1]];
    unsigned int rgb = 0;
    if (![scanner scanHexInt:&rgb] || ![scanner isAtEnd])
        return nil;
    return colorFromRgba((rgb << 8) | 0xff);
}

UIColor* contrastingColor(UIColor* color)
{
    const CGFloat* components = CGColorGetComponents(color.CGColor);
    const CGFloat luminance = CGColorGetNumberOfComponents(color.CGColor) < 3
        ? components[0]
        : components[0] * 0.299f + components[1] * 0.587f + components[2] * 0.114f;
    return luminance > kLightHeaderLuminance ? [UIColor blackColor] : [UIColor whiteColor];
}

id miniAppStringOrNull(NSDictionary* data, NSString* key)
{
    id value = [data objectForKey:key];
    return [value isKindOfClass:[NSString class]] ? value : [NSNull null];
}

BOOL miniAppEventNeedsUser(NSString* name)
{
    static NSSet* names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [[NSSet alloc] initWithObjects:@"web_app_open_popup", @"web_app_open_link", @"web_app_open_tg_link", @"web_app_open_invoice",
            @"web_app_open_scan_qr_popup", @"web_app_request_write_access", @"web_app_request_phone", @"web_app_switch_inline_query", @"web_app_data_send",
            @"web_app_biometry_request_access", @"web_app_biometry_request_auth", @"web_app_biometry_open_settings", nil];
    });
    return [names containsObject:name];
}

NSDictionary* unavailableMiniAppReplies()
{
    static NSDictionary* replies;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary* unsupported = @{@"error": @"UNSUPPORTED"};
        NSDictionary* unavailable = @{@"available": @NO};
        NSDictionary* insets = @{@"top": @0, @"bottom": @0, @"left": @0, @"right": @0};
        replies = [@{
            @"web_app_request_safe_area": @[@"safe_area_changed", insets],
            @"web_app_request_content_safe_area": @[@"content_safe_area_changed", insets],
            @"web_app_request_fullscreen": @[@"fullscreen_failed", unsupported],
            @"web_app_exit_fullscreen": @[@"fullscreen_changed", @{@"is_fullscreen": @NO}],
            @"web_app_check_home_screen": @[@"home_screen_checked", @{@"status": @"unsupported"}],
            @"web_app_add_to_home_screen": @[@"home_screen_failed", unsupported],
            @"web_app_check_location": @[@"location_checked", unavailable],
            @"web_app_request_location": @[@"location_requested", unavailable],
            @"web_app_start_accelerometer": @[@"accelerometer_failed", unsupported],
            @"web_app_start_gyroscope": @[@"gyroscope_failed", unsupported],
            @"web_app_start_device_orientation": @[@"device_orientation_failed", unsupported],
            @"web_app_set_emoji_status": @[@"emoji_status_failed", unsupported],
            @"web_app_request_emoji_status_access": @[@"emoji_status_access_requested", @{@"status": @"cancelled"}],
            @"web_app_send_prepared_message": @[@"prepared_message_failed", unsupported],
            @"web_app_request_file_download": @[@"file_download_requested", @{@"status": @"cancelled"}],
            @"web_app_request_chat": @[@"requested_chat_failed", unsupported],
            @"web_app_secure_storage_save_key": @[@"secure_storage_failed", unsupported],
            @"web_app_secure_storage_get_key": @[@"secure_storage_failed", unsupported],
            @"web_app_secure_storage_restore_key": @[@"secure_storage_failed", unsupported],
            @"web_app_secure_storage_clear": @[@"secure_storage_failed", unsupported]
        } copy];
    });
    return replies;
}

CGSize scaledContentSize(float width, float height, float scale)
{
    return CGSizeMake(ceilf(width * scale - kScaleRoundingTolerance), ceilf(height * scale - kScaleRoundingTolerance));
}

float miniAppZoom()
{
    UIScreen* screen = [UIScreen mainScreen];
    const CGSize size = screen.bounds.size;
    const BOOL doubled = [screen respondsToSelector:@selector(scale)] && screen.scale == 2;
    return doubled && MIN(size.width, size.height) == kCompactScreenWidth ? kCompactScreenWidth / kCompactMiniAppWidth : 1;
}

mh::StringView viewOf(NSString* string)
{
    return mh::StringView([string UTF8String], [string lengthOfBytesUsingEncoding:NSUTF8StringEncoding]);
}

}

@interface MHMiniAppTitleView : UIControl {
    UILabel* _label;
    UIImageView* _chevron;
}

- (id)initWithTitle:(NSString*)title color:(UIColor*)color;

@end

@implementation MHMiniAppTitleView

+ (UIImage*)chevronImageWithColor:(UIColor*)color
{
    const CGSize size = CGSizeMake(12, 8);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 2);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, 1, 1.5f);
    CGContextAddLineToPoint(context, size.width / 2, size.height - 1.5f);
    CGContextAddLineToPoint(context, size.width - 1, 1.5f);
    CGContextStrokePath(context);
    UIImage* image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (id)initWithTitle:(NSString*)title color:(UIColor*)color
{
    self = [super initWithFrame:CGRectMake(0, 0, 200, 44)];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        _label = [[UILabel alloc] initWithFrame:CGRectZero];
        _label.backgroundColor = [UIColor clearColor];
        _label.font = [UIFont boldSystemFontOfSize:17];
        _label.textColor = color;
        _label.lineBreakMode = NSLineBreakByTruncatingTail;
        _label.text = title;
        _label.userInteractionEnabled = NO;
        [self addSubview:_label];
        _chevron = [[UIImageView alloc] initWithImage:[MHMiniAppTitleView chevronImageWithColor:color]];
        _chevron.userInteractionEnabled = NO;
        [self addSubview:_chevron];
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        CGSize labelSize = [_label sizeThatFits:CGSizeMake(CGFLOAT_MAX, 44)];
        self.frame = CGRectMake(0, 0, ceilf(labelSize.width) + 8 + _chevron.bounds.size.width, 44);
    }
    return self;
}

- (void)dealloc
{
    [_label release];
    [_chevron release];
    [super dealloc];
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5f : 1;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGSize chevronSize = _chevron.bounds.size;
    CGFloat labelWidth = MAX(0, bounds.size.width - chevronSize.width - 8);
    CGFloat labelHeight = ceilf(_label.font.ascender - _label.font.descender);
    _label.frame = CGRectMake(0, floorf((bounds.size.height - labelHeight) / 2), labelWidth, labelHeight);
    _chevron.frame = CGRectMake(labelWidth + 8, floorf((bounds.size.height - chevronSize.height) / 2) + 1, chevronSize.width, chevronSize.height);
}

@end

@interface MHMiniAppButton : UIButton {
    UIActivityIndicatorView* _progress;
    BOOL _shown;
}

@property (nonatomic, readonly) BOOL shown;

- (void)applyData:(NSDictionary*)data color:(UIColor*)color textColor:(UIColor*)textColor;
- (void)hide;

@end

@implementation MHMiniAppButton

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.titleLabel.font = [UIFont boldSystemFontOfSize:16];
        self.titleLabel.adjustsFontSizeToFitWidth = YES;
#if __IPHONE_OS_VERSION_MIN_REQUIRED >= 60000
        self.titleLabel.minimumScaleFactor = 11.0f / 16.0f;
#else
        self.titleLabel.minimumFontSize = 11;
#endif
        self.titleEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);
        roundCorners(self.layer, 8);
        self.hidden = YES;
        _progress = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        [self addSubview:_progress];
    }
    return self;
}

- (void)dealloc
{
    [_progress release];
    [super dealloc];
}

- (BOOL)shown
{
    return _shown;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _progress.center = CGPointMake(floorf(self.bounds.size.width / 2), floorf(self.bounds.size.height / 2));
}

- (void)hide
{
    _shown = NO;
    self.hidden = YES;
    [_progress stopAnimating];
}

- (void)applyData:(NSDictionary*)data color:(UIColor*)color textColor:(UIColor*)textColor
{
    NSString* title = [data objectForKey:@"text"];
    _shown = [[data objectForKey:@"is_visible"] isEqual:@YES] && [title isKindOfClass:[NSString class]] && title.length;
    if (!_shown) {
        [self hide];
        return;
    }
    const BOOL progress = [[data objectForKey:@"is_progress_visible"] isEqual:@YES];
    [self setTitle:progress ? @"" : title forState:UIControlStateNormal];
    [self setTitleColor:textColor forState:UIControlStateNormal];
    [self setTitleColor:[textColor colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
    self.backgroundColor = color;
    self.accessibilityLabel = title;
    self.enabled = [[data objectForKey:@"is_active"] isEqual:@YES];
    self.hidden = NO;
    if ([_progress respondsToSelector:@selector(setColor:)])
        _progress.color = textColor;
    if (progress)
        [_progress startAnimating];
    else
        [_progress stopAnimating];
}

@end

class MHHostBridge final : public mh::app::HostListener {
public:
    explicit MHHostBridge(CFRunLoopSourceRef source)
        : m_source(source)
    {
    }

    void hostHasMessages() override
    {
        CFRunLoopSourceSignal(m_source);
        CFRunLoopWakeUp(CFRunLoopGetMain());
    }

    void setRefreshSource(CFRunLoopSourceRef source) { m_refreshSource = source; }

    void hostWantsRefresh() override
    {
        CFRunLoopSourceSignal(m_refreshSource);
        CFRunLoopWakeUp(CFRunLoopGetMain());
    }

private:
    CFRunLoopSourceRef m_source;
    CFRunLoopSourceRef m_refreshSource { nullptr };
};

@interface MHBrowserController () <MHNotificationPresenterDelegate>
+ (void)clearRetainedMiniApp;
+ (void)retainMiniApp:(MHBrowserController*)browser navigation:(UINavigationController*)navigation activeInterval:(NSTimeInterval)activeInterval;
+ (void)closeRetainedMiniAppInBackground;
- (void)hideMiniApp;
- (void)prepareMiniApp;
- (void)engineStopped;
- (void)shutdownInBackground;
- (BOOL)retainClosedMiniApp;
- (void)stopMiniAppKeepAlive;
- (void)dismissMiniApp;
- (void)sendMiniAppEvent:(NSString *)name data:(NSDictionary *)data;
- (UIColor *)miniAppColorFromData:(NSDictionary *)data;
- (void)sendMiniAppTheme;
- (void)updateMiniAppBackgroundColor:(NSDictionary *)data;
- (void)updateMiniAppBottomBarColor:(NSDictionary *)data;
- (UIColor *)miniAppHeaderColor;
- (void)drainMessages;
- (void)applyMessage:(mh::app::HostMessage&)message;
- (void)clearContent;
- (void)rememberPageScale;
- (void)applyState:(const mh::app::PageState&)state;
- (void)resetContent:(const mh::app::PageState&)state address:(NSString*)address;
- (void)applyPageZoom:(const mh::page::TouchZoom&)zoom;
- (void)settlePageScale;
- (void)rescalePage:(CGFloat)scale offset:(CGPoint)offset;
- (void)trackPanTouches:(const MHPageTouch*)contacts count:(NSUInteger)count phase:(MHPageTouchPhase)phase;
- (void)sendTouches:(const MHPageTouch*)contacts count:(NSUInteger)count phase:(MHPageTouchPhase)phase;
- (void)beginPan:(const mh::page::PanGesture&)gesture;
- (BOOL)claimPan:(mh::page::PanGesture&)gesture contacts:(const MHPageTouch*)contacts count:(NSUInteger)count;
- (BOOL)decidePan:(mh::page::PanGesture&)gesture expired:(BOOL)expired;
- (void)claimContestedPan;
- (void)cancelContestedPan;
- (BOOL)scrollPanByX:(CGFloat)x y:(CGFloat)y;
- (void)moveScrollerTo:(CGPoint)offset;
- (void)reportScroller;
- (void)releasePan;
- (void)panFrame:(CADisplayLink*)link;
- (void)finishPan;
- (void)updateViewportScroll;
- (void)addTile:(mh::app::TileImage&)tile;
- (void)finishTile:(mh::app::TileCoordinate)tile;
- (mh::paint::Rect)visiblePageRect;
- (void)updateTiles;
- (void)removeStaleTiles;
- (void)presentTilesIfVisibleComplete;
- (void)updateToolbar;
- (UIButton*)toolbarButtonWithGlyph:(ToolbarGlyph)glyph x:(CGFloat)x action:(SEL)action label:(NSString*)label;
- (void)startEngine;
- (void)showDialog:(mh::app::HostMessage&)message;
- (void)reportScroll:(BOOL)force;
- (mh::page::Screen)currentScreen;
- (mh::page::ScreenOrientation)currentOrientation;
- (void)applyTextInput:(const mh::page::TextInputState&)state;
- (void)hideTextInput;
- (void)showChoices:(const mh::page::ChoiceList&)list;
- (void)hideChoices;
- (void)showFilePicker:(const mh::page::FileRequest&)request;
- (void)finishFiles:(NSArray*)files;
- (void)hideFilePicker;
- (UIToolbar*)createInputToolbar;
- (UIReturnKeyType)returnKeyForInputType:(NSString*)type hint:(NSString*)hint;
- (NSString*)defaultDialogCancelTitle;
- (void)showNotice:(NSString*)text;
- (void)presentDialogWithTitle:(NSString*)title message:(NSString*)message cancelTitle:(NSString*)cancelTitle acceptTitle:(NSString*)acceptTitle input:(NSString*)input;
- (void)finishDialogAccepted:(BOOL)accepted input:(NSString*)input;
- (void)dismissDialog;
- (void)applyDeviceRequest:(mh::device::Request&)request;
- (void)removePermissionQuestion:(uint32_t)identifier;
- (void)showNextDialog;
- (MHNotificationPresenter*)notificationPresenter;
- (NSString*)questionForPermission:(mh::device::PermissionTopic)topic;
- (NSString*)allowTitle;
- (NSString*)refuseTitle;
- (void)positionTextInput;
- (void)sendTextInput:(mh::page::TextInputKey)key finished:(BOOL)finished;
- (void)backspaceWithoutText;
- (void)rememberInputText:(NSString*)text;
- (void)formFieldChanged:(UITextField*)field;
- (void)finishTextInput:(id)sender;
- (void)keyboardChanged:(NSNotification*)notification;
- (void)applicationWillResignActive:(NSNotification*)notification;
- (void)applicationDidEnterBackground:(NSNotification*)notification;
- (void)applicationWillEnterForeground:(NSNotification*)notification;
@end

@interface MHFixedViewport : UIView
@end

@implementation MHFixedViewport

- (UIView*)hitTest:(CGPoint)point withEvent:(UIEvent*)event
{
    UIView* target = [super hitTest:point withEvent:event];
    return target == self ? nil : target;
}

@end

@interface MHFormField : UITextField
@end

@implementation MHFormField
- (void)deleteBackward
{
    if (deletesNothing(self))
        [(MHBrowserController*)self.delegate backspaceWithoutText];
    [super deleteBackward];
}

- (void)setSelectedTextRange:(UITextRange*)range
{
    [super setSelectedTextRange:range];
    [self sendActionsForControlEvents:UIControlEventEditingChanged];
}
@end

namespace {

void performMessages(void* info)
{
    [static_cast<MHBrowserController*>(info) drainMessages];
}

}

@implementation MHBrowserController

+ (void)setTracingEnabled:(BOOL)enabled
{
    tracingRequested = enabled;
}

+ (void)setFallbackJsonReader:(MHJsonReader)reader writer:(MHJsonWriter)writer
{
    fallbackJsonReader = reader;
    fallbackJsonWriter = writer;
}

- (id)init
{
    self = [super init];
    if (!self)
        return nil;
    _tiles = [[NSMutableDictionary alloc] init];
    _fixedTiles = [[NSMutableDictionary alloc] init];
    _staleTiles = [[NSMutableArray alloc] init];
    _chosenScales = [[NSMutableDictionary alloc] init];
    _colorSpace = CGColorSpaceCreateDeviceRGB();
    _lastRequest = mh::constructAt<mh::Vector<mh::app::TileCoordinate>>(mh::memory::allocate(mh::Pool::Base, sizeof(mh::Vector<mh::app::TileCoordinate>)));
    CFRunLoopSourceContext context {};
    context.info = self;
    context.perform = &performMessages;
    _messageSource = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &context);
    CFRunLoopAddSource(CFRunLoopGetMain(), _messageSource, kCFRunLoopCommonModes);
    CFRunLoopAddSource(CFRunLoopGetMain(), _messageSource, (CFStringRef)UITrackingRunLoopMode);
    _bridge = mh::constructAt<MHHostBridge>(mh::memory::allocate(mh::Pool::Base, sizeof(MHHostBridge)), _messageSource);
    _host = mh::constructAt<mh::app::EngineHost>(mh::memory::allocate(mh::Pool::Base, sizeof(mh::app::EngineHost)), *_bridge, true, true);
    _refreshLink = [[MHRefreshLink alloc] initWithHost:_host];
    _bridge->setRefreshSource(_refreshLink.requestSource);
    _host->setSupportsFullscreen(true);
    UIScreen* screen = [UIScreen mainScreen];
    _screenScale = [screen respondsToSelector:@selector(scale)] ? [screen scale] : 1;
    _pageScale = 1;
    _pageZoom = 1;
    [self setToolbarBackgroundColor:[UIColor colorWithWhite:0.97f alpha:1] separatorColor:[UIColor colorWithWhite:0.7f alpha:1]
        buttonColor:[UIColor colorWithRed:0 green:0.48f blue:1 alpha:1]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardChanged:) name:keyboardFrameNotification() object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardChanged:) name:UIKeyboardWillHideNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationWillResignActive:) name:UIApplicationWillResignActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationDidEnterBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationWillEnterForeground:) name:UIApplicationWillEnterForegroundNotification object:nil];
    return self;
}

- (id)initWithMiniAppURL:(NSURL *)url theme:(NSDictionary *)theme storageKey:(NSString *)storageKey keepAlive:(void (^)(void))keepAlive
{
    self = [self init];
    if (self) {
        _miniAppURL = [url copy];
        _miniAppTheme = [theme copy];
        _miniAppStorageKey = [storageKey copy];
        _miniAppKeepAlive = [keepAlive copy];
        _pageZoom = miniAppZoom();
    }
    return self;
}

- (void)dealloc
{
    [_miniAppURL release];
    [_miniAppTheme release];
    [_miniAppStorageKey release];
    [_miniAppRetentionKey release];
    [_miniAppKeepAlive release];
    [_miniAppMinimize release];
    [_miniAppClose release];
    [_miniAppCustomMethod release];
    [_miniAppInvoice release];
    [_miniAppEvent release];
    [_miniAppHeader release];
    [_miniAppMenu release];
    [_miniAppCloseConfirmation release];
    [_miniAppMainButton release];
    [_miniAppSecondaryButton release];
    [_miniAppSecondaryButtonPosition release];
    [_miniAppBottomBar release];
    [_miniAppHeaderTitleColor release];
    [_miniAppHeaderColorData release];
    [_miniAppBackgroundColorData release];
    [_miniAppBottomBarColorData release];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _formField.delegate = nil;
    _formArea.delegate = nil;
    _dialog.delegate = nil;
    [_dialog dismissWithClickedButtonIndex:_dialog.cancelButtonIndex animated:NO];
    [_dialog release];
    [_deviceCenter invalidate];
    [_deviceCenter release];
    [_notifications invalidate];
    [_notifications release];
    [_permissionQuestions release];
    [_waitingDialog release];
    [self shutdown];
    [_refreshLink invalidate];
    [_refreshLink release];
    mh::destroyAt(_host);
    mh::memory::deallocate(mh::Pool::Base, _host, sizeof(mh::app::EngineHost));
    if (_layerTree) {
        mh::destroyAt(_layerTree);
        mh::memory::deallocate(mh::Pool::Base, _layerTree, sizeof(MHLayerTree));
    }
    mh::destroyAt(_bridge);
    mh::memory::deallocate(mh::Pool::Base, _bridge, sizeof(MHHostBridge));
    mh::destroyAt(_lastRequest);
    mh::memory::deallocate(mh::Pool::Base, _lastRequest, sizeof(mh::Vector<mh::app::TileCoordinate>));
    CFRunLoopSourceInvalidate(_messageSource);
    CFRelease(_messageSource);
    CGColorSpaceRelease(_colorSpace);
    [_committedAddress release];
    [_staleTiles release];
    [_chosenScales release];
    [_tiles release];
    [_fixedTiles release];
    [_fixedPlane release];
    [_fixedViewport release];
    [_backButton release];
    [_forwardButton release];
    [_reloadButton release];
    [_stopButton release];
    [_toolbarBackgroundColor release];
    [_toolbarSeparatorColor release];
    [_toolbarButtonColor release];
    [_toolbarSeparator release];
    [_toolbar release];
    [_pageView release];
    [_scrollView release];
    [_formField release];
    [_formArea release];
    [_formAreaClip release];
    [_inputFontName release];
    [_inputFallbackFonts release];
    [_inputText release];
    _choiceView.delegate = nil;
    [_choiceView release];
    [_filePicker dismiss];
    [_filePicker release];
    [_offeredFiles release];
    [_addressField release];
    [_topBar release];
    [super dealloc];
}

- (void)loadView
{
    CGRect frame = [[UIScreen mainScreen] applicationFrame];
    CGFloat width = frame.size.width;
    CGFloat height = frame.size.height;
    UIView* root = [[UIView alloc] initWithFrame:frame];
    root.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    root.backgroundColor = [UIColor colorWithWhite:0.86f alpha:1];

    _topBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, kBarHeight)];
    _topBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _topBar.backgroundColor = [UIColor colorWithRed:0.82f green:0.85f blue:0.89f alpha:1];
    _addressField = [[UITextField alloc] initWithFrame:CGRectMake(8, 8, width - 16, 28)];
    _addressField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _addressField.borderStyle = UITextBorderStyleRoundedRect;
    _addressField.font = [UIFont systemFontOfSize:15];
    _addressField.keyboardType = UIKeyboardTypeDefault;
    _addressField.returnKeyType = UIReturnKeyGo;
    _addressField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _addressField.autocorrectionType = UITextAutocorrectionTypeNo;
    _addressField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _addressField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _addressField.placeholder = @"Search or enter address";
    _addressField.delegate = self;
    [_topBar addSubview:_addressField];
    [root addSubview:_topBar];

    _scrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(0, kBarHeight, width, height - kBarHeight * 2)];
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scrollView.backgroundColor = root.backgroundColor;
    _scrollView.delegate = self;
    _scrollView.scrollsToTop = YES;
    _scrollView.bouncesZoom = YES;
    disableScrollGestures(_scrollView);
    _scrollView.delaysContentTouches = NO;
    _pageView = [[MHPageView alloc] initWithFrame:CGRectZero];
    _pageView.delegate = self;
    _pageView.opaque = YES;
    _pageView.backgroundColor = [UIColor whiteColor];
    [_scrollView addSubview:_pageView];
    [root addSubview:_scrollView];
    _fixedViewport = [[MHFixedViewport alloc] initWithFrame:_scrollView.frame];
    _fixedViewport.autoresizingMask = _scrollView.autoresizingMask;
    _fixedViewport.clipsToBounds = YES;
    _fixedPlane = [[CALayer alloc] init];
    _fixedPlane.anchorPoint = CGPointZero;
    [_fixedViewport.layer addSublayer:_fixedPlane];
    _layerTree = mh::constructAt<MHLayerTree>(mh::memory::allocate(mh::Pool::Base, sizeof(MHLayerTree)), _pageView.layer, _fixedPlane, _colorSpace);
    [root addSubview:_fixedViewport];

    _toolbar = [[UIView alloc] initWithFrame:CGRectMake(0, height - kBarHeight, width, kBarHeight)];
    _toolbar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    _toolbar.backgroundColor = _toolbarBackgroundColor;
    const CGFloat separatorHeight = 1 / _screenScale;
    _toolbarSeparator = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, separatorHeight)];
    _toolbarSeparator.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _toolbarSeparator.backgroundColor = _toolbarSeparatorColor;
    [_toolbar addSubview:_toolbarSeparator];
    const CGFloat centerX = floorf((width - kToolbarButtonWidth) / 2);
    const CGFloat rightX = width - kToolbarButtonWidth;
    _backButton = [[self toolbarButtonWithGlyph:ToolbarGlyph::Back x:0 action:@selector(goBack:) label:@"Back"] retain];
    _backButton.autoresizingMask = UIViewAutoresizingFlexibleRightMargin;
    _forwardButton = [[self toolbarButtonWithGlyph:ToolbarGlyph::Forward x:centerX action:@selector(goForward:) label:@"Forward"] retain];
    _forwardButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    _reloadButton = [[self toolbarButtonWithGlyph:ToolbarGlyph::Reload x:rightX action:@selector(reload:) label:@"Reload"] retain];
    _reloadButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    _stopButton = [[self toolbarButtonWithGlyph:ToolbarGlyph::Stop x:rightX action:@selector(stopLoading:) label:@"Stop"] retain];
    _stopButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    _backButton.enabled = NO;
    _forwardButton.enabled = NO;
    [root addSubview:_toolbar];

    if (_miniAppURL) {
        _topBar.hidden = YES;
        _toolbar.hidden = YES;
        _scrollView.frame = root.bounds;
        root.backgroundColor = [_miniAppTheme objectForKey:@"backgroundColor"];
        _fixedViewport.frame = _scrollView.frame;
        [self updateMiniAppNavigationButton];
        [self updateMiniAppMenuButton];
    }

    self.view = root;
    [root release];
    if (_miniAppURL)
        [self updateMiniAppTitleView];
    [self updateToolbar];
    [self startEngine];
    if (_started && _miniAppMinimized)
        _host->setVisible(false);
    if (_started && _miniAppURL)
        _host->launchMiniApp(viewOf([_miniAppURL absoluteString]));
}

- (void)setMiniAppMinimizeHandler:(void (^)(void))handler
{
    if (_miniAppMinimize == handler)
        return;
    [_miniAppMinimize release];
    _miniAppMinimize = [handler copy];
    if ([self isViewLoaded])
        [self updateMiniAppTitleView];
}

- (void)setMiniAppCloseHandler:(void (^)(void))handler
{
    if (_miniAppClose == handler)
        return;
    [_miniAppClose release];
    _miniAppClose = [handler copy];
}

- (void)setMiniAppCustomMethodHandler:(void (^)(uint32_t documentId, NSString *requestId, NSString *method, NSString *parameters))handler
{
    if (_miniAppCustomMethod == handler)
        return;
    [_miniAppCustomMethod release];
    _miniAppCustomMethod = [handler copy];
}

- (void)setMiniAppInvoiceHandler:(void (^)(uint32_t documentId, NSString *slug))handler
{
    if (_miniAppInvoice == handler)
        return;
    [_miniAppInvoice release];
    _miniAppInvoice = [handler copy];
}

- (void)setMiniAppEventHandler:(void (^)(uint32_t documentId, NSString *name, NSDictionary *data))handler
{
    if (_miniAppEvent == handler)
        return;
    [_miniAppEvent release];
    _miniAppEvent = [handler copy];
}

- (void)setMiniAppHeaderHandler:(void (^)(UIColor *backgroundColor, UIColor *titleColor))handler
{
    if (_miniAppHeader == handler)
        return;
    [_miniAppHeader release];
    _miniAppHeader = [handler copy];
}

- (void)setMiniAppMenuHandler:(void (^)(void))handler
{
    if (_miniAppMenu == handler)
        return;
    [_miniAppMenu release];
    _miniAppMenu = [handler copy];
    if ([self isViewLoaded])
        [self updateMiniAppMenuButton];
}

- (void)setMiniAppCloseConfirmationHandler:(void (^)(void))handler
{
    if (_miniAppCloseConfirmation == handler)
        return;
    [_miniAppCloseConfirmation release];
    _miniAppCloseConfirmation = [handler copy];
}

- (void)setMiniAppRetentionKey:(NSString *)key
{
    if (_miniAppRetentionKey == key)
        return;
    [_miniAppRetentionKey release];
    _miniAppRetentionKey = [key copy];
}

- (void)setTitle:(NSString *)title
{
    [super setTitle:title];
    if (_miniAppURL && [self isViewLoaded])
        [self updateMiniAppTitleView];
}

- (void)updateMiniAppTitleView
{
    if (!_miniAppURL || !_miniAppMinimize) {
        self.navigationItem.titleView = nil;
        return;
    }
    MHMiniAppTitleView *titleView = [[MHMiniAppTitleView alloc] initWithTitle:self.title color:[self miniAppHeaderColor]];
    CGRect frame = titleView.frame;
    frame.size.width = MIN(frame.size.width, MAX(44, self.view.bounds.size.width - 176));
    titleView.frame = frame;
    [titleView addTarget:self action:@selector(minimizeMiniApp) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = titleView;
    [titleView release];
}

- (UIImage *)backArrowImageWithColor:(UIColor *)color
{
    const CGSize size = CGSizeMake(18, 16);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 2);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, 8, 1.5f);
    CGContextAddLineToPoint(context, 1.5f, size.height / 2);
    CGContextAddLineToPoint(context, 8, size.height - 1.5f);
    CGContextMoveToPoint(context, 1.5f, size.height / 2);
    CGContextAddLineToPoint(context, size.width - 1.5f, size.height / 2);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (UIImage *)menuImageWithColor:(UIColor *)color
{
    const CGSize size = CGSizeMake(20, 4);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    for (int index = 0; index < 3; ++index)
        CGContextFillEllipseInRect(context, CGRectMake(index * 8, 0, size.height, size.height));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (UIColor *)miniAppHeaderColor
{
    if (_miniAppHeaderTitleColor)
        return _miniAppHeaderTitleColor;
    UIColor *color = [_miniAppTheme objectForKey:@"titleColor"];
    return [color isKindOfClass:[UIColor class]] ? color : [UIColor blackColor];
}

- (void)updateMiniAppMenuButton
{
    if (!_miniAppMenu) {
        self.navigationItem.rightBarButtonItem = nil;
        return;
    }
    UIColor *color = [self miniAppHeaderColor];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setImage:[self menuImageWithColor:color] forState:UIControlStateNormal];
    [button setImage:[self menuImageWithColor:[color colorWithAlphaComponent:0.5f]] forState:UIControlStateHighlighted];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
    button.accessibilityLabel = [_miniAppTheme objectForKey:@"menuTitle"];
    button.frame = CGRectMake(0, 0, 44, 44);
    [button addTarget:self action:@selector(miniAppMenuButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithCustomView:button] autorelease];
}

- (void)miniAppMenuButtonPressed
{
    [self.view endEditing:YES];
    if (_miniAppMenu)
        _miniAppMenu();
}

- (BOOL)miniAppNeedsCloseConfirmation
{
    return _started && _miniAppNeedsCloseConfirmation;
}

- (BOOL)miniAppHasSettings
{
    return _miniAppSettingsVisible;
}

- (BOOL)miniAppTouchedRecently
{
    return _miniAppTouchTime > 0 && CACurrentMediaTime() - _miniAppTouchTime < kMiniAppTouchInterval;
}

- (void)openMiniAppSettings
{
    _miniAppTouchTime = CACurrentMediaTime();
    [self sendMiniAppEvent:@"settings_button_pressed" data:nil];
}

- (void)reloadMiniApp
{
    if (!_started)
        return;
    _miniAppNeedsCloseConfirmation = NO;
    _miniAppSettingsVisible = NO;
    _miniAppBackButtonVisible = NO;
    [self updateMiniAppNavigationButton];
    [_miniAppMainButton hide];
    [_miniAppSecondaryButton hide];
    [self miniAppButtonsChanged];
    _host->reload();
}

- (void)updateMiniAppNavigationButton
{
    UIColor *color = [self miniAppHeaderColor];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setImage:[self backArrowImageWithColor:color] forState:UIControlStateNormal];
    [button setImage:[self backArrowImageWithColor:[color colorWithAlphaComponent:0.5f]] forState:UIControlStateHighlighted];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    CGFloat width = 44;
    if (_miniAppBackButtonVisible) {
        NSString *title = [_miniAppTheme objectForKey:@"backTitle"];
        button.titleLabel.font = [UIFont systemFontOfSize:17];
        [button setTitle:title forState:UIControlStateNormal];
        [button setTitleColor:color forState:UIControlStateNormal];
        [button setTitleColor:[color colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
        button.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
#if __IPHONE_OS_VERSION_MIN_REQUIRED >= 70000
        CGSize titleSize = [title sizeWithAttributes:[NSDictionary dictionaryWithObject:button.titleLabel.font forKey:NSFontAttributeName]];
#else
        CGSize titleSize = [title sizeWithFont:button.titleLabel.font];
#endif
        width = MAX(width, ceilf(titleSize.width) + 30);
    } else {
        button.accessibilityLabel = [_miniAppTheme objectForKey:@"closeTitle"];
    }
    button.frame = CGRectMake(0, 0, width, 44);
    [button addTarget:self action:@selector(miniAppNavigationButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithCustomView:button] autorelease];
}

- (void)miniAppNavigationButtonPressed
{
    if (_miniAppBackButtonVisible) {
        _miniAppTouchTime = CACurrentMediaTime();
        [self sendMiniAppEvent:@"back_button_pressed" data:nil];
    } else if ([self miniAppNeedsCloseConfirmation] && _miniAppCloseConfirmation) {
        [self.view endEditing:YES];
        _miniAppCloseConfirmation();
    } else {
        [self closeMiniApp];
    }
}

- (void)minimizeMiniApp
{
    if (!_miniAppMinimize || _miniAppMinimized)
        return;
    [self hideMiniApp];
    _miniAppMinimize();
}

- (void)hideMiniApp
{
    [self.view endEditing:YES];
    _miniAppMinimized = YES;
    [self sendMiniAppEvent:@"visibility_changed" data:@{@"is_visible": @NO}];
    [self setPageVisible:NO];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    if (_miniAppMinimized) {
        _miniAppMinimized = NO;
        [self setPageVisible:YES];
        [self sendMiniAppEvent:@"visibility_changed" data:@{@"is_visible": @YES}];
    }
    if (_miniAppKeepAlive && !_miniAppKeepAliveTimer)
        _miniAppKeepAliveTimer = [NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(keepMiniAppAlive) userInfo:nil repeats:YES];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    [_notifications layoutBanner];
    if (!_miniAppURL || _miniAppPreparing)
        return;

    CGRect viewport = self.view.bounds;
    UINavigationBar *bar = self.navigationController.navigationBar;
    if (bar.superview && !self.navigationController.navigationBarHidden) {
        CGRect barFrame = [self.view convertRect:bar.bounds fromView:bar];
        const CGFloat inset = MIN(viewport.size.height, MAX(0, CGRectGetMaxY(barFrame) - CGRectGetMinY(viewport)));
        viewport.origin.y += inset;
        viewport.size.height -= inset;
    }
    const CGFloat buttonAreaHeight = [self miniAppButtonAreaHeight];
    viewport.size.height = MAX(0, viewport.size.height - buttonAreaHeight);
    [self layoutMiniAppButtonsInArea:CGRectMake(viewport.origin.x, CGRectGetMaxY(viewport), viewport.size.width, buttonAreaHeight)];

    if (CGRectEqualToRect(_scrollView.frame, viewport))
        return;

    const BOOL resized = !CGSizeEqualToSize(_scrollView.bounds.size, viewport.size);
    _scrollView.frame = viewport;
    _fixedViewport.frame = viewport;
    if (_started && resized) {
        _host->setScreen([self currentScreen]);
        [self sendMiniAppViewport];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self finishPan];
    if (_miniAppMinimized)
        return;
    [_miniAppKeepAliveTimer invalidate];
    _miniAppKeepAliveTimer = nil;
}

- (void)keepMiniAppAlive
{
    if (_miniAppKeepAlive)
        _miniAppKeepAlive();
}

+ (void)clearRetainedMiniApp
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [retainedMiniAppSuspendTimer invalidate];
    retainedMiniAppSuspendTimer = nil;
    [retainedMiniAppExpirationTimer invalidate];
    retainedMiniAppExpirationTimer = nil;
    [retainedMiniAppBrowser autorelease];
    retainedMiniAppBrowser = nil;
    [retainedMiniAppNavigation autorelease];
    retainedMiniAppNavigation = nil;
}

+ (UINavigationController *)takeRetainedMiniAppForKey:(NSString *)key
{
    if (!retainedMiniAppBrowser || ![retainedMiniAppBrowser->_miniAppRetentionKey isEqualToString:key])
        return nil;
    UINavigationController *navigation = [[retainedMiniAppNavigation retain] autorelease];
    retainedMiniAppBrowser->_miniAppPreparing = NO;
    retainedMiniAppBrowser->_host->resume();
    [self clearRetainedMiniApp];
    mh::platform::trace::event("mini_app.reuse", mh::platform::trace::navigation());
    return navigation;
}

+ (void)discardRetainedMiniApp
{
    MHBrowserController *browser = [[retainedMiniAppBrowser retain] autorelease];
    if (!browser)
        return;
    [self clearRetainedMiniApp];
    [browser stopMiniAppKeepAlive];
    [browser shutdown];
    mh::platform::trace::event("mini_app.discard", mh::platform::trace::navigation());
}

+ (void)closeRetainedMiniAppInBackground
{
    MHBrowserController *browser = [[retainedMiniAppBrowser retain] autorelease];
    if (!browser)
        return;
    [self clearRetainedMiniApp];
    [browser stopMiniAppKeepAlive];
    [browser shutdownInBackground];
    mh::platform::trace::event("mini_app.discard", mh::platform::trace::navigation());
}

+ (BOOL)canPrepareMiniAppWithStorageKey:(NSString *)storageKey retentionKey:(NSString *)retentionKey
{
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive)
        return NO;
    if (retainedMiniAppBrowser && [retainedMiniAppBrowser->_miniAppRetentionKey isEqualToString:retentionKey])
        return NO;
    return [[NSFileManager defaultManager] fileExistsAtPath:libraryDirectory(storageKey)] && fitsMemoryShare(kPreparedMiniAppMemoryShare);
}

+ (void)prepareMiniAppNavigation:(UINavigationController *)navigation
{
    MHBrowserController *browser = [navigation.viewControllers objectAtIndex:0];
    [self closeRetainedMiniAppInBackground];
    [browser prepareMiniApp];
    if (!browser->_started)
        return;
    [self retainMiniApp:browser navigation:navigation activeInterval:kPreparedMiniAppActiveInterval];
    mh::platform::trace::event("mini_app.prepare", mh::platform::trace::navigation());
}

+ (void)cancelMiniAppPreparation
{
    if (retainedMiniAppBrowser && retainedMiniAppBrowser->_miniAppPreparing)
        [self closeRetainedMiniAppInBackground];
}

+ (void)suspendRetainedMiniApp
{
    retainedMiniAppSuspendTimer = nil;
    const BOOL prepared = retainedMiniAppBrowser->_miniAppPreparing;
    if (retainedMiniAppBrowser->_loading
        || (prepared && (!retainedMiniAppBrowser->_miniAppDocumentId || retainedMiniAppBrowser->_miniAppDocumentId != retainedMiniAppBrowser->_documentId))) {
        [self closeRetainedMiniAppInBackground];
        return;
    }
    retainedMiniAppBrowser->_miniAppPreparing = NO;
    [retainedMiniAppBrowser removeStaleTiles];
    retainedMiniAppBrowser->_host->persist();
    retainedMiniAppBrowser->_host->purgeMemory();
    retainedMiniAppBrowser->_host->suspend();
}

+ (void)retainedMiniAppMustBeDiscarded:(NSNotification *)notification
{
    [self performSelectorOnMainThread:@selector(discardRetainedMiniApp) withObject:nil waitUntilDone:NO];
}

- (BOOL)retainClosedMiniApp
{
    if (retainedMiniAppBrowser == self)
        return YES;
    UINavigationController *navigation = self.navigationController;
    if (!_miniAppRetentionKey || !navigation || !_started || !_hasContent || _loading || _dialogOpen
        || !_miniAppDocumentId || _miniAppDocumentId != _documentId
        || [UIApplication sharedApplication].applicationState == UIApplicationStateBackground
        || !fitsMemoryShare(kRetainedMiniAppMemoryShare))
        return NO;
    if (!_miniAppMinimized)
        [self hideMiniApp];
    [self persist];
    [MHBrowserController discardRetainedMiniApp];
    [MHBrowserController retainMiniApp:self navigation:navigation activeInterval:kRetainedMiniAppActiveInterval];
    mh::platform::trace::event("mini_app.retain", mh::platform::trace::navigation());
    return YES;
}

- (void)prepareMiniApp
{
    _miniAppPreparing = YES;
    _miniAppMinimized = YES;
    [self view];
    if (_miniAppKeepAlive && !_miniAppKeepAliveTimer)
        _miniAppKeepAliveTimer = [NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(keepMiniAppAlive) userInfo:nil repeats:YES];
    if (!_started)
        [self stopMiniAppKeepAlive];
}

+ (void)retainMiniApp:(MHBrowserController *)browser navigation:(UINavigationController *)navigation activeInterval:(NSTimeInterval)activeInterval
{
    retainedMiniAppNavigation = [navigation retain];
    retainedMiniAppBrowser = [browser retain];
    retainedMiniAppSuspendTimer = [NSTimer scheduledTimerWithTimeInterval:activeInterval target:[MHBrowserController class] selector:@selector(suspendRetainedMiniApp) userInfo:nil repeats:NO];
    retainedMiniAppExpirationTimer = [NSTimer scheduledTimerWithTimeInterval:kRetainedMiniAppLifetime target:[MHBrowserController class] selector:@selector(discardRetainedMiniApp) userInfo:nil repeats:NO];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:[MHBrowserController class] selector:@selector(retainedMiniAppMustBeDiscarded:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    [center addObserver:[MHBrowserController class] selector:@selector(retainedMiniAppMustBeDiscarded:) name:UIApplicationDidEnterBackgroundNotification object:nil];
}

- (void)stopMiniAppKeepAlive
{
    _miniAppMinimized = NO;
    [_miniAppKeepAliveTimer invalidate];
    _miniAppKeepAliveTimer = nil;
}

- (void)closeMiniApp
{
    if (![self retainClosedMiniApp])
        [self stopMiniAppKeepAlive];
    [self dismissMiniApp];
}

- (void)endMiniApp
{
    if (retainedMiniAppBrowser == self) {
        [MHBrowserController discardRetainedMiniApp];
        return;
    }
    [self stopMiniAppKeepAlive];
    [self dismissMiniApp];
}

- (void)dismissMiniApp
{
    dismissFromPresenter(self);
    if (_miniAppClose) {
        void (^close)(void) = [_miniAppClose retain];
        close();
        [close release];
    }
}

- (void)sendMiniAppEvent:(NSString *)name data:(NSDictionary *)data
{
    NSData *json = dataFromJsonContainer(data);
    if (!data || json)
        _host->sendMiniAppEvent(_miniAppDocumentId, viewOf(name), mh::StringView(static_cast<const char*>([json bytes]), [json length]));
}

- (void)sendMiniAppEvent:(NSString *)name data:(NSDictionary *)data documentId:(uint32_t)documentId
{
    if (_started && documentId == _miniAppDocumentId)
        [self sendMiniAppEvent:name data:data];
}

- (void)sendMiniAppViewport
{
    [self sendMiniAppEvent:@"viewport_changed" data:@{@"height": @([self currentScreen].height), @"is_expanded": @YES, @"is_state_stable": @YES}];
}

- (void)miniAppMainButtonPressed
{
    _miniAppTouchTime = CACurrentMediaTime();
    [self sendMiniAppEvent:@"main_button_pressed" data:nil];
}

- (void)miniAppSecondaryButtonPressed
{
    _miniAppTouchTime = CACurrentMediaTime();
    [self sendMiniAppEvent:@"secondary_button_pressed" data:nil];
}

- (void)handleMiniAppEvent:(mh::app::HostMessage&)message
{
    _miniAppDocumentId = message.miniAppDocumentId;
    NSString *name = stringFromText(message.miniAppEventName);
    if (retainedMiniAppBrowser == self && miniAppEventNeedsUser(name)) {
        [MHBrowserController discardRetainedMiniApp];
        return;
    }
    NSData *bytes = [NSData dataWithBytes:message.miniAppEventData.data() length:message.miniAppEventData.size()];
    id value = jsonObjectFromData(bytes);
    NSDictionary *data = [value isKindOfClass:[NSDictionary class]] ? value : nil;
    NSArray *reply = [unavailableMiniAppReplies() objectForKey:name];
    if (reply) {
        NSMutableDictionary *answer = [NSMutableDictionary dictionaryWithDictionary:[reply objectAtIndex:1]];
        NSString *requestId = [data objectForKey:@"req_id"];
        if ([requestId isKindOfClass:[NSString class]])
            [answer setObject:requestId forKey:@"req_id"];
        [self sendMiniAppEvent:[reply objectAtIndex:0] data:answer];
    } else if ([name isEqualToString:@"web_app_close"]) {
        [self endMiniApp];
    } else if ([name isEqualToString:@"web_app_request_theme"]) {
        [self sendMiniAppTheme];
    } else if ([name isEqualToString:@"web_app_request_viewport"] || [name isEqualToString:@"web_app_expand"]) {
        [self sendMiniAppViewport];
    } else if ([name isEqualToString:@"web_app_setup_main_button"]) {
        if (data)
            [self updateMiniAppMainButton:data];
    } else if ([name isEqualToString:@"web_app_setup_secondary_button"]) {
        if (data)
            [self updateMiniAppSecondaryButton:data];
    } else if ([name isEqualToString:@"web_app_setup_back_button"]) {
        const BOOL visible = [[data objectForKey:@"is_visible"] isEqual:@YES];
        if (!data || _miniAppBackButtonVisible == visible)
            return;
        _miniAppBackButtonVisible = visible;
        [self updateMiniAppNavigationButton];
    } else if ([name isEqualToString:@"web_app_setup_settings_button"]) {
        _miniAppSettingsVisible = [[data objectForKey:@"is_visible"] isEqual:@YES];
    } else if ([name isEqualToString:@"web_app_setup_closing_behavior"]) {
        _miniAppNeedsCloseConfirmation = [[data objectForKey:@"need_confirmation"] isEqual:@YES];
    } else if ([name isEqualToString:@"web_app_set_header_color"]) {
        [self updateMiniAppHeaderColor:data];
    } else if ([name isEqualToString:@"web_app_set_background_color"]) {
        [self updateMiniAppBackgroundColor:data];
    } else if ([name isEqualToString:@"web_app_set_bottom_bar_color"]) {
        [self updateMiniAppBottomBarColor:data];
    } else if ([name isEqualToString:@"web_app_hide_keyboard"]) {
        [self.view endEditing:YES];
    } else if ([name hasPrefix:@"web_app_device_storage_"]) {
        [self handleMiniAppDeviceStorage:name data:data];
    } else if ([name isEqualToString:@"web_app_invoke_custom_method"]) {
        [self invokeMiniAppCustomMethod:data];
    } else if ([name isEqualToString:@"web_app_open_invoice"]) {
        NSString *slug = [data objectForKey:@"slug"];
        if (_miniAppInvoice && [slug isKindOfClass:[NSString class]] && slug.length)
            _miniAppInvoice(_miniAppDocumentId, slug);
    } else if (_miniAppEvent && retainedMiniAppBrowser != self) {
        _miniAppEvent(_miniAppDocumentId, name, data ? data : @{});
    }
}

- (UIColor *)miniAppColorFromData:(NSDictionary *)data
{
    NSString *key = [data objectForKey:@"color_key"];
    if ([key isKindOfClass:[NSString class]] && key.length)
        return colorFromHexString([[_miniAppTheme objectForKey:@"params"] objectForKey:key]);
    return colorFromHexString([data objectForKey:@"color"]);
}

- (void)updateMiniAppHeaderColor:(NSDictionary *)data
{
    UIColor *color = [self miniAppColorFromData:data];
    if (!color)
        return;
    if (_miniAppHeaderColorData != data) {
        [_miniAppHeaderColorData release];
        _miniAppHeaderColorData = [data copy];
    }
    [_miniAppHeaderTitleColor release];
    _miniAppHeaderTitleColor = [contrastingColor(color) retain];
    if (_miniAppHeader)
        _miniAppHeader(color, _miniAppHeaderTitleColor);
    [self updateMiniAppNavigationButton];
    [self updateMiniAppMenuButton];
    [self updateMiniAppTitleView];
}

- (void)updateMiniAppBackgroundColor:(NSDictionary *)data
{
    UIColor *color = [self miniAppColorFromData:data];
    if (!color)
        return;
    if (_miniAppBackgroundColorData != data) {
        [_miniAppBackgroundColorData release];
        _miniAppBackgroundColorData = [data copy];
    }
    self.view.backgroundColor = color;
    _scrollView.backgroundColor = color;
}

- (void)updateMiniAppBottomBarColor:(NSDictionary *)data
{
    UIColor *color = [self miniAppColorFromData:data];
    if (!color)
        return;
    if (_miniAppBottomBarColorData != data) {
        [_miniAppBottomBarColorData release];
        _miniAppBottomBarColorData = [data copy];
    }
    [self miniAppBottomBar].backgroundColor = color;
}

- (void)sendMiniAppTheme
{
    [self sendMiniAppEvent:@"theme_changed" data:@{@"theme_params": [_miniAppTheme objectForKey:@"params"]}];
}

- (void)applyMiniAppTheme:(NSDictionary *)theme
{
    if (!_miniAppURL || !theme || [_miniAppTheme isEqualToDictionary:theme])
        return;
    [_miniAppTheme release];
    _miniAppTheme = [theme copy];
    if (![self isViewLoaded])
        return;
    UIColor *backgroundColor = [_miniAppTheme objectForKey:@"backgroundColor"];
    if (_miniAppBackgroundColorData)
        [self updateMiniAppBackgroundColor:_miniAppBackgroundColorData];
    else
        self.view.backgroundColor = backgroundColor;
    if (_miniAppBottomBarColorData)
        [self updateMiniAppBottomBarColor:_miniAppBottomBarColorData];
    else
        _miniAppBottomBar.backgroundColor = backgroundColor;
    if (_miniAppHeaderColorData) {
        [self updateMiniAppHeaderColor:_miniAppHeaderColorData];
    } else {
        [self updateMiniAppNavigationButton];
        [self updateMiniAppMenuButton];
        [self updateMiniAppTitleView];
    }
    if (!_started)
        return;
    _host->setScreen([self currentScreen]);
    [self sendMiniAppTheme];
}

- (NSString *)miniAppDeviceStoragePath
{
    return [libraryDirectory(_miniAppStorageKey) stringByAppendingPathComponent:@"device-storage.plist"];
}

- (void)failMiniAppDeviceStorage:(NSString *)requestId error:(NSString *)error
{
    [self sendMiniAppEvent:@"device_storage_failed" data:@{@"req_id": requestId, @"error": error}];
}

- (void)handleMiniAppDeviceStorage:(NSString *)name data:(NSDictionary *)data
{
    NSString *requestId = [data objectForKey:@"req_id"];
    if (![requestId isKindOfClass:[NSString class]] || !requestId.length)
        return;
    if (!_miniAppStorageKey) {
        [self failMiniAppDeviceStorage:requestId error:@"UNSUPPORTED"];
        return;
    }
    NSString *path = [self miniAppDeviceStoragePath];
    if ([name isEqualToString:@"web_app_device_storage_clear"]) {
        NSFileManager *files = [NSFileManager defaultManager];
        if (![files fileExistsAtPath:path] || [files removeItemAtPath:path error:NULL])
            [self sendMiniAppEvent:@"device_storage_cleared" data:@{@"req_id": requestId}];
        else
            [self failMiniAppDeviceStorage:requestId error:@"UNKNOWN_ERROR"];
        return;
    }
    id key = miniAppStringOrNull(data, @"key");
    if (![key isKindOfClass:[NSString class]] || ![key length]) {
        [self failMiniAppDeviceStorage:requestId error:@"KEY_INVALID"];
        return;
    }
    NSMutableDictionary *values = [NSMutableDictionary dictionaryWithContentsOfFile:path];
    if ([name isEqualToString:@"web_app_device_storage_get_key"]) {
        [self sendMiniAppEvent:@"device_storage_key_received" data:@{@"req_id": requestId, @"value": miniAppStringOrNull(values, key)}];
        return;
    }
    if (![name isEqualToString:@"web_app_device_storage_save_key"]) {
        [self failMiniAppDeviceStorage:requestId error:@"UNSUPPORTED"];
        return;
    }
    id value = [data objectForKey:@"value"];
    if (value && value != [NSNull null] && ![value isKindOfClass:[NSString class]]) {
        [self failMiniAppDeviceStorage:requestId error:@"VALUE_INVALID"];
        return;
    }
    if (!values)
        values = [NSMutableDictionary dictionary];
    if ([value isKindOfClass:[NSString class]])
        [values setObject:value forKey:key];
    else
        [values removeObjectForKey:key];
    NSData *contents = [NSPropertyListSerialization dataFromPropertyList:values format:NSPropertyListBinaryFormat_v1_0 errorDescription:NULL];
    if (contents.length > kDeviceStorageCapacity)
        [self failMiniAppDeviceStorage:requestId error:@"QUOTA_EXCEEDED"];
    else if (![contents writeToFile:path atomically:YES])
        [self failMiniAppDeviceStorage:requestId error:@"UNKNOWN_ERROR"];
    else
        [self sendMiniAppEvent:@"device_storage_key_saved" data:@{@"req_id": requestId}];
}

- (void)completeMiniAppInvoice:(NSString *)slug documentId:(uint32_t)documentId status:(NSString *)status
{
    if (!_started || documentId != _miniAppDocumentId)
        return;
    [self sendMiniAppEvent:@"invoice_closed" data:@{@"slug": slug, @"status": status}];
}

- (void)invokeMiniAppCustomMethod:(id)request
{
    if (![request isKindOfClass:[NSDictionary class]])
        return;
    NSString *requestId = [request objectForKey:@"req_id"];
    NSString *method = [request objectForKey:@"method"];
    if (![requestId isKindOfClass:[NSString class]] || !requestId.length)
        return;
    id parameters = [request objectForKey:@"params"];
    NSData *json = [method isKindOfClass:[NSString class]] && method.length ? dataFromJsonContainer(parameters) : nil;
    if (!json || !_miniAppCustomMethod) {
        [self completeMiniAppCustomMethod:requestId documentId:_miniAppDocumentId result:nil error:json ? @"UNSUPPORTED" : @"PARAMS_INVALID"];
        return;
    }
    _miniAppCustomMethod(_miniAppDocumentId, requestId, method, [[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] autorelease]);
}

- (void)completeMiniAppCustomMethod:(NSString *)requestId documentId:(uint32_t)documentId result:(NSString *)result error:(NSString *)error
{
    if (!_started || documentId != _miniAppDocumentId)
        return;
    NSData *json = [result dataUsingEncoding:NSUTF8StringEncoding];
    id value = jsonObjectFromData(json);
    if (value)
        [self sendMiniAppEvent:@"custom_method_invoked" data:@{@"req_id": requestId, @"result": value}];
    else
        [self sendMiniAppEvent:@"custom_method_invoked" data:@{@"req_id": requestId, @"error": error.length ? error : @"UNKNOWN_ERROR"}];
}

- (BOOL)miniAppButtonsStacked
{
    return _miniAppMainButton.shown && _miniAppSecondaryButton.shown
        && ([_miniAppSecondaryButtonPosition isEqualToString:@"top"] || [_miniAppSecondaryButtonPosition isEqualToString:@"bottom"]);
}

- (CGFloat)miniAppButtonAreaHeight
{
    if (!_miniAppMainButton.shown && !_miniAppSecondaryButton.shown)
        return 0;
    const int rows = [self miniAppButtonsStacked] ? 2 : 1;
    return rows * (kMainButtonHeight + kMainButtonVerticalInset) + kMainButtonVerticalInset;
}

- (UIView *)miniAppBottomBar
{
    if (!_miniAppBottomBar) {
        _miniAppBottomBar = [[UIView alloc] initWithFrame:CGRectZero];
        _miniAppBottomBar.backgroundColor = [_miniAppTheme objectForKey:@"backgroundColor"];
        _miniAppBottomBar.hidden = YES;
        [self.view addSubview:_miniAppBottomBar];
    }
    return _miniAppBottomBar;
}

- (void)layoutMiniAppButtonsInArea:(CGRect)area
{
    _miniAppBottomBar.frame = area;
    _miniAppBottomBar.hidden = area.size.height <= 0;
    const CGFloat width = area.size.width - 2 * kMainButtonSideInset;
    CGRect first = CGRectMake(kMainButtonSideInset, kMainButtonVerticalInset, width, kMainButtonHeight);
    CGRect second = first;
    if ([self miniAppButtonsStacked]) {
        second.origin.y += kMainButtonHeight + kMainButtonVerticalInset;
    } else if (_miniAppMainButton.shown && _miniAppSecondaryButton.shown) {
        first.size.width = floorf((width - kMainButtonSideInset) / 2);
        second.size.width = first.size.width;
        second.origin.x = CGRectGetMaxX(first) + kMainButtonSideInset;
    }
    const BOOL mainFirst = [_miniAppSecondaryButtonPosition isEqualToString:@"right"] || [_miniAppSecondaryButtonPosition isEqualToString:@"bottom"];
    _miniAppMainButton.frame = mainFirst ? first : second;
    _miniAppSecondaryButton.frame = mainFirst ? second : first;
}

- (void)miniAppButtonsChanged
{
    if (_miniAppPreparing) {
        _host->setScreen([self currentScreen]);
        [self sendMiniAppViewport];
    } else {
        [self.view setNeedsLayout];
    }
}

- (MHMiniAppButton *)createMiniAppButtonWithAction:(SEL)action
{
    MHMiniAppButton *button = [[MHMiniAppButton alloc] initWithFrame:CGRectZero];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [[self miniAppBottomBar] addSubview:button];
    return button;
}

- (UIColor *)miniAppMainButtonColor:(NSString *)value themeKey:(NSString *)key fallback:(UIColor *)fallback
{
    UIColor *color = colorFromHexString(value);
    if (!color)
        color = colorFromHexString([[_miniAppTheme objectForKey:@"params"] objectForKey:key]);
    return color ? color : fallback;
}

- (void)updateMiniAppMainButton:(NSDictionary *)data
{
    if (!_miniAppMainButton)
        _miniAppMainButton = [self createMiniAppButtonWithAction:@selector(miniAppMainButtonPressed)];
    const CGFloat height = [self miniAppButtonAreaHeight];
    const BOOL shown = _miniAppMainButton.shown;
    [_miniAppMainButton applyData:data
                            color:[self miniAppMainButtonColor:[data objectForKey:@"color"] themeKey:@"button_color" fallback:[UIColor colorWithRed:0.18f green:0.51f blue:0.87f alpha:1]]
                        textColor:[self miniAppMainButtonColor:[data objectForKey:@"text_color"] themeKey:@"button_text_color" fallback:[UIColor whiteColor]]];
    if (shown != _miniAppMainButton.shown || height != [self miniAppButtonAreaHeight])
        [self miniAppButtonsChanged];
}

- (void)updateMiniAppSecondaryButton:(NSDictionary *)data
{
    if (!_miniAppSecondaryButton)
        _miniAppSecondaryButton = [self createMiniAppButtonWithAction:@selector(miniAppSecondaryButtonPressed)];
    [_miniAppSecondaryButton applyData:data
                                 color:[self miniAppMainButtonColor:[data objectForKey:@"color"] themeKey:@"bottom_bar_bg_color" fallback:[self miniAppBottomBar].backgroundColor]
                             textColor:[self miniAppMainButtonColor:[data objectForKey:@"text_color"] themeKey:@"button_color" fallback:[UIColor colorWithRed:0.18f green:0.51f blue:0.87f alpha:1]]];
    NSString *position = [data objectForKey:@"position"];
    [_miniAppSecondaryButtonPosition release];
    _miniAppSecondaryButtonPosition = [([position isKindOfClass:[NSString class]] ? position : @"left") copy];
    [self miniAppButtonsChanged];
}

- (mh::page::ScreenOrientation)currentOrientation
{
    using Type = mh::page::ScreenOrientation::Type;
    switch ([UIApplication sharedApplication].statusBarOrientation) {
    case UIInterfaceOrientationLandscapeRight:
        return { Type::LandscapePrimary, 90 };
    case UIInterfaceOrientationPortraitUpsideDown:
        return { Type::PortraitSecondary, 180 };
    case UIInterfaceOrientationLandscapeLeft:
        return { Type::LandscapeSecondary, 270 };
    default:
        return {};
    }
}

- (mh::page::Screen)currentScreen
{
    CGSize size = _scrollView.bounds.size;
    if (_miniAppPreparing)
        size.height -= self.navigationController.navigationBar.frame.size.height + [self miniAppButtonAreaHeight];
    return { floorf(static_cast<float>(size.width) / _pageZoom + static_cast<float>(kScaleRoundingTolerance)), static_cast<float>(size.height) / _pageZoom, _screenScale * _pageZoom, [[_miniAppTheme objectForKey:@"isDark"] boolValue] == YES,
        [self currentOrientation], _fullscreen == YES };
}

- (void)setFullscreen:(BOOL)fullscreen
{
    _fullscreen = fullscreen;
    if (_started)
        _host->setScreen([self currentScreen]);
}

- (void)startEngine
{
    if (_started)
        return;
    dispatch_sync(engineClosingQueue(), ^{});
    NSFileManager* files = [NSFileManager defaultManager];
    NSString* library = libraryDirectory(_miniAppStorageKey);
    NSString* caches = [[NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) objectAtIndex:0] stringByAppendingPathComponent:@"Matterhorn"];
    if (_miniAppStorageKey) {
        caches = [[caches stringByAppendingPathComponent:@"MiniApps"] stringByAppendingPathComponent:_miniAppStorageKey];
    }
    mh::platform::trace::setEnabled(tracingRequested);
    [files createDirectoryAtPath:library withIntermediateDirectories:YES attributes:nil error:NULL];
    [files createDirectoryAtPath:caches withIntermediateDirectories:YES attributes:nil error:NULL];
    UIDevice* device = [UIDevice currentDevice];
    BOOL tablet = [[device model] rangeOfString:@"iPad"].location != NSNotFound;
    mh::StringView userAgent = mh::platform::mobileCompatibilityUserAgent(tablet);
    NSMutableString* languages = [NSMutableString string];
    NSArray* preferred = [NSLocale preferredLanguages];
    mh::usize count = 0;
    for (NSString* language in preferred) {
        if (count == kMaximumLanguages)
            break;
        if (count == 0)
            [languages appendString:language];
        else
            [languages appendFormat:@",%@;q=0.%d", language, static_cast<int>(10 - count)];
        ++count;
    }
    if (!count)
        [languages appendString:@"en"];
    _started = _host->start([library fileSystemRepresentation], [caches fileSystemRepresentation], userAgent, viewOf(languages), [self currentScreen]);
}

- (void)openAddress:(NSString*)address
{
    if (![address length])
        return;
    _addressField.text = address;
    _host->loadInput(viewOf(address));
}

- (void)purgeMemory
{
    _host->purgeMemory();
    [self renewTiles];
}

- (void)renewTiles
{
    [self removeStaleTiles];
    _tileWindowValid = NO;
    [self updateTiles];
}

- (void)setPageVisible:(BOOL)visible
{
    if (!visible)
        [self finishPan];
    if (_started)
        _host->setVisible(visible);
}

- (void)applicationWillResignActive:(NSNotification*)notification
{
    if (_started)
        [self persist];
}

- (void)applicationDidEnterBackground:(NSNotification*)notification
{
    _refreshLink.suspended = YES;
    if (!_miniAppMinimized)
        [self setPageVisible:NO];
}

- (void)applicationWillEnterForeground:(NSNotification*)notification
{
    _refreshLink.suspended = NO;
    if (!_miniAppMinimized)
        [self setPageVisible:YES];
}

- (void)persist
{
    _host->persist();
}

- (void)shutdown
{
    if (!_started)
        return;
    [self finishPan];
    _host->shutdown();
    [self engineStopped];
}

- (void)shutdownInBackground
{
    if (!_started)
        return;
    [self finishPan];
    [self engineStopped];
    mh::app::EngineHost* host = _host;
    __block MHBrowserController* browser = [self retain];
    dispatch_async(engineClosingQueue(), ^{
        host->shutdown();
        dispatch_async(dispatch_get_main_queue(), ^{
            [browser release];
        });
    });
}

- (void)engineStopped
{
    _started = NO;
    if (_loading) {
        _loading = NO;
        [UIApplication sharedApplication].networkActivityIndicatorVisible = NO;
    }
}

- (void)didReceiveMemoryWarning
{
    [super didReceiveMemoryWarning];
    _host->systemWarnedAboutMemory();
    [self renewTiles];
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation
{
    return YES;
}

- (void)didRotateFromInterfaceOrientation:(UIInterfaceOrientation)orientation
{
    [_notifications layoutBanner];
    _host->setScreen([self currentScreen]);
}

- (void)goBack:(id)sender
{
    _host->goBack();
}

- (void)goForward:(id)sender
{
    _host->goForward();
}

- (void)reload:(id)sender
{
    _host->reload();
}

- (void)stopLoading:(id)sender
{
    _host->stopLoading();
}

- (void)setToolbarBackgroundColor:(UIColor*)backgroundColor separatorColor:(UIColor*)separatorColor buttonColor:(UIColor*)buttonColor
{
    [backgroundColor retain];
    [_toolbarBackgroundColor release];
    _toolbarBackgroundColor = backgroundColor;
    [separatorColor retain];
    [_toolbarSeparatorColor release];
    _toolbarSeparatorColor = separatorColor;
    [buttonColor retain];
    [_toolbarButtonColor release];
    _toolbarButtonColor = buttonColor;
    _toolbar.backgroundColor = backgroundColor;
    _toolbarSeparator.backgroundColor = separatorColor;
}

- (BOOL)usesLightControls
{
    return NO;
}

- (CGFloat)consumeVerticalPan:(CGFloat)distance
{
    return distance;
}

- (CGFloat)hiddenBarHeight
{
    return 0;
}

- (CGFloat)revealedHeight
{
    return 0;
}

- (CGFloat)unsettledHeight
{
    return 0;
}

- (UIButton*)toolbarButtonWithGlyph:(ToolbarGlyph)glyph x:(CGFloat)x action:(SEL)action label:(NSString*)label
{
    UIButton* button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(x, 0, kToolbarButtonWidth, kBarHeight);
    [button setImage:toolbarGlyphImage(glyph, _toolbarButtonColor, 1) forState:UIControlStateNormal];
    [button setImage:toolbarGlyphImage(glyph, _toolbarButtonColor, kToolbarHighlightedAlpha) forState:UIControlStateHighlighted];
    [button setImage:toolbarGlyphImage(glyph, _toolbarButtonColor, kToolbarDisabledAlpha) forState:UIControlStateDisabled];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    button.accessibilityLabel = label;
    [_toolbar addSubview:button];
    return button;
}

- (void)updateToolbar
{
    _reloadButton.hidden = _loading;
    _stopButton.hidden = !_loading;
}

- (BOOL)textFieldShouldReturn:(UITextField*)textField
{
    if (textField == _formField) {
        [self sendTextInput:mh::page::TextInputKey::Enter finished:NO];
        return NO;
    }
    NSString* text = textField.text;
    [textField resignFirstResponder];
    [self openAddress:text];
    return YES;
}

- (void)textFieldDidEndEditing:(UITextField*)textField
{
    if (textField == _formField) {
        [self sendTextInput:mh::page::TextInputKey::None finished:YES];
        return;
    }
    if (![textField.text length] && _committedAddress)
        textField.text = _committedAddress;
}

- (void)drainMessages
{
    if (!_started)
        return;
    mh::Vector<mh::app::HostMessage> messages;
    _host->takeMessages(messages, !_presentationPending);
    for (mh::app::HostMessage& message : messages) {
        const BOOL clipboardRequest = message.type == mh::app::MessageType::Dialog && isClipboardDialog(message.dialog);
        if (retainedMiniAppBrowser == self && !clipboardRequest
            && (message.type == mh::app::MessageType::Dialog || message.type == mh::app::MessageType::External)) {
            [MHBrowserController discardRetainedMiniApp];
            return;
        }
        [self applyMessage:message];
        if (!_started)
            return;
    }
}

- (void)applyMessage:(mh::app::HostMessage&)message
{
    switch (message.type) {
    case mh::app::MessageType::State:
        [self applyState:message.state];
        break;
    case mh::app::MessageType::Scroll:
        _host->acceptScroll(message.scrollRequest);
        if (message.scrollDocumentId == _documentId && _hasContent && !_pagePinching) {
            CGSize content = _scrollView.contentSize;
            CGSize bounds = _scrollView.bounds.size;
            CGFloat scale = _pageScale * _scrollView.zoomScale;
            CGFloat x = MIN(message.x * scale, MAX(0, content.width - bounds.width));
            CGFloat y = MIN(message.y * scale, MAX(0, content.height - bounds.height));
            _applyingPageScroll = YES;
            [_scrollView setContentOffset:CGPointMake(MAX(0, x), MAX(0, y)) animated:NO];
            _reportedOffset = _scrollView.contentOffset;
            _applyingPageScroll = NO;
            [self holdPosition];
            if (!_pan.scroller)
                _panOffset = _scrollView.contentOffset;
            [self updateTiles];
        }
        break;
    case mh::app::MessageType::PanMoved:
        if (message.panDocumentId == _documentId && _panScrolling && message.pan.scroller == _pan.scroller)
            [self moveScrollerTo:CGPointMake(message.pan.scrollX, message.pan.scrollY)];
        break;
    case mh::app::MessageType::Pan:
        if (message.panDocumentId == _documentId && _hasContent && !_pagePinching)
            [self beginPan:message.pan];
        break;
    case mh::app::MessageType::Zoom:
        if (message.zoomDocumentId == _documentId && _hasContent)
            [self applyPageZoom:message.zoom];
        break;
    case mh::app::MessageType::Tile:
        [self addTile:message.tile];
        break;
    case mh::app::MessageType::External: {
        NSURL* url = [NSURL URLWithString:stringFromText(message.text)];
        if (url)
            [[UIApplication sharedApplication] openURL:url];
        break;
    }
    case mh::app::MessageType::Dialog:
        [self showDialog:message];
        break;
    case mh::app::MessageType::MiniAppEvent:
        if (_miniAppURL)
            [self handleMiniAppEvent:message];
        break;
    case mh::app::MessageType::Device:
        [self applyDeviceRequest:message.device];
        break;
    case mh::app::MessageType::TextInput:
        [self applyTextInput:message.textInput];
        break;
    case mh::app::MessageType::Fullscreen:
        [self setFullscreen:message.fullscreen];
        break;
    case mh::app::MessageType::Choices:
        [self showChoices:message.choices];
        break;
    case mh::app::MessageType::Files:
        [self showFilePicker:message.fileRequest];
        break;
    case mh::app::MessageType::TabOpened:
    case mh::app::MessageType::TabActivated:
    case mh::app::MessageType::TabUpdated:
    case mh::app::MessageType::TabClosed:
    case mh::app::MessageType::Target:
    case mh::app::MessageType::Image:
    case mh::app::MessageType::Icon:
    case mh::app::MessageType::Download:
    case mh::app::MessageType::DownloadRequested:
    case mh::app::MessageType::Found:
    case mh::app::MessageType::Article:
    case mh::app::MessageType::MemoryLow:
        break;
    }
}

- (void)applyState:(const mh::app::PageState&)state
{
    NSString* address = stringFromText(state.url);
    if (![_addressField isEditing] && [address length])
        _addressField.text = address;
    _backButton.enabled = state.canGoBack;
    _forwardButton.enabled = state.canGoForward;
    if (_loading != state.loading) {
        _loading = state.loading;
        [self updateToolbar];
        [UIApplication sharedApplication].networkActivityIndicatorVisible = _loading;
    }
    if (state.hasContent && (state.documentId != _documentId || state.generation != _generation || !_hasContent))
        [self resetContent:state address:address];
}

- (void)resetContent:(const mh::app::PageState&)state address:(NSString*)address
{
    BOOL sameDocument = _hasContent && _documentId == state.documentId;
    if (!sameDocument) {
        [self finishPan];
        _panTracked = NO;
        _pagePinching = NO;
        [self hideTextInput];
        [self hideChoices];
        [self hideFilePicker];
        _dismissedInputSession = 0;
    }
    if (!sameDocument)
        [self rememberPageScale];
    [_committedAddress release];
    _committedAddress = [address copy];
    const bool incremental = sameDocument && state.damageBase == _generation;
    _generation = state.generation;
    _documentId = state.documentId;
    _traceNavigation = state.traceNavigation;
    _tileWindowValid = NO;
    _lastRequest->clear();
    if (!sameDocument) {
        _reportedOffset = CGPointMake(-1, -1);
        _lastTileOffset = CGPointZero;
        _tileDirection = CGPointZero;
    }
    _hasContent = YES;
    _fixedBounds = CGRectMake(state.fixedBounds.x, state.fixedBounds.y, state.fixedBounds.width, state.fixedBounds.height);
    _contentWidth = state.contentWidth;
    _contentHeight = state.contentHeight;
    _minimumScale = state.minimumScale * _pageZoom;
    _maximumScale = state.maximumScale * _pageZoom;
    if (!sameDocument) {
        NSNumber* chosenScale = [_chosenScales objectForKey:[NSNumber numberWithUnsignedInt:state.documentId]];
        _initialPageScale = (state.initialScale > 0 ? state.initialScale : 1) * _pageZoom;
        _pageScale = chosenScale ? [chosenScale floatValue] : _initialPageScale;
    }
    [CATransaction begin];
    [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];
    if (!sameDocument) {
        [self removeStaleTiles];
        _layerTree->clear();
    }
    const float renderScale = _pageScale * _screenScale;
    _layerTree->setPageScale(_pageScale, renderScale);
    [self updateViewportScroll];
    _layerTree->update(state, incremental, renderScale, kTileSize);
    _presentationPending = YES;
    unsigned retained = 0, invalidated = 0;
    for (NSMutableDictionary* tiles in [NSArray arrayWithObjects:_tiles, _fixedTiles, nil]) {
        const auto& damage = tiles == _fixedTiles ? state.fixedDamage : state.documentDamage;
        for (NSNumber* key in [tiles allKeys]) {
            const int value = [key intValue];
            if (incremental && !damage.intersects(value >> 16, value & 0xffff, kTileSize, renderScale)) {
                ++retained;
                continue;
            }
            ++invalidated;
            CALayer* layer = [tiles objectForKey:key];
            if (sameDocument && !layer.hidden)
                [_staleTiles addObject:layer];
            else
                [layer removeFromSuperlayer];
            [tiles removeObjectForKey:key];
        }
    }
    if (sameDocument && (retained || invalidated))
        mh::platform::trace::event("ui.tile_damage", _traceNavigation, "generation=%u retained=%u invalidated=%u", _generation, retained, invalidated);
    _scrollView.minimumZoomScale = MIN(1.0f, _minimumScale / _pageScale);
    _scrollView.maximumZoomScale = MAX(1.0f, _maximumScale / _pageScale);
    CGSize size = scaledContentSize(_contentWidth, _contentHeight, _pageScale);
    if (!sameDocument) {
        [_scrollView setZoomScale:1 animated:NO];
        [_scrollView setContentOffset:CGPointZero animated:NO];
    }
    if (!sameDocument || CGSizeEqualToSize(_scrollView.contentSize, size) == NO) {
        if (!_pagePinching && !_scrollView.zooming && !_scrollView.zoomBouncing) {
            _pageView.frame = CGRectMake(0, 0, size.width, size.height);
            _scrollView.contentSize = size;
        }
    }
    if (!sameDocument && (state.scrollX || state.scrollY)) {
        const CGSize viewport = _scrollView.bounds.size;
        _applyingPageScroll = YES;
        _scrollView.contentOffset = CGPointMake(MAX(0, MIN(state.scrollX * _pageScale, size.width - viewport.width)),
            MAX(0, MIN(state.scrollY * _pageScale, size.height - viewport.height)));
        _applyingPageScroll = NO;
    }
    _pageView.backgroundColor = colorFromRgba(state.canvasColor);
    [CATransaction commit];
    [self settlePageScale];
    [self updateTiles];
    [self reportScroll:!sameDocument];
    [self positionTextInput];
}

- (void)rememberPageScale
{
    if (!_hasContent || _pageScale <= 0)
        return;
    NSNumber* key = [NSNumber numberWithUnsignedInt:_documentId];
    const float scale = static_cast<float>(_pageScale * _scrollView.zoomScale);
    if (fabsf(scale - _initialPageScale) < 0.001f) {
        [_chosenScales removeObjectForKey:key];
        return;
    }
    if ([_chosenScales count] >= kMaximumChosenScales)
        [_chosenScales removeAllObjects];
    [_chosenScales setObject:[NSNumber numberWithFloat:scale] forKey:key];
}

- (void)clearContent
{
    [self rememberPageScale];
    [self finishPan];
    _panTracked = NO;
    _pagePinching = NO;
    [self hideTextInput];
    [self hideChoices];
    [self hideFilePicker];
    _hasContent = NO;
    _documentId = 0;
    _presentationPending = NO;
    [_committedAddress release];
    _committedAddress = nil;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self removeStaleTiles];
    for (NSMutableDictionary* tiles in [NSArray arrayWithObjects:_tiles, _fixedTiles, nil]) {
        for (CALayer* layer in [tiles allValues])
            [layer removeFromSuperlayer];
        [tiles removeAllObjects];
    }
    _layerTree->clear();
    [CATransaction commit];
}

- (void)showChoices:(const mh::page::ChoiceList&)list
{
    if (!_hasContent || list.documentId != _documentId)
        return;
    [self hideFilePicker];
    [self hideChoices];
    NSMutableArray* items = [NSMutableArray arrayWithCapacity:list.items.size()];
    for (const mh::page::ChoiceItem& item : list.items)
        [items addObject:[MHChoice choiceWithTitle:stringFromText(item.label) heading:item.heading enabled:item.enabled chosen:item.chosen]];
    _choiceFrame = list.frame;
    _choiceSession = list.session;
    _choiceView = [[MHChoiceView alloc] initWithChoices:items multiple:list.multiple light:[self usesLightControls]];
    _choiceView.delegate = self;
    const CGRect control = CGRectMake(list.x * _pageScale, list.y * _pageScale, list.width * _pageScale, list.height * _pageScale);
    [_choiceView presentInView:self.view anchor:[self.view convertRect:control fromView:_scrollView]];
}

- (void)hideChoices
{
    _choiceView.delegate = nil;
    [_choiceView dismiss];
    [_choiceView release];
    _choiceView = nil;
}

- (NSArray*)downloadedFiles
{
    return nil;
}

- (void)showFilePicker:(const mh::page::FileRequest&)request
{
    if (!_hasContent || request.documentId != _documentId) {
        _host->finishFiles(request.documentId, request.frame, request.session, mh::Vector<mh::page::ChosenFile>());
        return;
    }
    _fileDocument = request.documentId;
    _fileFrame = request.frame;
    _fileSession = request.session;
    if (_filePicker)
        return;
    [self hideChoices];
    [self hideTextInput];
    _fileMultiple = request.multiple;
    _filePicker = [[MHFilePicker alloc] initWithAccept:stringFromText(request.accept) files:[self downloadedFiles] light:[self usesLightControls]];
    _filePicker.delegate = self;
    const CGRect control = CGRectMake(request.x * _pageScale, request.y * _pageScale, request.width * _pageScale, request.height * _pageScale);
    [_filePicker presentFromController:self anchor:[self.view convertRect:control fromView:_scrollView] capture:request.capture frontCamera:request.frontCamera];
}

- (void)filePicker:(MHFilePicker*)picker offerFiles:(NSArray*)files
{
    [_offeredFiles release];
    _offeredFiles = [files copy];
    NSMutableArray* items = [NSMutableArray arrayWithCapacity:[files count] + 1];
    for (MHPickedFile* file in files)
        [items addObject:[MHChoice choiceWithTitle:file.name heading:NO enabled:YES chosen:NO]];
    if (![items count])
        [items addObject:[MHChoice choiceWithTitle:NSLocalizedString(@"No downloaded files", nil) heading:YES enabled:NO chosen:NO]];
    _choiceView = [[MHChoiceView alloc] initWithChoices:items multiple:_fileMultiple light:[self usesLightControls]];
    _choiceView.delegate = self;
    const CGRect bounds = self.view.bounds;
    [_choiceView presentInView:self.view anchor:CGRectMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds), 1, 1)];
}

- (void)filePicker:(MHFilePicker*)picker didChooseFiles:(NSArray*)files
{
    [self finishFiles:files];
}

- (void)finishFiles:(NSArray*)files
{
    mh::Vector<mh::page::ChosenFile> chosen;
    BOOL tooLarge = NO;
    for (MHPickedFile* file in files) {
        const unsigned long long size = [[[NSFileManager defaultManager] attributesOfItemAtPath:file.path error:NULL] fileSize];
        if (size > mh::page::kLargestChosenFile) {
            tooLarge = YES;
            if (file.temporary)
                [[NSFileManager defaultManager] removeItemAtPath:file.path error:NULL];
            continue;
        }
        mh::page::ChosenFile entry;
        const auto copy = [](mh::Vector<char>& target, mh::StringView text) { target.append(text.data(), text.length()); };
        copy(entry.path, viewOf(file.path));
        copy(entry.name, viewOf(file.name));
        copy(entry.type, viewOf(file.type));
        entry.modified = floor([file.modified timeIntervalSince1970] * 1000);
        entry.temporary = file.temporary;
        chosen.push(mh::move(entry));
    }
    _host->finishFiles(_fileDocument, _fileFrame, _fileSession, mh::move(chosen));
    _filePicker.delegate = nil;
    [_filePicker autorelease];
    _filePicker = nil;
    [_offeredFiles release];
    _offeredFiles = nil;
    if (tooLarge)
        [self showNotice:NSLocalizedString(@"The file is larger than 64 MB and cannot be attached.", nil)];
}

- (void)showNotice:(NSString*)text
{
    [[[[UIAlertView alloc] initWithTitle:nil message:text delegate:nil cancelButtonTitle:NSLocalizedString(@"Close", nil) otherButtonTitles:nil] autorelease] show];
}

- (void)hideFilePicker
{
    if (!_filePicker)
        return;
    [_filePicker dismiss];
    if (_offeredFiles)
        [self hideChoices];
    [self finishFiles:nil];
}

- (void)choiceView:(MHChoiceView*)choiceView didFinishAccepted:(BOOL)accepted
{
    if (_offeredFiles) {
        NSMutableArray* files = [NSMutableArray array];
        if (accepted) {
            for (NSNumber* position in [choiceView chosenPositions]) {
                if ([position unsignedIntegerValue] < [_offeredFiles count])
                    [files addObject:[_offeredFiles objectAtIndex:[position unsignedIntegerValue]]];
            }
        }
        [self hideChoices];
        [self finishFiles:files];
        return;
    }
    NSString* chosen = [[choiceView chosenPositions] componentsJoinedByString:@","];
    _host->finishChoices(_documentId, _choiceFrame, _choiceSession, accepted, viewOf(chosen));
    [self hideChoices];
}

- (void)hideTextInput
{
    _applyingInput = YES;
    [_formField resignFirstResponder];
    [_formArea resignFirstResponder];
    _formField.hidden = YES;
    _formArea.hidden = YES;
    _formAreaClip.hidden = YES;
    _inputDocumentId = 0;
    _inputSession = 0;
    _inputRevision = 0;
    _applyingInput = NO;
}

- (void)positionTextInput
{
    if (!_inputSession)
        return;
    CGRect frame = CGRectMake(_inputRect.origin.x * _pageScale, _inputRect.origin.y * _pageScale, MAX(1, _inputRect.size.width * _pageScale), MAX(1, _inputRect.size.height * _pageScale));
    _formField.frame = frame;
    _formAreaClip.frame = frame;
    const CGFloat size = MAX(1, _inputFontSize * _pageScale);
    UIFont* font = _inputFontName ? [UIFont fontWithName:_inputFontName size:size] : nil;
    if (!font)
        font = [UIFont systemFontOfSize:size];
    _formField.font = font;
    _formArea.fallbackFonts = _inputFallbackFonts;
    _formArea.lineHeight = _inputLineHeight * _pageScale;
    _formArea.baseline = _inputBaseline * _pageScale;
    _formArea.letterSpacing = _inputLetterSpacing * _pageScale;
    _formArea.lineAlignment = _inputAlignment;
    _formArea.wrapsLines = _inputWraps;
    [_formArea arrangeInBounds:_formAreaClip.bounds font:font];
}

- (UIToolbar*)createInputToolbar
{
    UIToolbar* toolbar = [[[UIToolbar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)] autorelease];
    UIBarButtonItem* space = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:NULL];
    UIBarButtonItem* done = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(finishTextInput:)];
    toolbar.items = [NSArray arrayWithObjects:space, done, nil];
    [done release];
    [space release];
    return toolbar;
}

- (UIReturnKeyType)returnKeyForInputType:(NSString*)type hint:(NSString*)hint
{
    static const struct {
        NSString* hint;
        UIReturnKeyType key;
    } keys[] = {
        { @"enter", UIReturnKeyDefault },
        { @"done", UIReturnKeyDone },
        { @"go", UIReturnKeyGo },
        { @"next", UIReturnKeyNext },
        { @"previous", UIReturnKeyDefault },
        { @"search", UIReturnKeySearch },
        { @"send", UIReturnKeySend },
    };
    for (size_t index = 0; index < sizeof(keys) / sizeof(keys[0]); ++index) {
        if ([hint isEqualToString:keys[index].hint])
            return keys[index].key;
    }
    if ([type isEqualToString:@"textarea"])
        return UIReturnKeyDefault;
    return [type isEqualToString:@"search"] ? UIReturnKeySearch : UIReturnKeyGo;
}

- (void)applyTextInput:(const mh::page::TextInputState&)state
{
    if (!state.active) {
        [self hideTextInput];
        return;
    }
    if (state.documentId != _documentId || state.session == _dismissedInputSession)
        return;
    BOOL sameSession = _inputDocumentId == state.documentId && _inputSession == state.session;
    if (sameSession && state.revision < _inputRevision)
        return;
    _applyingInput = YES;
    if (!_formField) {
        _formField = [[MHFormField alloc] initWithFrame:CGRectZero];
        _formField.delegate = self;
        _formField.borderStyle = UITextBorderStyleNone;
        _formField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        [_formField addTarget:self action:@selector(formFieldChanged:) forControlEvents:UIControlEventEditingChanged];
        _formField.layer.zPosition = 10;
        _formArea = [[MHFormArea alloc] initWithFrame:CGRectZero];
        _formArea.delegate = self;
        _formAreaClip = [[UIView alloc] initWithFrame:CGRectZero];
        _formAreaClip.clipsToBounds = YES;
        _formAreaClip.layer.zPosition = 10;
        [_formAreaClip addSubview:_formArea];
        UIToolbar* toolbar = [self createInputToolbar];
        if ([_formField respondsToSelector:@selector(setInputAccessoryView:)]) {
            _formField.inputAccessoryView = toolbar;
            _formArea.inputAccessoryView = toolbar;
        }
    }
    UIView* plane = state.fixed ? _fixedViewport : _pageView;
    if (_formField.superview != plane) {
        [plane addSubview:_formField];
        [plane addSubview:_formAreaClip];
    }
    _inputDocumentId = state.documentId;
    _inputSession = state.session;
    _inputRevision = state.revision;
    _inputRect = CGRectMake(state.x, state.y, state.width, state.height);
    _inputFontSize = state.fontSize;
    _inputWraps = state.wraps;
    [_inputFontName release];
    _inputFontName = state.fontName.isEmpty() ? nil : [stringFromText(state.fontName) copy];
    [_inputFallbackFonts release];
    _inputFallbackFonts = state.fallbackFonts.isEmpty() ? nil : [[stringFromText(state.fallbackFonts) componentsSeparatedByString:@"\n"] retain];
    _inputBaseline = state.baseline;
    _inputLineHeight = state.lineHeight;
    _inputLetterSpacing = state.letterSpacing;
    _inputAlignment = static_cast<NSUInteger>(state.alignment);
    _inputReadOnly = state.readOnly;
    _formField.hidden = state.multiline;
    _formArea.hidden = !state.multiline;
    _formAreaClip.hidden = !state.multiline;
    _formField.textColor = colorFromRgba(state.color);
    _formArea.textColor = colorFromRgba(state.color);
    _formField.backgroundColor = colorFromRgba(state.background);
    _formAreaClip.backgroundColor = colorFromRgba(state.background);
    NSString* type = [stringFromText(state.type) lowercaseString];
    BOOL secure = [type isEqualToString:@"password"];
    if (_formField.secureTextEntry != secure)
        _formField.secureTextEntry = secure;
    _formField.autocorrectionType = UITextAutocorrectionTypeNo;
    _formField.keyboardType = [type isEqualToString:@"email"] ? UIKeyboardTypeEmailAddress : [type isEqualToString:@"url"] ? UIKeyboardTypeURL : [type isEqualToString:@"tel"] ? UIKeyboardTypePhonePad : [type isEqualToString:@"number"] ? UIKeyboardTypeDecimalPad : UIKeyboardTypeDefault;
    const mh::StringView capitalization(state.capitalization.data(), state.capitalization.size());
    UITextAutocapitalizationType capitals = state.multiline ? UITextAutocapitalizationTypeSentences : UITextAutocapitalizationTypeNone;
    if (capitalization.equalsIgnoringAsciiCase("off") || capitalization.equalsIgnoringAsciiCase("none"))
        capitals = UITextAutocapitalizationTypeNone;
    else if (capitalization.equalsIgnoringAsciiCase("on") || capitalization.equalsIgnoringAsciiCase("sentences"))
        capitals = UITextAutocapitalizationTypeSentences;
    else if (capitalization.equalsIgnoringAsciiCase("words"))
        capitals = UITextAutocapitalizationTypeWords;
    else if (capitalization.equalsIgnoringAsciiCase("characters"))
        capitals = UITextAutocapitalizationTypeAllCharacters;
    UITextAutocorrectionType correction = state.corrects ? UITextAutocorrectionTypeDefault : UITextAutocorrectionTypeNo;
    BOOL traitsChanged = state.multiline && (_formArea.autocorrectionType != correction || _formArea.autocapitalizationType != capitals);
    _formField.autocapitalizationType = capitals;
    _formArea.autocapitalizationType = capitals;
    _formArea.autocorrectionType = correction;
    UIReturnKeyType returnKey = [self returnKeyForInputType:type hint:[stringFromText(state.enterKeyHint) lowercaseString]];
    BOOL returnKeyChanged = (state.multiline ? _formArea.returnKeyType : _formField.returnKeyType) != returnKey;
    _formField.returnKeyType = returnKey;
    _formArea.returnKeyType = returnKey;
    if (_formArea.editable == state.readOnly)
        _formArea.editable = !state.readOnly;
    NSString* value = stringFromText(state.value);
    BOOL composing = composesText(state.multiline ? static_cast<UIView*>(_formArea) : _formField);
    if (!composing || !sameSession) {
        if (state.multiline) {
            if (![_formArea.text isEqualToString:value])
                _formArea.text = value;
            NSUInteger start = MIN(static_cast<NSUInteger>(state.selectionStart), [value length]);
            NSUInteger end = MIN(static_cast<NSUInteger>(state.selectionEnd), [value length]);
            NSRange selection = NSMakeRange(start, end >= start ? end - start : 0);
            if (!NSEqualRanges(_formArea.selectedRange, selection))
                _formArea.selectedRange = selection;
        } else {
            if (![_formField.text isEqualToString:value])
                _formField.text = value;
            NSUInteger start = MIN(static_cast<NSUInteger>(state.selectionStart), [value length]);
            NSUInteger end = MIN(static_cast<NSUInteger>(state.selectionEnd), [value length]);
            const BOOL selects = [_formField respondsToSelector:@selector(setSelectedTextRange:)];
            UITextPosition* beginning = selects ? _formField.beginningOfDocument : nil;
            UITextRange* current = selects ? _formField.selectedTextRange : nil;
            if (selects && (!current || [_formField offsetFromPosition:beginning toPosition:current.start] != static_cast<NSInteger>(start)
                || [_formField offsetFromPosition:beginning toPosition:current.end] != static_cast<NSInteger>(end))) {
                UITextPosition* first = [_formField positionFromPosition:beginning offset:start];
                UITextPosition* last = [_formField positionFromPosition:beginning offset:end];
                if (first && last)
                    _formField.selectedTextRange = [_formField textRangeFromPosition:first toPosition:last];
            }
        }
    }
    [self rememberInputText:state.multiline ? _formArea.text : _formField.text];
    [self positionTextInput];
    UIResponder* const field = state.multiline ? static_cast<UIResponder*>(_formArea) : _formField;
    if ((returnKeyChanged || traitsChanged) && [field respondsToSelector:@selector(reloadInputViews)])
        [field reloadInputViews];
    if (!state.readOnly) {
        if (state.multiline) {
            [_formField resignFirstResponder];
            if (![_formArea isFirstResponder])
                [_formArea becomeFirstResponder];
            if (!sameSession) {
                _formArea.selectedRange = NSMakeRange(state.selectionStart, MAX(state.selectionStart, state.selectionEnd) - state.selectionStart);
                _formArea.contentOffset = CGPointMake(0, state.scrollY * _pageScale);
            }
        } else {
            [_formArea resignFirstResponder];
            if (![_formField isFirstResponder])
                [_formField becomeFirstResponder];
        }
    } else {
        [_formField resignFirstResponder];
        [_formArea resignFirstResponder];
    }
    _applyingInput = NO;
    if (!sameSession) {
        mh::platform::trace::event("input.focus", _traceNavigation, "doc=%u session=%u width=%g height=%g font=%g", state.documentId, state.session, state.width, state.height, state.fontSize);
        float desired = state.fontSize > 0 ? MAX(_pageScale, 16.0f * _pageZoom / state.fontSize) : _pageScale;
        float zoom = MIN(_scrollView.maximumZoomScale, desired / _pageScale);
        if (zoom > 1.01f)
            [_scrollView setZoomScale:zoom animated:YES];
        UIView* editor = _formField;
        if (state.multiline)
            editor = _formAreaClip;
        if (editor.superview == _pageView)
            [_scrollView scrollRectToVisible:editor.frame animated:YES];
    }
}

- (void)sendTextInput:(mh::page::TextInputKey)key finished:(BOOL)finished
{
    if (_applyingInput || !_inputSession || !_started)
        return;
    NSString* value;
    NSUInteger start;
    NSUInteger end;
    float scrollY = -1;
    if (!_formArea.hidden) {
        value = _formArea.text;
        start = _formArea.selectedRange.location;
        end = start + _formArea.selectedRange.length;
        scrollY = static_cast<float>(_formArea.contentOffset.y) / _pageScale;
    } else {
        value = _formField.text;
        UITextRange* range = [_formField respondsToSelector:@selector(setSelectedTextRange:)] ? _formField.selectedTextRange : nil;
        start = range ? [_formField offsetFromPosition:_formField.beginningOfDocument toPosition:range.start] : [value length];
        end = range ? [_formField offsetFromPosition:_formField.beginningOfDocument toPosition:range.end] : start;
    }
    mh::page::TextInputEdit edit;
    edit.session = _inputSession;
    edit.revision = ++_inputRevision;
    edit.selectionStart = static_cast<mh::u32>(start);
    edit.selectionEnd = static_cast<mh::u32>(end);
    edit.scrollY = scrollY;
    edit.key = key;
    edit.composing = composesText(!_formArea.hidden ? static_cast<UIView*>(_formArea) : _formField);
    edit.finish = finished;
    mh::platform::trace::event("input.queue", _traceNavigation, "doc=%u session=%u revision=%u finish=%d key=%u", _inputDocumentId, _inputSession, _inputRevision, finished, static_cast<mh::u32>(key));
    _host->editTextInput(_inputDocumentId, edit, viewOf(_inputText), viewOf(value));
    [self rememberInputText:value];
}

- (void)rememberInputText:(NSString*)text
{
    NSString* kept = [text copy];
    [_inputText release];
    _inputText = kept;
}

- (void)backspaceWithoutText
{
    [self sendTextInput:mh::page::TextInputKey::Backspace finished:NO];
}

- (BOOL)textView:(UITextView*)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString*)text
{
    if (textView != _formArea)
        return YES;
    if (_inputReadOnly)
        return NO;
    if (![text isEqualToString:@"\n"] || composesText(textView))
        return YES;
    [self sendTextInput:mh::page::TextInputKey::Enter finished:NO];
    return NO;
}

- (void)formFieldChanged:(UITextField*)field
{
    [self sendTextInput:mh::page::TextInputKey::None finished:NO];
}

- (void)textViewDidChange:(UITextView*)textView
{
    [self sendTextInput:mh::page::TextInputKey::None finished:NO];
}

- (void)textViewDidChangeSelection:(UITextView*)textView
{
    [self sendTextInput:mh::page::TextInputKey::None finished:NO];
}

- (void)textViewDidEndEditing:(UITextView*)textView
{
    [self sendTextInput:mh::page::TextInputKey::None finished:YES];
}

- (BOOL)textField:(UITextField*)field shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString*)string
{
    return field != _formField || !_inputReadOnly;
}

- (BOOL)textFieldShouldBeginEditing:(UITextField*)field
{
    return field != _formField || !_inputReadOnly;
}

- (void)finishTextInput:(id)sender
{
    [self sendTextInput:mh::page::TextInputKey::None finished:YES];
    _dismissedInputSession = _inputSession;
    [self hideTextInput];
}

- (void)keyboardChanged:(NSNotification*)notification
{
    if (!_scrollView)
        return;
    CGRect keyboard = keyboardFrame(notification);
    CGRect frame = [self.view convertRect:keyboard fromView:nil];
    CGFloat overlap = MAX(0, CGRectGetMaxY(_scrollView.frame) - CGRectGetMinY(frame));
    UIEdgeInsets inset = _scrollView.contentInset;
    inset.bottom = overlap;
    _scrollView.contentInset = inset;
    _scrollView.scrollIndicatorInsets = inset;
    [self reportScroll:YES];
    if (_inputSession) {
        UIView* editor = _formField;
        if (!_formArea.hidden)
            editor = _formAreaClip;
        if (editor.superview == _pageView)
            [_scrollView scrollRectToVisible:editor.frame animated:YES];
    }
}

- (void)removeStaleTiles
{
    if (![_staleTiles count])
        return;
    [CATransaction begin];
    [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];
    for (CALayer* layer in _staleTiles)
        [layer removeFromSuperlayer];
    for (CALayer* layer in [_tiles allValues])
        layer.hidden = NO;
    for (CALayer* layer in [_fixedTiles allValues])
        layer.hidden = NO;
    [_staleTiles removeAllObjects];
    [CATransaction commit];
}

- (mh::paint::Rect)visiblePageRect
{
    const CGRect visible = _scrollView.bounds;
    return { static_cast<float>(visible.origin.x / _pageScale), static_cast<float>(visible.origin.y / _pageScale),
        static_cast<float>(visible.size.width / _pageScale), static_cast<float>(visible.size.height / _pageScale) };
}

- (void)presentTilesIfVisibleComplete
{
    if (!_presentationPending || _scrollView.zooming || _scrollView.zoomBouncing)
        return;
    for (int row = _lastVisibleTiles.firstRow; row <= _lastVisibleTiles.lastRow; ++row) {
        for (int column = _lastVisibleTiles.firstColumn; column <= _lastVisibleTiles.lastColumn; ++column) {
            if (![_tiles objectForKey:[NSNumber numberWithInt:(column << 16) | row]])
                return;
        }
    }
    for (int row = _lastFixedTiles.firstRow; row <= _lastFixedTiles.lastRow; ++row) {
        for (int column = _lastFixedTiles.firstColumn; column <= _lastFixedTiles.lastColumn; ++column) {
            if (![_fixedTiles objectForKey:[NSNumber numberWithInt:(column << 16) | row]])
                return;
        }
    }
    mh::Vector<mh::app::TileCoordinate> missing;
    _layerTree->collectMissing([self visiblePageRect], 0, missing);
    if (!missing.isEmpty())
        return;
    const BOOL replaced = [_staleTiles count] != 0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self removeStaleTiles];
    _layerTree->present();
    [CATransaction commit];
    _presentationPending = NO;
    CFRunLoopSourceSignal(_messageSource);
    CFRunLoopWakeUp(CFRunLoopGetMain());
    if (replaced)
        mh::platform::trace::event("ui.present_tiles", _traceNavigation, "doc=%u generation=%u", _documentId, _generation);
    ++_presentedFrames;
    const CFTimeInterval now = CACurrentMediaTime();
    if (now - _frameReportTime >= 1) {
        mh::platform::trace::event("ui.frames", _traceNavigation, "presented=%u window_ms=%.0f", _presentedFrames, _frameReportTime ? (now - _frameReportTime) * 1000 : 0);
        _frameReportTime = now;
        _presentedFrames = 0;
    }
}

- (void)updateTiles
{
    if (!_hasContent || !_started || _scrollView.zooming || _scrollView.zoomBouncing)
        return;
    float renderScale = _pageScale * _screenScale;
    CGFloat tilePoints = kTileSize / _screenScale;
    CGRect visible = _scrollView.bounds;
    CGRect page = _pageView.frame;
    CGRect wanted = CGRectInset(visible, -visible.size.width * 0.25f, -visible.size.height * 0.75f);
    wanted.origin.x += _tileDirection.x * visible.size.width * 0.125f;
    wanted.origin.y += _tileDirection.y * visible.size.height * 0.5f;
    CGRect keep = CGRectInset(wanted, -visible.size.width, -visible.size.height);
    int columns = static_cast<int>(ceilf(_contentWidth * renderScale / kTileSize));
    int rows = static_cast<int>(ceilf(_contentHeight * renderScale / kTileSize));
    auto viewport = tileViewport(CGRectIntersection(visible, page), tilePoints, columns, rows);
    auto wantedTiles = tileViewport(CGRectIntersection(wanted, page), tilePoints, columns, rows);
    CGRect fixedArea = CGRectApplyAffineTransform(_fixedBounds, CGAffineTransformMakeScale(_pageScale, _pageScale));
    CGRect viewportFrame = { CGPointZero, visible.size };
    auto fixedTiles = tileViewport(CGRectIntersection(fixedArea, viewportFrame), tilePoints,
        static_cast<int>(ceilf(visible.size.width / tilePoints)), static_cast<int>(ceilf(visible.size.height / tilePoints)));
    bool viewportChanged = viewport != _lastVisibleTiles || fixedTiles != _lastFixedTiles;
    _lastFixedTiles = fixedTiles;
    const mh::paint::Rect pageArea = [self visiblePageRect];
    mh::Vector<mh::app::TileCoordinate> layerTiles;
    _layerTree->collectMissing(pageArea, 0, layerTiles);
    const mh::usize requiredLayerTiles = layerTiles.size();
    _layerTree->collectMissing(pageArea, kLayerPrefetchMargin, layerTiles);
    _layerTree->evict(pageArea, kLayerRetentionMargin);
    if (_tileWindowValid && !viewportChanged && wantedTiles == _lastWantedTiles && layerTiles.isEmpty()) {
        [self presentTilesIfVisibleComplete];
        return;
    }
    _tileWindowValid = YES;
    _lastVisibleTiles = viewport;
    _lastWantedTiles = wantedTiles;
    CGFloat centerX = CGRectGetMidX(visible);
    CGFloat centerY = CGRectGetMidY(visible);
    mh::Vector<mh::app::TileCoordinate> missing;
    mh::Vector<CGFloat> distances;
    for (int row = wantedTiles.firstRow; row <= wantedTiles.lastRow; ++row) {
        for (int column = wantedTiles.firstColumn; column <= wantedTiles.lastColumn; ++column) {
            if ([_tiles objectForKey:[NSNumber numberWithInt:(column << 16) | row]])
                continue;
            CGRect tile = CGRectMake(column * tilePoints, row * tilePoints, tilePoints, tilePoints);
            CGFloat dx = CGRectGetMidX(tile) - centerX;
            CGFloat dy = CGRectGetMidY(tile) - centerY;
            CGFloat distance = dx * dx + dy * dy;
            if (!viewport.contains({ column, row })) {
                dx -= _tileDirection.x * visible.size.width * 0.5f;
                dy -= _tileDirection.y * visible.size.height * 0.5f;
                distance = dx * dx + dy * dy;
                CGFloat width = visible.size.width + tilePoints;
                CGFloat height = visible.size.height + tilePoints;
                distance += width * width + height * height;
            }
            mh::usize position = missing.size();
            missing.push({ column, row });
            distances.push(distance);
            while (position > 0 && distances[position - 1] > distance) {
                missing[position] = missing[position - 1];
                distances[position] = distances[position - 1];
                --position;
            }
            missing[position] = { column, row };
            distances[position] = distance;
        }
    }
    mh::Vector<mh::app::TileCoordinate> ordered;
    for (int row = fixedTiles.firstRow; row <= fixedTiles.lastRow; ++row) {
        for (int column = fixedTiles.firstColumn; column <= fixedTiles.lastColumn; ++column) {
            if (![_fixedTiles objectForKey:[NSNumber numberWithInt:(column << 16) | row]])
                ordered.push({ column, row, true });
        }
    }
    ordered.append(layerTiles.data(), requiredLayerTiles);
    mh::usize visibleTiles = 0;
    while (visibleTiles < missing.size() && viewport.contains(missing[visibleTiles]))
        ++visibleTiles;
    ordered.append(missing.data(), visibleTiles);
    ordered.append(layerTiles.data() + requiredLayerTiles, layerTiles.size() - requiredLayerTiles);
    ordered.append(missing.data() + visibleTiles, missing.size() - visibleTiles);
    missing = mh::move(ordered);
    NSMutableArray* evicted = nil;
    for (NSNumber* key in _tiles) {
        int value = [key intValue];
        CGRect tile = CGRectMake((value >> 16) * tilePoints, (value & 0xffff) * tilePoints, tilePoints, tilePoints);
        if (CGRectIntersectsRect(tile, keep))
            continue;
        if (!evicted)
            evicted = [NSMutableArray array];
        [evicted addObject:key];
    }
    for (NSNumber* key in evicted) {
        [[_tiles objectForKey:key] removeFromSuperlayer];
        [_tiles removeObjectForKey:key];
    }
    [self presentTilesIfVisibleComplete];
    bool changed = viewportChanged || missing.size() != _lastRequest->size();
    for (mh::usize index = 0; !changed && index < missing.size(); ++index)
        changed = missing[index] != (*_lastRequest)[index];
    if (!changed)
        return;
    _host->requestTiles(_generation, renderScale, kTileSize, missing.data(), static_cast<mh::u32>(missing.size()), _documentId, viewport);
    *_lastRequest = mh::move(missing);
}

- (void)addTile:(mh::app::TileImage&)tile
{
    float renderScale = _pageScale * _screenScale;
    if (tile.documentId != _documentId || tile.generation != _generation || tile.scale != renderScale) {
        mh::app::EngineHost::releaseTile(tile);
        return;
    }
    const mh::app::TileCoordinate coordinate { tile.column, tile.row, tile.fixed, tile.plane };
    if (tile.plane) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        const bool added = _layerTree->addTile(tile);
        [CATransaction commit];
        if (added)
            [self finishTile:coordinate];
        return;
    }
    NSNumber* key = [NSNumber numberWithInt:(tile.column << 16) | tile.row];
    NSMutableDictionary* tiles = tile.fixed ? _fixedTiles : _tiles;
    if ([tiles objectForKey:key]) {
        mh::app::EngineHost::releaseTile(tile);
        return;
    }
    CGImageRef image = tile.pixels ? MHCreateTileImage(tile, _colorSpace, !tile.fixed) : NULL;
    CGFloat tilePoints = kTileSize / _screenScale;
    [CATransaction begin];
    [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];
    CALayer* layer = [[CALayer alloc] init];
    CALayer* parent = tile.fixed ? _fixedPlane : _pageView.layer;
    layer.opaque = image && !tile.fixed;
    layer.frame = CGRectMake(tile.column * tilePoints, tile.row * tilePoints, tilePoints, tilePoints);
    layer.contents = (id)image;
    for (CALayer* old in _staleTiles) {
        if (old.superlayer == parent && CGRectIntersectsRect(old.frame, layer.frame)) {
            layer.hidden = YES;
            break;
        }
    }
    [parent addSublayer:layer];
    [tiles setObject:layer forKey:key];
    if (_tracedDocument != _documentId) {
        _tracedDocument = _documentId;
        mh::platform::trace::event("ui.first_tile", _traceNavigation, "doc=%u generation=%u", _documentId, _generation);
    }
    [layer release];
    [CATransaction commit];
    CGImageRelease(image);
    [self finishTile:coordinate];
}

- (void)finishTile:(mh::app::TileCoordinate)tile
{
    for (mh::usize index = 0; index < _lastRequest->size(); ++index) {
        if ((*_lastRequest)[index] == tile) {
            _lastRequest->remove(index);
            break;
        }
    }
    [self presentTilesIfVisibleComplete];
    if (_scrollView.dragging && !_tracedTileWhileDragging && ![_staleTiles count]) {
        _tracedTileWhileDragging = YES;
        mh::platform::trace::event("ui.drag_tile", _traceNavigation, "doc=%u generation=%u", _documentId, _generation);
    }
}

- (void)showDialog:(mh::app::HostMessage&)message
{
    const BOOL clipboardAllowed = retainedMiniAppBrowser != self && !_miniAppMinimized && [self miniAppTouchedRecently];
    if (_dialogOpen || (isClipboardDialog(message.dialog) && (!clipboardAllowed || !clipboardAvailable()))) {
        _host->answerDialog(false, mh::StringView());
        return;
    }
    if (message.dialog == mh::script::DialogKind::Copy) {
        [UIPasteboard generalPasteboard].string = stringFromText(message.text);
        _host->answerDialog(true, mh::StringView());
        return;
    }
    if (message.dialog == mh::script::DialogKind::OfferCopy) {
        _host->answerDialog(true, mh::StringView());
        [_pageView offerCopyingText:stringFromText(message.text)];
        return;
    }
    const mh::script::DialogKind kind = message.dialog;
    NSString* title = [[NSURL URLWithString:_committedAddress] host];
    NSString* text = stringFromText(message.text);
    BOOL alert = kind == mh::script::DialogKind::Alert;
    NSString* cancelTitle = [_miniAppTheme objectForKey:@"cancelTitle"];
    NSString* acceptTitle = @"OK";
    if (kind == mh::script::DialogKind::Paste) {
        NSString* pasteTitle = [_miniAppTheme objectForKey:@"pasteTitle"];
        NSString* pasteText = [_miniAppTheme objectForKey:@"pasteText"];
        acceptTitle = pasteTitle ? pasteTitle : @"Paste";
        text = pasteText ? pasteText : @"Allow this page to read the clipboard?";
    }
    NSString* input = kind == mh::script::DialogKind::Prompt ? stringFromText(message.defaultText) : nil;
    _dialogOpen = YES;
    void (^present)(void) = ^{
        _dialogKind = kind;
        [self presentDialogWithTitle:[title length] ? title : @"" message:text cancelTitle:alert ? nil : cancelTitle ? cancelTitle : [self defaultDialogCancelTitle]
            acceptTitle:acceptTitle input:input];
    };
    if (_permissionShown)
        _waitingDialog = [present copy];
    else
        present();
}

- (MHNotificationPresenter*)notificationPresenter
{
    if (!_notifications)
        _notifications = [[MHNotificationPresenter alloc] initWithHost:_host delegate:self];
    _notifications.light = [self usesLightControls];
    return _notifications;
}

- (UIView*)viewForNotificationPresenter:(MHNotificationPresenter*)presenter
{
    return self.view;
}

- (void)notificationPresenter:(MHNotificationPresenter*)presenter didOpenTab:(uint32_t)tab address:(NSString*)address
{
    [self openNotificationTab:tab address:address];
}

- (void)openNotificationTab:(uint32_t)tab address:(NSString*)address
{
    if (!tab && [address length])
        [self openAddress:address];
}

- (BOOL)openLocalNotification:(UILocalNotification*)notification
{
    return [[self notificationPresenter] openLocalNotification:notification];
}

- (void)applyDeviceRequest:(mh::device::Request&)request
{
    if (!_deviceCenter)
        _deviceCenter = [[MHDeviceCenter alloc] initWithHost:_host];
    if (request.type == mh::device::Request::Type::AskPermission) {
        if (!_permissionQuestions)
            _permissionQuestions = [[NSMutableArray alloc] init];
        NSString* origin = stringFromText(request.origin);
        NSString* host = [[NSURL URLWithString:origin] host];
        [_permissionQuestions addObject:[NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithUnsignedInt:request.id], @"id",
            [NSNumber numberWithUnsignedInt:static_cast<unsigned>(request.topic)], @"topic", [host length] ? host : @"", @"host", nil]];
        [self showNextDialog];
    } else if (request.type == mh::device::Request::Type::CancelPermission) {
        [self removePermissionQuestion:request.id];
    } else if (request.type == mh::device::Request::Type::ShowNotification || request.type == mh::device::Request::Type::CloseNotification) {
        [[self notificationPresenter] applyRequest:request];
    } else {
        [_deviceCenter applyRequest:request];
    }
}

- (void)removePermissionQuestion:(uint32_t)identifier
{
    for (NSUInteger index = 0; index < [_permissionQuestions count]; ++index) {
        if ([[[_permissionQuestions objectAtIndex:index] objectForKey:@"id"] unsignedIntValue] != identifier)
            continue;
        [_permissionQuestions removeObjectAtIndex:index];
        if (!index && _permissionShown) {
            _permissionShown = NO;
            [self dismissDialog];
            [self showNextDialog];
        }
        return;
    }
}

- (void)showNextDialog
{
    if (_permissionShown)
        return;
    if (void (^present)(void) = _waitingDialog) {
        _waitingDialog = nil;
        present();
        [present release];
        return;
    }
    if (_dialogOpen || ![_permissionQuestions count])
        return;
    NSDictionary* question = [_permissionQuestions objectAtIndex:0];
    const auto topic = static_cast<mh::device::PermissionTopic>([[question objectForKey:@"topic"] unsignedIntValue]);
    _permissionShown = YES;
    _dialogKind = mh::script::DialogKind::Confirm;
    [self presentDialogWithTitle:[question objectForKey:@"host"] message:[self questionForPermission:topic] cancelTitle:[self refuseTitle]
        acceptTitle:[self allowTitle] input:nil];
}

- (NSString*)questionForPermission:(mh::device::PermissionTopic)topic
{
    switch (topic) {
    case mh::device::PermissionTopic::Location:
        return @"Allow this site to use your location?";
    case mh::device::PermissionTopic::Motion:
        return @"Allow this site to use the motion sensors?";
    case mh::device::PermissionTopic::Notifications:
        return @"Allow this site to show notifications?";
    }
    return nil;
}

- (NSString*)allowTitle
{
    return @"Allow";
}

- (NSString*)refuseTitle
{
    return @"Don’t Allow";
}

- (NSString*)defaultDialogCancelTitle
{
    return @"Cancel";
}

- (void)presentDialogWithTitle:(NSString*)title message:(NSString*)message cancelTitle:(NSString*)cancelTitle acceptTitle:(NSString*)acceptTitle input:(NSString*)input
{
    _dialog = [[UIAlertView alloc] initWithTitle:title message:message delegate:self cancelButtonTitle:cancelTitle otherButtonTitles:acceptTitle, nil];
    if (input)
        addPromptField(_dialog).text = input;
    [_dialog show];
}

- (void)dismissDialog
{
    _dialog.delegate = nil;
    [_dialog dismissWithClickedButtonIndex:_dialog.cancelButtonIndex animated:NO];
    [_dialog release];
    _dialog = nil;
}

- (void)finishDialogAccepted:(BOOL)accepted input:(NSString*)input
{
    if (_permissionShown) {
        NSDictionary* question = [[[_permissionQuestions objectAtIndex:0] retain] autorelease];
        [_permissionQuestions removeObjectAtIndex:0];
        _permissionShown = NO;
        void (^answer)(void) = ^{
            mh::device::Report report;
            report.type = mh::device::Report::Type::Permission;
            report.id = [[question objectForKey:@"id"] unsignedIntValue];
            report.granted = accepted;
            _host->reportDevice(mh::move(report));
        };
        const auto topic = static_cast<mh::device::PermissionTopic>([[question objectForKey:@"topic"] unsignedIntValue]);
        if (accepted && topic == mh::device::PermissionTopic::Notifications)
            [[self notificationPresenter] authorizeWithCompletion:answer];
        else if (accepted)
            [_deviceCenter authorizeTopic:topic completion:answer];
        else
            answer();
        [self showNextDialog];
        return;
    }
    _dialogOpen = NO;
    if (_dialogKind == mh::script::DialogKind::Paste)
        input = [UIPasteboard generalPasteboard].string;
    _host->answerDialog(accepted || _dialogKind == mh::script::DialogKind::Alert, input ? viewOf(input) : mh::StringView());
    [self showNextDialog];
}

- (void)willPresentAlertView:(UIAlertView*)alertView
{
    if (alertView != _dialog || _dialogKind != mh::script::DialogKind::Prompt || [alertView respondsToSelector:@selector(textFieldAtIndex:)])
        return;
    const CGSize size = alertView.bounds.size;
    promptField(alertView).frame = CGRectMake(kPromptFieldSideInset, size.height - kPromptFieldBottomInset - kPromptFieldHeight,
        size.width - kPromptFieldSideInset * 2, kPromptFieldHeight);
    [promptField(alertView) becomeFirstResponder];
}

- (void)alertView:(UIAlertView*)alertView didDismissWithButtonIndex:(NSInteger)buttonIndex
{
    if (alertView != _dialog)
        return;
    const BOOL accepted = buttonIndex != alertView.cancelButtonIndex;
    NSString* input = _dialogKind == mh::script::DialogKind::Prompt ? promptField(alertView).text : nil;
    _dialog.delegate = nil;
    [_dialog autorelease];
    _dialog = nil;
    [self finishDialogAccepted:accepted input:input];
}

- (void)reportScroll:(BOOL)force
{
    if (!_hasContent || _pageScale <= 0)
        return;
    const CGPoint offset = _scrollView.contentOffset;
    const CGFloat scale = _pageScale * _scrollView.zoomScale;
    const UIEdgeInsets inset = _scrollView.contentInset;
    const CGSize bounds = _scrollView.bounds.size;
    const CGSize visible = CGSizeMake((bounds.width - inset.left - inset.right) / scale, (bounds.height - [self unsettledHeight] - inset.top - inset.bottom) / scale);
    const BOOL moved = !CGPointEqualToPoint(offset, _reportedOffset);
    const BOOL resized = scale != _reportedScale || !CGSizeEqualToSize(visible, _reportedVisibleSize) || _documentId != _reportedDocument;
    if (!moved && !resized)
        return;
    CFTimeInterval now = CACurrentMediaTime();
    if (!force && now - _lastScrollReport < 0.1)
        return;
    _lastScrollReport = now;
    if (resized) {
        _reportedScale = scale;
        _reportedVisibleSize = visible;
        _reportedDocument = _documentId;
        _host->setVisualViewport(scale, MAX(0, visible.width), MAX(0, visible.height), _documentId);
    }
    if (!moved)
        return;
    _reportedOffset = offset;
    _host->setScrollPosition(MAX(0, offset.x) / scale, MAX(0, offset.y) / scale, _documentId);
}

- (void)updateViewportScroll
{
    if (!_hasContent || _pageScale <= 0)
        return;
    const CGFloat scale = _pageScale * _scrollView.zoomScale;
    const CGPoint offset = _scrollView.contentOffset;
    [CATransaction begin];
    [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];
    _layerTree->setViewportScroll(offset.x / scale, offset.y / scale);
    _layerTree->setRevealedHeight([self revealedHeight] / scale);
    [CATransaction commit];
}

- (void)holdPosition
{
    if (!_hasContent || _pageScale <= 0 || _rescalingPage)
        return;
    const BOOL moved = !_applyingPageScroll && ((_panScrolling && !_pan.scroller) || _pagePinching || _scrollView.zooming || _scrollView.zoomBouncing);
    const CGFloat scale = _pageScale * _scrollView.zoomScale;
    const CGPoint offset = _scrollView.contentOffset;
    if (!moved || !_layerTree->holdsX())
        _heldPosition.x = MAX(0, offset.x) / scale;
    if (!moved || !_layerTree->holdsY())
        _heldPosition.y = MAX(0, offset.y) / scale;
}

- (void)pageOffsetFrom:(CGPoint*)minimum to:(CGPoint*)maximum
{
    const CGSize content = _scrollView.contentSize;
    const CGSize viewport = _scrollView.bounds.size;
    const CGFloat scale = _pageScale * _scrollView.zoomScale;
    const CGFloat zoom = _initialPageScale > 0 ? MAX(1, scale / _initialPageScale) : 1;
    *minimum = CGPointZero;
    *maximum = CGPointMake(MAX(0, content.width - viewport.width), MAX(0, content.height - viewport.height));
    if (_layerTree->holdsX()) {
        minimum->x = MIN(maximum->x, _heldPosition.x * scale);
        maximum->x = MIN(maximum->x, minimum->x + viewport.width * (zoom - 1));
    }
    if (_layerTree->holdsY()) {
        minimum->y = MIN(maximum->y, _heldPosition.y * scale);
        maximum->y = MIN(maximum->y, minimum->y + viewport.height * (zoom - 1));
    }
}

- (void)scrollViewDidScroll:(UIScrollView*)scrollView
{
    CGPoint offset = scrollView.contentOffset;
    [self holdPosition];
    if (_applyingPageScroll || (_panScrolling && !_pan.scroller) || scrollView.dragging || scrollView.decelerating) {
        if (offset.x != _lastTileOffset.x)
            _tileDirection.x = offset.x > _lastTileOffset.x ? 1 : -1;
        if (offset.y != _lastTileOffset.y)
            _tileDirection.y = offset.y > _lastTileOffset.y ? 1 : -1;
    } else {
        _tileDirection = CGPointZero;
    }
    _lastTileOffset = offset;
    [self updateViewportScroll];
    [self updateTiles];
    if (!_applyingPageScroll)
        [self reportScroll:_panScrolling];
}

- (void)scrollViewWillBeginDragging:(UIScrollView*)scrollView
{
    _tracedTileWhileDragging = NO;
    mh::platform::trace::event("ui.drag_begin", _traceNavigation, "doc=%u generation=%u", _documentId, _generation);
}

- (void)scrollViewDidEndDragging:(UIScrollView*)scrollView willDecelerate:(BOOL)decelerate
{
    mh::platform::trace::event("ui.drag_end", _traceNavigation, "doc=%u generation=%u", _documentId, _generation);
    if (!decelerate) {
        _tileDirection = CGPointZero;
        [self updateTiles];
        [self reportScroll:YES];
    }
}

- (BOOL)scrollViewShouldScrollToTop:(UIScrollView*)scrollView
{
    if (_layerTree->holdsY())
        return NO;
    [self finishPan];
    return YES;
}

- (void)scrollViewDidScrollToTop:(UIScrollView*)scrollView
{
    [self reportScroll:YES];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView*)scrollView
{
    _tileDirection = CGPointZero;
    [self updateTiles];
    [self reportScroll:YES];
}

- (UIView*)viewForZoomingInScrollView:(UIScrollView*)scrollView
{
    return _hasContent ? _pageView : nil;
}

- (void)scrollViewDidZoom:(UIScrollView*)scrollView
{
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fixedPlane.transform = CATransform3DMakeScale(scrollView.zoomScale, scrollView.zoomScale, 1);
    [CATransaction commit];
}

- (void)scrollViewDidEndZooming:(UIScrollView*)scrollView withView:(UIView*)view atScale:(CGFloat)scale
{
    if (!_hasContent || _pagePinching)
        return;
    if (scale == 1) {
        [self updateTiles];
        [self presentTilesIfVisibleComplete];
    } else {
        [self rescalePage:scale offset:_scrollView.contentOffset];
    }
    [self settlePageScale];
}

- (void)settlePageScale
{
    if (!_hasContent || _pagePinching || _scrollView.zooming || _scrollView.zoomBouncing || _scrollView.zoomScale != 1)
        return;
    const CGFloat scale = MIN(_maximumScale, MAX(_minimumScale, _pageScale)) / _pageScale;
    if (fabs(scale - 1) < 0.001)
        return;
    const CGSize content = scaledContentSize(_contentWidth, _contentHeight, _pageScale * scale);
    const CGSize viewport = _scrollView.bounds.size;
    CGPoint offset = _scrollView.contentOffset;
    offset.x = MIN(MAX(0, content.width - viewport.width), MAX(0, offset.x * scale));
    offset.y = MIN(MAX(0, content.height - viewport.height), MAX(0, offset.y * scale));
    [self rescalePage:scale offset:offset];
}

- (void)rescalePage:(CGFloat)scale offset:(CGPoint)offset
{
    _rescalingPage = YES;
    _pageScale *= scale;
    [CATransaction begin];
    [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];
    for (CALayer* layer in _staleTiles) {
        CGRect frame = layer.frame;
        layer.frame = CGRectMake(frame.origin.x * scale, frame.origin.y * scale, frame.size.width * scale, frame.size.height * scale);
    }
    for (NSMutableDictionary* tiles in [NSArray arrayWithObjects:_tiles, _fixedTiles, nil]) {
        for (CALayer* layer in [tiles allValues]) {
            if (layer.hidden) {
                [layer removeFromSuperlayer];
                continue;
            }
            CGRect frame = layer.frame;
            layer.frame = CGRectMake(frame.origin.x * scale, frame.origin.y * scale, frame.size.width * scale, frame.size.height * scale);
            [_staleTiles addObject:layer];
        }
        [tiles removeAllObjects];
    }
    _fixedPlane.transform = CATransform3DIdentity;
    _layerTree->setPageScale(_pageScale, _pageScale * _screenScale);
    _presentationPending = YES;
    _scrollView.minimumZoomScale = MIN(1.0f, _minimumScale / _pageScale);
    _scrollView.maximumZoomScale = MAX(1.0f, _maximumScale / _pageScale);
    [_scrollView setZoomScale:1 animated:NO];
    CGSize size = scaledContentSize(_contentWidth, _contentHeight, _pageScale);
    _pageView.frame = CGRectMake(0, 0, size.width, size.height);
    _scrollView.contentSize = size;
    _scrollView.contentOffset = offset;
    _rescalingPage = NO;
    [self updateViewportScroll];
    [CATransaction commit];
    _lastRequest->clear();
    _tileWindowValid = NO;
    [self updateTiles];
    [self reportScroll:YES];
    [self positionTextInput];
}

- (void)applyPageZoom:(const mh::page::TouchZoom&)zoom
{
    if (zoom.finished) {
        if (_pagePinching) {
            _pagePinching = NO;
            _reportedOffset = CGPointMake(-1, -1);
            [self scrollViewDidEndZooming:_scrollView withView:_pageView atScale:_scrollView.zoomScale];
        }
        return;
    }
    _pagePinching = YES;
    const CGFloat oldScale = _scrollView.zoomScale;
    CGFloat newScale = MIN(_maximumScale / _pageScale, MAX(_minimumScale / _pageScale, oldScale * zoom.scale));
    const CGPoint oldOffset = _scrollView.contentOffset;
    const CGPoint anchor = [_scrollView convertPoint:CGPointMake(zoom.previousX, zoom.previousY) fromView:[_pageView screenView]];
    const CGPoint center = [_scrollView convertPoint:CGPointMake(zoom.screenX, zoom.screenY) fromView:[_pageView screenView]];
    CGPoint offset = CGPointMake(anchor.x * (newScale / oldScale) - (center.x - oldOffset.x),
        anchor.y * (newScale / oldScale) - (center.y - oldOffset.y));
    [_scrollView setZoomScale:newScale animated:NO];
    const CGPoint pageOrigin = _pageView.frame.origin;
    _pageView.center = CGPointMake(_pageView.center.x - pageOrigin.x, _pageView.center.y - pageOrigin.y);
    CGPoint minimum, maximum;
    [self pageOffsetFrom:&minimum to:&maximum];
    offset.x = MIN(maximum.x, MAX(minimum.x, offset.x));
    offset.y = MIN(maximum.y, MAX(minimum.y, offset.y));
    [_scrollView setContentOffset:offset animated:NO];
    [self updateViewportScroll];
    [self reportScroll:YES];
}

- (void)pageView:(MHPageView*)pageView selectionKey:(NSString*)key
{
    if (_host && _hasContent)
        _host->dialogKey(mh::StringView::fromCString([key UTF8String]), _documentId);
}

- (void)pageView:(MHPageView*)pageView touches:(const MHPageTouch*)contacts count:(NSUInteger)count phase:(MHPageTouchPhase)phase
{
    _miniAppTouchTime = CACurrentMediaTime();
    if (phase == MHPageTouchStart)
        [self trackPanTouches:contacts count:count phase:phase];
    mh::page::PanGesture gesture;
    const BOOL claimed = phase == MHPageTouchMove && [self claimPan:gesture contacts:contacts count:count];
    [self sendTouches:contacts count:count phase:phase];
    if (claimed)
        [self beginPan:gesture];
    if (phase != MHPageTouchStart)
        [self trackPanTouches:contacts count:count phase:phase];
}

- (void)sendTouches:(const MHPageTouch*)contacts count:(NSUInteger)count phase:(MHPageTouchPhase)phase
{
    if (!_host || !_hasContent || _pageScale <= 0)
        return;
    if (phase == MHPageTouchStart && [_addressField isFirstResponder])
        [_addressField resignFirstResponder];
    const CGFloat scale = _pageScale * _scrollView.zoomScale;
    const CGPoint offset = _scrollView.contentOffset;
    mh::Vector<mh::page::TouchInput> inputs;
    for (NSUInteger i = 0; i < count; ++i) {
        const CGPoint point = contacts[i].page;
        const CGPoint screen = contacts[i].screen;
        inputs.push({ contacts[i].identifier, static_cast<float>(point.x / _pageScale - offset.x / scale),
            static_cast<float>(point.y / _pageScale - offset.y / scale),
            static_cast<float>(screen.x), static_cast<float>(screen.y), false, true,
            static_cast<mh::u64>(contacts[i].timestamp * 1000000) });
    }
    _host->touch(static_cast<mh::page::TouchPhase>(phase), inputs.data(), inputs.size(), _documentId);
}

- (void)trackPanTouches:(const MHPageTouch*)contacts count:(NSUInteger)count phase:(MHPageTouchPhase)phase
{
    if (phase == MHPageTouchStart) {
        [self finishPan];
        [self cancelContestedPan];
        _panTracked = _panContacts == 0 && count == 1;
        _panContacts += count;
        if (!_panTracked)
            return;
        _panPressed = YES;
        _panIdentifier = contacts[0].identifier;
        _panPoint = contacts[0].screen;
        _panStart = _panPoint;
        const CGFloat scale = _pageScale * _scrollView.zoomScale;
        const CGPoint offset = _scrollView.contentOffset;
        _panClient = CGPointMake(contacts[0].page.x / _pageScale - offset.x / scale, contacts[0].page.y / _pageScale - offset.y / scale);
        _panTouchTime = contacts[0].timestamp;
        _panMoveTime = 0;
        _panShiftTime = 0;
        _panImmediate = NO;
        _panContested = NO;
        _panPrevented = NO;
        _panVelocity = CGPointZero;
        _panSamples = {};
        _panSamples.add(static_cast<mh::u64>(contacts[0].timestamp * 1000000), _panPoint.x, _panPoint.y);
        return;
    }
    const BOOL released = phase == MHPageTouchEnd || phase == MHPageTouchCancel;
    if (released)
        _panContacts -= MIN(count, _panContacts);
    if (!_panTracked || !_panPressed)
        return;
    for (NSUInteger i = 0; i < count; ++i) {
        if (contacts[i].identifier != _panIdentifier)
            continue;
        const mh::u64 timestamp = static_cast<mh::u64>(contacts[i].timestamp * 1000000);
        if (!released) {
            const CGPoint point = contacts[i].screen;
            _panSamples.add(timestamp, point.x, point.y);
            if (_panScrolling)
                [self scrollPanByX:_panPoint.x - point.x y:_panPoint.y - point.y];
            _panPoint = point;
            return;
        }
        _panPressed = NO;
        [self cancelContestedPan];
        float x, y;
        if (phase == MHPageTouchEnd && _panSamples.estimate(timestamp, x, y))
            _panVelocity = CGPointMake(MAX(-kPanMaximumVelocity, MIN(kPanMaximumVelocity, x)), MAX(-kPanMaximumVelocity, MIN(kPanMaximumVelocity, y)));
        if (_panScrolling)
            [self releasePan];
        return;
    }
}

- (BOOL)claimPan:(mh::page::PanGesture&)gesture contacts:(const MHPageTouch*)contacts count:(NSUInteger)count
{
    if (!_host || !_hasContent || !_panTracked || !_panPressed || _panScrolling || _panMoveTime > 0 || count != 1 || contacts[0].identifier != _panIdentifier)
        return NO;
    const CGPoint point = contacts[0].screen;
    const CGFloat distance = hypotf(point.x - _panStart.x, point.y - _panStart.y);
    if (distance <= mh::page::kTouchSlop)
        return NO;
    _panMoveTime = contacts[0].timestamp;
    _panClaimPoint = point;
    if (![self decidePan:gesture expired:NO])
        return NO;
    _panPoint = point;
    return YES;
}

- (void)claimContestedPan
{
    if (!_host || !_hasContent || !_panTracked || !_panPressed || _panScrolling || _panPrevented)
        return;
    mh::page::PanGesture gesture;
    if (![self decidePan:gesture expired:YES])
        return;
    _panContested = YES;
    [self beginPan:gesture];
}

- (void)cancelContestedPan
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(claimContestedPan) object:nil];
}

- (BOOL)decidePan:(mh::page::PanGesture&)gesture expired:(BOOL)expired
{
    const CGPoint point = _panClaimPoint;
    const CGFloat distance = hypotf(point.x - _panStart.x, point.y - _panStart.y);
    const CGFloat scale = _pageScale * _scrollView.zoomScale;
    const CGPoint offset = _scrollView.contentOffset;
    CGPoint minimum, maximum;
    [self pageOffsetFrom:&minimum to:&maximum];
    minimum.y -= [self hiddenBarHeight];
    const mh::page::TouchQuery query = { static_cast<float>(_panClient.x), static_cast<float>(_panClient.y),
        static_cast<float>((_panStart.x - point.x) / scale), static_cast<float>((_panStart.y - point.y) / scale),
        static_cast<float>(offset.x / scale), static_cast<float>(offset.y / scale),
        static_cast<float>(MIN(minimum.x, offset.x) / scale), static_cast<float>(MIN(minimum.y, offset.y) / scale),
        static_cast<float>(maximum.x / scale), static_cast<float>(maximum.y / scale) };
    mh::page::TouchDecision decision = _layerTree->decidePan(query);
    if (_pagePinching || _scrollView.zooming || _scrollView.zoomBouncing)
        decision.refusal = "zoom";
    else if (_panMoveTime - _panTouchTime >= kPanSelectionHold)
        decision.refusal = "held";
    else if (!decision.refusal && decision.contested && _panPrevented)
        decision.refusal = "prevented";
    if (!decision.refusal && decision.contested && !expired) {
        mh::platform::trace::event("ui.pan_wait", _traceNavigation, "reason=listener target=%s", decision.label);
        [self performSelector:@selector(claimContestedPan) withObject:nil afterDelay:kPanAnswerTime inModes:[NSArray arrayWithObject:NSRunLoopCommonModes]];
        return NO;
    }
    if (decision.refusal) {
        mh::platform::trace::event("ui.pan_wait", _traceNavigation, "reason=%s target=%s", decision.refusal, decision.label);
        return NO;
    }
    gesture.identifier = _panIdentifier;
    gesture.screenX = _panStart.x + (point.x - _panStart.x) * mh::page::kTouchSlop / distance;
    gesture.screenY = _panStart.y + (point.y - _panStart.y) * mh::page::kTouchSlop / distance;
    gesture.horizontal = decision.horizontal;
    gesture.vertical = !decision.horizontal;
    gesture.scroller = decision.scroller;
    gesture.scrollX = decision.scrollX;
    gesture.scrollY = decision.scrollY;
    gesture.minimumX = decision.minimumX;
    gesture.minimumY = decision.minimumY;
    gesture.maximumX = decision.maximumX;
    gesture.maximumY = decision.maximumY;
    gesture.unitsX = decision.unitsX;
    gesture.unitsY = decision.unitsY;
    _panImmediate = YES;
    _host->startPan(_documentId, _panIdentifier, gesture.scroller, gesture.horizontal);
    return YES;
}

- (void)beginPan:(const mh::page::PanGesture&)gesture
{
    if (gesture.prevented) {
        if (gesture.identifier == _panIdentifier) {
            _panPrevented = YES;
            [self cancelContestedPan];
        }
        return;
    }
    if (gesture.refused) {
        if (_panScrolling && _panImmediate && gesture.identifier == _panIdentifier)
            [self finishPan];
        return;
    }
    if (!_panTracked || _panScrolling || gesture.identifier != _panIdentifier)
        return;
    [self cancelContestedPan];
    _panScrolling = YES;
    _pan = gesture;
    _panOffset = gesture.scroller ? CGPointMake(gesture.scrollX, gesture.scrollY) : _scrollView.contentOffset;
    _panReportTime = 0;
    _panStartTime = CACurrentMediaTime();
    _panFrameTime = 0;
    _panLongestFrame = 0;
    _panFrames = 0;
    _panLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(panFrame:)];
    [_panLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    [self scrollPanByX:gesture.screenX - _panPoint.x y:gesture.screenY - _panPoint.y];
    if (!_panPressed)
        [self releasePan];
}

- (BOOL)scrollPanByX:(CGFloat)x y:(CGFloat)y
{
    BOOL consumed = NO;
    if (!_pan.scroller && _pan.vertical) {
        const CGFloat rest = [self consumeVerticalPan:y];
        consumed = rest != y;
        y = rest;
    }
    const CGPoint previous = _panOffset;
    CGPoint minimum = CGPointMake(_pan.minimumX, _pan.minimumY);
    CGPoint maximum = CGPointMake(_pan.maximumX, _pan.maximumY);
    if (_pan.scroller) {
        const CGFloat scale = _pageScale * _scrollView.zoomScale;
        x *= _pan.unitsX / scale;
        y *= _pan.unitsY / scale;
    } else {
        [self pageOffsetFrom:&minimum to:&maximum];
        minimum = CGPointMake(MIN(minimum.x, previous.x), MIN(minimum.y, previous.y));
        maximum = CGPointMake(MAX(maximum.x, previous.x), MAX(maximum.y, previous.y));
    }
    CGPoint offset = previous;
    if (_pan.horizontal)
        offset.x = MAX(minimum.x, MIN(maximum.x, previous.x + x));
    if (_pan.vertical)
        offset.y = MAX(minimum.y, MIN(maximum.y, previous.y + y));
    if (consumed && _panShiftTime == 0)
        _panShiftTime = CACurrentMediaTime();
    if (CGPointEqualToPoint(offset, previous))
        return consumed;
    if (_panShiftTime == 0)
        _panShiftTime = CACurrentMediaTime();
    if (_pan.scroller) {
        [self moveScrollerTo:offset];
        if (!_panLayered || CACurrentMediaTime() - _panReportTime >= 0.1)
            [self reportScroller];
    } else {
        _panOffset = offset;
        [_scrollView setContentOffset:offset animated:NO];
    }
    return YES;
}

- (void)moveScrollerTo:(CGPoint)offset
{
    _panOffset = offset;
    [CATransaction begin];
    [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];
    _panLayered = _layerTree->setScrollOffset(_pan.scroller, offset.x, offset.y);
    [CATransaction commit];
    if (_panLayered)
        [self updateTiles];
}

- (void)reportScroller
{
    _panReportTime = CACurrentMediaTime();
    _host->setScrollPosition(_panOffset.x, _panOffset.y, _documentId, _pan.scroller);
}

- (void)releasePan
{
    if (!_pan.horizontal)
        _panVelocity.x = 0;
    if (!_pan.vertical)
        _panVelocity.y = 0;
    if (hypotf(_panVelocity.x, _panVelocity.y) <= kPanMinimumFlingVelocity)
        [self finishPan];
}

- (void)panFrame:(CADisplayLink*)link
{
    const CFTimeInterval timestamp = link.timestamp;
    const CFTimeInterval elapsed = _panFrameTime > 0 ? timestamp - _panFrameTime : link.duration;
    _panFrameTime = timestamp;
    _panLongestFrame = MAX(_panLongestFrame, elapsed);
    ++_panFrames;
    if (_panPressed)
        return;
    const float decay = -1 / logf(UIScrollViewDecelerationRateNormal);
    const float remaining = expf(static_cast<float>(-elapsed * 1000) / decay);
    const float distance = decay * (1 - remaining);
    const BOOL moved = [self scrollPanByX:_panVelocity.x * distance y:_panVelocity.y * distance];
    _panVelocity = CGPointMake(_panVelocity.x * remaining, _panVelocity.y * remaining);
    if (!moved || hypotf(_panVelocity.x, _panVelocity.y) < kPanRestVelocity)
        [self finishPan];
}

- (void)finishPan
{
    if (!_panScrolling)
        return;
    [_panLink invalidate];
    _panLink = nil;
    _tileDirection = CGPointZero;
    if (_pan.scroller)
        [self reportScroller];
    [self reportScroll:YES];
    _panScrolling = NO;
    const uint32_t finishedPan = _host->finishPan(_documentId);
    if (_pan.scroller)
        _layerTree->finishScroll(_pan.scroller, finishedPan);
    [self updateTiles];
    mh::platform::trace::event("ui.pan_end", _traceNavigation, "doc=%u nested=%d layered=%d frames=%u duration_ms=%.0f longest_ms=%.1f immediate=%d contested=%d touch_ms=%.0f shift_ms=%.0f", _documentId, _pan.scroller != 0, _pan.scroller && _panLayered, _panFrames,
        (CACurrentMediaTime() - _panStartTime) * 1000, _panLongestFrame * 1000, _panImmediate, _panContested,
        _panShiftTime > 0 ? (_panShiftTime - _panTouchTime) * 1000 : -1.0, _panShiftTime > 0 && _panMoveTime > 0 ? (_panShiftTime - _panMoveTime) * 1000 : -1.0);
}

@end
