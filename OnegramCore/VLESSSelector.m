#import "VLESSSelector.h"
#import "VLESSSession.h"
#include <sys/socket.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netdb.h>
#include <string.h>
#include <sys/sysctl.h>

static NSString * const kVLRememberedKey = @"vless_choice";
static NSString * const kVLLegacyRememberedKey = @"power_choice";
static NSString * const kVLHistoryKey = @"vless_history";
static NSString * const kVLLegacyHistoryKey = @"power_history";
static const NSUInteger kVLHistoryMax = 8;
static const NSUInteger kVLRememberedMax = 32;

static const NSTimeInterval kVLFailMemory = 15 * 60;
static const NSUInteger kVLRaceWidth = 4;
static const NSUInteger kVLRaceWidthSingleCore = 2;
static const NSTimeInterval kVLRaceStagger = 0.5;
static const NSTimeInterval kVLRacePoll = 0.25;

static NSUInteger VLSelectorRaceWidth(void) {
    static NSUInteger width = 0;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        int cpus = 1;
        size_t size = sizeof(cpus);
        if (sysctlbyname("hw.ncpu", &cpus, &size, NULL, 0) != 0 || cpus < 1) cpus = 1;
        width = cpus > 1 ? kVLRaceWidth : kVLRaceWidthSingleCore;
    });
    return width;
}

@interface VLSelectorRace : NSObject {
@public
    NSCondition *condition;
    NSMutableArray *results;
    NSMutableArray *failures;
    NSInteger winner;
    int winnerMs;
    NSUInteger running, finished;
}
- (instancetype)initWithCount:(NSUInteger)count;
@end

@implementation VLSelectorRace

- (instancetype)initWithCount:(NSUInteger)count {
    self = [super init];
    if (self) {
        condition = [[NSCondition alloc] init];
        results = [[NSMutableArray alloc] initWithCapacity:count];
        failures = [[NSMutableArray alloc] initWithCapacity:count];
        for (NSUInteger index = 0; index < count; index++) {
            [results addObject:[NSNull null]];
            [failures addObject:[NSNull null]];
        }
        winner = -1;
        winnerMs = -1;
    }
    return self;
}

- (void)dealloc {
    [condition release];
    [results release];
    [failures release];
    [super dealloc];
}

@end

@interface VLESSSelector ()
- (void)startProbeOf:(VLESSConfig *)config index:(NSUInteger)index race:(VLSelectorRace *)race timeout:(NSTimeInterval)timeout;
@end

@implementation VLESSSelector {
    NSMutableDictionary *_failedAt;   
    NSMutableArray *_activeSessions;
    BOOL _cancelSearch;
    NSUInteger _progressDone, _progressTotal;
    NSString *_lastReport;
    NSString *_lastFailure;
}

+ (void)initialize {
    if (self != [VLESSSelector class]) return;
    OGCoreMoveUserDefaultsValue(kVLLegacyRememberedKey, kVLRememberedKey);
    OGCoreMoveUserDefaultsValue(kVLLegacyHistoryKey, kVLHistoryKey);
}

- (void)dealloc {
    [_failedAt release]; [_lastReport release]; [_lastFailure release]; [_activeSessions release];
    [super dealloc];
}

- (NSString *)lastReport { @synchronized (self) { return [[_lastReport retain] autorelease] ?: @""; } }
- (NSString *)lastFailure { @synchronized (self) { return [[_lastFailure retain] autorelease]; } }
- (void)setLastFailure:(NSString *)failure { @synchronized (self) { [_lastFailure release]; _lastFailure = [failure copy]; } }
- (void)setReport:(NSString *)report { @synchronized (self) { [_lastReport release]; _lastReport = [report copy]; } }
- (NSUInteger)progressDone { @synchronized (self) { return _progressDone; } }
- (NSUInteger)progressTotal { @synchronized (self) { return _progressTotal; } }

- (NSString *)networkKey {
    struct ifaddrs *interfaces = NULL;
    NSMutableArray *addresses = [NSMutableArray array];
    if (getifaddrs(&interfaces) == 0) {
        for (struct ifaddrs *item = interfaces; item; item = item->ifa_next) {
            if (!item->ifa_addr || !(item->ifa_flags & IFF_UP) || (item->ifa_flags & IFF_LOOPBACK)) continue;
            if (item->ifa_addr->sa_family != AF_INET || strncmp(item->ifa_name, "utun", 4) == 0) continue;
            NSString *entry;
            if (strncmp(item->ifa_name, "pdp_ip", 6) == 0) entry = [NSString stringWithUTF8String:item->ifa_name];
            else {
                char host[NI_MAXHOST];
                if (getnameinfo(item->ifa_addr, sizeof(struct sockaddr_in), host, sizeof(host), NULL, 0, NI_NUMERICHOST) != 0) continue;
                entry = [NSString stringWithFormat:@"%s:%s", item->ifa_name, host];
            }
            if (![addresses containsObject:entry]) [addresses addObject:entry];
        }
        freeifaddrs(interfaces);
    }
    [addresses sortUsingSelector:@selector(compare:)];
    return addresses.count ? [addresses componentsJoinedByString:@"|"] : @"нет сети";
}

- (BOOL)searchCancelled { @synchronized (self) { return _cancelSearch; } }

- (void)cancelSearch {
    NSArray *active;
    @synchronized (self) {
        _cancelSearch = YES;
        _progressTotal = 0;
        active = [[_activeSessions copy] autorelease];
    }
    for (VLESSSession *session in active) [session cancel];
}

- (VLESSConfig *)chooseWorkingFrom:(NSArray *)configs
                           timeout:(NSTimeInterval)timeoutPerConfig {
    if (!configs.count) {
        [self setReport:@"Добавьте сервер или подписку"];
        return nil;
    }

    NSString *key = [self networkKey];
    NSDictionary *remembered = [[NSUserDefaults standardUserDefaults] objectForKey:kVLRememberedKey];
    NSString *winner = [remembered objectForKey:key];

    NSArray *history = [[NSUserDefaults standardUserDefaults] objectForKey:kVLHistoryKey] ?: @[];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSMutableDictionary *failed;
    @synchronized (self) {
        if (!_failedAt) _failedAt = [[NSMutableDictionary alloc] init];
        failed = [[_failedAt copy] autorelease];
    }
    NSMutableArray *first = [NSMutableArray array], *hist = [NSMutableArray array];
    NSMutableArray *rest = [NSMutableArray array], *recentFail = [NSMutableArray array];
    for (VLESSConfig *c in configs) {
        NSString *hp = [NSString stringWithFormat:@"%@:%u", c.host, c.port];
        NSNumber *when = [failed objectForKey:hp];
        BOOL recent = when && now - when.doubleValue < kVLFailMemory;
        if (winner.length && [hp isEqualToString:winner] && !recent) [first addObject:c];
        else if ([history containsObject:hp] && !recent) [hist addObject:c];
        else if (recent) [recentFail addObject:c];
        else [rest addObject:c];
    }
    [hist sortUsingComparator:^NSComparisonResult(VLESSConfig *a, VLESSConfig *b) {
        NSUInteger ia = [history indexOfObject:[NSString stringWithFormat:@"%@:%u", a.host, a.port]];
        NSUInteger ib = [history indexOfObject:[NSString stringWithFormat:@"%@:%u", b.host, b.port]];
        return ia < ib ? NSOrderedAscending : ia > ib ? NSOrderedDescending : NSOrderedSame;
    }];
    NSMutableArray *order = [NSMutableArray arrayWithArray:first];
    [order addObjectsFromArray:hist];
    [order addObjectsFromArray:rest];
    [order addObjectsFromArray:recentFail];
    DLog(@"[vless] очередь: в этой сети %lu, из истории %lu, прочих %lu, недавно не ответивших %lu",
         (unsigned long)first.count, (unsigned long)hist.count, (unsigned long)rest.count,
         (unsigned long)recentFail.count);

    NSMutableString *report = [NSMutableString stringWithFormat:@"сеть %@\n", key];
    NSMutableArray *candidates = [NSMutableArray array];
    for (VLESSConfig *c in order) {
        if ([c isSupported]) [candidates addObject:c];
        else [report appendFormat:@"  %@ — пропуск: %@\n", c.name, [c unsupportedReason]];
    }
    NSUInteger total = candidates.count;
    @synchronized (self) { _progressDone = 0; _progressTotal = total; }
    OGCoreLog(@"[vless] probing %lu servers", (unsigned long)total);

    VLSelectorRace *race = [[[VLSelectorRace alloc] initWithCount:total] autorelease];
    NSUInteger width = VLSelectorRaceWidth(), next = 0;
    NSTimeInterval nextStart = 0;
    [race->condition lock];
    while (race->winner < 0 && race->finished < total && ![self searchCancelled]) {
        NSTimeInterval current = [NSDate timeIntervalSinceReferenceDate];
        if (next < total && race->running < width && current >= nextStart) {
            race->running++;
            [race->condition unlock];
            [self startProbeOf:[candidates objectAtIndex:next] index:next race:race timeout:timeoutPerConfig];
            [race->condition lock];
            next++;
            nextStart = current + kVLRaceStagger;
            continue;
        }
        NSTimeInterval wait = kVLRacePoll;
        if (next < total && race->running < width) wait = MIN(wait, MAX(0.01, nextStart - current));
        [race->condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:wait]];
    }
    NSInteger winnerIndex = race->winner;
    int winnerMs = race->winnerMs;
    NSUInteger finished = race->finished;
    NSArray *results = [[race->results copy] autorelease];
    NSArray *failures = [[race->failures copy] autorelease];
    [race->condition unlock];

    NSArray *active;
    @synchronized (self) {
        active = [[_activeSessions copy] autorelease];
        _progressDone = finished;
        _progressTotal = 0;
    }
    for (VLESSSession *session in active) [session cancel];

    NSTimeInterval failedAt = [NSDate timeIntervalSinceReferenceDate];
    for (NSUInteger index = 0; index < total; index++) {
        VLESSConfig *c = [candidates objectAtIndex:index];
        id outcome = [results objectAtIndex:index];
        if (![outcome isKindOfClass:[NSNumber class]] || (NSInteger)index == winnerIndex) continue;
        VLProbeResult r = (VLProbeResult)[outcome intValue];
        NSString *why = r == VLProbeNoRoute ? @"сеть не пускает к серверу"
                      : r == VLProbeTLSFailed ? @"TLS не встал"
                      : r == VLProbeUnsupported ? @"не поддержано"
                      : @"сервер не ответил";
        id detail = [failures objectAtIndex:index];
        if ([detail isKindOfClass:[NSString class]] && [detail length]) why = detail;
        [report appendFormat:@"  %@ — %@\n", c.name, why];
        [self setLastFailure:why];
        @synchronized (self) {
            [_failedAt setObject:[NSNumber numberWithDouble:failedAt]
                          forKey:[NSString stringWithFormat:@"%@:%u", c.host, c.port]];
        }
        OGCoreLog(@"[vless] server %lu/%lu failed (%@): %@", (unsigned long)index + 1, (unsigned long)total,
             r == VLProbeNoRoute ? @"blocked" : r == VLProbeTLSFailed ? @"handshake"
             : r == VLProbeRejected ? @"rejected" : @"timeout", why);
    }

    if (winnerIndex >= 0) {
        VLESSConfig *c = [candidates objectAtIndex:(NSUInteger)winnerIndex];
        OGCoreLog(@"[vless] server %ld/%lu ok, %d ms", (long)winnerIndex + 1, (unsigned long)total, winnerMs);
        [report appendFormat:@"  %@ — работает, %d мс\n", c.name, winnerMs];
        [self setReport:report];
        DLog(@"[vless] подошла %@ (%d мс)", c.name, winnerMs);

        NSString *hp = [NSString stringWithFormat:@"%@:%u", c.host, c.port];
        NSMutableDictionary *save = [NSMutableDictionary dictionaryWithDictionary:remembered.count && remembered.count < kVLRememberedMax ? remembered : @{}];
        [save setObject:hp forKey:key];
        [[NSUserDefaults standardUserDefaults] setObject:save forKey:kVLRememberedKey];
        NSMutableArray *h = [NSMutableArray arrayWithArray:history];
        [h removeObject:hp];
        [h insertObject:hp atIndex:0];
        while (h.count > kVLHistoryMax) [h removeLastObject];
        [[NSUserDefaults standardUserDefaults] setObject:h forKey:kVLHistoryKey];
        @synchronized (self) { [_failedAt removeObjectForKey:hp]; }
        [[NSUserDefaults standardUserDefaults] synchronize];
        return c;
    }

    if ([self searchCancelled]) {
        OGCoreLog(@"[vless] probing cancelled");
        [self setReport:[report stringByAppendingString:@"прервано"]];
        return nil;
    }

    OGCoreLog(@"[vless] all %lu servers failed", (unsigned long)finished);
    [report appendFormat:@"проверено %lu, рабочих нет", (unsigned long)finished];
    [self setReport:report];
    DLog(@"[vless] рабочей конфигурации не нашлось (проверено %lu)", (unsigned long)finished);
    return nil;
}

- (void)startProbeOf:(VLESSConfig *)config index:(NSUInteger)index race:(VLSelectorRace *)race timeout:(NSTimeInterval)timeout {
    VLESSSession *session = [[[VLESSSession alloc] initWithConfig:config] autorelease];
    @synchronized (self) {
        if (!_activeSessions) _activeSessions = [[NSMutableArray alloc] init];
        [_activeSessions addObject:session];
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        int ms = -1;
        VLProbeResult result = [session probeTelegramWithTimeout:timeout latencyMillis:&ms];
        @synchronized (self) { [_activeSessions removeObject:session]; }
        [race->condition lock];
        race->running--;
        if (race->winner < 0) {
            race->finished++;
            [race->results replaceObjectAtIndex:index withObject:[NSNumber numberWithInt:(int)result]];
            NSString *failure = result == VLProbeOK ? nil : session.lastFailure;
            if (failure) [race->failures replaceObjectAtIndex:index withObject:failure];
            if (result == VLProbeOK) {
                race->winner = (NSInteger)index;
                race->winnerMs = ms;
            }
        }
        NSUInteger finished = race->finished;
        [race->condition signal];
        [race->condition unlock];
        @synchronized (self) { if (_progressTotal) _progressDone = finished; }
        [pool drain];
    });
}

@end
