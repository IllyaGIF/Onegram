#import "TGApplication.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"

#import "../submodules/LegacyComponents/SafariServices/SafariServices.h"
#import "../submodules/LegacyComponents/Contacts/Contacts.h"
#import "../submodules/LegacyComponents/WatchConnectivity/WatchConnectivity.h"
#import "TGWebAppController.h"
#import "TGHashtagOverviewController.h"
#import "TGRootController.h"
#import "TGCrashReportCenter.h"
#import "TGPluginHost.h"
#import "TGOnegramBrowser.h"
#import <dlfcn.h>

#import <QuartzCore/QuartzCore.h>
#import "../OnegramPlatform/OGPlatformDispatch.h"

enum
{
    TGApplicationLoopPhaseOther = 0,
    TGApplicationLoopPhaseTimers = 1,
    TGApplicationLoopPhaseSources = 2,
    TGApplicationLoopPhaseCommit = 3,
    TGApplicationLoopPhaseCount = 4
};

typedef struct
{
    bool hasMinimumOffset;
    double minimumOffset;
    double windowStart;
    unsigned int events;
    unsigned int moves;
    unsigned int late;
    double ageTotal;
    double ageMaximum;
    double handleTotal;
    double handleMaximum;
    double loopBusy;
    double loopMaximum;
    unsigned int loops;
    unsigned int slowLoops;
    unsigned int slowReports;
    double phases[TGApplicationLoopPhaseCount];
} TGApplicationInputStatistics;

typedef struct
{
    double start;
    double phaseStart;
    int phase;
    double phases[TGApplicationLoopPhaseCount];
    double events;
    unsigned int eventCount;
} TGApplicationLoopIteration;

static TGApplicationInputStatistics TGApplicationInput = {};
static TGApplicationLoopIteration TGApplicationLoop = {};
static double TGApplicationLastTouch = 0.0;
static CFRunLoopObserverRef TGApplicationLoopPhaseObserver = NULL;
static CFRunLoopObserverRef TGApplicationLoopCommitObserver = NULL;

static void TGApplicationCloseLoopPhase(double now, int nextPhase)
{
    if (TGApplicationLoop.start <= 0.0)
        return;
    TGApplicationLoop.phases[TGApplicationLoop.phase] += now - TGApplicationLoop.phaseStart;
    TGApplicationLoop.phaseStart = now;
    TGApplicationLoop.phase = nextPhase;
}

static void TGApplicationFinishLoopIteration(double now)
{
    if (TGApplicationLoop.start <= 0.0)
        return;
    TGApplicationCloseLoopPhase(now, TGApplicationLoopPhaseOther);
    double busy = now - TGApplicationLoop.start;
    TGApplicationLoop.start = 0.0;
    if (TGApplicationInput.events == 0)
        return;
    TGApplicationInput.loopBusy += busy;
    TGApplicationInput.loopMaximum = MAX(TGApplicationInput.loopMaximum, busy);
    TGApplicationInput.loops++;
    for (int phase = 0; phase < TGApplicationLoopPhaseCount; phase++)
        TGApplicationInput.phases[phase] += TGApplicationLoop.phases[phase];
    if (busy < 0.1)
        return;
    TGApplicationInput.slowLoops++;
    if (now - TGApplicationLastTouch > 1.0 || TGApplicationInput.slowReports >= 20)
        return;
    TGApplicationInput.slowReports++;
    OGPlatformDiagnosticLog(@"LOOPSLOW busy_ms=%.0f timers_ms=%.0f sources_ms=%.0f events_ms=%.0f events=%u commit_ms=%.0f other_ms=%.0f", busy * 1000.0, TGApplicationLoop.phases[TGApplicationLoopPhaseTimers] * 1000.0, TGApplicationLoop.phases[TGApplicationLoopPhaseSources] * 1000.0, TGApplicationLoop.events * 1000.0, TGApplicationLoop.eventCount, TGApplicationLoop.phases[TGApplicationLoopPhaseCommit] * 1000.0, TGApplicationLoop.phases[TGApplicationLoopPhaseOther] * 1000.0);
}

static void TGApplicationLoopPhaseActivity(__unused CFRunLoopObserverRef observer, CFRunLoopActivity activity, __unused void *info)
{
    double now = CACurrentMediaTime();
    switch (activity)
    {
        case kCFRunLoopAfterWaiting:
            memset(&TGApplicationLoop, 0, sizeof(TGApplicationLoop));
            TGApplicationLoop.start = now;
            TGApplicationLoop.phaseStart = now;
            TGApplicationLoop.phase = TGApplicationLoopPhaseOther;
            break;
        case kCFRunLoopBeforeTimers:
            TGApplicationCloseLoopPhase(now, TGApplicationLoopPhaseTimers);
            break;
        case kCFRunLoopBeforeSources:
            TGApplicationCloseLoopPhase(now, TGApplicationLoopPhaseSources);
            break;
        case kCFRunLoopBeforeWaiting:
            TGApplicationCloseLoopPhase(now, TGApplicationLoopPhaseCommit);
            break;
        default:
            break;
    }
}

static void TGApplicationLoopCommitActivity(__unused CFRunLoopObserverRef observer, __unused CFRunLoopActivity activity, __unused void *info)
{
    TGApplicationFinishLoopIteration(CACurrentMediaTime());
}

static void TGApplicationInstallLoopObservers(void)
{
    if (TGApplicationLoopPhaseObserver != NULL)
        return;
    TGApplicationLoopPhaseObserver = CFRunLoopObserverCreate(kCFAllocatorDefault, kCFRunLoopAfterWaiting | kCFRunLoopBeforeTimers | kCFRunLoopBeforeSources | kCFRunLoopBeforeWaiting, true, 1999999, TGApplicationLoopPhaseActivity, NULL);
    TGApplicationLoopCommitObserver = CFRunLoopObserverCreate(kCFAllocatorDefault, kCFRunLoopBeforeWaiting | kCFRunLoopExit, true, 2000001, TGApplicationLoopCommitActivity, NULL);
    if (TGApplicationLoopPhaseObserver != NULL)
        CFRunLoopAddObserver(CFRunLoopGetMain(), TGApplicationLoopPhaseObserver, kCFRunLoopCommonModes);
    if (TGApplicationLoopCommitObserver != NULL)
        CFRunLoopAddObserver(CFRunLoopGetMain(), TGApplicationLoopCommitObserver, kCFRunLoopCommonModes);
}

static void TGApplicationRecordInput(double arrival, double offset, double handled, bool moved)
{
    TGApplicationInputStatistics *statistics = &TGApplicationInput;
    TGApplicationInstallLoopObservers();
    TGApplicationLastTouch = arrival;
    TGApplicationLoop.events += handled;
    TGApplicationLoop.eventCount++;
    if (!statistics->hasMinimumOffset || offset < statistics->minimumOffset)
    {
        statistics->minimumOffset = offset;
        statistics->hasMinimumOffset = true;
    }
    double age = MAX(0.0, offset - statistics->minimumOffset);
    if (statistics->events == 0)
        statistics->windowStart = arrival;
    statistics->events++;
    if (moved)
        statistics->moves++;
    if (age >= 0.05)
        statistics->late++;
    statistics->ageTotal += age;
    statistics->ageMaximum = MAX(statistics->ageMaximum, age);
    statistics->handleTotal += handled;
    statistics->handleMaximum = MAX(statistics->handleMaximum, handled);
    double window = arrival - statistics->windowStart;
    if (window < 5.0)
        return;
    OGPlatformDiagnosticLog(@"INPUT window_ms=%.0f events=%u moves=%u late=%u age_avg_ms=%.1f age_max_ms=%.1f handle_avg_ms=%.1f handle_max_ms=%.1f handle_total_ms=%.0f loops=%u slow=%u loop_busy_ms=%.0f loop_max_ms=%.0f timers_ms=%.0f sources_ms=%.0f commit_ms=%.0f other_ms=%.0f", window * 1000.0, statistics->events, statistics->moves, statistics->late, statistics->ageTotal * 1000.0 / statistics->events, statistics->ageMaximum * 1000.0, statistics->handleTotal * 1000.0 / statistics->events, statistics->handleMaximum * 1000.0, statistics->handleTotal * 1000.0, statistics->loops, statistics->slowLoops, statistics->loopBusy * 1000.0, statistics->loopMaximum * 1000.0, statistics->phases[TGApplicationLoopPhaseTimers] * 1000.0, statistics->phases[TGApplicationLoopPhaseSources] * 1000.0, statistics->phases[TGApplicationLoopPhaseCommit] * 1000.0, statistics->phases[TGApplicationLoopPhaseOther] * 1000.0);
    double minimumOffset = statistics->minimumOffset;
    memset(statistics, 0, sizeof(*statistics));
    statistics->hasMinimumOffset = true;
    statistics->minimumOffset = minimumOffset;
}

void TGAssert(bool value)
{
    if (!value)
        NSLog(@"TGAssert failed");
}

static Class OGCompatResolveSystemClass(NSString *name, Class stubClass)
{
    Class resolved = NSClassFromString(name);
    if (resolved == Nil)
    {
        NSString *frameworkPath = nil;
        if ([name hasPrefix:@"PH"])
            frameworkPath = @"/System/Library/Frameworks/Photos.framework/Photos";
        else if ([name hasPrefix:@"CN"])
            frameworkPath = @"/System/Library/Frameworks/Contacts.framework/Contacts";
        else if ([name isEqualToString:@"WCSession"])
            frameworkPath = @"/System/Library/Frameworks/WatchConnectivity.framework/WatchConnectivity";
        if (frameworkPath != nil)
            dlopen([frameworkPath fileSystemRepresentation], RTLD_LAZY | RTLD_LOCAL);

        resolved = NSClassFromString(name);
    }
    return (resolved == Nil || resolved == stubClass) ? Nil : resolved;
}

static IMP OGCompatSystemFactory(NSString *name, Class stubClass, SEL selector, Class *systemClassOut)
{
    Class resolved = OGCompatResolveSystemClass(name, stubClass);
    if (resolved == Nil || ![resolved respondsToSelector:selector])
        return NULL;
    *systemClassOut = resolved;
    return [resolved methodForSelector:selector];
}

#define OG_COMPAT_SYSTEM_CLASS_FORWARDING(systemName) \
+ (Class)class \
{ \
    Class resolved = OGCompatResolveSystemClass(@systemName, self); \
    return resolved != Nil ? resolved : self; \
} \
+ (id)allocWithZone:(NSZone *)zone \
{ \
    Class resolved = OGCompatResolveSystemClass(@systemName, self); \
    return resolved != Nil ? [resolved allocWithZone:zone] : [super allocWithZone:zone]; \
} \
+ (id)forwardingTargetForSelector:(SEL)selector \
{ \
    Class resolved = OGCompatResolveSystemClass(@systemName, self); \
    return (resolved != Nil && [resolved respondsToSelector:selector]) ? resolved : nil; \
}

#define OG_COMPAT_FORWARDED_STUB(ClassName) \
@implementation ClassName \
OG_COMPAT_SYSTEM_CLASS_FORWARDING(#ClassName) \
@end

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 80000
OG_COMPAT_FORWARDED_STUB(PHAsset)
OG_COMPAT_FORWARDED_STUB(PHAssetChangeRequest)
OG_COMPAT_FORWARDED_STUB(PHAssetCollection)
OG_COMPAT_FORWARDED_STUB(PHCachingImageManager)
OG_COMPAT_FORWARDED_STUB(PHFetchOptions)
OG_COMPAT_FORWARDED_STUB(PHImageManager)
OG_COMPAT_FORWARDED_STUB(PHImageRequestOptions)
OG_COMPAT_FORWARDED_STUB(PHObject)
OG_COMPAT_FORWARDED_STUB(PHPhotoLibrary)
OG_COMPAT_FORWARDED_STUB(PHVideoRequestOptions)
OG_COMPAT_FORWARDED_STUB(UIAlertController)
OG_COMPAT_FORWARDED_STUB(UIDocumentPickerViewController)
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 90000
OG_COMPAT_FORWARDED_STUB(CNContactFormatter)
OG_COMPAT_FORWARDED_STUB(CNContactVCardSerialization)
OG_COMPAT_FORWARDED_STUB(CNLabeledValue)
OG_COMPAT_FORWARDED_STUB(CNMutableContact)
OG_COMPAT_FORWARDED_STUB(CNPhoneNumber)
OG_COMPAT_FORWARDED_STUB(PHAssetResource)
OG_COMPAT_FORWARDED_STUB(PHAssetResourceManager)
OG_COMPAT_FORWARDED_STUB(PHLivePhotoRequestOptions)
OG_COMPAT_FORWARDED_STUB(WCSession)
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
@implementation NSURLSessionConfiguration
OG_COMPAT_SYSTEM_CLASS_FORWARDING("NSURLSessionConfiguration")
+ (instancetype)defaultSessionConfiguration
{
    Class systemClass = Nil;
    IMP factory = OGCompatSystemFactory(@"NSURLSessionConfiguration", self, @selector(defaultSessionConfiguration), &systemClass);
    if (factory != NULL)
        return ((id (*)(id, SEL))factory)(systemClass, @selector(defaultSessionConfiguration));
    return [[self alloc] init];
}
@end
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
@implementation NSURLSession
OG_COMPAT_SYSTEM_CLASS_FORWARDING("NSURLSession")
+ (instancetype)sessionWithConfiguration:(NSURLSessionConfiguration *)configuration
{
    Class systemClass = Nil;
    IMP factory = OGCompatSystemFactory(@"NSURLSession", self, @selector(sessionWithConfiguration:), &systemClass);
    if (factory != NULL)
        return ((id (*)(id, SEL, id))factory)(systemClass, @selector(sessionWithConfiguration:), configuration);
    return [[self alloc] init];
}
+ (instancetype)sessionWithConfiguration:(NSURLSessionConfiguration *)configuration delegate:(id)delegate delegateQueue:(NSOperationQueue *)queue
{
    Class systemClass = Nil;
    IMP factory = OGCompatSystemFactory(@"NSURLSession", self, @selector(sessionWithConfiguration:delegate:delegateQueue:), &systemClass);
    if (factory != NULL)
        return ((id (*)(id, SEL, id, id, id))factory)(systemClass, @selector(sessionWithConfiguration:delegate:delegateQueue:), configuration, delegate, queue);
    return [[self alloc] init];
}
- (NSURLSessionDataTask *)dataTaskWithURL:(NSURL *)url
{
    return nil;
}
- (NSURLSessionDataTask *)dataTaskWithRequest:(NSURLRequest *)request
{
    return nil;
}
- (void)invalidateAndCancel {}
@end

OG_COMPAT_FORWARDED_STUB(NSURLSessionDataTask)

@implementation NSURLSessionTask
OG_COMPAT_SYSTEM_CLASS_FORWARDING("NSURLSessionTask")
- (void)cancel {}
- (void)resume {}
@end
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 100000
@implementation UIImpactFeedbackGenerator
OG_COMPAT_SYSTEM_CLASS_FORWARDING("UIImpactFeedbackGenerator")
- (instancetype)initWithStyle:(NSInteger)style
{
    return [super init];
}
- (void)prepare {}
- (void)impactOccurred {}
@end
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
@implementation UIKeyCommand
OG_COMPAT_SYSTEM_CLASS_FORWARDING("UIKeyCommand")
+ (instancetype)keyCommandWithInput:(NSString *)input modifierFlags:(NSUInteger)modifierFlags action:(SEL)action
{
    Class systemClass = Nil;
    IMP factory = iosMajorVersion() >= 7 ? OGCompatSystemFactory(@"UIKeyCommand", self, @selector(keyCommandWithInput:modifierFlags:action:), &systemClass) : NULL;
    if (factory != NULL)
    {
        typedef id (*TGKeyCommandFactory)(id receiver, SEL name, NSString *input, NSUInteger modifiers, SEL handler);
        TGKeyCommandFactory createKeyCommand = (TGKeyCommandFactory)factory;
        return createKeyCommand(systemClass, _cmd, input, modifierFlags, action);
    }

    return [[self alloc] init];
}
@end
#endif

static NSCharacterSet *OGCompatIdentifierInvalidCharacters(void)
{
    static NSCharacterSet *invalid = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        invalid = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"] invertedSet];
    });
    return invalid;
}

static NSString *OGCompatUnescapedRepeatedly(NSString *text)
{
    NSString *current = text;
    for (NSUInteger pass = 0; pass < 3 && current.length != 0; pass++)
    {
        NSString *next = [current stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
        if (next.length == 0 || [next isEqualToString:current])
            break;
        current = next;
    }
    return current;
}

static NSArray *TGApplicationNonEmptyPathComponents(NSURL *url)
{
    NSArray *segments = [url.path componentsSeparatedByString:@"/"];
    NSPredicate *notEmpty = [NSPredicate predicateWithFormat:@"length > 0"];
    return [segments filteredArrayUsingPredicate:notEmpty] ?: [NSArray array];
}

static NSDictionary *TGLinkArguments(NSURL *url)
{
    NSMutableDictionary *arguments = [[NSMutableDictionary alloc] init];
    NSString *query = [url.query stringByReplacingOccurrencesOfString:@"+" withString:@" "];
    for (NSString *assignment in [query componentsSeparatedByString:@"&"])
    {
        NSMutableArray *sides = [[assignment componentsSeparatedByString:@"="] mutableCopy];
        NSString *name = [OGCompatUnescapedRepeatedly(sides[0]) lowercaseString];
        [sides removeObjectAtIndex:0];
        if (arguments[name] == nil)
            arguments[name] = OGCompatUnescapedRepeatedly([sides componentsJoinedByString:@"="]);
    }
    return arguments;
}

static bool TGLinkBelongsToDomain(NSURL *url, NSString *domain)
{
    NSString *host = [@"." stringByAppendingString:[url.host lowercaseString] ?: @""];
    return [host hasSuffix:[@"." stringByAppendingString:domain]];
}

static NSString *TGYouTubeIdentifierAtStart(NSString *text)
{
    NSString *decoded = OGCompatUnescapedRepeatedly(text) ?: @"";
    NSString *identifier = [[decoded componentsSeparatedByCharactersInSet:OGCompatIdentifierInvalidCharacters()] objectAtIndex:0];
    return identifier.length == 11 ? identifier : nil;
}

NSString *TGYouTubeVideoIdentifier(NSURL *url)
{
    NSURL *siteRoot = [NSURL URLWithString:@"https://www.youtube.com/"];
    for (NSInteger redirectsLeft = 3; redirectsLeft >= 0 && url != nil; redirectsLeft--)
    {
        NSArray *segments = TGApplicationNonEmptyPathComponents(url);
        if (TGLinkBelongsToDomain(url, @"youtu.be"))
            return segments.count == 0 ? nil : TGYouTubeIdentifierAtStart(segments[0]);
        if (!TGLinkBelongsToDomain(url, @"youtube.com") && !TGLinkBelongsToDomain(url, @"youtube-nocookie.com"))
            return nil;

        NSDictionary *arguments = TGLinkArguments(url);
        NSString *page = segments.count == 1 ? [segments[0] lowercaseString] : nil;
        if ([page isEqualToString:@"redirect"] || [page isEqualToString:@"attribution_link"])
        {
            NSString *target = arguments[@"u"] ?: arguments[@"url"] ?: arguments[@"q"];
            bool isSiteRelative = [target hasPrefix:@"/"];
            bool hasScheme = [target rangeOfString:@"://"].location != NSNotFound;
            if (target.length != 0 && !isSiteRelative && !hasScheme)
                target = [@"https://" stringByAppendingString:target];
            url = target.length == 0 ? nil : [[NSURL URLWithString:target relativeToURL:siteRoot] absoluteURL];
            continue;
        }

        NSString *candidate = arguments[@"v"];
        NSString *section = nil;
        for (NSString *segment in segments)
        {
            if (candidate.length != 0)
                break;
            if (section != nil && [@[@"v", @"embed", @"live", @"shorts"] containsObject:section])
                candidate = segment;
            section = [segment lowercaseString];
        }
        return TGYouTubeIdentifierAtStart(candidate);
    }
    return nil;
}

NSURL *TGYouTubeApplicationURL(NSString *videoId)
{
    if (videoId.length == 0)
        return nil;
    for (NSString *scheme in @[@"troubadour", @"youtube", @"vnd.youtube"])
    {
        NSURL *applicationURL = [NSURL URLWithString:[NSString stringWithFormat:@"%@://watch?v=%@", scheme, videoId]];
        if ([[UIApplication sharedApplication] canOpenURL:applicationURL])
            return applicationURL;
    }
    return nil;
}

@interface TGApplication ()
{
}

@end

@implementation TGApplication

- (id)init
{
    self = [super init];
    if (self != nil)
    {
    }
    return self;
}

- (void)sendEvent:(UIEvent *)event
{
    void (^touchTracker)(UITouch *) = _touchTracker;
    if (touchTracker != nil && event.type == UIEventTypeTouches)
    {
        UITouch *touch = [[event allTouches] anyObject];
        if (touch != nil)
            touchTracker(touch);
    }
    if (event.type == UIEventTypeTouches)
        [TGCrashReportCenter recordTouchesInEvent:event];
    if (!OGDiagnosticsEnabled() || event.type != UIEventTypeTouches)
    {
        [super sendEvent:event];
        return;
    }
    double arrival = CACurrentMediaTime();
    double offset = arrival - event.timestamp;
    bool moved = false;
    bool transition = false;
    for (UITouch *touch in [event allTouches])
    {
        UITouchPhase phase = touch.phase;
        if (phase == UITouchPhaseMoved)
            moved = true;
        else if (phase != UITouchPhaseStationary)
            transition = true;
    }
    [super sendEvent:event];
    TGApplicationRecordInput(arrival, offset, CACurrentMediaTime() - arrival, moved && !transition);
}

- (BOOL)sendAction:(SEL)action to:(id)target from:(id)sender forEvent:(UIEvent *)event
{
    if (event != nil)
        [TGCrashReportCenter recordAction:action target:target sender:sender];
    return [super sendAction:action to:target from:sender forEvent:event];
}

- (NSMutableDictionary *)gameShareDict {
    if (_gameShareDict == nil) {
        _gameShareDict = [[NSMutableDictionary alloc] init];
    }
    return _gameShareDict;
}

- (NSString *)addThemeSlugFromURL:(NSURL *)url
{
    NSString *scheme = [url.scheme lowercaseString];
    NSString *host = [url.host lowercaseString];
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"])
        return nil;
    if (![host isEqualToString:@"t.me"] && ![host isEqualToString:@"telegram.me"] && ![host isEqualToString:@"telegram.dog"])
        return nil;
    NSArray *components = TGApplicationNonEmptyPathComponents(url);
    if (components.count < 2 || ![[components[0] lowercaseString] isEqualToString:@"addtheme"])
        return nil;
    NSString *slug = components[1];
    return [slug rangeOfCharacterFromSet:OGCompatIdentifierInvalidCharacters()].location == NSNotFound ? slug : nil;
}

- (NSArray *)telegramLinkPathComponentsFromURL:(NSURL *)url
{
    NSString *scheme = [url.scheme lowercaseString];
    NSString *host = [url.host lowercaseString];
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"])
        return nil;
    if (![host isEqualToString:@"t.me"] && ![host isEqualToString:@"telegram.me"] && ![host isEqualToString:@"telegram.dog"])
        return nil;
    return TGApplicationNonEmptyPathComponents(url);
}

static bool OGCompatLinkStringIsNumeric(NSString *string)
{
    static NSCharacterSet *nonDigits = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        nonDigits = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    });
    return string.length != 0 && [string rangeOfCharacterFromSet:nonDigits].location == NSNotFound;
}

static NSSet *TGApplicationReservedLinkKinds(void)
{
    static NSSet *kinds = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        kinds = [[NSSet alloc] initWithObjects:@"a", @"addemoji", @"addlist", @"addstickers", @"addstyle", @"addtheme", @"auction", @"bg", @"boost", @"c", @"call", @"confirmphone", @"contact", @"giftcode", @"invoice", @"iv", @"joinchat", @"login", @"m", @"newbot", @"nft", @"proxy", @"s", @"setlanguage", @"share", @"socks", nil];
    });
    return kinds;
}

- (NSString *)miniAppURLForTelegramLink:(NSURL *)url components:(NSArray *)components
{
    NSString *domain = components[0];
    if (components.count > 2 || [domain rangeOfCharacterFromSet:OGCompatIdentifierInvalidCharacters()].location != NSNotFound || [TGApplicationReservedLinkKinds() containsObject:[domain lowercaseString]])
        return nil;
    NSString *appName = components.count == 2 ? components[1] : nil;
    if (appName != nil && (OGCompatLinkStringIsNumeric(appName) || [appName rangeOfCharacterFromSet:OGCompatIdentifierInvalidCharacters()].location != NSNotFound))
        return nil;
    NSString *startParameter = nil;
    for (NSString *argument in [url.query componentsSeparatedByString:@"&"])
    {
        if ([argument isEqualToString:@"startapp"])
            startParameter = @"";
        else if ([argument hasPrefix:@"startapp="])
            startParameter = [[argument substringFromIndex:9] stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    }
    if (appName == nil && startParameter == nil)
        return nil;
    NSMutableString *internalURL = [[NSMutableString alloc] initWithFormat:@"tg://resolve?domain=%@", domain];
    if (appName != nil)
        [internalURL appendFormat:@"&appname=%@", appName];
    [internalURL appendFormat:@"&startapp=%@", [TGStringUtils stringByEscapingForURL:startParameter ?: @""]];
    return internalURL;
}

- (NSString *)settingsURLForTelegramLink:(NSURL *)url components:(NSArray *)components
{
    NSString *kind = [components[0] lowercaseString];
    if (components.count != 1 || (![kind isEqualToString:@"onegramsettings"] && ![kind isEqualToString:@"exterasettings"]))
        return nil;
    return url.query.length == 0 ? @"tg://settings/onegram" : [@"tg://settings/onegram?" stringByAppendingString:url.query];
}

- (NSString *)internalURLForTelegramLink:(NSURL *)url
{
    NSArray *components = [self telegramLinkPathComponentsFromURL:url];
    if (components.count == 0)
        return nil;
    NSString *settingsURL = [self settingsURLForTelegramLink:url components:components];
    if (settingsURL != nil)
        return settingsURL;
    NSString *miniAppURL = [self miniAppURLForTelegramLink:url components:components];
    if (miniAppURL != nil)
        return miniAppURL;
    NSString *first = components[0];
    if (first.length > 1 && [first hasPrefix:@"+"])
    {
        NSString *value = [first substringFromIndex:1];
        if (OGCompatLinkStringIsNumeric(value))
            return [[NSString alloc] initWithFormat:@"tg://resolve?phone=%@", value];
        if ([value rangeOfCharacterFromSet:OGCompatIdentifierInvalidCharacters()].location == NSNotFound)
            return [[NSString alloc] initWithFormat:@"tg://join?invite=%@", value];
        return nil;
    }
    NSString *kind = [first lowercaseString];
    if ((first.length > 1 && [first hasPrefix:@"$"] && components.count == 1) || ([kind isEqualToString:@"invoice"] && components.count == 2))
    {
        NSString *slug = components.count == 1 ? [first substringFromIndex:1] : components[1];
        if ([slug rangeOfCharacterFromSet:OGCompatIdentifierInvalidCharacters()].location == NSNotFound)
            return [[NSString alloc] initWithFormat:@"tg://invoice?slug=%@", slug];
        return nil;
    }
    if ([kind isEqualToString:@"c"] && (components.count == 3 || components.count == 4))
    {
        NSString *channelId = components[1];
        NSString *postId = components.lastObject;
        if (OGCompatLinkStringIsNumeric(channelId) && OGCompatLinkStringIsNumeric(postId) && (components.count == 3 || OGCompatLinkStringIsNumeric(components[2])))
            return [[NSString alloc] initWithFormat:@"tg://privatepost?channel=%@&post=%@", channelId, postId];
        return nil;
    }
    if ([kind isEqualToString:@"addlist"] && components.count == 2)
    {
        NSString *slug = components[1];
        if ([slug rangeOfCharacterFromSet:OGCompatIdentifierInvalidCharacters()].location == NSNotFound)
            return [[NSString alloc] initWithFormat:@"tg://addlist?slug=%@", slug];
        return nil;
    }
    if ([kind isEqualToString:@"nft"] && components.count == 2)
    {
        NSString *slug = components[1];
        if ([slug rangeOfCharacterFromSet:OGCompatIdentifierInvalidCharacters()].location == NSNotFound)
            return [[NSString alloc] initWithFormat:@"tg://nft?slug=%@", slug];
        return nil;
    }
    return nil;
}

- (NSString *)setLanguageCodeFromURL:(NSURL *)url
{
    NSString *scheme = [url.scheme lowercaseString];
    NSString *host = [url.host lowercaseString];
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"])
        return nil;
    if (![host isEqualToString:@"t.me"] && ![host isEqualToString:@"telegram.me"] && ![host isEqualToString:@"telegram.dog"])
        return nil;
    NSArray *components = TGApplicationNonEmptyPathComponents(url);
    if (components.count < 2 || ![[components[0] lowercaseString] isEqualToString:@"setlanguage"])
        return nil;
    NSString *code = components[1];
    return [code rangeOfCharacterFromSet:OGCompatIdentifierInvalidCharacters()].location == NSNotFound ? code : nil;
}

static NSArray *OGCompatIgnoredTelegramLinkArguments(void)
{
    static NSArray *arguments = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        arguments = [[NSArray alloc] initWithObjects:@"comment", @"thread", @"t", @"embed", @"voicechat", @"videochat", @"livestream", nil];
    });
    return arguments;
}

- (NSString *)telegramMeLinkFromText:(NSString *)text startPrivatePayload:(__autoreleasing NSString **)startPrivatePayload startGroupPayload:(__autoreleasing NSString **)startGroupPayload gamePayload:(__autoreleasing NSString **)gamePayload freeToken:(__autoreleasing NSString **)freeToken groupedSingle:(bool *)groupedSingle
{
    NSString *pattern = @"https?:\\/\\/(telegram\\.me|t\\.me|telegram\\.dog)\\/([a-zA-Z0-9_\\/]+)(\\?.*)?$";
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:NULL];
    NSTextCheckingResult *match = [regex firstMatchInString:text options:0 range:NSMakeRange(0, [text length])];
    if (match != nil)
    {
        NSString *arguments = ([match numberOfRanges] >= 3 && [match rangeAtIndex:3].location != NSNotFound) ? [[text substringWithRange:[match rangeAtIndex:3]] substringFromIndex:1] : nil;
        if (arguments.length != 0)
        {
            if ([arguments isEqualToString:@"single"])
            {
                if (groupedSingle)
                   *groupedSingle = true;
            }
            else
            {
                NSMutableDictionary *dict = [[TGStringUtils argumentDictionaryInUrlString:arguments] mutableCopy];
                if ([dict[@"free"] isKindOfClass:[NSString class]])
                {
                    if (freeToken)
                        *freeToken = dict[@"free"];
                    [dict removeObjectForKey:@"free"];
                }
                [dict removeObjectsForKeys:OGCompatIgnoredTelegramLinkArguments()];
                if (dict.count == 1 && (dict[@"start"] != nil || dict[@"startgroup"] || dict[@"game"]))
                {
                    if (startPrivatePayload)
                       *startPrivatePayload = dict[@"start"];
                    if (startGroupPayload)
                       *startGroupPayload = dict[@"startgroup"];
                    if (gamePayload)
                       *gamePayload = dict[@"game"];
                }
                else if (dict.count != 0)
                    return nil;
            }
        }
        return [text substringWithRange:[match rangeAtIndex:2]];
    }
    
    {
        NSString *pattern = @"https?:\\/\\/t\\.me\\/([a-zA-Z0-9_\\/]+)(\\?.*)?$";
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:NULL];
        NSTextCheckingResult *match = [regex firstMatchInString:text options:0 range:NSMakeRange(0, [text length])];
        if (match != nil)
        {
            NSString *arguments = ([match numberOfRanges] >= 2 && [match rangeAtIndex:2].location != NSNotFound) ? [[text substringWithRange:[match rangeAtIndex:2]] substringFromIndex:1] : nil;
            if (arguments.length != 0)
            {
                NSMutableDictionary *dict = [[TGStringUtils argumentDictionaryInUrlString:arguments] mutableCopy];
                if ([dict[@"free"] isKindOfClass:[NSString class]])
                {
                    if (freeToken)
                        *freeToken = dict[@"free"];
                    [dict removeObjectForKey:@"free"];
                }
                [dict removeObjectsForKeys:OGCompatIgnoredTelegramLinkArguments()];
                if (dict.count == 1 && (dict[@"start"] != nil || dict[@"startgroup"] || dict[@"game"]))
                {
                    if (startPrivatePayload)
                       *startPrivatePayload = dict[@"start"];
                    if (startGroupPayload)
                       *startGroupPayload = dict[@"startgroup"];
                    if (gamePayload)
                       *gamePayload = dict[@"game"];
                }
                else if (dict.count != 0)
                    return nil;
            }
            return [text substringWithRange:[match rangeAtIndex:1]];
        }
    }
    return nil;
}

- (NSString *)shareLinkFromText:(NSString *)text {
    NSString *pattern = @"https?:\\/\\/telegram\\.me\\/share(?:\\/url)?\\?(.*)$";
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    NSTextCheckingResult *match = [regex firstMatchInString:text options:0 range:NSMakeRange(0, [text length])];
    if (match != nil) {
        NSString *arguments = ([match numberOfRanges] >= 1 && [match rangeAtIndex:1].location != NSNotFound) ? [text substringWithRange:[match rangeAtIndex:1]] : nil;
        if (arguments.length != 0)
        {
            return arguments;
        }
        return [text substringWithRange:[match rangeAtIndex:1]];
    }
    
    {
        NSString *pattern = @"https?:\\/\\/t\\.me\\/share(?:\\/url)?\\?(.*)$";
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
        NSTextCheckingResult *match = [regex firstMatchInString:text options:0 range:NSMakeRange(0, [text length])];
        if (match != nil) {
            NSString *arguments = ([match numberOfRanges] >= 1 && [match rangeAtIndex:1].location != NSNotFound) ? [text substringWithRange:[match rangeAtIndex:1]] : nil;
            if (arguments.length != 0)
            {
                return arguments;
            }
            return [text substringWithRange:[match rangeAtIndex:1]];
        }
    }
    
    return nil;
}

- (NSString *)proxyLinkFromText:(NSString *)text {
    NSString *pattern = @"(https|http)?:\\/\\/(telegram|t)\\.me\\/proxy\\?(.*)$";
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    NSTextCheckingResult *match = [regex firstMatchInString:text options:0 range:NSMakeRange(0, [text length])];
    if (match != nil) {
        NSString *arguments = ([match numberOfRanges] >= 3 && [match rangeAtIndex:3].location != NSNotFound) ? [text substringWithRange:[match rangeAtIndex:3]] : nil;
        if (arguments.length != 0) {
            return arguments;
        }
    }
    
    return nil;
}

- (NSString *)socksLinkFromText:(NSString *)text {
    NSString *pattern = @"(https|http)?:\\/\\/(telegram|t)\\.me\\/socks\\?(.*)$";
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    NSTextCheckingResult *match = [regex firstMatchInString:text options:0 range:NSMakeRange(0, [text length])];
    if (match != nil) {
        NSString *arguments = ([match numberOfRanges] >= 3 && [match rangeAtIndex:3].location != NSNotFound) ? [text substringWithRange:[match rangeAtIndex:3]] : nil;
        if (arguments.length != 0) {
            return arguments;
        }
    }
    
    return nil;
}

- (BOOL)openURL:(NSURL *)url forceNative:(BOOL)forceNative {
    return [self openURL:url forceNative:forceNative keepStack:false];
}

- (BOOL)openURL:(NSURL *)url forceNative:(BOOL)__unused forceNative keepStack:(bool)keepStack
{
#if OG_PLUGINS_AVAILABLE
    __block BOOL result = true;
    [TGPluginHost resolveLink:url completion:^(NSURL *resolved)
    {
        if (resolved == nil)
            return;
        result = [self routeURL:resolved keepStack:keepStack];
        [TGPluginHost completeLink:resolved];
    }];
    return result;
#else
    return [self routeURL:url keepStack:keepStack];
#endif
}

- (BOOL)routeURL:(NSURL *)url keepStack:(bool)keepStack
{
    if (url.absoluteString.length == 0)
        return true;
    
    if (url.scheme.length == 0) {
        url = [NSURL URLWithString:[@"http://" stringByAppendingString:[url absoluteString]]];
    }

    NSString *normalizedScheme = [url.scheme lowercaseString];
    if ([@[@"http", @"https"] containsObject:normalizedScheme])
    {
        NSURL *youtubeApplicationURL = TGYouTubeApplicationURL(TGYouTubeVideoIdentifier(url));
        if (youtubeApplicationURL != nil)
            return [super openURL:youtubeApplicationURL];
    }
    
    NSString *rawAbsoluteString = url.absoluteString;
    NSString *absolutePrefixString = [url.absoluteString lowercaseString];
    if ([absolutePrefixString hasPrefix:@"tel:"] || [absolutePrefixString hasPrefix:@"facetime:"])
    {
        [TGAppDelegateInstance performPhoneCall:url];
        return true;
    }
    
    if ([url.scheme isEqualToString:@"tg"] || [url.scheme isEqualToString:@"telegram"])
    {
        [(TGAppDelegate *)self.delegate handleOpenDocument:url animated:true];
        return true;
    }
    
    NSString *telegramLinkURL = [self internalURLForTelegramLink:url];
    if (telegramLinkURL.length != 0)
    {
        [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:telegramLinkURL] animated:true keepStack:keepStack];
        return true;
    }
    
    NSString *languageCode = [self setLanguageCodeFromURL:url];
    if (languageCode.length != 0)
    {
        NSString *internalUrl = [[NSString alloc] initWithFormat:@"tg://setlanguage?lang=%@", languageCode];
        [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:internalUrl] animated:true];
        return true;
    }
    
    NSString *themeSlug = [self addThemeSlugFromURL:url];
    if (themeSlug.length != 0)
    {
        NSString *internalUrl = [[NSString alloc] initWithFormat:@"tg://addtheme?slug=%@", themeSlug];
        [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:internalUrl] animated:true];
        return true;
    }
    
    for (NSString *linkHost in @[@"t.me", @"telegram.me"])
    {
        for (NSString *linkScheme in @[@"https://", @"http://", @""])
        {
            NSString *invitePrefix = [NSString stringWithFormat:@"%@%@/joinchat/", linkScheme, linkHost];
            if (![absolutePrefixString hasPrefix:invitePrefix])
                continue;
            NSString *inviteLink = [@"tg://join?invite=" stringByAppendingString:[rawAbsoluteString substringFromIndex:invitePrefix.length]];
            [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:inviteLink] animated:true keepStack:keepStack];
            return true;
        }
        
        for (NSString *linkScheme in @[@"https://", @"http://"])
        {
            NSString *stickersPrefix = [NSString stringWithFormat:@"%@%@/addstickers/", linkScheme, linkHost];
            if (![absolutePrefixString hasPrefix:stickersPrefix])
                continue;
            NSString *stickersLink = [@"tg://addstickers?set=" stringByAppendingString:[rawAbsoluteString substringFromIndex:stickersPrefix.length]];
            [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:stickersLink] animated:true];
            return true;
        }
        
        NSString *confirmationPrefix = [NSString stringWithFormat:@"https://%@/confirmphone?", linkHost];
        if ([absolutePrefixString hasPrefix:confirmationPrefix])
        {
            NSString *confirmationLink = [@"tg://confirmphone?" stringByAppendingString:[rawAbsoluteString substringFromIndex:confirmationPrefix.length]];
            [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:confirmationLink] animated:true];
            return true;
        }
    }
    
    NSString *startPrivatePayload = nil;
    NSString *startGroupPayload = nil;
    NSString *gamePayload = nil;
    NSString *freeToken = nil;
    bool groupedSingle = false;
    NSString *telegramMeLink = [self telegramMeLinkFromText:rawAbsoluteString startPrivatePayload:&startPrivatePayload startGroupPayload:&startGroupPayload gamePayload:&gamePayload freeToken:&freeToken groupedSingle:&groupedSingle];
    if (telegramMeLink.length != 0 && ![telegramMeLink isEqualToString:@"iv"])
    {
        NSRange separator = [telegramMeLink rangeOfString:@"/"];
        bool pointsToPost = separator.location != NSNotFound;
        NSString *postId = pointsToPost ? [telegramMeLink substringFromIndex:NSMaxRange(separator)] : nil;
        NSString *domainName = pointsToPost ? [telegramMeLink substringToIndex:separator.location] : telegramMeLink;
        
        NSMutableArray *arguments = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"domain=%@", domainName]];
        if (postId.length != 0)
            [arguments addObject:[NSString stringWithFormat:@"post=%@", postId]];
        if (groupedSingle)
            [arguments addObject:@"single"];
        if (startPrivatePayload.length != 0)
            [arguments addObject:[NSString stringWithFormat:@"start=%@", startPrivatePayload]];
        if (startGroupPayload.length != 0)
            [arguments addObject:[NSString stringWithFormat:@"startgroup=%@", startGroupPayload]];
        if (gamePayload.length != 0)
            [arguments addObject:[NSString stringWithFormat:@"game=%@", gamePayload]];
        if (freeToken.length != 0)
            [arguments addObject:[NSString stringWithFormat:@"free=%@", [TGStringUtils stringByEscapingForURL:freeToken]]];
        
        NSString *resolveLink = [@"tg://resolve?" stringByAppendingString:[arguments componentsJoinedByString:@"&"]];
        [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:resolveLink] animated:true keepStack:keepStack];
        return true;
    }
    
    NSString *shareLinkFromText = [self shareLinkFromText:rawAbsoluteString];
    if (shareLinkFromText.length != 0) {
        NSMutableString *internalUrl = [[NSMutableString alloc] initWithFormat:@"tg://msg_url?%@", shareLinkFromText];
        [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:internalUrl] animated:true];
        return true;
    }
    
    NSString *socksLink = [self socksLinkFromText:rawAbsoluteString];
    if (socksLink.length != 0) {
        NSMutableString *internalUrl = [[NSMutableString alloc] initWithFormat:@"tg://socks?%@", socksLink];
        [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:internalUrl] animated:true];
        return true;
    }
    
    NSString *proxyLink = [self proxyLinkFromText:rawAbsoluteString];
    if (proxyLink.length != 0) {
        NSMutableString *internalUrl = [[NSMutableString alloc] initWithFormat:@"tg://proxy?%@", proxyLink];
        [(TGAppDelegate *)self.delegate handleOpenDocument:[NSURL URLWithString:internalUrl] animated:true];
        return true;
    }
    
    if (([url.scheme isEqual:@"http"] || [url.scheme isEqual:@"https"]) && [TGOnegramBrowser openURL:url])
        return true;

    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPhone && iosMajorVersion() >= 9 && ([url.scheme isEqual:@"http"] || [url.scheme isEqual:@"https"])) {
        
        UIViewController *parentController = TGAppDelegateInstance.window.rootViewController;
        if ([parentController.presentedViewController isKindOfClass:[TGHashtagOverviewController class]])
        {
            parentController = parentController.presentedViewController;
        }
        
        if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
            dispatch_async(dispatch_get_main_queue(), ^{
                SFSafariViewController *controller = [[SFSafariViewController alloc] initWithURL:url entersReaderIfAvailable:false];
                [parentController presentViewController:controller animated:true completion:nil];
            });
        } else {
            SFSafariViewController *controller = [[SFSafariViewController alloc] initWithURL:url entersReaderIfAvailable:false];
            [parentController presentViewController:controller animated:true completion:nil];
        }
        return true;
    }
    
    return [super openURL:url];
}

- (BOOL)openURL:(NSURL *)url
{
    return [self openURL:url forceNative:false];
}

- (BOOL)nativeOpenURL:(NSURL *)url
{
    return [super openURL:url];
}

- (void)setStatusBarStyle:(UIStatusBarStyle)statusBarStyle
{
    [self setStatusBarStyle:statusBarStyle animated:false];
}

- (void)setStatusBarStyle:(UIStatusBarStyle)statusBarStyle animated:(BOOL)animated
{
    if (iosMajorVersion() >= 7)
        [super setStatusBarStyle:statusBarStyle animated:animated];
}

- (void)setStatusBarHidden:(BOOL)statusBarHidden
{
    [self setStatusBarHidden:statusBarHidden withAnimation:UIStatusBarAnimationNone];
}

- (void)setStatusBarHidden:(BOOL)hidden withAnimation:(UIStatusBarAnimation)animation
{
    if (iosMajorVersion() >= 7 || _processStatusBarHiddenRequests)
        [self forceSetStatusBarHidden:hidden withAnimation:animation];
}

- (void)forceSetStatusBarStyle:(UIStatusBarStyle)statusBarStyle animated:(BOOL)animated
{
    [super setStatusBarStyle:statusBarStyle animated:animated];
}

- (void)forceSetStatusBarHidden:(BOOL)hidden withAnimation:(UIStatusBarAnimation)animation
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 32000
    [super setStatusBarHidden:hidden withAnimation:animation];
#else
    [super setStatusBarHidden:hidden animated:animation != UIStatusBarAnimationNone];
#endif
}

@end
