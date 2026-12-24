#import "TGOnegramProxyTools.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGProxyItem.h"
#import "TGProxySignals.h"
#import "TGTelegramNetworking.h"
#import "TGOnegramSettings.h"

#import <SystemConfiguration/SystemConfiguration.h>
#import <CFNetwork/CFNetwork.h>
#import <netinet/in.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <arpa/inet.h>

static const NSTimeInterval TGOnegramProxyStallInterval = 20.0;
static const NSTimeInterval TGOnegramProxySwitchCooldown = 90.0;
static const NSTimeInterval TGOnegramProxyProbeTimeout = 10.0;

@interface TGOnegramProxyNetworkRule : NSObject
{
    SCNetworkReachabilityRef _reachability;
    NSTimer *_vpnTimer;
}

- (void)evaluate;

@end

@interface TGOnegramProxyWeakTimerTarget : NSObject
{
    void (^_block)(void);
}

- (instancetype)initWithBlock:(void (^)(void))block;
- (void)fire;

@end

@implementation TGOnegramProxyWeakTimerTarget

- (instancetype)initWithBlock:(void (^)(void))block
{
    self = [super init];
    if (self != nil)
        _block = [block copy];
    return self;
}

- (void)fire
{
    if (_block != nil)
        _block();
}

@end

static NSString *const TGOnegramProxySuspendedByRuleKey = @"Onegram.Proxy.SuspendedByRule";

static void TGOnegramProxyReachabilityChanged(__unused SCNetworkReachabilityRef target, __unused SCNetworkReachabilityFlags flags, void *info)
{
    TGOnegramProxyNetworkRule *rule = (__bridge TGOnegramProxyNetworkRule *)info;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [rule evaluate];
    });
}

@implementation TGOnegramProxyNetworkRule

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        struct sockaddr_in address;
        memset(&address, 0, sizeof(address));
        address.sin_len = sizeof(address);
        address.sin_family = AF_INET;
        _reachability = SCNetworkReachabilityCreateWithAddress(kCFAllocatorDefault, (const struct sockaddr *)&address);
        if (_reachability != NULL)
        {
            SCNetworkReachabilityContext context = {0, (__bridge void *)self, NULL, NULL, NULL};
            if (!SCNetworkReachabilitySetCallback(_reachability, TGOnegramProxyReachabilityChanged, &context) || !SCNetworkReachabilityScheduleWithRunLoop(_reachability, CFRunLoopGetMain(), kCFRunLoopDefaultMode))
                TGLog(@"[Onegram] proxy network rule: reachability scheduling failed");
        }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationBecameActive:) name:@"UIApplicationDidBecomeActiveNotification" object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationResignedActive:) name:@"UIApplicationWillResignActiveNotification" object:nil];
        [self evaluate];
        [self updateVPNTimer];
    }
    return self;
}

- (void)dealloc
{
    [_vpnTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_reachability != NULL)
    {
        SCNetworkReachabilityUnscheduleFromRunLoop(_reachability, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
        CFRelease(_reachability);
    }
}

- (void)settingsChanged:(NSNotification *)notification
{
    NSString *key = notification.userInfo[TGOnegramSettingsChangedKey];
    if (key == nil || [key isEqualToString:TGOnegramSettingProxyNetworkRule] || [key isEqualToString:TGOnegramSettingProxyDisableOnVPN])
    {
        [self evaluate];
        [self updateVPNTimer];
    }
}

- (void)applicationBecameActive:(NSNotification *)__unused notification
{
    [self evaluate];
    [self updateVPNTimer];
}

- (void)applicationResignedActive:(NSNotification *)__unused notification
{
    [_vpnTimer invalidate];
    _vpnTimer = nil;
}

- (void)updateVPNTimer
{
    bool needed = [TGOnegramSettings boolForKey:TGOnegramSettingProxyDisableOnVPN];
    if (needed && _vpnTimer == nil)
    {
        __weak TGOnegramProxyNetworkRule *weakSelf = self;
        _vpnTimer = [NSTimer scheduledTimerWithTimeInterval:8.0 target:[[TGOnegramProxyWeakTimerTarget alloc] initWithBlock:^
        {
            [weakSelf evaluate];
        }] selector:@selector(fire) userInfo:nil repeats:true];
    }
    else if (!needed && _vpnTimer != nil)
    {
        [_vpnTimer invalidate];
        _vpnTimer = nil;
    }
}

+ (bool)interfaceListHasVPN
{
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0 || list == NULL)
        return false;
    bool found = false;
    for (struct ifaddrs *entry = list; entry != NULL && !found; entry = entry->ifa_next)
    {
        if (entry->ifa_name == NULL || entry->ifa_addr == NULL)
            continue;
        if ((entry->ifa_flags & IFF_UP) == 0 || (entry->ifa_flags & IFF_RUNNING) == 0)
            continue;
        const char *name = entry->ifa_name;
        bool tunnelName = strncmp(name, "ipsec", 5) == 0 || strncmp(name, "ppp", 3) == 0 || strncmp(name, "tap", 3) == 0 || strncmp(name, "tun", 3) == 0;
        bool utun = strncmp(name, "utun", 4) == 0;
        if (!tunnelName && !utun)
            continue;
        int family = entry->ifa_addr->sa_family;
        if (family == AF_INET)
        {
            const struct sockaddr_in *address = (const struct sockaddr_in *)entry->ifa_addr;
            if (address->sin_addr.s_addr != htonl(INADDR_ANY))
                found = true;
        }
        else if (family == AF_INET6 && tunnelName)
            found = true;
        else if (family == AF_INET6)
        {
            const struct sockaddr_in6 *address = (const struct sockaddr_in6 *)entry->ifa_addr;
            const uint8_t *bytes = address->sin6_addr.s6_addr;
            bool linkLocal = bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80;
            bool uniqueLocal = (bytes[0] & 0xfe) == 0xfc;
            if (!linkLocal && !uniqueLocal && !IN6_IS_ADDR_UNSPECIFIED(&address->sin6_addr) && !IN6_IS_ADDR_LOOPBACK(&address->sin6_addr))
                found = true;
        }
    }
    freeifaddrs(list);
    return found;
}

+ (bool)vpnActive
{
    CFDictionaryRef settings = CFNetworkCopySystemProxySettings();
    if (settings == NULL)
        return false;
    bool active = false;
    NSDictionary *scoped = ((__bridge NSDictionary *)settings)[@"__SCOPED__"];
    if ([scoped isKindOfClass:[NSDictionary class]])
    {
        for (NSString *name in scoped)
        {
            if (![name isKindOfClass:[NSString class]])
                continue;
            if ([name hasPrefix:@"tap"] || [name hasPrefix:@"tun"] || [name hasPrefix:@"ppp"] || [name hasPrefix:@"ipsec"] || [name hasPrefix:@"utun"])
            {
                active = true;
                break;
            }
        }
    }
    CFRelease(settings);
    return active || [self interfaceListHasVPN];
}

- (void)evaluate
{
    NSInteger rule = [TGOnegramSettings integerForKey:TGOnegramSettingProxyNetworkRule];
    bool vpnRule = [TGOnegramSettings boolForKey:TGOnegramSettingProxyDisableOnVPN];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    bool suspendedByRule = [defaults boolForKey:TGOnegramProxySuspendedByRuleKey];
    bool inactive = true;
    TGProxyItem *proxy = [TGProxySignals currentProxy:&inactive];
    if (proxy == nil)
        return;
    if (rule == 0 && !vpnRule)
    {
        if (suspendedByRule)
        {
            [defaults setBool:false forKey:TGOnegramProxySuspendedByRuleKey];
            if (inactive)
                [TGProxySignals applyProxy:proxy inactive:false];
        }
        return;
    }
    if (inactive && !suspendedByRule)
        return;

    bool allowed = true;
    SCNetworkReachabilityFlags flags = 0;
    if (_reachability != NULL && SCNetworkReachabilityGetFlags(_reachability, &flags) && (flags & kSCNetworkReachabilityFlagsReachable) != 0)
    {
        bool cellular = (flags & kSCNetworkReachabilityFlagsIsWWAN) != 0;
        if (rule == 1 && !cellular)
            allowed = false;
        else if (rule == 2 && cellular)
            allowed = false;
    }
    if (allowed && vpnRule && [TGOnegramProxyNetworkRule vpnActive])
        allowed = false;

    if (!allowed && !inactive)
    {
        [defaults setBool:true forKey:TGOnegramProxySuspendedByRuleKey];
        [TGProxySignals applyProxy:proxy inactive:true];
    }
    else if (allowed && inactive && suspendedByRule)
    {
        [defaults setBool:false forKey:TGOnegramProxySuspendedByRuleKey];
        [TGProxySignals applyProxy:proxy inactive:false];
    }
}

@end

@interface TGOnegramProxyAutoSwitch : NSObject
{
    id<SDisposable> _statusDisposable;
    SMetaDisposable *_probeDisposable;
    STimer *_stallTimer;
    CFAbsoluteTime _lastSwitchTime;
    bool _probing;
}

@end

@implementation TGOnegramProxyTools

static NSString *const TGOnegramProxyNamesKey = @"Onegram.Proxy.Names";

+ (NSString *)keyForProxy:(TGProxyItem *)proxy
{
    return [[NSString alloc] initWithFormat:@"%@:%d", [proxy.server lowercaseString] ?: @"", (int)proxy.port];
}

+ (NSString *)nameForProxy:(TGProxyItem *)proxy
{
    if (proxy == nil)
        return nil;
    NSDictionary *names = [[NSUserDefaults standardUserDefaults] objectForKey:TGOnegramProxyNamesKey];
    if (![names isKindOfClass:[NSDictionary class]])
        return nil;
    NSString *name = names[[self keyForProxy:proxy]];
    return [name isKindOfClass:[NSString class]] && name.length != 0 ? name : nil;
}

+ (void)setName:(NSString *)name forProxy:(TGProxyItem *)proxy
{
    if (proxy == nil)
        return;
    NSDictionary *stored = [[NSUserDefaults standardUserDefaults] objectForKey:TGOnegramProxyNamesKey];
    NSMutableDictionary *names = [[NSMutableDictionary alloc] initWithDictionary:[stored isKindOfClass:[NSDictionary class]] ? stored : @{}];
    NSString *trimmed = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0)
        [names removeObjectForKey:[self keyForProxy:proxy]];
    else
        names[[self keyForProxy:proxy]] = trimmed;
    [[NSUserDefaults standardUserDefaults] setObject:names forKey:TGOnegramProxyNamesKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (SSignal *)addressInfoForServer:(NSString *)server
{
    NSString *host = [server stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (host.length == 0)
        return [SSignal fail:nil];
    return [[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        NSString *escaped = [TGStringUtils stringByEscapingForURL:host];
        NSURL *url = [NSURL URLWithString:[[NSString alloc] initWithFormat:@"http://ip-api.com/json/%@?fields=status,message,country,regionName,city,isp,org,as,query", escaped]];
        NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:url];
        request.timeoutInterval = 15.0;
        request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        NSURLResponse *response = nil;
        NSError *error = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&error];
        id json = data.length != 0 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![json isKindOfClass:[NSDictionary class]] || ![json[@"status"] isEqual:@"success"])
        {
            NSString *message = [json isKindOfClass:[NSDictionary class]] && [json[@"message"] isKindOfClass:[NSString class]] ? json[@"message"] : error.localizedDescription;
            [subscriber putError:message ?: @""];
            return nil;
        }
        NSMutableArray *lines = [[NSMutableArray alloc] init];
        NSArray *fields = @[@[@"query", @"OnegramProxy.InfoAddress"], @[@"country", @"OnegramProxy.InfoCountry"], @[@"regionName", @"OnegramProxy.InfoRegion"], @[@"city", @"OnegramProxy.InfoCity"], @[@"isp", @"OnegramProxy.InfoProvider"], @[@"org", @"OnegramProxy.InfoOrganization"], @[@"as", @"OnegramProxy.InfoNetwork"]];
        for (NSArray *field in fields)
        {
            id value = json[field[0]];
            if ([value isKindOfClass:[NSString class]] && ((NSString *)value).length != 0)
                [lines addObject:[[NSString alloc] initWithFormat:@"%@: %@", TGLocalized(field[1]), value]];
        }
        [subscriber putNext:[lines componentsJoinedByString:@"\n"]];
        [subscriber putCompletion];
        return nil;
    }] startOn:[SQueue concurrentDefaultQueue]];
}

+ (TGProxyItem *)proxyFromLink:(NSString *)link
{
    NSString *lowercase = [link lowercaseString];
    NSRange queryStart = [link rangeOfString:@"?"];
    if (queryStart.location == NSNotFound)
        return nil;
    NSString *prefix = [lowercase substringToIndex:queryStart.location];
    bool socks = false;
    if ([prefix hasSuffix:@"tg://socks"] || [prefix hasSuffix:@"t.me/socks"] || [prefix hasSuffix:@"telegram.me/socks"])
        socks = true;
    else if (!([prefix hasSuffix:@"tg://proxy"] || [prefix hasSuffix:@"t.me/proxy"] || [prefix hasSuffix:@"telegram.me/proxy"]))
        return nil;
    NSDictionary *arguments = [TGStringUtils argumentDictionaryInUrlString:[link substringFromIndex:queryStart.location + 1]];
    NSString *server = arguments[@"server"];
    NSString *port = arguments[@"port"];
    if (![server isKindOfClass:[NSString class]] || ![port isKindOfClass:[NSString class]] || server.length == 0)
        return nil;
    int portValue = [port intValue];
    if (portValue <= 0 || portValue > 65535)
        return nil;
    if (socks)
    {
        NSString *user = [arguments[@"user"] isKindOfClass:[NSString class]] ? arguments[@"user"] : nil;
        NSString *pass = [arguments[@"pass"] isKindOfClass:[NSString class]] ? arguments[@"pass"] : nil;
        return [[TGProxyItem alloc] initWithServer:server port:(uint16_t)portValue username:user.length != 0 ? user : nil password:pass.length != 0 ? pass : nil secret:nil];
    }
    NSString *secret = [arguments[@"secret"] isKindOfClass:[NSString class]] ? arguments[@"secret"] : nil;
    if (secret.length == 0)
        return nil;
    return [[TGProxyItem alloc] initWithServer:server port:(uint16_t)portValue username:nil password:nil secret:secret];
}

+ (NSArray *)proxiesFromText:(NSString *)text
{
    if (text.length == 0)
        return @[];
    NSMutableCharacterSet *separators = [[NSCharacterSet whitespaceAndNewlineCharacterSet] mutableCopy];
    [separators addCharactersInString:@"\"'<>()[]{},"];
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (NSString *token in [text componentsSeparatedByCharactersInSet:separators])
    {
        if (token.length < 12)
            continue;
        TGProxyItem *proxy = [self proxyFromLink:token];
        if (proxy != nil && ![result containsObject:proxy])
            [result addObject:proxy];
    }
    return result;
}

+ (NSUInteger)importProxies:(NSArray *)proxies
{
    NSMutableArray *stored = [[NSMutableArray alloc] initWithArray:[TGProxySignals loadStoredProxies]];
    NSUInteger added = 0;
    for (TGProxyItem *proxy in proxies)
    {
        if (![stored containsObject:proxy])
        {
            [stored addObject:proxy];
            added++;
        }
    }
    if (added != 0)
        [TGProxySignals storeProxies:stored];
    return added;
}

+ (SSignal *)availabilityForProxies:(NSArray *)proxies
{
    MTContext *context = [[TGTelegramNetworking instance] context];
    NSInteger datacenterId = [[TGTelegramNetworking instance] masterDatacenterId];
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    for (TGProxyItem *proxy in proxies)
    {
        TGProxyCachedAvailability *unavailable = [[TGProxyCachedAvailability alloc] init];
        unavailable.availability = TGProxyUnavailable;
        SSignal *probe = [[[[TGProxySignals availabiltyForProxy:proxy withContext:context datacenterId:datacenterId] take:1] timeout:TGOnegramProxyProbeTimeout onQueue:[SQueue concurrentDefaultQueue] orSignal:[SSignal single:unavailable]] catch:^SSignal *(__unused id error)
        {
            return [SSignal single:unavailable];
        }];
        [signals addObject:probe];
    }
    if (signals.count == 0)
        return [SSignal single:@[]];
    return [[SSignal combineSignals:signals] take:1];
}

+ (SSignal *)removeUnavailableProxiesKeeping:(TGProxyItem *)keptProxy
{
    NSArray *proxies = [TGProxySignals loadStoredProxies];
    return [[[self availabilityForProxies:proxies] deliverOn:[SQueue mainQueue]] map:^id(NSArray *availabilities)
    {
        NSArray *current = [TGProxySignals loadStoredProxies];
        NSMutableArray *remaining = [[NSMutableArray alloc] init];
        NSUInteger removed = 0;
        for (TGProxyItem *proxy in current)
        {
            NSUInteger index = [proxies indexOfObject:proxy];
            TGProxyCachedAvailability *availability = index != NSNotFound && index < availabilities.count ? availabilities[index] : nil;
            if (availability != nil && availability.availability == TGProxyUnavailable && ![proxy isEqual:keptProxy])
                removed++;
            else
                [remaining addObject:proxy];
        }
        if (removed != 0)
            [TGProxySignals storeProxies:remaining];
        return @(removed);
    }];
}

+ (void)startAutoSwitch
{
    static TGOnegramProxyAutoSwitch *autoSwitch = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        autoSwitch = [[TGOnegramProxyAutoSwitch alloc] init];
    });
    static TGOnegramProxyNetworkRule *networkRule = nil;
    static dispatch_once_t networkRuleToken;
    dispatch_once(&networkRuleToken, ^
    {
        networkRule = [[TGOnegramProxyNetworkRule alloc] init];
    });
}

@end

@implementation TGOnegramProxyAutoSwitch

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _probeDisposable = [[SMetaDisposable alloc] init];
        __weak TGOnegramProxyAutoSwitch *weakSelf = self;
        _statusDisposable = [[[TGProxySignals connectionStatus] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *state)
        {
            __strong TGOnegramProxyAutoSwitch *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf connectionStateChanged:(TGConnectionState)[state intValue]];
        }];
    }
    return self;
}

- (void)dealloc
{
    [_statusDisposable dispose];
    [_probeDisposable dispose];
    [_stallTimer invalidate];
}

- (void)connectionStateChanged:(TGConnectionState)state
{
    if (state != TGConnectionStateConnecting && state != TGConnectionStateTimedOut)
    {
        [_stallTimer invalidate];
        _stallTimer = nil;
        return;
    }
    if (_stallTimer != nil || _probing)
        return;
    __weak TGOnegramProxyAutoSwitch *weakSelf = self;
    _stallTimer = [[STimer alloc] initWithTimeout:TGOnegramProxyStallInterval repeat:false completion:^
    {
        __strong TGOnegramProxyAutoSwitch *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_stallTimer = nil;
        [strongSelf switchIfNeeded];
    } queue:[SQueue mainQueue]];
    [_stallTimer start];
}

- (void)switchIfNeeded
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingProxyAutoSwitch] || _probing)
        return;
    if (CFAbsoluteTimeGetCurrent() - _lastSwitchTime < TGOnegramProxySwitchCooldown)
        return;
    bool inactive = true;
    TGProxyItem *current = [TGProxySignals currentProxy:&inactive];
    if (current == nil || inactive)
        return;
    NSMutableArray *candidates = [[NSMutableArray alloc] init];
    for (TGProxyItem *proxy in [TGProxySignals loadStoredProxies])
    {
        if (![proxy isEqual:current])
            [candidates addObject:proxy];
    }
    if (candidates.count == 0)
        return;
    _probing = true;
    __weak TGOnegramProxyAutoSwitch *weakSelf = self;
    [_probeDisposable setDisposable:[[[TGOnegramProxyTools availabilityForProxies:candidates] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *availabilities)
    {
        __strong TGOnegramProxyAutoSwitch *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_probing = false;
        TGProxyItem *best = nil;
        NSTimeInterval bestRtt = 0.0;
        NSUInteger index = 0;
        for (TGProxyCachedAvailability *availability in availabilities)
        {
            if (index < candidates.count && availability.availability == TGProxyAvailable && (best == nil || availability.rtt < bestRtt))
            {
                best = candidates[index];
                bestRtt = availability.rtt;
            }
            index++;
        }
        bool stillInactive = true;
        TGProxyItem *stillCurrent = [TGProxySignals currentProxy:&stillInactive];
        if (best == nil || stillInactive || ![stillCurrent isEqual:current] || ![TGOnegramSettings boolForKey:TGOnegramSettingProxyAutoSwitch])
            return;
        strongSelf->_lastSwitchTime = CFAbsoluteTimeGetCurrent();
        [TGProxySignals saveProxy:best];
        [TGProxySignals applyProxy:best inactive:false];
    } error:^(__unused id error)
    {
        __strong TGOnegramProxyAutoSwitch *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_probing = false;
    } completed:nil]];
}

@end
