#import "OGOnegramCore.h"
#import "OGTorRuntime.h"
#import "OGTorBridges.h"
#import "OGTorSettings.h"
#import "OGTorCircumvention.h"
#import "AWGConfig.h"
#import "OGVLESSTunnel.h"
#import "OGPublicServers.h"
#import "VLESSSubscriptions.h"
#import "AWGCrypto.h"
#import "AWGTunnel.h"
#import "AWGWarpRegistrar.h"
#import "OGMASQUEIdentity.h"
#import "OGCoreSocket.h"
#import "OGCoreHTTPSFetch.h"
#import <Security/Security.h>
#import <SystemConfiguration/SystemConfiguration.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <unistd.h>
#include <errno.h>
#include <arpa/inet.h>
#include <string.h>

NSString * const OGOnegramCoreDidChangeNotification = @"OGOnegramCoreDidChangeNotification";
static NSString * const OGCoreModeKey = @"OGOnegramCoreMode";
static NSString * const OGCorePreferredModeKey = @"OGOnegramCorePreferredMode";
static NSString * const OGWarpKeychainService = @"Onegram.WARP";
static NSString * const OGWarpLegacyKeychainService = @"Onegram.DanteWARP";
static NSString * const OGWarpKeychainAccount = @"identity";
static NSString * const OGWarpMASQUEKeychainAccount = @"masque";
static const NSUInteger OGWarpQuickAttempts = 12;
static const uint64_t OGWarpFrozenRouteBytes = 4096;
static const NSUInteger OGWarpRaceWidth = 3;
static const NSUInteger OGWarpRoamWidth = 4;
static const unsigned int OGWarpWireGuardSeconds = 16;
static const NSTimeInterval OGWarpCompanionDelay = 1.5;
static const NSTimeInterval OGWarpMobileCompanionDelay = 2.5;

static BOOL OGHasIPv6Interface(void)
{
    struct ifaddrs *interfaces = NULL;
    if (getifaddrs(&interfaces) != 0) return NO;
    BOOL available = NO;
    for (struct ifaddrs *item = interfaces; item; item = item->ifa_next) {
        if (!item->ifa_addr || item->ifa_addr->sa_family != AF_INET6 ||
            !(item->ifa_flags & IFF_UP) || (item->ifa_flags & IFF_LOOPBACK)) continue;
        struct in6_addr address = ((struct sockaddr_in6 *)item->ifa_addr)->sin6_addr;
        if (!IN6_IS_ADDR_LINKLOCAL(&address) && !IN6_IS_ADDR_UNSPECIFIED(&address) && !IN6_IS_ADDR_MULTICAST(&address)) {
            available = YES;
            break;
        }
    }
    freeifaddrs(interfaces);
    return available;
}

static NSString * const OGMASQUESecondaryHTTP2Host = @"162.159.199.2";

static NSArray *OGMASQUEHosts(OGMASQUEIdentity *identity, BOOL http3)
{
    NSString *primary = http3 ? identity.endpointV4 : identity.endpointHTTP2V4;
    NSMutableArray *hosts = [NSMutableArray arrayWithObject:primary];
    struct in6_addr address;
    if ([identity.endpointV6 length] && inet_pton(AF_INET6, [identity.endpointV6 UTF8String], &address) == 1 &&
        !IN6_IS_ADDR_UNSPECIFIED(&address) && !IN6_IS_ADDR_LOOPBACK(&address) && !IN6_IS_ADDR_LINKLOCAL(&address) &&
        !IN6_IS_ADDR_MULTICAST(&address) && OGHasIPv6Interface())
        [hosts addObject:identity.endpointV6];
    if (!http3 && ![hosts containsObject:identity.endpointV4]) [hosts addObject:identity.endpointV4];
    if (!http3 && ![hosts containsObject:OGMASQUESecondaryHTTP2Host]) [hosts addObject:OGMASQUESecondaryHTTP2Host];
    return hosts;
}

static NSString * const OGWarpIdentityRenewedKey = @"OGWarpIdentityRenewed";
static const NSUInteger OGWarpSilentRaces = 2;
static const NSTimeInterval OGWarpVerificationDelay = 2;
static const NSTimeInterval OGWarpIdentityRenewInterval = 86400;
static const NSTimeInterval OGWarpIdentityRenewRetry = 600;
static const NSTimeInterval OGWarpMASQUEEnrollRetry = 30;
static const NSTimeInterval OGWarpMASQUEEnrollRetryLimit = 600;

static BOOL OGCoreModeSupported(OGOnegramCoreMode mode)
{
#ifdef ONEGRAM_ARMV6
    if (mode == OGOnegramCoreModeTor) return NO;
#endif
    return mode >= OGOnegramCoreModeNone && mode <= OGOnegramCoreModeTor;
}

static NSMutableDictionary *OGWarpKeychainQuery(NSString *account)
{
    return [NSMutableDictionary dictionaryWithObjectsAndKeys:
            (id)kSecClassGenericPassword, (id)kSecClass,
            OGWarpKeychainService, (id)kSecAttrService,
            account, (id)kSecAttrAccount, nil];
}

static NSData *OGWarpKeychainData(NSString *account)
{
    NSMutableDictionary *query = OGWarpKeychainQuery(account);
    [query setObject:(id)kCFBooleanTrue forKey:(id)kSecReturnData];
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((CFDictionaryRef)query, &result) != errSecSuccess) return nil;
    return [(NSData *)result autorelease];
}

static BOOL OGWarpKeychainStore(NSString *account, NSData *data, NSError **error)
{
    NSMutableDictionary *query = OGWarpKeychainQuery(account);
    NSDictionary *attributes = [NSDictionary dictionaryWithObject:data forKey:(id)kSecValueData];
    OSStatus status = SecItemUpdate((CFDictionaryRef)query, (CFDictionaryRef)attributes);
    if (status == errSecItemNotFound) {
        [query addEntriesFromDictionary:attributes];
        status = SecItemAdd((CFDictionaryRef)query, NULL);
    }
    if (status != errSecSuccess && error)
        *error = [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil];
    return status == errSecSuccess;
}

static BOOL OGWarpKeychainArchive(NSString *account, id object, NSError **error)
{
    return OGWarpKeychainStore(account, [NSKeyedArchiver archivedDataWithRootObject:object], error);
}

static AWGConfig *OGLoadWarpConfig(NSError **error)
{
    CFTypeRef result = NULL;
    OSStatus status = OGCoreMoveKeychainItem(OGWarpLegacyKeychainService, OGWarpKeychainService, OGWarpKeychainAccount);
    if (status == errSecSuccess) {
        NSMutableDictionary *query = OGWarpKeychainQuery(OGWarpKeychainAccount);
        [query setObject:(id)kCFBooleanTrue forKey:(id)kSecReturnData];
        status = SecItemCopyMatching((CFDictionaryRef)query, &result);
    }
    if (status == errSecItemNotFound) return nil;
    if (status != errSecSuccess) {
        if (error) *error = [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil];
        return nil;
    }
    AWGConfig *config = nil;
    @try {
        id object = [NSKeyedUnarchiver unarchiveObjectWithData:(NSData *)result];
        if ([object isKindOfClass:[AWGConfig class]]) config = object;
    } @catch (NSException *exception) {
        config = nil;
    }
    CFRelease(result);
    struct in_addr address;
    NSString *ip = [[config.ipv4Address componentsSeparatedByString:@"/"] objectAtIndex:0];
    if ([AWGCrypto base64Decode:config.privateKey].length != 32 ||
        [AWGCrypto base64Decode:config.peerPublicKey].length != 32 ||
        !config.hasReservedBytes || !ip || inet_pton(AF_INET, [ip UTF8String], &address) != 1 ||
        config.peerEndpoint.length == 0) {
        if (error) *error = [NSError errorWithDomain:@"OnegramWARP" code:1
                                          userInfo:[NSDictionary dictionaryWithObject:@"Saved WARP identity is invalid" forKey:NSLocalizedDescriptionKey]];
        return nil;
    }
    return config;
}

static BOOL OGSaveWarpConfig(AWGConfig *config, NSError **error)
{
    return OGWarpKeychainArchive(OGWarpKeychainAccount, config, error);
}

static OGMASQUEIdentity *OGLoadMASQUEIdentity(void)
{
    NSMutableDictionary *query = OGWarpKeychainQuery(OGWarpMASQUEKeychainAccount);
    [query setObject:(id)kCFBooleanTrue forKey:(id)kSecReturnData];
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((CFDictionaryRef)query, &result) != errSecSuccess) return nil;
    OGMASQUEIdentity *identity = nil;
    @try {
        id object = [NSKeyedUnarchiver unarchiveObjectWithData:(NSData *)result];
        if ([object isKindOfClass:[OGMASQUEIdentity class]] && [(OGMASQUEIdentity *)object isUsable]) identity = object;
    } @catch (NSException *exception) {
        identity = nil;
    }
    CFRelease(result);
    return identity;
}

static void OGDeleteMASQUEIdentity(void)
{
    SecItemDelete((CFDictionaryRef)OGWarpKeychainQuery(OGWarpMASQUEKeychainAccount));
}

@interface OGWarpCompanion : NSObject {
@public
    AWGTunnel *tunnel;
    NSString *route;
    NSUInteger generation;
    BOOL finished;
    BOOL succeeded;
    BOOL cancelled;
}
@end

@implementation OGWarpCompanion

- (void)dealloc {
    [tunnel release];
    [route release];
    [super dealloc];
}

@end

static NSString *OGWarpFamilyName(BOOL mobile)
{
    return mobile ? @"OGWarp.mobile" : @"OGWarp.wifi";
}

@interface OGOnegramCore () <AWGTunnelDelegate> {
    NSCondition *_condition;
    OGOnegramCoreMode _mode;
    OGOnegramCoreMode _preferredMode;
    OGOnegramCoreState _state;
    NSError *_lastError;
    BOOL _torWorkerStarted;
    uint16_t _torPort;
    NSUInteger _torProgress;
    uint64_t _torIncoming;
    uint64_t _torOutgoing;
    NSTimeInterval _torSampleTime;
    NSString *_torRoute;
    NSString *_torPhase;
    OGTorRuntime *_torRuntime;
    NSUInteger _warpSession;
    NSUInteger _warpAttempt;
    NSTimeInterval _warpInactiveAt;
    BOOL _warpBackgrounded;
    NSTimeInterval _warpStarted;
    AWGTunnel *_activeTunnel;
    OGVLESSTunnel *_activeVLESS;
    OGVLESSTunnel *_pendingVLESS;
    NSUInteger _generation;
    int _listener;
    BOOL _acceptingClients;
    uint16_t _socksPort;
    NSUInteger _clientCount;
    BOOL _vlessProbeRequested;
    SCNetworkReachabilityRef _reachability;
    SCNetworkReachabilityFlags _routeFlags;
    BOOL _routeKnown;
    NSMutableSet *_webSocketConnections;
    NSError *_webSocketError;
    NSMutableDictionary *_warpPlans;
    NSString *_warpEndpoint;
}
- (void)updateWebSocketStateLocked;
- (void)routeChanged:(SCNetworkReachabilityFlags)flags;
- (void)restartWarpLocked;
- (void)clearVLESSLocked;
#ifndef ONEGRAM_ARMV6
- (void)startTorWorkerLocked;
#endif
@end

static void OGRouteChanged(SCNetworkReachabilityRef __unused target, SCNetworkReachabilityFlags flags, void *context)
{
    [(OGOnegramCore *)context routeChanged:flags];
}

@implementation OGOnegramCore

+ (OGOnegramCore *)sharedCore
{
    static OGOnegramCore *core;
    @synchronized(self) {
        if (!core) core = [[self alloc] init];
    }
    return core;
}

- (id)init
{
    self = [super init];
    if (self) {
        _condition = [[NSCondition alloc] init];
        _listener = -1;
        _webSocketConnections = [[NSMutableSet alloc] init];
        _warpPlans = [[NSMutableDictionary alloc] init];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        if (![defaults objectForKey:OGCoreModeKey]) {
            NSNumber *previousMode = [defaults objectForKey:@"OGOnegramProxyMode"];
            NSInteger initialMode = previousMode != nil ? [previousMode integerValue] : ([defaults boolForKey:@"TGOnegramWebSocketEnabled"] ? OGOnegramCoreModeWebSocket : OGOnegramCoreModeNone);
            [defaults setInteger:initialMode forKey:OGCoreModeKey];
            [defaults synchronize];
        }
        NSInteger stored = [defaults integerForKey:OGCoreModeKey];
        _mode = OGCoreModeSupported(stored) ? stored : OGOnegramCoreModeNone;
        NSInteger preferred = [defaults objectForKey:OGCorePreferredModeKey] != nil ? [defaults integerForKey:OGCorePreferredModeKey] : _mode;
        _preferredMode = preferred != OGOnegramCoreModeNone && OGCoreModeSupported(preferred) ? preferred : OGOnegramCoreModeWebSocket;
        _state = _mode == OGOnegramCoreModeNone ? OGOnegramCoreStateDisabled : OGOnegramCoreStateConnecting;
        if (OGCoreUsesSOCKS(_mode)) [self startListener];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(vlessSettingsChanged:) name:VLESSSubscriptionsDidChangeNotification object:nil];
        [center addObserver:self selector:@selector(vlessSettingsChanged:) name:OGPublicServersDidChangeNotification object:nil];
#ifndef ONEGRAM_ARMV6
        [center addObserver:self selector:@selector(torSettingsChanged:) name:OGTorSettingsDidChangeNotification object:nil];
#endif
        [center addObserver:self selector:@selector(warpInactive:) name:@"UIApplicationWillResignActiveNotification" object:nil];
        [center addObserver:self selector:@selector(warpInactive:) name:@"UIApplicationDidEnterBackgroundNotification" object:nil];
        [center addObserver:self selector:@selector(warpActivated:) name:@"UIApplicationDidBecomeActiveNotification" object:nil];
        [center addObserver:self selector:@selector(foreground:) name:@"UIApplicationWillEnterForegroundNotification" object:nil];
        struct sockaddr_in route;
        memset(&route, 0, sizeof(route));
        route.sin_len = sizeof(route);
        route.sin_family = AF_INET;
        _reachability = SCNetworkReachabilityCreateWithAddress(NULL, (const struct sockaddr *)&route);
        if (_reachability) {
            SCNetworkReachabilityContext context = {0, self, NULL, NULL, NULL};
            SCNetworkReachabilityFlags initial = 0;
            if (SCNetworkReachabilityGetFlags(_reachability, &initial)) [self routeChanged:initial];
            if (!SCNetworkReachabilitySetCallback(_reachability, OGRouteChanged, &context) ||
                !SCNetworkReachabilityScheduleWithRunLoop(_reachability, CFRunLoopGetMain(), kCFRunLoopCommonModes)) {
                CFRelease(_reachability);
                _reachability = NULL;
                DLog(@"[core] route monitoring unavailable");
            }
        }
#ifndef ONEGRAM_ARMV6
        if (_mode == OGOnegramCoreModeTor) [self startTorWorkerLocked];
#endif
        [NSThread detachNewThreadSelector:@selector(vlessWorker) toTarget:self withObject:nil];
        [NSThread detachNewThreadSelector:@selector(worker) toTarget:self withObject:nil];
    }
    return self;
}

- (OGOnegramCoreMode)mode { [_condition lock]; OGOnegramCoreMode value = _mode; [_condition unlock]; return value; }
- (OGOnegramCoreMode)preferredMode { [_condition lock]; OGOnegramCoreMode value = _preferredMode; [_condition unlock]; return value; }
- (OGOnegramCoreState)state { [_condition lock]; OGOnegramCoreState value = _state; [_condition unlock]; return value; }
- (uint16_t)socksPort { [_condition lock]; uint16_t value = _mode == OGOnegramCoreModeTor && _torPort ? _torPort : _socksPort; [_condition unlock]; return value; }
- (uint16_t)datagramProxyPort { [_condition lock]; uint16_t value = _mode == OGOnegramCoreModeWARP || (_mode == OGOnegramCoreModeVLESS && (!_activeVLESS || _activeVLESS.supportsDatagrams)) ? _socksPort : 0; [_condition unlock]; return value; }
- (uint16_t)streamProxyPort { [_condition lock]; uint16_t value = OGCoreUsesSOCKS(_mode) && _state == OGOnegramCoreStateConnected ? (_mode == OGOnegramCoreModeTor ? _torPort : _socksPort) : 0; [_condition unlock]; return value; }
- (NSError *)lastError { [_condition lock]; NSError *value = [[_lastError retain] autorelease]; [_condition unlock]; return value; }

- (NSUInteger)torProgress
{
    [_condition lock];
    NSUInteger progress = _torProgress;
    [_condition unlock];
    return progress;
}

- (NSString *)torRoute
{
    [_condition lock];
    NSString *route = [[_torRoute retain] autorelease];
    [_condition unlock];
    return route;
}

- (NSString *)torPhase
{
    [_condition lock];
    NSString *phase = [[_torPhase retain] autorelease];
    [_condition unlock];
    return phase;
}

- (OGTorRuntime *)connectedTorRuntime
{
    [_condition lock];
    OGTorRuntime *runtime = _mode == OGOnegramCoreModeTor && _state == OGOnegramCoreStateConnected ? [[_torRuntime retain] autorelease] : nil;
    [_condition unlock];
    return runtime;
}

- (NSArray *)torCircuits
{
#ifndef ONEGRAM_ARMV6
    return [[self connectedTorRuntime] circuits];
#else
    return nil;
#endif
}

- (BOOL)torNewIdentity
{
#ifndef ONEGRAM_ARMV6
    return [[self connectedTorRuntime] newIdentity];
#else
    return NO;
#endif
}

- (OGWarpMetrics)warpMetrics
{
    if (self.mode == OGOnegramCoreModeWARP) return self.connectionMetrics;
    return (OGWarpMetrics){0};
}

- (OGWarpMetrics)connectionMetrics
{
    OGWarpMetrics metrics = {0};
    [_condition lock];
    AWGTunnel *tunnel = nil;
    if (OGCoreHasMetrics(_mode)) {
        metrics.offline = _reachability && _routeKnown && !(_routeFlags & kSCNetworkReachabilityFlagsReachable);
        metrics.mobile = (_routeFlags & kSCNetworkReachabilityFlagsIsWWAN) != 0;
        metrics.attempt = _warpAttempt;
        if (_mode == OGOnegramCoreModeTor && _torPort) {
            metrics.session = _warpSession;
            metrics.duration = MAX(0.0, [NSDate timeIntervalSinceReferenceDate] - _warpStarted);
            metrics.sampleTime = _torSampleTime;
            metrics.incoming = _torIncoming;
            metrics.outgoing = _torOutgoing;
        } else if (_activeTunnel && _activeTunnel.state == AWGTunnelStateConnected) {
            tunnel = [_activeTunnel retain];
            metrics.session = _warpSession;
            metrics.duration = MAX(0.0, [NSDate timeIntervalSinceReferenceDate] - _warpStarted);
        }
    }
    [_condition unlock];
    if (tunnel) {
        [tunnel getReceivedBytes:&metrics.incoming sentBytes:&metrics.outgoing];
        metrics.latency = tunnel.recentRttMilliseconds;
        metrics.waiting = tunnel.waitingForReply;
        [tunnel release];
    }
    return metrics;
}

- (AWGWarpEndpointPlan *)warpPlanForConfig:(AWGConfig *)config mobile:(BOOL)mobile
{
    NSString *network = [@"OGWarp." stringByAppendingString:OGCoreNetworkKey(mobile)];
    @synchronized(_warpPlans) {
        AWGWarpEndpointPlan *plan = [_warpPlans objectForKey:network];
        if (!plan) {
            plan = [[[AWGWarpEndpointPlan alloc] initWithConfig:config network:network family:OGWarpFamilyName(mobile)
                                                           ipv6:OGHasIPv6Interface()] autorelease];
            [_warpPlans setObject:plan forKey:network];
        }
        return [[plan retain] autorelease];
    }
}

- (AWGTunnel *)mediaTunnelWithCancellation:(BOOL (^)(void))cancelled error:(NSError **)error
{
    if (OGCoreUsesSOCKS(self.mode) || cancelled()) return nil;
    AWGConfig *config = OGLoadWarpConfig(error);
    if (!config) return nil;
    [_condition lock];
    BOOL mobile = [self warpMobileLocked];
    [_condition unlock];
    AWGWarpEndpointPlan *plan = [self warpPlanForConfig:config mobile:mobile];
    NSArray *candidates;
    @synchronized(plan) {
        candidates = [plan wireGuardCandidates:config count:OGWarpRaceWidth];
    }
    AWGTunnel *tunnel = [[[AWGTunnel alloc] initWithConfigs:candidates] autorelease];
    tunnel.mobileNetwork = mobile;
    if (![tunnel startWithError:error cancelled:cancelled]) {
        [tunnel stop];
        return nil;
    }
    return tunnel;
}

- (void)resetWarpPlans
{
    @synchronized(_warpPlans) {
        [_warpPlans removeAllObjects];
    }
}

- (BOOL)warpMobileLocked
{
    return (_routeFlags & kSCNetworkReachabilityFlagsIsWWAN) != 0;
}

- (NSArray *)warpRoamingCandidates:(AWGConfig *)current
{
    [_condition lock];
    BOOL mobile = [self warpMobileLocked];
    [_condition unlock];
    AWGWarpEndpointPlan *plan = [self warpPlanForConfig:current mobile:mobile];
    @synchronized(plan) {
        return [plan roamingCandidates:current count:OGWarpRoamWidth];
    }
}

- (void)tunnel:(id)tunnel didRoamToConfig:(AWGConfig *)config
{
    [_condition lock];
    BOOL mobile = [self warpMobileLocked];
    BOOL active = tunnel == _activeTunnel;
    NSString *previous = [[_warpEndpoint retain] autorelease];
    if (active) {
        [_warpEndpoint release];
        _warpEndpoint = [config.peerEndpoint copy];
    }
    [_condition unlock];
    if (!active) return;
    AWGWarpEndpointPlan *plan = [self warpPlanForConfig:config mobile:mobile];
    @synchronized(plan) {
        [plan noteRoamFrom:previous to:config];
    }
    OGSaveWarpConfig(config, NULL);
    [self notifyChange];
}

- (void)runWarpCompanion:(OGWarpCompanion *)companion
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [_condition lock];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:companion->tunnel.mobileNetwork ? OGWarpMobileCompanionDelay : OGWarpCompanionDelay];
    while (!companion->cancelled && companion->generation == _generation && _mode == OGOnegramCoreModeWARP &&
           [deadline timeIntervalSinceNow] > 0)
        [_condition waitUntilDate:deadline];
    BOOL go = !companion->cancelled && companion->generation == _generation && _mode == OGOnegramCoreModeWARP;
    [_condition unlock];
    BOOL succeeded = NO;
    if (go) {
        DLog(@"[warp] WireGuard has not answered yet, trying %@ alongside", companion->route);
        NSError *error = nil;
        succeeded = [companion->tunnel startWithError:&error cancelled:^BOOL{
            [_condition lock];
            BOOL cancelled = companion->cancelled || companion->generation != _generation || _mode != OGOnegramCoreModeWARP;
            [_condition unlock];
            return cancelled;
        }];
        if (!succeeded) [companion->tunnel stop];
    }
    [_condition lock];
    companion->succeeded = succeeded;
    companion->finished = YES;
    [_condition broadcast];
    [_condition unlock];
    [pool drain];
}

- (void)tunnelDidChangeState:(AWGTunnelState)state
{
    if (state == AWGTunnelStateReconnecting || state == AWGTunnelStateFailed) {
        [_condition lock];
        [_condition broadcast];
        [_condition unlock];
    }
}

- (void)postChange
{
    [[NSNotificationCenter defaultCenter] postNotificationName:OGOnegramCoreDidChangeNotification object:self];
}

- (void)notifyChange
{
    [self performSelectorOnMainThread:@selector(postChange) withObject:nil waitUntilDone:NO];
}

static NSString *OGCoreModeName(OGOnegramCoreMode mode)
{
    switch (mode) {
        case OGOnegramCoreModeNone: return @"off";
        case OGOnegramCoreModeWebSocket: return @"WebSocket";
        case OGOnegramCoreModeWARP: return @"WARP";
        case OGOnegramCoreModeVLESS: return @"VLESS";
        case OGOnegramCoreModeTor: return @"Tor";
    }
    return @"unknown";
}

- (void)clearVLESSLocked
{
    OGVLESSTunnel *pending = _pendingVLESS;
    OGVLESSTunnel *active = _activeVLESS;
    if (pending || active) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            [pending stop];
            [active stop];
        });
    }
    [_activeVLESS release];
    _activeVLESS = nil;
}

- (void)setMode:(OGOnegramCoreMode)mode
{
    if (!OGCoreModeSupported(mode)) return;
    [_condition lock];
    DLog(@"[core] mode %@ -> %@, restarting the connection", OGCoreModeName(_mode), OGCoreModeName(mode));
    _warpInactiveAt = 0;
    _warpBackgrounded = NO;
    _mode = mode;
    _torPort = 0;
    _torProgress = 0;
    [_torRoute release];
    _torRoute = nil;
    [_torPhase release];
    _torPhase = nil;
    _warpAttempt = 0;
    _generation++;
    [self clearVLESSLocked];
    [_activeTunnel release];
    _activeTunnel = nil;
    [_lastError release];
    _lastError = nil;
    [_webSocketError release];
    _webSocketError = nil;
    _state = mode == OGOnegramCoreModeNone ? OGOnegramCoreStateDisabled : OGOnegramCoreStateConnecting;
    if (mode == OGOnegramCoreModeWebSocket) [self updateWebSocketStateLocked];
    if (OGCoreUsesSOCKS(mode)) [self startListener];
#ifndef ONEGRAM_ARMV6
    if (mode == OGOnegramCoreModeTor) [self startTorWorkerLocked];
#endif
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:mode forKey:OGCoreModeKey];
    if (mode != OGOnegramCoreModeNone) {
        _preferredMode = mode;
        [defaults setInteger:mode forKey:OGCorePreferredModeKey];
    }
    [defaults setBool:mode == OGOnegramCoreModeWebSocket forKey:@"TGOnegramWebSocketEnabled"];
    [defaults synchronize];
    [_condition broadcast];
    [_condition unlock];
    [self notifyChange];
}

+ (NSDictionary *)warpIdentities
{
    NSMutableDictionary *identities = [NSMutableDictionary dictionary];
    if (!OGLoadWarpConfig(NULL)) return identities;
    for (NSString *account in [NSArray arrayWithObjects:OGWarpKeychainAccount, OGWarpMASQUEKeychainAccount, nil]) {
        NSData *data = OGWarpKeychainData(account);
        if (data) [identities setObject:data forKey:account];
    }
    return identities;
}

+ (BOOL)restoreWarpIdentities:(NSDictionary *)identities error:(NSError **)error
{
    NSData *identity = [identities objectForKey:OGWarpKeychainAccount];
    if (!identity || OGWarpKeychainData(OGWarpKeychainAccount)) return YES;
    if (!OGWarpKeychainStore(OGWarpKeychainAccount, identity, error)) return NO;
    if (!OGLoadWarpConfig(error)) {
        SecItemDelete((CFDictionaryRef)OGWarpKeychainQuery(OGWarpKeychainAccount));
        return NO;
    }
    NSData *masque = [identities objectForKey:OGWarpMASQUEKeychainAccount];
    if (!masque) return YES;
    if (!OGWarpKeychainStore(OGWarpMASQUEKeychainAccount, masque, error)) return NO;
    if (!OGLoadMASQUEIdentity()) OGDeleteMASQUEIdentity();
    return YES;
}

- (void)setPreferredMode:(OGOnegramCoreMode)mode
{
    if (mode == OGOnegramCoreModeNone || !OGCoreModeSupported(mode)) return;
    [_condition lock];
    BOOL changed = _preferredMode != mode;
    _preferredMode = mode;
    [_condition unlock];
    if (!changed) return;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:mode forKey:OGCorePreferredModeKey];
    [defaults synchronize];
    [self notifyChange];
}

- (void)restartWarpLocked
{
    _mode = OGOnegramCoreModeWARP;
    _warpAttempt = 0;
    _generation++;
    [_activeTunnel release];
    _activeTunnel = nil;
    [_lastError release];
    _lastError = nil;
    _state = OGOnegramCoreStateConnecting;
    [_condition broadcast];
}

- (void)restartTorLocked
{
    _torPort = 0;
    _torProgress = 0;
    [_torRoute release];
    _torRoute = nil;
    [_torPhase release];
    _torPhase = nil;
    _warpInactiveAt = 0;
    _warpBackgrounded = NO;
    _warpAttempt = 0;
    ++_generation;
    _state = OGOnegramCoreStateConnecting;
    [_lastError release];
    _lastError = nil;
    [_condition broadcast];
}

- (void)routeChanged:(SCNetworkReachabilityFlags)flags
{
    flags &= kSCNetworkReachabilityFlagsReachable | kSCNetworkReachabilityFlagsIsWWAN;
    [_condition lock];
    BOOL changed = _routeKnown ? flags != _routeFlags :
        !(flags & kSCNetworkReachabilityFlagsReachable) || (flags & kSCNetworkReachabilityFlagsIsWWAN);
    _routeFlags = flags;
    _routeKnown = YES;
    BOOL restart = changed && OGCoreHasMetrics(_mode);
    if (_mode == OGOnegramCoreModeWARP && _activeTunnel) _activeTunnel.mobileNetwork = (flags & kSCNetworkReachabilityFlagsIsWWAN) != 0;
    if (restart && _mode == OGOnegramCoreModeWARP && _activeTunnel.canRoam && _state == OGOnegramCoreStateConnected) {
        BOOL reachable = (flags & kSCNetworkReachabilityFlagsReachable) != 0;
        if (!reachable || [_activeTunnel roam]) {
            DLog(@"[warp] network changed, %@", reachable ? @"moving the session to the new path" : @"waiting for a route");
            restart = NO;
        }
    }
    if (restart && _mode == OGOnegramCoreModeTor) [self restartTorLocked];
    else if (restart) [self restartWarpLocked];
    else if (changed && (flags & kSCNetworkReachabilityFlagsReachable) && _mode == OGOnegramCoreModeVLESS) {
        _vlessProbeRequested = YES;
        [_condition broadcast];
    }
    [_condition unlock];
    if (restart) [self notifyChange];
}

- (void)reconnect
{
    [_condition lock];
    if (_mode == OGOnegramCoreModeWARP) {
        [self restartWarpLocked];
    } else if (_mode == OGOnegramCoreModeTor) {
        [self restartTorLocked];
    } else if (_mode == OGOnegramCoreModeVLESS) {
        [self clearVLESSLocked];
        _generation++;
        _state = OGOnegramCoreStateConnecting;
        [_lastError release];
        _lastError = nil;
        [_condition broadcast];
    } else if (_mode == OGOnegramCoreModeWebSocket) {
        [_webSocketError release];
        _webSocketError = nil;
        [self updateWebSocketStateLocked];
    }
    [_condition unlock];
    [self notifyChange];
}

- (void)updateWebSocketStateLocked
{
    if (_mode != OGOnegramCoreModeWebSocket) return;
    [_lastError release];
    if (_webSocketConnections.count != 0) {
        _state = OGOnegramCoreStateConnected;
        _lastError = nil;
    } else if (_webSocketError != nil) {
        _state = OGOnegramCoreStateFailed;
        _lastError = [_webSocketError retain];
    } else {
        _state = OGOnegramCoreStateConnecting;
        _lastError = nil;
    }
}

- (void)webSocketConnectionOpened:(id)connection
{
    if (connection == nil) return;
    [_condition lock];
    [_webSocketConnections addObject:connection];
    [_webSocketError release];
    _webSocketError = nil;
    [self updateWebSocketStateLocked];
    [_condition unlock];
    [self notifyChange];
}

- (void)webSocketConnectionClosed:(id)connection
{
    if (connection == nil) return;
    [_condition lock];
    [_webSocketConnections removeObject:connection];
    [self updateWebSocketStateLocked];
    [_condition unlock];
    [self notifyChange];
}

- (void)webSocketUnavailableWithError:(NSError *)error
{
    [_condition lock];
    [_webSocketError release];
    _webSocketError = [error retain];
    [self updateWebSocketStateLocked];
    [_condition unlock];
    [self notifyChange];
}

#ifndef ONEGRAM_ARMV6
- (void)torSettingsChanged:(NSNotification *)notification
{
    [_condition lock];
    BOOL restart = _mode == OGOnegramCoreModeTor;
    if (restart) [self restartTorLocked];
    [_condition unlock];
    if (restart) [self notifyChange];
}
#endif

- (void)vlessSettingsChanged:(NSNotification *)notification {
    if (self.mode != OGOnegramCoreModeVLESS) return;
    [_condition lock];
    OGVLESSTunnel *active = [_activeVLESS retain];
    [_condition unlock];
    BOOL keeps = [notification.name isEqualToString:VLESSSubscriptionsDidChangeNotification] && [active keepsServerOf:[VLESSSubscriptions shared]];
    [active release];
    if (!keeps) [self reconnect];
}

- (void)warpInactive:(NSNotification *)notification
{
    [_condition lock];
    if (OGCoreHasMetrics(_mode)) {
        if (!_warpInactiveAt) _warpInactiveAt = [NSDate timeIntervalSinceReferenceDate];
        if ([notification.name isEqualToString:@"UIApplicationDidEnterBackgroundNotification"])
            _warpBackgrounded = YES;
    }
    [_condition unlock];
}

- (void)warpActivated:(NSNotification *)notification
{
    [_condition lock];
    BOOL pending = _warpInactiveAt > 0 && _mode == OGOnegramCoreModeWARP;
    if (_mode == OGOnegramCoreModeTor) {
        _warpInactiveAt = 0;
        _warpBackgrounded = NO;
    }
    [_condition unlock];
    if (!pending) return;
    SCNetworkReachabilityFlags flags;
    if (_reachability && SCNetworkReachabilityGetFlags(_reachability, &flags)) [self routeChanged:flags];
    [_condition lock];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    BOOL resumed = _warpBackgrounded || now - _warpInactiveAt >= 3.0;
    BOOL online = !_reachability || !_routeKnown || (_routeFlags & kSCNetworkReachabilityFlagsReachable);
    BOOL restart = NO;
    if (_mode == OGOnegramCoreModeWARP && _warpInactiveAt > 0 && online && resumed) {
        NSTimeInterval last = _activeTunnel.lastPayloadAt;
        BOOL idle = _activeTunnel && _warpStarted <= _warpInactiveAt &&
            (last <= _warpInactiveAt || now - last > 10.0 || _activeTunnel.waitingForReply);
        restart = idle || _state == OGOnegramCoreStateFailed;
        if (restart && _state == OGOnegramCoreStateConnected && _activeTunnel.state == AWGTunnelStateConnected && [_activeTunnel roam]) {
            DLog(@"[warp] resume after %.1fs, checking the path without dropping connections", now - _warpInactiveAt);
            restart = NO;
        }
        if (restart) {
            DLog(@"[warp] resume after %.1fs, refreshing stale transport", now - _warpInactiveAt);
            [self restartWarpLocked];
        }
    }
    _warpInactiveAt = 0;
    _warpBackgrounded = NO;
    [_condition unlock];
    if (restart) [self notifyChange];
}

- (void)foreground:(NSNotification *)notification
{
    SCNetworkReachabilityFlags flags;
    if (_reachability && SCNetworkReachabilityGetFlags(_reachability, &flags)) [self routeChanged:flags];
    [_condition lock];
    if (_mode == OGOnegramCoreModeTor) {
        if (_state == OGOnegramCoreStateFailed ||
            (_warpInactiveAt > 0 && [NSDate timeIntervalSinceReferenceDate] - _warpInactiveAt > 30.0))
            [self restartTorLocked];
        _warpInactiveAt = 0;
        _warpBackgrounded = NO;
    }
    if (_mode == OGOnegramCoreModeVLESS) {
        _vlessProbeRequested = YES;
        [_condition broadcast];
    }
    if (_mode == OGOnegramCoreModeWARP && (!_routeKnown || (_routeFlags & kSCNetworkReachabilityFlagsReachable))) {
        BOOL connected = _activeTunnel.state == AWGTunnelStateConnected;
        BOOL broken = _activeTunnel && (!connected || _activeTunnel.waitingForReply);
        if (broken && connected && _state != OGOnegramCoreStateFailed && [_activeTunnel roam]) [_condition broadcast];
        else if (broken || _state == OGOnegramCoreStateFailed) [self restartWarpLocked];
        else [_condition broadcast];
    }
    [_condition unlock];
    [self notifyChange];
}

#ifndef ONEGRAM_ARMV6
- (void)startTorWorkerLocked
{
    if (_torWorkerStarted) return;
    _torWorkerStarted = YES;
    [NSThread detachNewThreadSelector:@selector(torWorker) toTarget:self withObject:nil];
}

- (BOOL)torOnlineLocked
{
    return _mode == OGOnegramCoreModeTor && (!_routeKnown || (_routeFlags & kSCNetworkReachabilityFlagsReachable));
}

- (void)setTorRouteLocked:(OGTorBridges *)bridges
{
    [_torRoute release];
    _torRoute = [[bridges.transports componentsJoinedByString:@" + "] copy];
}

- (void)torWorker
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    OGTorRuntime *runtime = [[OGTorRuntime alloc] init];
    [_condition lock];
    _torRuntime = [runtime retain];
    [_condition unlock];
    NSUInteger previous = NSNotFound;
    OGTorPlan *plan = nil;
    NSUInteger cycles = 0;
    NSUInteger attempts = 0;
    for (;;) {
        NSAutoreleasePool *iteration = [[NSAutoreleasePool alloc] init];
        [_condition lock];
        while (![self torOnlineLocked]) [_condition wait];
        NSUInteger generation = _generation;
        BOOL mobile = (_routeFlags & kSCNetworkReachabilityFlagsIsWWAN) != 0;
        if (previous != generation) {
            [plan cancel];
            [plan release];
            plan = nil;
            cycles = 0;
            attempts = 0;
        }
        previous = generation;
        _warpAttempt = ++attempts;
        _state = OGOnegramCoreStateConnecting;
        [_lastError release];
        _lastError = nil;
        [_condition unlock];
        [self notifyChange];

        if (!plan)
            plan = [[OGTorPlan alloc] initWithNetwork:[OGTorCircumvention networkKeyMobile:mobile] mobile:mobile dual:OGHasIPv6Interface()];
        NSInteger preference = 0;
        NSTimeInterval initialBudget = 60.0;
        OGTorBridges *bridges = [plan nextBridgesWithPreference:&preference budget:&initialBudget];
        [_condition lock];
        BOOL current = generation == _generation && [self torOnlineLocked];
        if (current && bridges) [self setTorRouteLocked:bridges];
        [_condition unlock];
        if (!bridges) {
            [plan release];
            plan = nil;
            ++cycles;
            [_condition lock];
            NSTimeInterval delay = MIN(60, 1 << MIN(cycles, 6)) + OGCoreRandomUniform(1000) / 1000.0;
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:delay];
            while (generation == _generation && [self torOnlineLocked] && [deadline timeIntervalSinceNow] > 0)
                [_condition waitUntilDate:deadline];
            [_condition unlock];
            [iteration drain];
            continue;
        }
        [self notifyChange];
        DLog(@"[tor] trying %@", bridges.count ? [bridges.transports componentsJoinedByString:@" + "] : @"direct connection");
        runtime.mobileNetwork = mobile;
        BOOL running = current && [runtime resumeWithBridges:bridges preference:preference];
        NSTimeInterval started = [NSDate timeIntervalSinceReferenceDate];
        NSTimeInterval lastProgress = started;
        NSUInteger progress = 0;
        BOOL stalled = NO, connected = NO;
        NSTimeInterval lastRebuild = 0;
        NSArray *transports = bridges.transports;
        BOOL quickHandshake = ![transports containsObject:@"Snowflake"] && ![transports containsObject:@"DNSTT"] &&
                              ![transports containsObject:@"meek"];
        uint64_t baseRead = 0, baseWritten = 0;
        BOOL first = YES;
        while (running) {
            NSAutoreleasePool *samplePool = [[NSAutoreleasePool alloc] init];
            OGTorStatus sample;
            if (![runtime readStatus:&sample]) {
                [samplePool drain];
                break;
            }
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            BOOL ready = sample.established && sample.port != 0 && sample.progress == 100;
            if (first) {
                baseRead = sample.received;
                baseWritten = sample.sent;
                first = NO;
            }
            if (ready || sample.progress > progress) lastProgress = now;
            NSString *phase = [NSString stringWithUTF8String:sample.phase];
            if (sample.progress != progress)
                DLog(@"[tor] bootstrap %u%% %@ after %.1fs", (unsigned)sample.progress, phase, now - started);
            progress = sample.progress;
            [_condition lock];
            if (generation != _generation || ![self torOnlineLocked]) {
                [_condition unlock];
                [samplePool drain];
                break;
            }
            BOOL wasConnected = _state == OGOnegramCoreStateConnected;
            BOOL changed = _torProgress != progress || ready != wasConnected || ![_torPhase isEqualToString:phase];
            BOOL established = ready && (!wasConnected || _torPort != sample.port);
            if (established) {
                _warpStarted = now;
                ++_warpSession;
                attempts = 0;
                cycles = 0;
                changed = YES;
            }
            _state = ready ? OGOnegramCoreStateConnected : OGOnegramCoreStateConnecting;
            _torProgress = progress;
            [_torPhase release];
            _torPhase = [phase copy];
            _torPort = ready ? sample.port : 0;
            _torSampleTime = now;
            _torIncoming = sample.received >= baseRead ? sample.received - baseRead : 0;
            _torOutgoing = sample.sent >= baseWritten ? sample.sent - baseWritten : 0;
            NSTimeInterval budget = progress < 20 && !connected ? initialBudget : (mobile ? 180.0 : 120.0);
            if (!connected && progress >= 10 && progress < 15 && quickHandshake) budget = MIN(budget, mobile ? 25.0 : 20.0);
            stalled = !ready && now - lastProgress >= budget;
            NSTimeInterval rebuildAfter = mobile ? 25.0 : 15.0;
            BOOL rebuild = !ready && !stalled && progress >= 90 && now - MAX(lastProgress, lastRebuild) >= rebuildAfter;
            if (changed) [_condition broadcast];
            [_condition unlock];
            if (rebuild) {
                lastRebuild = now;
                NSUInteger closed = [runtime closeUnbuiltCircuits];
                DLog(@"[tor] no circuit after %.0fs, rebuilding %lu pending, %.0f KB received", now - lastProgress, (unsigned long)closed,
                     (sample.received >= baseRead ? sample.received - baseRead : 0) / 1024.0);
            }
            if (established && !connected) {
                connected = YES;
                [plan connectedWithBridges:bridges fingerprints:[runtime firstHopFingerprints]
                                preference:preference socksPort:sample.port];
            }
            if (changed) [self notifyChange];
            [_condition lock];
            if (!stalled && generation == _generation && [self torOnlineLocked]) {
                NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:ready ? 2.0 : progress >= 90 ? 0.25 : 0.75];
                while (generation == _generation && [self torOnlineLocked] && [deadline timeIntervalSinceNow] > 0)
                    [_condition waitUntilDate:deadline];
            }
            running = !stalled && generation == _generation && [self torOnlineLocked];
            [_condition unlock];
            [samplePool drain];
        }
        [_condition lock];
        BOOL failed = generation == _generation && [self torOnlineLocked];
        if (failed) {
            _torPort = 0;
            _torProgress = 0;
            _state = OGOnegramCoreStateFailed;
            [_lastError release];
            NSInteger code = runtime.optionsRejected ? 4 : runtime.bridgeSetupFailed ? 3 : stalled ? 2 : 1;
            _lastError = [[NSError alloc] initWithDomain:@"OnegramTor" code:code userInfo:nil];
            [_condition broadcast];
        }
        [_condition unlock];
        if (failed) [self notifyChange];
        if (failed && !connected && !bridges.count && !runtime.optionsRejected) [plan directFailed];
        else if (failed && !connected && bridges.count) [plan failedWithBridges:bridges];
        if (![runtime pause]) DLog(@"[tor] controller closed during suspension");
        if (connected) {
            [plan release];
            plan = nil;
        }
        if (failed) {
            [_condition lock];
            NSTimeInterval delay = stalled ? 0.5 : MIN(60, 1 << MIN(attempts, 6)) + OGCoreRandomUniform(1000) / 1000.0;
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:delay];
            while (generation == _generation && [self torOnlineLocked] && [deadline timeIntervalSinceNow] > 0)
                [_condition waitUntilDate:deadline];
            [_condition unlock];
        }
        [iteration drain];
    }
    [plan release];
    [runtime release];
    [pool drain];
}
#endif

static BOOL OGCoreListenerIsLost(int failure)
{
    return failure == ECONNABORTED || failure == EINVAL || failure == EBADF || failure == ENOTSOCK || failure == ENOTCONN;
}

- (BOOL)openListenerOnPort:(uint16_t)port
{
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    int reuse = 1;
    if (fd >= 0 && port) setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
    struct sockaddr_in address;
    memset(&address, 0, sizeof(address));
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t length = sizeof(address);
    if (fd < 0 || bind(fd, (struct sockaddr *)&address, length) != 0 ||
        listen(fd, 32) != 0 || getsockname(fd, (struct sockaddr *)&address, &length) != 0) {
        int failure = errno;
        if (fd >= 0) close(fd);
        errno = failure;
        return NO;
    }
    _listener = fd;
    _socksPort = ntohs(address.sin_port);
    return YES;
}

- (void)startListener
{
    if (_acceptingClients) return;
    if (![self openListenerOnPort:0]) {
        int failure = errno;
        _state = OGOnegramCoreStateFailed;
        [_lastError release];
        _lastError = [[NSError errorWithDomain:NSPOSIXErrorDomain code:failure userInfo:nil] retain];
        return;
    }
    _acceptingClients = YES;
    [NSThread detachNewThreadSelector:@selector(acceptClients) toTarget:self withObject:nil];
}

- (BOOL)restoreListener
{
    [_condition lock];
    uint16_t port = _socksPort;
    if (_listener >= 0) close(_listener);
    _listener = -1;
    BOOL restored = [self openListenerOnPort:port] || [self openListenerOnPort:0];
    BOOL moved = restored && _socksPort != port;
    [_condition unlock];
    DLog(@"[core] listener restored=%d moved=%d", restored, moved);
    if (moved) [self notifyChange];
    return restored;
}

- (void)acceptClients
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    for (;;) {
        NSAutoreleasePool *iteration = [[NSAutoreleasePool alloc] init];
        [_condition lock];
        while (_clientCount >= 32) [_condition wait];
        [_condition unlock];
        int fd = accept(_listener, NULL, NULL);
        if (fd < 0) {
            int failure = errno;
            if (failure != EINTR && !(OGCoreListenerIsLost(failure) && [self restoreListener])) {
                [_condition lock];
                [_condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]];
                [_condition unlock];
            }
            [iteration drain];
            continue;
        }
        [_condition lock];
        BOOL canServe = _mode == OGOnegramCoreModeWARP || _mode == OGOnegramCoreModeVLESS;
        [_condition unlock];
        if (!canServe || OGCoreSocketPrepare(fd) < 0) {
            close(fd);
            [iteration drain];
            continue;
        }
        struct timeval timeout = {20, 0};
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
        [_condition lock];
        _clientCount++;
        [_condition unlock];
        NSThread *thread = [[NSThread alloc] initWithTarget:self selector:@selector(serveClient:) object:[NSNumber numberWithInt:fd]];
        [thread setStackSize:256 * 1024];
        [thread start];
        [thread release];
        [iteration drain];
    }
    [pool drain];
}

- (void)serveClient:(NSNumber *)number
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int fd = [number intValue];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:25];
    [_condition lock];
    NSUInteger generation = _generation;
    while (!_activeTunnel && !_activeVLESS && (_mode == OGOnegramCoreModeWARP || _mode == OGOnegramCoreModeVLESS) &&
           generation == _generation && [deadline timeIntervalSinceNow] > 0)
        [_condition waitUntilDate:deadline];
    AWGTunnel *tunnel = generation == _generation && _mode == OGOnegramCoreModeWARP ? [_activeTunnel retain] : nil;
    OGVLESSTunnel *vlessTunnel = generation == _generation && _mode == OGOnegramCoreModeVLESS ? [_activeVLESS retain] : nil;
    [_condition unlock];
    if (tunnel) [tunnel handleSOCKSClient:fd];
    else if (vlessTunnel) [vlessTunnel handleSOCKSClient:fd];
    else close(fd);
    [vlessTunnel release];
    [tunnel release];
    [_condition lock];
    _clientCount--;
    [_condition broadcast];
    [_condition unlock];
    [pool drain];
}

static const NSTimeInterval kVLESSProbeInterval = 30.0;

- (void)runVLESSGeneration:(NSUInteger)generation
{
    [_condition lock];
    if (generation != _generation || _mode != OGOnegramCoreModeVLESS) { [_condition unlock]; return; }
    [self startListener];
    NSError *error = _socksPort ? nil : [[_lastError retain] autorelease];
    _state = OGOnegramCoreStateConnecting;
    _vlessProbeRequested = NO;
    [_condition unlock];
    [self notifyChange];
    OGVLESSTunnel *vlessTunnel = [[OGVLESSTunnel alloc] init];
    [_condition lock];
    if (generation != _generation || _mode != OGOnegramCoreModeVLESS) {
        [_condition unlock];
        [vlessTunnel release];
        return;
    }
    _pendingVLESS = [vlessTunnel retain];
    [_condition unlock];
    BOOL connected = !error && [vlessTunnel startWithError:&error];
    [_condition lock];
    [_pendingVLESS release];
    _pendingVLESS = nil;
    if (generation == _generation && _mode == OGOnegramCoreModeVLESS) {
        if (connected) _activeVLESS = [vlessTunnel retain];
        _state = connected ? OGOnegramCoreStateConnected : OGOnegramCoreStateFailed;
        [_lastError release];
        _lastError = [error retain];
        [_condition broadcast];
    }
    [_condition unlock];
    [self notifyChange];
    [_condition lock];
    NSTimeInterval nextProbeAt = [NSDate timeIntervalSinceReferenceDate] + kVLESSProbeInterval;
    while (connected && generation == _generation && _mode == OGOnegramCoreModeVLESS && vlessTunnel.connected) {
        NSAutoreleasePool *iteration = [[NSAutoreleasePool alloc] init];
        [_condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]];
        if ((_vlessProbeRequested || vlessTunnel.needsCheck || [NSDate timeIntervalSinceReferenceDate] >= nextProbeAt) && generation == _generation &&
            (!vlessTunnel.usesPublicServers || OGCoreSocketHasNetwork())) {
            _vlessProbeRequested = NO;
            [_condition unlock];
            if ([vlessTunnel checkHealth] && vlessTunnel.usesPublicServers) [[OGPublicServers shared] prepareReserve];
            nextProbeAt = [NSDate timeIntervalSinceReferenceDate] + kVLESSProbeInterval;
            [_condition lock];
        }
        [iteration drain];
    }
    if (_activeVLESS == vlessTunnel) {
        [_activeVLESS release]; _activeVLESS = nil;
        if (generation == _generation) {
            _state = OGOnegramCoreStateFailed;
            [_lastError release];
            _lastError = [[NSError errorWithDomain:@"Onegram.VLESS" code:3 userInfo:
                [NSDictionary dictionaryWithObject:@"Соединение VLESS прервано. Повторный выбор сервера…" forKey:NSLocalizedDescriptionKey]] retain];
        }
    }
    [_condition unlock];
    [vlessTunnel stop];
    [self notifyChange];
    [_condition lock];
    NSDate *retryAt = [NSDate dateWithTimeIntervalSinceNow:connected ? (vlessTunnel.usesPublicServers ? 0 : 2) : 10];
    while (generation == _generation && _mode == OGOnegramCoreModeVLESS && !_vlessProbeRequested && [retryAt timeIntervalSinceNow] > 0)
        [_condition waitUntilDate:retryAt];
    _vlessProbeRequested = NO;
    [_condition unlock];
    [vlessTunnel release];
}

- (void)vlessWorker
{
    for (;;) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        [_condition lock];
        while (_mode != OGOnegramCoreModeVLESS) [_condition wait];
        NSUInteger generation = _generation;
        [_condition unlock];
        if (OGCoreSocketHasNetwork()) [self runVLESSGeneration:generation];
        else {
            [_condition lock];
            if (generation == _generation) [_condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:3]];
            [_condition unlock];
        }
        [pool drain];
    }
}

static unsigned int OGWarpConnectSeconds(NSString *key, AWGWarpTransport transport, NSUInteger attempts, BOOL mobile)
{
    if (transport == AWGWarpTransportWireGuard) return OGWarpWireGuardSeconds;
    unsigned int limit = mobile ? 14 : 10;
    if (attempts >= OGWarpQuickAttempts) return limit;
    unsigned int floorSeconds = mobile ? 7 : 5;
    double previous = [[NSUserDefaults standardUserDefaults] doubleForKey:key];
    if (previous <= 0 || previous >= limit) return attempts == 0 ? limit : floorSeconds;
    return MIN(limit, MAX(floorSeconds, (unsigned int)(previous * 3.0 + 2.0)));
}

static int OGWarpVerificationReceive(void *context, const uint8_t *bytes, size_t length, int64_t expected)
{
    (void)bytes;
    (void)expected;
    *(uint64_t *)context += length;
    return 0;
}

- (void)verifyWarpPath:(NSNumber *)number
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [_condition lock];
    uint16_t port = [number unsignedIntegerValue] == _generation && _mode == OGOnegramCoreModeWARP ? _socksPort : 0;
    [_condition unlock];
    if (port) {
        uint64_t received = 0;
        OGCoreFetchRequest request;
        OGCoreFetchHead head;
        memset(&request, 0, sizeof(request));
        memset(&head, 0, sizeof(head));
        request.host = "speed.cloudflare.com";
        request.port = 80;
        request.path = "/__down?bytes=98304";
        request.cleartext = 1;
        request.idleTimeoutSeconds = 10;
        request.maximumBodyLength = 131072;
        request.receiveBody = OGWarpVerificationReceive;
        request.context = &received;
        request.socksPort = port;
        OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
        DLog(@"[warp] path check: status %d, HTTP %d, %llu bytes", (int)status, head.statusCode, received);
        [_condition lock];
        [_condition broadcast];
        [_condition unlock];
    }
    [pool drain];
}

- (void)worker
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    AWGConfig *config = nil;
    AWGTunnel *tunnel = nil;
    OGMASQUEIdentity *masqueIdentity = nil;
    NSTimeInterval wireGuardEnrollAfter = 0;
    NSTimeInterval masqueEnrollAfter = 0;
    NSUInteger masqueEnrollFailures = 0;
    NSUInteger attempts = 0;
    NSUInteger planGeneration = NSNotFound;
    NSUInteger silentRaces = 0;
    NSTimeInterval identityRenewAfter = 0;
    for (;;) {
        NSAutoreleasePool *iteration = [[NSAutoreleasePool alloc] init];
        [_condition lock];
        while (_mode != OGOnegramCoreModeWARP ||
               (_reachability && _routeKnown && !(_routeFlags & kSCNetworkReachabilityFlagsReachable)))
            [_condition wait];
        NSUInteger generation = _generation;
        BOOL mobile = [self warpMobileLocked];
        if (generation != planGeneration) {
            [self resetWarpPlans];
            planGeneration = generation;
            [config release];
            config = nil;
            attempts = 0;
            wireGuardEnrollAfter = 0;
            masqueEnrollAfter = 0;
            masqueEnrollFailures = 0;
        }
        [self startListener];
        _warpAttempt = attempts + 1;
        NSError *error = _socksPort ? nil : [[_lastError retain] autorelease];
        _state = OGOnegramCoreStateConnecting;
        [_lastError release];
        _lastError = nil;
        [_condition unlock];
        [self notifyChange];
        NSString *stage = error ? @"OnegramCore.WarpNetwork" : @"OnegramCore.WarpStorage";
        if (!config && !error && [NSDate timeIntervalSinceReferenceDate] >= wireGuardEnrollAfter) {
            config = [OGLoadWarpConfig(&error) retain];
            if (!config && !masqueIdentity) masqueIdentity = [OGLoadMASQUEIdentity() retain];
            if (!config && masqueIdentity && attempts == 0) {
                wireGuardEnrollAfter = [NSDate timeIntervalSinceReferenceDate] + 30;
            } else if (!config && (!error || [[error domain] isEqualToString:@"OnegramWARP"])) {
                stage = @"OnegramCore.WarpRegistration";
                error = nil;
                config = [[AWGWarpRegistrar generateConfigWithError:&error] retain];
                if (config) stage = @"OnegramCore.WarpStorage";
                if (config && !OGSaveWarpConfig(config, &error)) {
                    [config release];
                    config = nil;
                }
            }
            if (config) {
                [self resetWarpPlans];
            } else if (wireGuardEnrollAfter <= [NSDate timeIntervalSinceReferenceDate]) {
                wireGuardEnrollAfter = [NSDate timeIntervalSinceReferenceDate] + 60;
                DLog(@"[warp] WireGuard unavailable (%@/%ld), checking MASQUE", [error domain], (long)[error code]);
            }
        }
        if (config && silentRaces >= OGWarpSilentRaces && [NSDate timeIntervalSinceReferenceDate] >= identityRenewAfter) {
            NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
            NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - [defaults doubleForKey:OGWarpIdentityRenewedKey];
            if (age < 0 || age >= OGWarpIdentityRenewInterval) {
                DLog(@"[warp] no WARP server answers this identity, registering a new one");
                NSError *renewError = nil;
                AWGConfig *renewed = [AWGWarpRegistrar generateConfigWithError:&renewError];
                if (renewed && OGSaveWarpConfig(renewed, &renewError)) {
                    [config release];
                    config = [renewed retain];
                    [self resetWarpPlans];
                    [defaults setDouble:[NSDate timeIntervalSinceReferenceDate] forKey:OGWarpIdentityRenewedKey];
                    [defaults synchronize];
                    silentRaces = 0;
                } else {
                    identityRenewAfter = [NSDate timeIntervalSinceReferenceDate] + OGWarpIdentityRenewRetry;
                    DLog(@"[warp] unable to renew the WARP identity: %@", [renewError localizedDescription]);
                }
            }
        }
        [_condition lock];
        BOOL current = generation == _generation && _mode == OGOnegramCoreModeWARP;
        [_condition unlock];
        NSString *timingKey = nil;
        NSTimeInterval started = 0;
        NSTimeInterval elapsed = 0;
        BOOL attempted = NO;
        BOOL masqueRejected = NO;
        BOOL raced = NO;
        AWGWarpTransport transport = AWGWarpTransportWireGuard;
        NSString *masqueRoute = nil;
        NSArray *candidates = nil;
        OGWarpCompanion *companion = nil;
        AWGWarpEndpointPlan *plan = [self warpPlanForConfig:config mobile:mobile];
        if (current && self.socksPort) {
            @synchronized(plan) {
                while (!config && [plan upcomingTransport] == AWGWarpTransportWireGuard) [plan skipUnavailableTransport];
            }
            if (([plan upcomingTransport] != AWGWarpTransportWireGuard || config) && !masqueIdentity) {
                masqueIdentity = [OGLoadMASQUEIdentity() retain];
                if (!masqueIdentity && [plan upcomingTransport] != AWGWarpTransportWireGuard &&
                    [NSDate timeIntervalSinceReferenceDate] >= masqueEnrollAfter) {
                    NSError *enrollError = nil;
                    masqueIdentity = [[AWGWarpRegistrar enrollMASQUEWithSocksPort:0 socketOpener:nil error:&enrollError] retain];
                    if (masqueIdentity) {
                        masqueEnrollFailures = 0;
                        NSError *saveError = nil;
                        if (!OGWarpKeychainArchive(OGWarpMASQUEKeychainAccount, masqueIdentity, &saveError))
                            DLog(@"[warp] unable to keep the MASQUE identity: %@", [saveError localizedDescription]);
                    } else {
                        NSTimeInterval retry = MIN(OGWarpMASQUEEnrollRetryLimit, OGWarpMASQUEEnrollRetry * (1 << MIN(masqueEnrollFailures, 5)));
                        masqueEnrollFailures++;
                        masqueEnrollAfter = [NSDate timeIntervalSinceReferenceDate] + retry;
                        DLog(@"[warp] MASQUE enrollment failed, next try in %.0fs: %@", retry, [enrollError localizedDescription]);
                        if (enrollError) {
                            stage = @"OnegramCore.WarpRegistration";
                            error = enrollError;
                        }
                    }
                }
            }
            @synchronized(plan) {
                while (config && !masqueIdentity && [plan upcomingTransport] != AWGWarpTransportWireGuard) [plan skipUnavailableTransport];
            }
            if (config || masqueIdentity) {
                stage = @"OnegramCore.WarpNetwork";
                error = nil;
                @synchronized(plan) {
                    transport = [plan upcomingTransport];
                    if (transport == AWGWarpTransportWireGuard) {
                        candidates = [plan wireGuardCandidates:config count:OGWarpRaceWidth];
                        if (masqueIdentity && ![plan transportResting:AWGWarpTransportMASQUEHTTP2]) {
                            NSDictionary *route = [plan chooseMASQUERoute:OGMASQUEHosts(masqueIdentity, NO) http3:NO];
                            if (route) {
                                companion = [[[OGWarpCompanion alloc] init] autorelease];
                                companion->generation = generation;
                                companion->route = [[route objectForKey:@"route"] copy];
                                companion->tunnel = [[AWGTunnel alloc] initWithMASQUEIdentity:masqueIdentity
                                    transport:OGMASQUETransportHTTP2 host:[route objectForKey:@"host"]
                                    port:[[route objectForKey:@"port"] unsignedShortValue] serverName:[route objectForKey:@"serverName"]];
                            }
                        }
                    } else {
                        BOOL http3 = transport == AWGWarpTransportMASQUEHTTP3;
                        NSDictionary *route = [plan chooseMASQUERoute:OGMASQUEHosts(masqueIdentity, http3) http3:http3];
                        NSString *host = [route objectForKey:@"host"];
                        uint16_t masquePort = [[route objectForKey:@"port"] unsignedShortValue];
                        masqueRoute = [route objectForKey:@"route"];
                        DLog(@"[warp] %@ %@ port %u, %@", mobile ? @"mobile" : @"wifi",
                             [host rangeOfString:@":"].location == NSNotFound ? @"IPv4" : @"IPv6", (unsigned)masquePort,
                             [route objectForKey:@"serverName"]);
                        tunnel = [[AWGTunnel alloc] initWithMASQUEIdentity:masqueIdentity
                            transport:(http3 ? OGMASQUETransportHTTP3 : OGMASQUETransportHTTP2) host:host port:masquePort
                            serverName:[route objectForKey:@"serverName"]];
                    }
                }
                if (transport == AWGWarpTransportWireGuard) tunnel = [[AWGTunnel alloc] initWithConfigs:candidates];
                attempted = YES;
                timingKey = [NSString stringWithFormat:@"%@.setup.%ld", OGWarpFamilyName(mobile), (long)transport];
                tunnel.connectSeconds = OGWarpConnectSeconds(timingKey, transport, attempts, mobile);
                tunnel.mobileNetwork = mobile;
                tunnel.delegate = self;
                tunnel.startsSOCKSListener = NO;
                if (transport == AWGWarpTransportWireGuard) {
                    tunnel.roamingCandidates = ^NSArray *(AWGConfig *currentConfig) {
                        return [self warpRoamingCandidates:currentConfig];
                    };
                }
                if (companion) {
                    companion->tunnel.mobileNetwork = mobile;
                    companion->tunnel.connectSeconds = OGWarpConnectSeconds([NSString stringWithFormat:@"%@.setup.%ld",
                        OGWarpFamilyName(mobile), (long)AWGWarpTransportMASQUEHTTP2], AWGWarpTransportMASQUEHTTP2, attempts, mobile);
                    companion->tunnel.delegate = self;
                    companion->tunnel.startsSOCKSListener = NO;
                    [NSThread detachNewThreadSelector:@selector(runWarpCompanion:) toTarget:self withObject:companion];
                }
                started = [NSDate timeIntervalSinceReferenceDate];
                DLog(@"[warp] attempt %lu, %@, budget %us", (unsigned long)(attempts + 1),
                     mobile ? @"mobile" : @"wifi", tunnel.connectSeconds);
                [_condition lock];
                current = generation == _generation && _mode == OGOnegramCoreModeWARP;
                [_condition unlock];
                BOOL ok = current && [tunnel startWithError:&error cancelled:^BOOL{
                    [_condition lock];
                    BOOL cancelled = generation != _generation || _mode != OGOnegramCoreModeWARP || (companion && companion->succeeded);
                    [_condition unlock];
                    return cancelled;
                }];
                BOOL answered = ok;
                raced = transport == AWGWarpTransportWireGuard && current;
                NSArray *raceOutcomes = raced ? tunnel.raceOutcomes : nil;
                if (!ok) {
                    [tunnel stop];
                    masqueRejected = tunnel.masqueIdentityRejected;
                }
                if (companion) {
                    [_condition lock];
                    if (ok) companion->cancelled = YES;
                    [_condition broadcast];
                    while (!companion->finished) [_condition wait];
                    [_condition unlock];
                    if (companion->tunnel.masqueIdentityRejected) masqueRejected = YES;
                    if (ok && companion->succeeded) [companion->tunnel stop];
                    if (!ok && companion->succeeded) {
                        DLog(@"[warp] MASQUE HTTP/2 connected first");
                        [tunnel release];
                        tunnel = [companion->tunnel retain];
                        transport = AWGWarpTransportMASQUEHTTP2;
                        masqueRoute = companion->route;
                        timingKey = [NSString stringWithFormat:@"%@.setup.%ld", OGWarpFamilyName(mobile), (long)transport];
                        ok = YES;
                        error = nil;
                    }
                }
                [_condition lock];
                BOOL online = !_reachability || !_routeKnown || (_routeFlags & kSCNetworkReachabilityFlagsReachable);
                BOOL interrupted = generation != _generation || _mode != OGOnegramCoreModeWARP;
                [_condition unlock];
                if (raced && answered) silentRaces = 0;
                else if (raced && online && !interrupted && !(companion && companion->succeeded)) ++silentRaces;
                if (raced && online) {
                    @synchronized(plan) {
                        [plan noteRace:candidates outcomes:raceOutcomes ?: [NSArray array]];
                        if (companion && companion->finished && !companion->succeeded && !companion->cancelled && !masqueRejected)
                            [plan noteMASQUERoute:companion->route working:NO cut:NO];
                    }
                }
                if (!ok) {
                    [tunnel release];
                    tunnel = nil;
                }
            }
        }
        [_condition lock];
        current = generation == _generation && _mode == OGOnegramCoreModeWARP;
        if (current) {
            if (tunnel) {
                _warpStarted = [NSDate timeIntervalSinceReferenceDate];
                elapsed = _warpStarted - started;
                ++_warpSession;
                [_warpEndpoint release];
                _warpEndpoint = [tunnel.config.peerEndpoint copy];
                DLog(@"[warp] transport ready in %.2fs, waiting for traffic", elapsed);
            }
            _activeTunnel = [tunnel retain];
            _state = tunnel ? OGOnegramCoreStateConnected : OGOnegramCoreStateFailed;
            [_lastError release];
            _lastError = nil;
            if (!tunnel && error) {
                if (masqueRejected) stage = @"OnegramCore.WarpIdentity";
                NSMutableDictionary *details = [NSMutableDictionary dictionaryWithDictionary:[error userInfo] ?: [NSDictionary dictionary]];
                [details setObject:stage forKey:@"OGWarpStage"];
                [details setObject:[error localizedDescription] forKey:NSLocalizedDescriptionKey];
                [details setObject:error forKey:NSUnderlyingErrorKey];
                _lastError = [[NSError alloc] initWithDomain:[error domain] code:[error code] userInfo:details];
                DLog(@"[warp] %@ failed (%@/%ld)", stage, [error domain], (long)[error code]);
            }
            [_condition broadcast];
        }
        [_condition unlock];
        [self notifyChange];
        BOOL confirmed = NO;
        BOOL verified = NO;
        [_condition lock];
        while (tunnel && generation == _generation && _mode == OGOnegramCoreModeWARP &&
               tunnel.state == AWGTunnelStateConnected) {
            if (!confirmed && tunnel.trafficConfirmed) {
                confirmed = YES;
                BOOL confirmedMobile = [self warpMobileLocked];
                [_condition unlock];
                attempts = 0;
                AWGConfig *working = tunnel.config;
                AWGWarpEndpointPlan *workingPlan = [self warpPlanForConfig:working mobile:confirmedMobile];
                @synchronized(workingPlan) {
                    if (transport == AWGWarpTransportWireGuard) [workingPlan noteWorkingConfig:working];
                    else [workingPlan noteMASQUERoute:masqueRoute working:YES cut:NO];
                }
                if (elapsed > 0 && elapsed < 30)
                    [[NSUserDefaults standardUserDefaults] setDouble:elapsed forKey:timingKey];
                if (transport == AWGWarpTransportWireGuard) OGSaveWarpConfig(working, NULL);
                [_condition lock];
                continue;
            }
            if (!confirmed && !verified && [NSDate timeIntervalSinceReferenceDate] - _warpStarted >= OGWarpVerificationDelay) {
                verified = YES;
                [NSThread detachNewThreadSelector:@selector(verifyWarpPath:) toTarget:self withObject:[NSNumber numberWithUnsignedInteger:generation]];
            }
            NSDate *deadline = [[NSDate alloc] initWithTimeIntervalSinceNow:(confirmed ? 30 : 1)];
            [_condition waitUntilDate:deadline];
            [deadline release];
        }
        BOOL lost = tunnel && _activeTunnel == tunnel;
        if (lost) {
            [_activeTunnel release];
            _activeTunnel = nil;
            _state = OGOnegramCoreStateConnecting;
        }
        [_condition unlock];
        if (lost) [self notifyChange];
        [tunnel stop];
        if (tunnel.masqueIdentityRejected) masqueRejected = YES;
        BOOL cut = tunnel.pathCut;
        uint64_t carried = 0;
        [tunnel getReceivedBytes:&carried sentBytes:NULL];
        BOOL froze = cut && transport != AWGWarpTransportWireGuard && masqueRoute && carried >= OGWarpFrozenRouteBytes;
        AWGConfig *lastConfig = [[tunnel.config retain] autorelease];
        [tunnel release];
        tunnel = nil;
        [_condition lock];
        current = generation == _generation && _mode == OGOnegramCoreModeWARP;
        [_condition unlock];
        if (masqueRejected && current) {
            DLog(@"[warp] Cloudflare no longer accepts the MASQUE key, enrolling a new one next time");
            OGDeleteMASQUEIdentity();
            [masqueIdentity release];
            masqueIdentity = nil;
        }
        [_condition lock];
        if (generation == _generation && _mode == OGOnegramCoreModeWARP) {
            BOOL online = !_reachability || !_routeKnown || (_routeFlags & kSCNetworkReachabilityFlagsReachable);
            [_condition unlock];
            if (attempted && !confirmed) {
                @synchronized(plan) {
                    if (online && !masqueRejected && cut) {
                        if (transport == AWGWarpTransportWireGuard) [plan noteCutConfig:lastConfig];
                        else if (froze) [plan noteMASQUERouteFroze:masqueRoute];
                        else [plan noteMASQUERoute:masqueRoute working:NO cut:YES];
                    } else if (online && !masqueRejected && transport != AWGWarpTransportWireGuard) {
                        [plan noteMASQUERoute:masqueRoute working:NO cut:NO];
                    }
                    if (online && !masqueRejected) {
                        if (!froze) [plan advanceTransport];
                    } else {
                        [plan skipUnavailableTransport];
                    }
                }
            }
            [_condition lock];
            attempts = confirmed || (froze && online && !masqueRejected) ? 0 : attempts + 1;
            NSTimeInterval delay = online && (config || masqueIdentity) && attempts <= OGWarpQuickAttempts ? 0.5 : MIN(30, 2 * MIN(MAX(attempts, 1), 15));
            if (!config && !masqueIdentity && wireGuardEnrollAfter > 0 && masqueEnrollAfter > 0)
                delay = MAX(delay, MIN(wireGuardEnrollAfter, masqueEnrollAfter) - [NSDate timeIntervalSinceReferenceDate]);
            NSDate *retryAt = [NSDate dateWithTimeIntervalSinceNow:delay];
            while (generation == _generation && _mode == OGOnegramCoreModeWARP && [retryAt timeIntervalSinceNow] > 0)
                [_condition waitUntilDate:retryAt];
        }
        [_condition unlock];
        [iteration drain];
    }
    [config release];
    [masqueIdentity release];
    [pool drain];
}

@end
