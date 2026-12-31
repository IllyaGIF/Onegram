#import "MHNotificationPresenter.h"

#import "MHSystemSupport.h"

#import <QuartzCore/QuartzCore.h>

#include "base/string_view.h"

namespace {

NSString* const kIdentifierKey = @"id";
NSString* const kTabKey = @"tab";
NSString* const kAddressKey = @"address";
NSString* const kLaunchKey = @"launch";
NSString* const kTitleKey = @"title";
NSString* const kBodyKey = @"body";
NSString* const kSiteKey = @"site";
NSString* const kSilentKey = @"silent";
NSString* const kPersistentKey = @"persistent";

constexpr NSTimeInterval kBannerTime = 6;
constexpr NSTimeInterval kBannerSlide = 0.25;
constexpr NSTimeInterval kSystemQuestionDelay = 1;
constexpr NSUInteger kAlertAndSound = 1 << 1 | 1 << 2;
constexpr CGFloat kBannerWidth = 480;
constexpr CGFloat kPadding = 12;
constexpr CGFloat kGap = 3;
constexpr CGFloat kCloseSize = 44;

NSString* launchIdentifier()
{
    static NSString* identifier = [[NSString alloc] initWithFormat:@"%.6f", [[NSDate date] timeIntervalSince1970]];
    return identifier;
}

NSString* textFrom(const mh::Vector<char>& text)
{
    NSString* string = [[[NSString alloc] initWithBytes:text.data() length:text.size() encoding:NSUTF8StringEncoding] autorelease];
    return string ? string : @"";
}

UILabel* bannerLabel(UIFont* font, NSInteger lines, CGFloat brightness)
{
    UILabel* label = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [UIColor colorWithWhite:brightness alpha:1];
    label.font = font;
    label.numberOfLines = lines;
    return label;
}

CGFloat statusBarHeightIn(UIView* view)
{
    UIApplication* application = [UIApplication sharedApplication];
    if (application.statusBarHidden || !view.window)
        return 0;
    const CGRect bar = [view convertRect:[view.window convertRect:application.statusBarFrame fromWindow:nil] fromView:nil];
    return MAX(0, CGRectGetMaxY(bar));
}

}

@interface NSObject (MHUserNotificationSettings)
+ (id)settingsForTypes:(NSUInteger)types categories:(NSSet*)categories;
- (void)registerUserNotificationSettings:(id)settings;
- (id)currentUserNotificationSettings;
- (NSUInteger)types;
@end

@interface MHNotificationBanner : UIControl {
    UILabel* _site;
    UILabel* _title;
    UILabel* _body;
    UIButton* _close;
    NSDictionary* _content;
}

@property (nonatomic, readonly) NSDictionary* content;
@property (nonatomic, readonly) UIButton* closeButton;

- (id)initWithContent:(NSDictionary*)content light:(BOOL)light;
- (CGFloat)heightForWidth:(CGFloat)width;

@end

@implementation MHNotificationBanner

@synthesize content = _content;
@synthesize closeButton = _close;

- (id)initWithContent:(NSDictionary*)content light:(BOOL)light
{
    self = [super initWithFrame:CGRectZero];
    if (!self)
        return nil;
    _content = [content retain];
    self.backgroundColor = [UIColor colorWithWhite:light ? 0.97f : 0.13f alpha:0.97f];
    roundCorners(self.layer, 10);
    _site = bannerLabel([UIFont systemFontOfSize:12], 1, light ? 0.4f : 0.65f);
    _title = bannerLabel([UIFont boldSystemFontOfSize:15], 2, light ? 0 : 1);
    _body = bannerLabel([UIFont systemFontOfSize:14], 4, light ? 0.15f : 0.9f);
    _site.text = [content objectForKey:kSiteKey];
    _title.text = [content objectForKey:kTitleKey];
    _body.text = [content objectForKey:kBodyKey];
    _close = [UIButton buttonWithType:UIButtonTypeCustom];
    [_close setTitle:@"×" forState:UIControlStateNormal];
    [_close setTitleColor:[UIColor colorWithWhite:light ? 0.4f : 0.65f alpha:1] forState:UIControlStateNormal];
    _close.titleLabel.font = [UIFont systemFontOfSize:24];
    _close.accessibilityLabel = NSLocalizedString(@"Close", nil);
    for (UIView* view in [NSArray arrayWithObjects:_site, _title, _body, _close, nil])
        [self addSubview:view];
    self.isAccessibilityElement = NO;
    return self;
}

- (void)dealloc
{
    [_content release];
    [super dealloc];
}

- (CGFloat)placeLabelsForWidth:(CGFloat)width moving:(BOOL)moving
{
    const CGFloat space = width - kPadding - kCloseSize;
    CGFloat top = kPadding;
    for (UILabel* label in [NSArray arrayWithObjects:_site, _title, _body, nil]) {
        if (![label.text length])
            continue;
        const CGFloat height = [label sizeThatFits:CGSizeMake(space, 0)].height;
        if (moving)
            label.frame = CGRectMake(kPadding, top, space, height);
        top += height + kGap;
    }
    return top - kGap + kPadding;
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    return MAX(kCloseSize, ceilf(static_cast<float>([self placeLabelsForWidth:width moving:NO])));
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    const CGFloat width = self.bounds.size.width;
    [self placeLabelsForWidth:width moving:YES];
    _close.frame = CGRectMake(width - kCloseSize, 0, kCloseSize, kCloseSize);
}

@end

@interface MHNotificationPresenter ()
- (void)report:(mh::device::NotificationEvent)event identifier:(NSNumber*)identifier;
- (void)showNotification:(const mh::device::NotificationContent&)notification;
- (void)closeNotification:(NSNumber*)identifier;
- (void)scheduleNotification:(NSDictionary*)content;
- (void)showNextBanner;
- (void)hideBanner;
- (void)settleDecisions;
@end

@implementation MHNotificationPresenter

@synthesize light = _light;

- (id)initWithHost:(mh::app::EngineHost*)host delegate:(id<MHNotificationPresenterDelegate>)delegate
{
    self = [super init];
    if (!self)
        return nil;
    _host = host;
    _delegate = delegate;
    _waiting = [[NSMutableArray alloc] init];
    _scheduled = [[NSMutableDictionary alloc] init];
    _decisions = [[NSMutableArray alloc] init];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settleDecisions) name:UIApplicationDidBecomeActiveNotification object:nil];
    return self;
}

- (void)dealloc
{
    [self invalidate];
    [_waiting release];
    [_scheduled release];
    [_decisions release];
    [super dealloc];
}

- (void)invalidate
{
    _host = nullptr;
    _delegate = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [_waiting removeAllObjects];
    [_decisions removeAllObjects];
    [_banner removeFromSuperview];
    [_banner release];
    _banner = nil;
}

- (void)report:(mh::device::NotificationEvent)event identifier:(NSNumber*)identifier
{
    if (!_host)
        return;
    mh::device::Report report;
    report.type = mh::device::Report::Type::Notification;
    report.id = [identifier unsignedIntValue];
    report.event = event;
    _host->reportDevice(mh::move(report));
}

- (void)applyRequest:(mh::device::Request&)request
{
    if (request.type == mh::device::Request::Type::ShowNotification)
        [self showNotification:request.notification];
    else if (request.type == mh::device::Request::Type::CloseNotification)
        [self closeNotification:[NSNumber numberWithUnsignedInt:request.id]];
}

- (void)showNotification:(const mh::device::NotificationContent&)notification
{
    NSString* site = [[NSURL URLWithString:textFrom(notification.origin)] host];
    NSDictionary* content = [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithUnsignedInt:notification.id], kIdentifierKey,
        [NSNumber numberWithUnsignedInt:notification.tab], kTabKey, textFrom(notification.address), kAddressKey, launchIdentifier(), kLaunchKey,
        textFrom(notification.title), kTitleKey, textFrom(notification.body), kBodyKey, [site length] ? site : @"", kSiteKey,
        [NSNumber numberWithBool:notification.silent], kSilentKey, [NSNumber numberWithBool:notification.persistent], kPersistentKey, nil];
    if ([UIApplication sharedApplication].applicationState == UIApplicationStateBackground) {
        [self scheduleNotification:content];
        return;
    }
    [_waiting addObject:content];
    [self showNextBanner];
}

- (void)scheduleNotification:(NSDictionary*)content
{
    NSNumber* identifier = [content objectForKey:kIdentifierKey];
    UIApplication* application = [UIApplication sharedApplication];
    if ([application respondsToSelector:@selector(currentUserNotificationSettings)] && ![[application currentUserNotificationSettings] types]) {
        [self report:mh::device::NotificationEvent::Failed identifier:identifier];
        return;
    }
    NSMutableArray* lines = [NSMutableArray array];
    for (NSString* key in [NSArray arrayWithObjects:kSiteKey, kTitleKey, kBodyKey, nil]) {
        NSString* line = [content objectForKey:key];
        if ([line length])
            [lines addObject:line];
    }
    UILocalNotification* notification = [[[UILocalNotification alloc] init] autorelease];
    notification.alertBody = [[lines componentsJoinedByString:@"\n"] stringByReplacingOccurrencesOfString:@"%" withString:@"%%"];
    notification.userInfo = content;
    if (![[content objectForKey:kSilentKey] boolValue])
        notification.soundName = UILocalNotificationDefaultSoundName;
    [_scheduled setObject:notification forKey:identifier];
    [application presentLocalNotificationNow:notification];
    [self report:mh::device::NotificationEvent::Shown identifier:identifier];
}

- (void)closeNotification:(NSNumber*)identifier
{
    if (UILocalNotification* notification = [_scheduled objectForKey:identifier]) {
        [[UIApplication sharedApplication] cancelLocalNotification:notification];
        [_scheduled removeObjectForKey:identifier];
    }
    for (NSUInteger index = 0; index < [_waiting count]; ++index) {
        if ([[[_waiting objectAtIndex:index] objectForKey:kIdentifierKey] isEqual:identifier]) {
            [_waiting removeObjectAtIndex:index];
            break;
        }
    }
    [self report:mh::device::NotificationEvent::Closed identifier:identifier];
    if ([[_banner.content objectForKey:kIdentifierKey] isEqual:identifier])
        [self hideBanner];
}

- (void)showNextBanner
{
    UIView* container = [_delegate viewForNotificationPresenter:self];
    if (_banner || ![_waiting count] || !container)
        return;
    NSDictionary* content = [_waiting objectAtIndex:0];
    _banner = [[MHNotificationBanner alloc] initWithContent:content light:_light];
    [_waiting removeObjectAtIndex:0];
    [_banner addTarget:self action:@selector(openBanner) forControlEvents:UIControlEventTouchUpInside];
    [_banner.closeButton addTarget:self action:@selector(closeBanner) forControlEvents:UIControlEventTouchUpInside];
    [container addSubview:_banner];
    [self layoutBanner];
    const CGRect place = _banner.frame;
    _banner.frame = CGRectOffset(place, 0, -CGRectGetMaxY(place));
    MHNotificationBanner* banner = _banner;
    [UIView animateWithDuration:kBannerSlide delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ banner.frame = place; } completion:nil];
    if (![[content objectForKey:kPersistentKey] boolValue])
        [self performSelector:@selector(closeBanner) withObject:nil afterDelay:kBannerTime];
    [self report:mh::device::NotificationEvent::Shown identifier:[content objectForKey:kIdentifierKey]];
}

- (void)layoutBanner
{
    UIView* container = _banner.superview;
    if (!container)
        return;
    const CGFloat full = container.bounds.size.width;
    const CGFloat width = MIN(kBannerWidth, full - 2 * kPadding);
    _banner.frame = CGRectMake(floorf(static_cast<float>(full - width) / 2), statusBarHeightIn(container) + kPadding / 2, width, [_banner heightForWidth:width]);
}

- (void)hideBanner
{
    MHNotificationBanner* banner = [_banner autorelease];
    _banner = nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(closeBanner) object:nil];
    banner.userInteractionEnabled = NO;
    [UIView animateWithDuration:kBannerSlide animations:^{ banner.alpha = 0; } completion:^(BOOL) { [banner removeFromSuperview]; }];
    [self showNextBanner];
}

- (void)closeBanner
{
    if (_banner)
        [self closeNotification:[_banner.content objectForKey:kIdentifierKey]];
}

- (void)openBanner
{
    NSDictionary* content = [[_banner.content retain] autorelease];
    if (!content)
        return;
    [_delegate notificationPresenter:self didOpenTab:[[content objectForKey:kTabKey] unsignedIntValue] address:[content objectForKey:kAddressKey]];
    [self report:mh::device::NotificationEvent::Clicked identifier:[content objectForKey:kIdentifierKey]];
    [self closeBanner];
}

- (BOOL)openLocalNotification:(UILocalNotification*)notification
{
    NSDictionary* content = notification.userInfo;
    NSNumber* identifier = [content objectForKey:kIdentifierKey];
    if (!identifier)
        return NO;
    const BOOL current = [[content objectForKey:kLaunchKey] isEqual:launchIdentifier()];
    [_delegate notificationPresenter:self didOpenTab:current ? [[content objectForKey:kTabKey] unsignedIntValue] : 0 address:[content objectForKey:kAddressKey]];
    if (current) {
        [self report:mh::device::NotificationEvent::Clicked identifier:identifier];
        [self closeNotification:identifier];
    } else {
        [[UIApplication sharedApplication] cancelLocalNotification:notification];
    }
    return YES;
}

- (void)authorizeWithCompletion:(void (^)(void))completion
{
    UIApplication* application = [UIApplication sharedApplication];
    if (![application respondsToSelector:@selector(registerUserNotificationSettings:)] || [[application currentUserNotificationSettings] types]) {
        completion();
        return;
    }
    [_decisions addObject:[[completion copy] autorelease]];
    [application registerUserNotificationSettings:[NSClassFromString(@"UIUserNotificationSettings") settingsForTypes:kAlertAndSound categories:nil]];
    [self performSelector:@selector(settleUnasked) withObject:nil afterDelay:kSystemQuestionDelay];
}

- (void)settleUnasked
{
    if ([UIApplication sharedApplication].applicationState == UIApplicationStateActive)
        [self settleDecisions];
}

- (void)settleDecisions
{
    NSArray* decisions = [[_decisions copy] autorelease];
    [_decisions removeAllObjects];
    for (void (^decision)(void) in decisions)
        decision();
}

@end
