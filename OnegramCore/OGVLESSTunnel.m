#import "OGVLESSTunnel.h"
#import "OGPublicServers.h"
#import "VLESSConfig.h"
#import "VLESSChain.h"
#import "VLESSSelector.h"
#import "VLESSSession.h"
#import "VLESSSubscriptions.h"
#import "OGCoreSOCKS.h"
#import "OGCoreSocket.h"
#import "AWGTunnel.h"
#include <unistd.h>
#include <sys/socket.h>

static const NSUInteger OGVLESSRelayFailureLimit = 3;
static const NSTimeInterval OGVLESSRecheckInterval = 5.0;
static const NSTimeInterval OGVLESSReplacementWait = 20.0;
static const NSTimeInterval OGVLESSPageInterval = 600.0;
static const NSTimeInterval OGVLESSVideoRetryInterval = 90.0;

@implementation OGVLESSTunnel {
    VLESSConfig *_config;
    NSString *_route;
    AWGTunnel *_wireGuard;
    VLESSSelector *_selector;
    NSMutableSet *_sessions;
    NSMutableSet *_clients;
    BOOL _connected;
    BOOL _stopped;
    NSUInteger _relayFailures;
    NSCondition *_replacement;
    BOOL _replacing;
    BOOL _public;
    BOOL _needsCheck;
    NSTimeInterval _answeredAt;
    NSTimeInterval _pageLoadedAt;
}

- (id)init {
    self = [super init];
    if (self) {
        _clients = [[NSMutableSet alloc] init];
        _sessions = [[NSMutableSet alloc] init];
        _selector = [[VLESSSelector alloc] init];
        _replacement = [[NSCondition alloc] init];
        _public = [OGPublicServers enabled];
    }
    return self;
}

- (void)dealloc {
    [self stop];
    [_wireGuard release];
    [_config release];
    [_route release];
    [_selector release];
    [_sessions release];
    [_clients release];
    [_replacement release];
    [super dealloc];
}

- (BOOL)connected { @synchronized (self) { return _connected; } }
- (BOOL)needsCheck { @synchronized (self) { return _needsCheck || (_public && !_pageLoadedAt); } }
- (BOOL)usesPublicServers { return _public; }
- (BOOL)stopped { @synchronized (self) { return _stopped; } }
- (NSString *)serverName { @synchronized (self) { return [[_config.name retain] autorelease]; } }
- (BOOL)supportsDatagrams { @synchronized (self) { return !_config || [_config supportsDatagrams]; } }

- (OGVLESSFailure)failureOfConfigs:(NSArray *)configs {
    if (configs.count > 1) return OGVLESSFailureEveryServer;
    VLESSConfig *config = [configs lastObject];
    OGCoreSocketAddress address;
    OGCoreConnectFailure failure = OGCoreConnectOK;
    BOOL missing = config.host.length && ![VLESSChain relayLineForConfig:config] && !OGCoreSocketResolve([config.host UTF8String], config.port, 3.0, &address, 1, &failure) && failure == OGCoreConnectNoAddress;
    return missing ? OGVLESSFailureAddressMissing : OGVLESSFailureNoAnswer;
}

- (BOOL)startPublicWithError:(NSError **)error {
    OGPublicServers *servers = [OGPublicServers shared];
    VLESSConfig *config = [servers chooseServerWithCancellation:^BOOL{ return [self stopped]; }];
    @synchronized (self) {
        if (config && !_stopped) {
            _config = [config retain];
            _connected = YES;
        }
        if (!_connected && error)
            *error = [NSError errorWithDomain:@"Onegram.VLESS" code:servers.hasServers ? OGVLESSFailurePublicServers : OGVLESSFailurePublicLists userInfo:nil];
        return _connected;
    }
}

- (void)setReplacing:(BOOL)replacing {
    [_replacement lock];
    _replacing = replacing;
    [_replacement broadcast];
    [_replacement unlock];
}

- (void)waitForReplacement {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:OGVLESSReplacementWait];
    [_replacement lock];
    while (_replacing && [_replacement waitUntilDate:limit]) continue;
    [_replacement unlock];
}

- (BOOL)replaceServer {
    VLESSConfig *previous;
    @synchronized (self) { previous = [[_config retain] autorelease]; }
    [self setReplacing:YES];
    VLESSConfig *config = [[OGPublicServers shared] replaceServer:previous cancellation:^BOOL{ return [self stopped]; }];
    BOOL replaced;
    @synchronized (self) {
        if (config && !_stopped) {
            [_config release];
            _config = [config retain];
        } else _connected = NO;
        _relayFailures = 0;
        _needsCheck = NO;
        _pageLoadedAt = 0;
        replaced = _connected;
    }
    [self setReplacing:NO];
    return replaced;
}

- (BOOL)serverAnswers:(VLESSConfig *)config {
    VLESSSession *session = [[VLESSSession alloc] initWithConfig:config];
    @synchronized (self) { [_sessions addObject:session]; }
    BOOL answers = [session probeTelegramWithTimeout:8 latencyMillis:NULL] == VLProbeOK;
    if (!answers && ![self stopped]) answers = [session probeTelegramWithTimeout:8 latencyMillis:NULL] == VLProbeOK;
    if (!answers && ![self stopped]) OGCoreLog(@"[public] server does not answer: %@", session.lastFailure ?: @"-");
    @synchronized (self) { [_sessions removeObject:session]; }
    [session release];
    return answers;
}

- (BOOL)checkPublicHealth {
    OGPublicServers *servers = [OGPublicServers shared];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    VLESSConfig *config;
    BOOL failing, loadsPage;
    @synchronized (self) {
        if (_stopped || !_connected) return NO;
        config = [[_config retain] autorelease];
        failing = _needsCheck;
        loadsPage = !failing && !servers.restricted && (now < _pageLoadedAt || now - _pageLoadedAt >= OGVLESSPageInterval);
    }
    if (failing) OGCoreLog(@"[public] several connections were not opened, checking the server");
    BOOL pageLoaded = loadsPage && [servers serverLoadsPages:config cancellation:^BOOL{ return [self stopped]; }];
    BOOL healthy = pageLoaded || [self serverAnswers:config];
    if (!healthy && !OGCoreSocketHasNetwork()) return NO;
    if (!healthy) return [self stopped] ? NO : [self replaceServer];
    @synchronized (self) {
        _relayFailures = 0;
        _needsCheck = NO;
        _answeredAt = [NSDate timeIntervalSinceReferenceDate];
        if (pageLoaded || (!loadsPage && !_pageLoadedAt)) _pageLoadedAt = now;
        else if (loadsPage) _pageLoadedAt = now - OGVLESSPageInterval + OGVLESSVideoRetryInterval;
    }
    if (loadsPage) [self checkVideoOnServer:config];
    return YES;
}

- (void)checkVideoOnServer:(VLESSConfig *)config {
    BOOL (^cancelled)(void) = ^BOOL{ return [self stopped]; };
    OGPublicServers *servers = [OGPublicServers shared];
    if ([servers serverPlaysVideo:config cancellation:cancelled] || cancelled()) return;
    VLESSConfig *better = [servers videoServerInsteadOf:config cancellation:cancelled];
    @synchronized (self) {
        if (_stopped || config != _config) return;
        if (better) {
            for (VLESSSession *session in _sessions)
                if (session.config == config) [session cancel];
            [_config release];
            _config = [better retain];
            _relayFailures = 0;
        } else _pageLoadedAt -= OGVLESSPageInterval - OGVLESSVideoRetryInterval;
    }
}

- (BOOL)startWithError:(NSError **)error {
    if (_public) return [self startPublicWithError:error];
    VLESSSubscriptions *subscriptions = [VLESSSubscriptions shared];
    if (subscriptions.storageError) { if (error) *error = subscriptions.storageError; return NO; }
    [subscriptions refreshIfStale];
    NSMutableArray *configs = [NSMutableArray array];
    NSString *selectedLine = subscriptions.selectedLine;
    for (NSString *line in [subscriptions allLines]) {
        if (selectedLine && ![selectedLine isEqualToString:line]) continue;
        VLESSConfig *config = [VLESSConfig configFromURI:line];
        if (config) [configs addObject:config];
    }
    VLESSSelector *selector = _selector;
    VLESSConfig *selected = [selector chooseWorkingFrom:configs timeout:8];
    AWGTunnel *wireGuard = nil;
    NSError *wireGuardError = nil;
    if (selected.protocol == VLProtocolWireGuard) {
        wireGuard = [[AWGTunnel alloc] initWithConfig:[selected wireGuardConfig]];
        wireGuard.startsSOCKSListener = NO;
        if (![wireGuard startWithError:&wireGuardError]) {
            [wireGuard stop];
            [wireGuard release];
            wireGuard = nil;
            selected = nil;
        }
    }
    NSString *description = configs.count == 1 && selector.lastFailure.length ? selector.lastFailure : selector.lastReport;
    OGVLESSFailure failure = selected ? OGVLESSFailureNoAnswer : [self failureOfConfigs:configs];
    @synchronized (self) {
        if (wireGuard && !_stopped) _wireGuard = [wireGuard retain];
        else [wireGuard stop];
        [wireGuard release];
        if (selected && !_stopped) {
            _config = [selected retain];
            _route = [[VLESSChain routeForConfig:selected] copy];
            _connected = YES;
        }
        if (!_connected && error)
            *error = wireGuardError ?: [NSError errorWithDomain:@"Onegram.VLESS" code:failure userInfo:
                [NSDictionary dictionaryWithObject:description forKey:NSLocalizedDescriptionKey]];
        return _connected;
    }
}

- (BOOL)keepsServerOf:(VLESSSubscriptions *)subscriptions {
    if (_public) return [OGPublicServers enabled];
    NSString *identity, *route;
    VLESSConfig *config;
    @synchronized (self) {
        if (_stopped || !_connected) return NO;
        config = [[_config retain] autorelease];
        identity = config.identityLine;
        route = [[_route retain] autorelease];
    }
    if (!identity.length || ![route isEqualToString:[VLESSChain routeForConfig:config]]) return NO;
    NSString *selected = subscriptions.selectedLine;
    if (selected) return [[VLESSConfig identityOfLine:selected] isEqualToString:identity];
    for (NSString *line in [subscriptions allLines])
        if ([[VLESSConfig identityOfLine:line] isEqualToString:identity]) return YES;
    return NO;
}

- (BOOL)checkHealth {
    if (_public) return [self checkPublicHealth];
    VLESSSession *session;
    @synchronized (self) {
        if (_stopped || !_connected) return NO;
        if (_wireGuard) {
            if (_wireGuard.state != AWGTunnelStateConnected) _connected = NO;
            return _connected;
        }
        session = [[VLESSSession alloc] initWithConfig:_config];
        [_sessions addObject:session];
    }
    VLProbeResult result = [session probeTelegramWithTimeout:8 latencyMillis:NULL];
    if (result != VLProbeOK && result != VLProbeUnsupported)
        result = [session probeTelegramWithTimeout:8 latencyMillis:NULL];
    @synchronized (self) {
        [_sessions removeObject:session];
        _relayFailures = 0;
        _needsCheck = NO;
        _answeredAt = [NSDate timeIntervalSinceReferenceDate];
        if (result != VLProbeOK) {
            _connected = NO;
            if (!_stopped) OGCoreLog(@"[vless] server does not answer: %@", session.lastFailure ?: @"-");
        }
    }
    [session release];
    return result == VLProbeOK;
}

- (void)stop {
    @synchronized (self) {
        _stopped = YES;
        _connected = NO;
        [_selector cancelSearch];
        [_wireGuard stop];
        for (VLESSSession *session in _sessions) [session cancel];
        for (NSNumber *client in _clients) shutdown([client intValue], SHUT_RDWR);
    }
}

- (void)countRelayFailureOfConfig:(VLESSConfig *)config {
    if (_stopped || config != _config || ++_relayFailures < OGVLESSRelayFailureLimit) return;
    NSTimeInterval passed = [NSDate timeIntervalSinceReferenceDate] - _answeredAt;
    if (passed < 0 || passed >= OGVLESSRecheckInterval) _needsCheck = YES;
}

- (void)handleSOCKSClient:(int)fd {
    [self waitForReplacement];
    int control = OGCoreSocketDuplicate(fd);
    if (control < 0) { close(fd); return; }
    NSNumber *key = [NSNumber numberWithInt:control];
    AWGTunnel *wireGuard;
    @synchronized (self) {
        if (!_connected || _stopped) { close(control); close(fd); return; }
        [_clients addObject:key];
        wireGuard = [_wireGuard retain];
    }
    if (wireGuard) {
        [wireGuard handleSOCKSClient:fd];
        [wireGuard release];
        @synchronized (self) {
            [_clients removeObject:key];
            close(control);
        }
        return;
    }
    OGCoreSOCKSRequest request;
    BOOL parsed = OGCoreReadSOCKSRequest(fd, &request);
    if (parsed && request.command == OGCoreSOCKSCommandUDPAssociate) {
        VLESSSession *session;
        @synchronized (self) {
            session = [[VLESSSession alloc] initWithConfig:_config];
            [_sessions addObject:session];
            if (_stopped) [session cancel];
        }
        [session relayUDPAssociation:fd];
        @synchronized (self) { [_sessions removeObject:session]; }
        [session release];
    } else if (parsed) {
        VLESSSession *session;
        @synchronized (self) {
            session = [[VLESSSession alloc] initWithConfig:_config];
            [_sessions addObject:session];
            if (_stopped) [session cancel];
        }
        const uint8_t success[] = {5, 0, 0, 1, 0, 0, 0, 0, 0, 0};
        NSData *reply = [NSData dataWithBytes:success length:sizeof(success)];
        BOOL handled = [session relayClient:fd host:[NSString stringWithUTF8String:request.host]
                                      port:request.port okReply:reply initialData:nil];
        @synchronized (self) {
            [_sessions removeObject:session];
            if (handled) _relayFailures = 0;
            else {
                if (!_stopped) OGCoreLog(@"[vless] connection was not opened: %@", session.lastFailure ?: @"-");
                [self countRelayFailureOfConfig:session.config];
            }
        }
        [session release];
        if (!handled) {
            const uint8_t failure[] = {5, 1, 0, 1, 0, 0, 0, 0, 0, 0};
            OGCoreSocketSend(fd, failure, sizeof(failure));
            close(fd);
        }
    } else close(fd);
    @synchronized (self) {
        [_clients removeObject:key];
        close(control);
    }
}

@end
