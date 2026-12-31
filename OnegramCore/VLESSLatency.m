#import "VLESSLatency.h"
#import "VLESSSession.h"
#import "VLESSSubscriptions.h"
#import "VLESSChain.h"
#import "OGCoreSocket.h"

#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <string.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>

NSString * const VLESSLatencyDidChangeNotification = @"VLESSLatencyDidChangeNotification";

static const NSUInteger kVLLatencyWorkers = 6;
static const NSUInteger kVLLatencySingleCoreWorkers = 2;
static const double kVLLatencyWorkerPriority = 0.2;
static const NSTimeInterval kVLChangeCoalesceInterval = 0.25;
static const NSTimeInterval kVLPingInterval = 3.0;
static const NSTimeInterval kVLPingTimeout = 3.0;
static const NSTimeInterval kVLCheckInterval = 15.0;
static const NSTimeInterval kVLDatagramCheckInterval = 3.0;
static const NSTimeInterval kVLCheckTimeout = 8.0;
static const NSTimeInterval kVLRetryInterval = 1.0;
static const NSTimeInterval kVLFailedRetryInterval = 5.0;
static const NSTimeInterval kVLEchoRetryInterval = 30.0;
static const NSInteger kVLFailuresForUnavailable = 3;

enum {
    VLLatencySampleLimit = 5
};

typedef struct {
    int values[VLLatencySampleLimit];
    NSUInteger count, next;
} VLLatencySamples;

static int VLLatencySamplesAdd(VLLatencySamples *samples, int value) {
    samples->values[samples->next] = value;
    samples->next = (samples->next + 1) % VLLatencySampleLimit;
    if (samples->count < VLLatencySampleLimit) samples->count++;
    int sorted[VLLatencySampleLimit];
    memcpy(sorted, samples->values, sizeof(sorted[0]) * samples->count);
    for (NSUInteger i = 1; i < samples->count; i++) {
        int item = sorted[i];
        NSUInteger at = i;
        while (at > 0 && sorted[at - 1] > item) {
            sorted[at] = sorted[at - 1];
            at--;
        }
        sorted[at] = item;
    }
    return samples->count % 2 ? sorted[samples->count / 2] : (sorted[samples->count / 2 - 1] + sorted[samples->count / 2] + 1) / 2;
}

typedef NS_ENUM(NSInteger, VLLatencyJob) {
    VLLatencyJobNone = -1,
    VLLatencyJobPing = 0,
    VLLatencyJobCheck
};

static BOOL VLLatencyIntervalPassed(NSTimeInterval since, NSTimeInterval interval, NSTimeInterval now) {
    return now < since || now - since >= interval;
}

static NSUInteger VLLatencyWorkerLimit(void) {
    static NSUInteger limit = 0;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        int cpus = 1;
        size_t size = sizeof(cpus);
        if (sysctlbyname("hw.ncpu", &cpus, &size, NULL, 0) != 0 || cpus < 1) cpus = 1;
        limit = cpus > 1 ? kVLLatencyWorkers : kVLLatencySingleCoreWorkers;
    });
    return limit;
}

static int VLLatencyPing(VLESSConfig *config, BOOL datagram, NSString **failure) {
    if (datagram) return OGCoreSocketEcho([config.host UTF8String], kVLPingTimeout);
    OGCoreConnectFailure reason = OGCoreConnectOK;
    int ms = -1;
    BOOL shadowed = [config usesShadowTLS] && config.shadowTLSPort;
    int fd = OGCoreSocketConnect([shadowed ? config.shadowTLSAddress : config.host UTF8String], shadowed ? config.shadowTLSPort : config.port, kVLPingTimeout, &reason, &ms);
    if (fd < 0) {
        *failure = [VLESSSession descriptionForConnectFailure:reason];
        return -1;
    }
    close(fd);
    return ms;
}

@interface VLLatencyState : NSObject {
@public
    VLESSConfig *config;
    BOOL unsupported;
    BOOL datagram;
    NSTimeInterval pingedAt;
    int pingMs;
    VLLatencySamples pingSamples;
    NSInteger pingFailures;
    NSTimeInterval checkedAt;
    int checkMs;
    VLLatencySamples checkSamples;
    NSInteger checkFailures;
    BOOL checked;
    NSString *failure;
    NSString *relay;
}

- (void)forgetMeasurements;
- (BOOL)adoptRelay:(NSString *)line;
- (BOOL)unavailable;
- (VLLatencyJob)dueJobAt:(NSTimeInterval)now allowCheck:(BOOL)allowCheck;

@end

@implementation VLLatencyState

- (void)dealloc {
    [config release];
    [failure release];
    [relay release];
    [super dealloc];
}

- (BOOL)adoptRelay:(NSString *)line {
    if (relay == line || [relay isEqualToString:line]) return NO;
    [relay release];
    relay = [line copy];
    unsupported = ![config isSupported];
    [self forgetMeasurements];
    return YES;
}

- (void)forgetMeasurements {
    pingedAt = 0;
    pingMs = -1;
    memset(&pingSamples, 0, sizeof(pingSamples));
    pingFailures = 0;
    checkedAt = 0;
    checkMs = -1;
    memset(&checkSamples, 0, sizeof(checkSamples));
    checkFailures = 0;
    checked = NO;
    [failure release];
    failure = nil;
}

- (BOOL)unavailable {
    return checkFailures >= kVLFailuresForUnavailable || (!datagram && pingFailures >= kVLFailuresForUnavailable);
}

- (VLLatencyJob)dueJobAt:(NSTimeInterval)now allowCheck:(BOOL)allowCheck {
    if (!datagram && !relay && pingedAt <= 0) return VLLatencyJobPing;
    if (allowCheck || relay) {
        NSTimeInterval checkEvery = checkFailures == 0 ? (config.protocol == VLProtocolHysteria2 || config.protocol == VLProtocolTUIC ? kVLDatagramCheckInterval : kVLCheckInterval)
                                  : checkFailures < kVLFailuresForUnavailable ? kVLRetryInterval : kVLFailedRetryInterval;
        if (!checked || VLLatencyIntervalPassed(checkedAt, checkEvery, now)) return VLLatencyJobCheck;
    }
    if (relay) return VLLatencyJobNone;
    NSTimeInterval pingEvery = pingFailures == 0 ? kVLPingInterval : pingFailures < kVLFailuresForUnavailable ? kVLRetryInterval
                             : datagram ? kVLEchoRetryInterval : kVLFailedRetryInterval;
    if (VLLatencyIntervalPassed(pingedAt, pingEvery, now)) return VLLatencyJobPing;
    return VLLatencyJobNone;
}

@end

@implementation VLESSLatency {
    NSMutableDictionary *_states;
    NSMutableArray *_queue;
    NSMutableSet *_queuedLines;
    NSMutableSet *_running;
    BOOL _changePending;
    NSUInteger _workers;
    unsigned long _generation;
}

+ (VLESSLatency *)shared {
    static VLESSLatency *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[VLESSLatency alloc] init]; });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _states = [[NSMutableDictionary alloc] init];
        _queue = [[NSMutableArray alloc] init];
        _queuedLines = [[NSMutableSet alloc] init];
        _running = [[NSMutableSet alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(subscriptionsChanged)
                                                     name:VLESSSubscriptionsDidChangeNotification object:nil];
    }
    return self;
}

- (void)subscriptionsChanged {
    NSSet *stored = [NSSet setWithArray:[[VLESSSubscriptions shared] allLines]];
    @synchronized (self) {
        for (NSString *line in [_states allKeys])
            if (![stored containsObject:line] && ![_running containsObject:line] && ![_queuedLines containsObject:line])
                [_states removeObjectForKey:line];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_states release];
    [_queue release];
    [_queuedLines release];
    [_running release];
    [super dealloc];
}

- (void)postChange {
    @synchronized (self) {
        if (_changePending) return;
        _changePending = YES;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kVLChangeCoalesceInterval * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @synchronized (self) { _changePending = NO; }
        [[NSNotificationCenter defaultCenter] postNotificationName:VLESSLatencyDidChangeNotification object:self];
    });
}

- (VLLatencyState *)stateForLine:(NSString *)line {
    VLLatencyState *state = [_states objectForKey:line];
    if (!state) {
        state = [[[VLLatencyState alloc] init] autorelease];
        VLESSConfig *config = [VLESSConfig configFromURI:line];
        state->config = [config retain];
        state->unsupported = ![config isSupported];
        state->datagram = config.protocol == VLProtocolHysteria2 || config.protocol == VLProtocolTUIC || config.protocol == VLProtocolWireGuard;
        state->pingMs = -1;
        state->checkMs = -1;
        [state adoptRelay:[VLESSChain relayLineForLine:line]];
        [_states setObject:state forKey:line];
    }
    return state;
}

- (void)updateLines:(NSArray *)lines checkedLines:(NSArray *)checkedLines {
    NSUInteger start = 0;
    BOOL changed = NO;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    unsigned long generation = OGCoreSocketNetworkGeneration();
    @synchronized (self) {
        if (generation != _generation) {
            _generation = generation;
            for (VLLatencyState *state in [_states allValues]) [state forgetMeasurements];
            changed = YES;
        }
        NSSet *checkable = [NSSet setWithArray:checkedLines ?: [NSArray array]];
        NSMutableArray *queue = [NSMutableArray array];
        NSMutableSet *queued = [NSMutableSet set];
        for (NSString *line in lines) {
            if (![line isKindOfClass:[NSString class]] || [queued containsObject:line] || [_running containsObject:line]) continue;
            VLLatencyState *state = [self stateForLine:line];
            if ([state adoptRelay:[VLESSChain relayLineForLine:line]]) changed = YES;
            if (state->unsupported) continue;
            VLLatencyJob job = [state dueJobAt:now allowCheck:[checkable containsObject:line]];
            if (job == VLLatencyJobNone) continue;
            [queue addObject:[NSDictionary dictionaryWithObjectsAndKeys:line, @"line", [NSNumber numberWithInteger:job], @"job", nil]];
            [queued addObject:line];
        }
        if (![queued isEqualToSet:_queuedLines]) changed = YES;
        [_queue setArray:queue];
        [_queuedLines setSet:queued];
        NSUInteger limit = VLLatencyWorkerLimit();
        while (_workers + start < limit && start < _queue.count) start++;
        _workers += start;
    }
    for (NSUInteger i = 0; i < start; i++)
        [NSThread detachNewThreadSelector:@selector(work) toTarget:self withObject:nil];
    if (changed) [self postChange];
}

- (void)work {
    [NSThread setThreadPriority:kVLLatencyWorkerPriority];
    for (;;) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSString *line = nil;
        VLLatencyJob job = VLLatencyJobPing;
        VLESSConfig *config = nil;
        BOOL datagram = NO;
        unsigned long generation = 0;
        NSString *relay = nil;
        @synchronized (self) {
            if (_queue.count) {
                NSDictionary *entry = [_queue objectAtIndex:0];
                line = [[[entry objectForKey:@"line"] retain] autorelease];
                job = (VLLatencyJob)[[entry objectForKey:@"job"] integerValue];
                VLLatencyState *state = [self stateForLine:line];
                config = [[state->config retain] autorelease];
                datagram = state->datagram;
                generation = _generation;
                relay = [[state->relay retain] autorelease];
                [_queue removeObjectAtIndex:0];
                [_queuedLines removeObject:line];
                [_running addObject:line];
            } else _workers--;
        }
        if (!line) {
            [pool drain];
            return;
        }
        int ms = -1;
        NSString *failure = nil;
        if (job == VLLatencyJobPing) {
            ms = VLLatencyPing(config, datagram, &failure);
        } else {
            VLESSSession *session = [[VLESSSession alloc] initWithConfig:config];
            if ([session probeTelegramWithTimeout:kVLCheckTimeout latencyMillis:&ms] != VLProbeOK || ms < 0) {
                ms = -1;
                failure = [[session.lastFailure retain] autorelease];
            }
            [session release];
        }
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        BOOL current = OGCoreSocketNetworkGeneration() == generation;
        @synchronized (self) {
            VLLatencyState *state = [self stateForLine:line];
            if (!current || generation != _generation || (relay != state->relay && ![relay isEqualToString:state->relay])) {
                [_running removeObject:line];
                [pool drain];
                continue;
            }
            if (failure) {
                [state->failure release];
                state->failure = [failure copy];
            }
            if (job == VLLatencyJobPing) {
                state->pingedAt = now;
                if (ms >= 0) {
                    state->pingMs = VLLatencySamplesAdd(&state->pingSamples, ms);
                    state->pingFailures = 0;
                } else if (++state->pingFailures >= kVLFailuresForUnavailable) {
                    memset(&state->pingSamples, 0, sizeof(state->pingSamples));
                    if (state->datagram) state->pingMs = -1;
                }
            } else {
                state->checked = YES;
                state->checkedAt = now;
                if (ms >= 0) {
                    state->checkMs = VLLatencySamplesAdd(&state->checkSamples, ms);
                    state->checkFailures = 0;
                } else if (++state->checkFailures >= kVLFailuresForUnavailable) {
                    memset(&state->checkSamples, 0, sizeof(state->checkSamples));
                }
            }
            [_running removeObject:line];
        }
        [self postChange];
        [pool drain];
    }
}

- (NSNumber *)latencyForLine:(NSString *)line {
    if (!line) return nil;
    @synchronized (self) {
        VLLatencyState *state = [_states objectForKey:line];
        if (!state || state->unsupported) return nil;
        if ([state unavailable]) return [NSNumber numberWithInt:-1];
        if (state->pingMs >= 0) return [NSNumber numberWithInt:state->pingMs];
        if (state->checkMs >= 0) return [NSNumber numberWithInt:state->checkMs];
        return nil;
    }
}

- (NSNumber *)responseForLine:(NSString *)line {
    if (!line) return nil;
    @synchronized (self) {
        VLLatencyState *state = [_states objectForKey:line];
        BOOL known = state && !state->unsupported && state->config.protocol != VLProtocolWireGuard && ![state unavailable];
        return known && state->pingMs >= 0 && state->checkMs >= 0 ? [NSNumber numberWithInt:state->checkMs] : nil;
    }
}

- (NSString *)failureForLine:(NSString *)line {
    if (!line) return nil;
    @synchronized (self) {
        VLLatencyState *state = [_states objectForKey:line];
        return state && [state unavailable] ? [[state->failure retain] autorelease] : nil;
    }
}

- (BOOL)isTestingLine:(NSString *)line {
    if (!line) return NO;
    @synchronized (self) {
        return [_running containsObject:line] || [_queuedLines containsObject:line];
    }
}

@end
