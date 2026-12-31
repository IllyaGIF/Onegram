#import "OGPublicServers.h"
#import "OGConnectRace.h"
#import "OGCoreHTTPSFetch.h"
#import "OGCoreJSON.h"
#import "OGCoreSOCKS.h"
#import "OGCoreSocket.h"
#import "OGCountryTable.h"
#import "OGNetworkAccess.h"
#import "OGOnegramCore.h"
#import "VLESSConfig.h"
#import "VLESSSession.h"
#include <arpa/inet.h>
#include <float.h>
#include <netinet/in.h>
#include <poll.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <unistd.h>

NSString * const OGPublicServersEnabledKey = @"OGPublicServers.enabled";
NSString * const OGPublicServersDidChangeNotification = @"OGPublicServersDidChangeNotification";

static NSString * const OGPublicFittingKey = @"fitting";
static NSString * const OGPublicFittingTimeKey = @"fittingAt";
static NSString * const OGPublicFetchedKey = @"fetchedAt";
static NSString * const OGPublicCheckedKey = @"checkedAt";
static NSString * const OGPublicOpenReserveKey = @"open";
static NSString * const OGPublicRestrictedReserveKey = @"restricted";
static NSString * const OGPublicRequirementKey = @"requirement";
static NSString * const OGPublicRequirement = @"three videos";

static const NSTimeInterval OGPublicListLifetime = 10800.0;
static const NSTimeInterval OGPublicMobileListLifetime = 86400.0;
static const NSTimeInterval OGPublicListRetry = 300.0;
static const NSTimeInterval OGPublicListLimit = 45.0;
static const NSTimeInterval OGPublicReserveLifetime = 1800.0;
static const NSTimeInterval OGPublicPrepareInterval = 600.0;
static const NSTimeInterval OGPublicFailureLifetime = 900.0;
static const NSTimeInterval OGPublicRefusalLifetime = 21600.0;
static const NSTimeInterval OGPublicTrustedReserveLifetime = 600.0;
static const NSTimeInterval OGPublicProbeLimit = 5.0;
static const NSTimeInterval OGPublicShortestProbe = 3.0;
static const NSTimeInterval OGPublicPatience = 4.0;
static const NSUInteger OGPublicSilentLimit = 3;
static const NSTimeInterval OGPublicPageLimit = 9.0;
static const NSTimeInterval OGPublicWaitStep = 0.25;
static const uint64_t OGPublicListBytes = 3 * 1024 * 1024;
static const uint64_t OGPublicPageBytes = 65536;
static const char OGPublicPageHost[] = "www.youtube.com";
static const char OGPublicVideoPath[] = "/youtubei/v1/player?prettyPrint=false";
static const char * const OGPublicVideos[] = {"tvcOeobfPGY", "4hLX9zlg-hw", "Ap9TaNkEPxg", "6G_AKY9uKP8", "MIWHyqcGxF0", "8yC3Jl77Ywo"};
static const NSUInteger OGPublicVideoCount = sizeof(OGPublicVideos) / sizeof(OGPublicVideos[0]);
static const NSUInteger OGPublicVideoChecks = 3;
static const uint64_t OGPublicVideoAnswerBytes = 262144;
static const NSUInteger OGPublicLineLimit = 3500;
static const NSUInteger OGPublicChunk = 200;
static const NSUInteger OGPublicResolvers = 12;
static const NSUInteger OGPublicFirstChoice = 3;
static const NSUInteger OGPublicReserveSize = 8;
static const NSUInteger OGPublicReserveMinimum = 4;
static const NSUInteger OGPublicReserveSearchLimit = 600;
static const NSTimeInterval OGPublicSparePatience = 10.0;
static const NSUInteger OGPublicSiteMinimum = 4;
static const int OGPublicConnectMilliseconds = 2500;

enum {
    OGPublicSourceMirrors = 2
};

typedef struct {
    const char *host;
    const char *path;
} OGPublicAddress;

typedef struct {
    BOOL quick;
    OGPublicAddress mirrors[OGPublicSourceMirrors];
} OGPublicSource;

static const OGPublicSource OGPublicSources[] = {
    {YES, {{"raw.githubusercontent.com", "/whoahaow/rjsxrd/main/githubmirror/bypass/bypass-all.txt"},
           {"raw.githack.com", "/whoahaow/rjsxrd/main/githubmirror/bypass/bypass-all.txt"}}},
    {YES, {{"raw.githubusercontent.com", "/kort0881/vpn-vless-configs-russia/main/data/githubmirror/ru-sni/vless.txt"},
           {"raw.githack.com", "/kort0881/vpn-vless-configs-russia/main/data/githubmirror/ru-sni/vless.txt"}}},
    {YES, {{"raw.githubusercontent.com", "/igareck/vpn-configs-for-russia/main/WHITE-CIDR-RU-all.txt"},
           {"gitlab.com", "/igareck/vpn-configs-for-russia/-/raw/main/WHITE-CIDR-RU-all.txt"}}},
    {NO, {{"raw.githubusercontent.com", "/sakha1370/OpenRay/main/output/site_access/all_sites.txt"},
          {"raw.githack.com", "/sakha1370/OpenRay/main/output/site_access/all_sites.txt"}}},
    {NO, {{"raw.githubusercontent.com", "/0xRadikal/Free-v2ray-Configs/main/protocols/vless.txt"},
          {"raw.githack.com", "/0xRadikal/Free-v2ray-Configs/main/protocols/vless.txt"}}},
    {NO, {{"codeberg.org", "/VALCHIK/bypass-rkn-blocks/raw/branch/main/configs/obhod_WL"}, {NULL, NULL}}}
};

static const char *const OGPublicSites[] = {"www.instagram.com", "discord.com", "www.tiktok.com", "soundcloud.com", "open.spotify.com"};
static const NSUInteger OGPublicSiteCount = sizeof(OGPublicSites) / sizeof(OGPublicSites[0]);

static const NSUInteger OGPublicSourceCount = sizeof(OGPublicSources) / sizeof(OGPublicSources[0]);

typedef NS_ENUM(NSInteger, OGPublicFitness) {
    OGPublicFitnessPermittedName,
    OGPublicFitnessPermittedPort,
    OGPublicFitnessDomestic,
    OGPublicFitnessForeign
};

@interface OGPublicServer : NSObject {
@public
    NSString *_line;
    VLESSConfig *_config;
    OGCoreSocketAddress _address;
    OGPublicFitness _fitness;
    uint32_t _order;
    int _milliseconds;
    double _speed;
    BOOL _playsVideo;
}
@end

@implementation OGPublicServer

- (void)dealloc
{
    [_line release];
    [_config release];
    [super dealloc];
}

- (NSComparisonResult)compareFitness:(OGPublicServer *)other
{
    if (_fitness != other->_fitness) return _fitness < other->_fitness ? NSOrderedAscending : NSOrderedDescending;
    return [self compareOrder:other];
}

- (NSComparisonResult)compareOrder:(OGPublicServer *)other
{
    if (_order == other->_order) return NSOrderedSame;
    return _order < other->_order ? NSOrderedAscending : NSOrderedDescending;
}

- (NSComparisonResult)compareAnswer:(OGPublicServer *)other
{
    if (_milliseconds == other->_milliseconds) return NSOrderedSame;
    return _milliseconds < other->_milliseconds ? NSOrderedAscending : NSOrderedDescending;
}

- (NSComparisonResult)compareSpeed:(OGPublicServer *)other
{
    if (_speed == other->_speed) return [self compareAnswer:other];
    return _speed > other->_speed ? NSOrderedAscending : NSOrderedDescending;
}

@end

@interface OGPublicTask : NSObject {
@public
    NSCondition *_condition;
    NSUInteger _next;
    NSUInteger _count;
    NSUInteger _running;
    BOOL _stopped;
    void (^_work)(NSUInteger index);
}
@end

@implementation OGPublicTask

- (void)dealloc
{
    [_condition release];
    [_work release];
    [super dealloc];
}

- (void)run
{
    [_condition lock];
    while (!_stopped && _next < _count) {
        NSUInteger index = _next++;
        [_condition unlock];
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        _work(index);
        [pool drain];
        [_condition lock];
        [_condition broadcast];
    }
    _running--;
    [_condition broadcast];
    [_condition unlock];
}

+ (void)performCount:(NSUInteger)count workers:(NSUInteger)workers finished:(BOOL (^)(void))finished interrupt:(void (^)(void))interrupt
                work:(void (^)(NSUInteger index))work
{
    OGPublicTask *task = [[OGPublicTask alloc] init];
    task->_condition = [[NSCondition alloc] init];
    task->_count = count;
    task->_work = [work copy];
    task->_running = MIN(count, workers);
    for (NSUInteger index = 0; index < MIN(count, workers); index++)
        [NSThread detachNewThreadSelector:@selector(run) toTarget:task withObject:nil];
    BOOL interrupted = NO;
    [task->_condition lock];
    while (task->_running) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        [task->_condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:OGPublicWaitStep]];
        [task->_condition unlock];
        BOOL stops = !interrupted && finished();
        if (stops && interrupt) interrupt();
        [task->_condition lock];
        if (stops) {
            interrupted = YES;
            task->_stopped = YES;
        }
        [pool drain];
    }
    [task->_condition unlock];
    [task release];
}

@end

typedef struct {
    NSMutableData *body;
    uint64_t received;
    NSTimeInterval deadline;
    BOOL (^cancelled)(void);
} OGPublicTransfer;

static int OGPublicTransferCancelled(void *context)
{
    OGPublicTransfer *transfer = context;
    return [NSDate timeIntervalSinceReferenceDate] >= transfer->deadline || (transfer->cancelled && transfer->cancelled());
}

static int OGPublicTransferReceive(void *context, const uint8_t *bytes, size_t length, int64_t expected)
{
    (void)expected;
    OGPublicTransfer *transfer = context;
    [transfer->body appendBytes:bytes length:length];
    transfer->received += length;
    return 0;
}

static int OGPublicPageReceive(void *context, const uint8_t *bytes, size_t length, int64_t expected)
{
    (void)bytes;
    (void)expected;
    OGPublicTransfer *transfer = context;
    transfer->received += length;
    return transfer->received >= OGPublicPageBytes;
}

static int OGPublicHeadReceive(void *context, const uint8_t *bytes, size_t length, int64_t expected)
{
    (void)context;
    (void)bytes;
    (void)length;
    (void)expected;
    return 1;
}

static int OGPublicRaceCancelled(void *context)
{
    return ((BOOL (^)(void))context)();
}

static NSUInteger OGPublicWorkers(void)
{
    int processors = 1;
    size_t size = sizeof(processors);
    if (sysctlbyname("hw.ncpu", &processors, &size, NULL, 0) != 0 || processors < 2) return 8;
    return 20;
}

static BOOL OGPublicAddressIsReachable(uint32_t address)
{
    uint32_t first = address >> 24;
    uint32_t second = address >> 16 & 0xff;
    return first != 0 && first != 10 && first != 127 && first < 224 && !(first == 100 && second >= 64 && second < 128) &&
        !(first == 169 && second == 254) && !(first == 172 && second >= 16 && second < 32) && !(first == 192 && second == 168) &&
        !(first == 198 && (second == 18 || second == 19));
}

static BOOL OGPublicNameIsPermitted(NSString *name)
{
    NSString *lowered = [name lowercaseString];
    for (NSString *ending in [NSArray arrayWithObjects:@".ru", @".su", @".xn--p1ai", nil])
        if ([lowered hasSuffix:ending]) return YES;
    for (NSString *domain in [NSArray arrayWithObjects:@"vk.com", @"userapi.com", @"yandex.net", @"yandex.com", @"yastatic.net", @"mycdn.me", @"vk-portal.net", nil])
        if ([lowered isEqualToString:domain] || [lowered hasSuffix:[@"." stringByAppendingString:domain]]) return YES;
    return NO;
}

static BOOL OGPublicConfigIsSafe(VLESSConfig *config)
{
    BOOL verified = config.security == VLSecurityReality || (config.security == VLSecurityTLS && !config.allowInsecure);
    return verified && (config.protocol == VLProtocolVLESS || config.protocol == VLProtocolTrojan) && [config isSupported];
}

@interface OGPublicServers ()
- (NSArray *)workingAmong:(NSArray *)servers wanted:(NSUInteger)wanted spares:(NSMutableArray *)spares cancellation:(BOOL (^)(void))cancelled;

@end

@implementation OGPublicServers {
    NSMutableDictionary *_state;
    NSArray *_lines;
    NSMutableDictionary *_failures;
    NSCountedSet *_silentNetworks;
    NSMutableSet *_livingNetworks;
    NSCountedSet *_probeResults;
    NSTimeInterval _listTriedAt;
    NSTimeInterval _preparedAt;
    BOOL _preparing;
    BOOL _restricted;
    BOOL _updating;
}

+ (OGPublicServers *)shared
{
    static OGPublicServers *servers = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ servers = [[OGPublicServers alloc] init]; });
    return servers;
}

+ (BOOL)enabled
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:OGPublicServersEnabledKey];
}

+ (void)setEnabled:(BOOL)enabled
{
    if (enabled == [self enabled]) return;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:enabled forKey:OGPublicServersEnabledKey];
    [defaults synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:OGPublicServersDidChangeNotification object:nil];
}

+ (NSString *)pathOfFile:(NSString *)name
{
    NSString *root = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) lastObject];
    return [root stringByAppendingPathComponent:name];
}

+ (NSString *)statePath
{
    return [self pathOfFile:@"OGPublicServers.plist"];
}

+ (NSString *)linesPath
{
    return [self pathOfFile:@"OGPublicLines.plist"];
}

- (id)init
{
    self = [super init];
    if (self) {
        NSDictionary *stored = [NSDictionary dictionaryWithContentsOfFile:[OGPublicServers statePath]];
        _state = [[NSMutableDictionary alloc] initWithDictionary:stored ?: [NSDictionary dictionary]];
        if (![[_state objectForKey:OGPublicRequirementKey] isEqual:OGPublicRequirement]) {
            [_state removeAllObjects];
            [_state setObject:OGPublicRequirement forKey:OGPublicRequirementKey];
        }
        _lines = [[NSArray alloc] initWithContentsOfFile:[OGPublicServers linesPath]] ?: [[NSArray alloc] init];
        _failures = [[NSMutableDictionary alloc] init];
        _silentNetworks = [[NSCountedSet alloc] init];
        _livingNetworks = [[NSMutableSet alloc] init];
        _probeResults = [[NSCountedSet alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_state release];
    [_lines release];
    [_failures release];
    [_silentNetworks release];
    [_livingNetworks release];
    [_probeResults release];
    [super dealloc];
}

- (NSArray *)storedLinesForKey:(NSString *)key
{
    @synchronized (self) {
        NSArray *lines = [_state objectForKey:key];
        return [lines isKindOfClass:[NSArray class]] ? [[lines retain] autorelease] : [NSArray array];
    }
}

- (void)writeObject:(id)object toFile:(NSString *)path
{
    NSString *failure = nil;
    NSData *data = [NSPropertyListSerialization dataFromPropertyList:object format:NSPropertyListBinaryFormat_v1_0 errorDescription:&failure];
    NSError *error = nil;
    if (![data writeToFile:path options:NSDataWritingAtomic error:&error])
        OGCoreLog(@"[public] servers were not saved: %@", failure ?: [error localizedDescription]);
    [failure release];
}

- (void)storeValue:(id)value forKey:(NSString *)key
{
    @synchronized (self) {
        [_state setObject:value forKey:key];
        [self writeObject:_state toFile:[OGPublicServers statePath]];
    }
}

- (NSArray *)lines
{
    @synchronized (self) { return [[_lines retain] autorelease]; }
}

- (void)storeLines:(NSArray *)lines
{
    @synchronized (self) {
        [_lines release];
        _lines = [lines copy];
        [self writeObject:_lines toFile:[OGPublicServers linesPath]];
    }
}

- (NSTimeInterval)ageOfKey:(NSString *)key
{
    @synchronized (self) {
        NSNumber *time = [_state objectForKey:key];
        NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - [time doubleValue];
        return time && age >= 0 ? age : DBL_MAX;
    }
}

- (BOOL)hasServers
{
    return [self lines].count != 0;
}

- (BOOL)restricted
{
    @synchronized (self) { return _restricted; }
}

- (BOOL)failedRecently:(NSString *)line
{
    @synchronized (self) {
        NSNumber *time = [_failures objectForKey:line];
        NSTimeInterval left = [time doubleValue] - [NSDate timeIntervalSinceReferenceDate];
        if (!time) return NO;
        if (left > 0 && left <= OGPublicRefusalLifetime) return YES;
        [_failures removeObjectForKey:line];
        return NO;
    }
}

- (void)rememberFailures:(NSArray *)lines lifetime:(NSTimeInterval)lifetime
{
    NSNumber *end = [NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate] + lifetime];
    @synchronized (self) {
        for (NSString *line in lines) [_failures setObject:end forKey:line];
    }
}

- (void)rememberFailures:(NSArray *)lines
{
    [self rememberFailures:lines lifetime:OGPublicFailureLifetime];
}

- (BOOL)currentAccessIsRestricted
{
    BOOL restricted = [OGNetworkAccessCheck currentAccess] == OGNetworkAccessRestricted;
    @synchronized (self) { _restricted = restricted; }
    return restricted;
}

- (NSData *)downloadAddress:(OGPublicAddress)address socksPort:(uint16_t)port cancellation:(BOOL (^)(void))cancelled
{
    NSMutableData *body = [NSMutableData data];
    OGPublicTransfer transfer = {body, 0, [NSDate timeIntervalSinceReferenceDate] + OGPublicListLimit, cancelled};
    OGCoreFetchRequest request;
    OGCoreFetchHead head;
    memset(&request, 0, sizeof(request));
    memset(&head, 0, sizeof(head));
    request.host = address.host;
    request.port = 443;
    request.path = address.path;
    request.idleTimeoutSeconds = 10;
    request.maximumBodyLength = OGPublicListBytes;
    request.isCancelled = OGPublicTransferCancelled;
    request.receiveBody = OGPublicTransferReceive;
    request.context = &transfer;
    request.socksPort = port;
    OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
    if (status == OGCoreFetchStatusOK && head.statusCode == 200 && body.length) return body;
    OGCoreLog(@"[public] list from %s failed: status %d, HTTP %d", address.host, (int)status, head.statusCode);
    return nil;
}

- (NSDictionary *)safeLinesInText:(NSString *)text
{
    NSMutableDictionary *safe = [NSMutableDictionary dictionary];
    for (NSString *raw in [text componentsSeparatedByString:@"\n"]) {
        if (![raw hasPrefix:@"vless://"] && ![raw hasPrefix:@"trojan://"]) continue;
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSRange name = [raw rangeOfString:@"#"];
        NSString *line = name.location == NSNotFound ? raw : [raw substringToIndex:name.location];
        line = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        VLESSConfig *config = [VLESSConfig configFromURI:line];
        NSString *identity = OGPublicConfigIsSafe(config) ? [config connectionIdentity] : nil;
        if (identity) [safe setObject:line forKey:identity];
        [pool drain];
    }
    return safe;
}

- (NSDictionary *)linesOfSource:(NSUInteger)source cancellation:(BOOL (^)(void))cancelled
{
    uint16_t port = [OGOnegramCore sharedCore].streamProxyPort;
    for (NSUInteger mirror = 0; mirror < OGPublicSourceMirrors && !cancelled(); mirror++) {
        OGPublicAddress address = OGPublicSources[source].mirrors[mirror];
        if (!address.host) continue;
        NSData *body = port ? [self downloadAddress:address socksPort:port cancellation:cancelled] : nil;
        if (!body) body = [self downloadAddress:address socksPort:0 cancellation:cancelled];
        NSString *text = body ? [[[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding] autorelease] : nil;
        NSDictionary *safe = text ? [self safeLinesInText:text] : nil;
        if (safe.count) return safe;
    }
    return nil;
}

- (NSArray *)mixedLines:(NSArray *)lines
{
    NSMutableArray *mixed = [NSMutableArray arrayWithArray:lines];
    for (NSUInteger index = mixed.count; index > 1; index--)
        [mixed exchangeObjectAtIndex:index - 1 withObjectAtIndex:OGCoreRandomUniform((uint32_t)index)];
    NSMutableSet *hosts = [NSMutableSet set];
    NSMutableArray *distinct = [NSMutableArray array];
    NSMutableArray *repeated = [NSMutableArray array];
    for (NSString *line in mixed) {
        NSRange at = [line rangeOfString:@"@"];
        NSUInteger start = at.location == NSNotFound ? 0 : NSMaxRange(at);
        NSRange end = [line rangeOfString:@":" options:0 range:NSMakeRange(start, line.length - start)];
        NSString *host = [line substringWithRange:NSMakeRange(start, (end.location == NSNotFound ? line.length : end.location) - start)];
        [[hosts containsObject:host] ? repeated : distinct addObject:line];
        [hosts addObject:host];
    }
    [distinct addObjectsFromArray:repeated];
    return distinct;
}

- (BOOL)refreshListsQuickly:(BOOL)quickly cancellation:(BOOL (^)(void))cancelled
{
    if (!quickly) @synchronized (self) { _listTriedAt = [NSDate timeIntervalSinceReferenceDate]; }
    NSMutableArray *lists = [NSMutableArray array];
    for (NSUInteger source = 0; source < OGPublicSourceCount; source++) [lists addObject:[NSDictionary dictionary]];
    __block NSUInteger answered = 0;
    [OGPublicTask performCount:OGPublicSourceCount workers:OGPublicSourceCount finished:cancelled interrupt:nil work:^(NSUInteger source) {
        if (quickly && !OGPublicSources[source].quick) return;
        NSDictionary *lines = [self linesOfSource:source cancellation:cancelled];
        @synchronized (lists) {
            if (!lines) return;
            answered++;
            [lists replaceObjectAtIndex:source withObject:lines];
        }
    }];
    if (!answered || cancelled()) return NO;
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    NSMutableArray *kept = [NSMutableArray array];
    for (NSUInteger source = 0; source < OGPublicSourceCount; source++) {
        NSDictionary *list = [lists objectAtIndex:source];
        if (OGPublicSources[source].quick) [kept addObjectsFromArray:[list allValues]];
        [merged addEntriesFromDictionary:list];
    }
    NSMutableArray *lines = [NSMutableArray arrayWithArray:[[NSSet setWithArray:kept] allObjects]];
    NSSet *known = [NSSet setWithArray:lines];
    for (NSString *line in [self mixedLines:[merged allValues]])
        if (lines.count < OGPublicLineLimit && ![known containsObject:line]) [lines addObject:line];
    OGCoreLog(@"[public] lists: %lu of %lu loaded, %lu safe servers, %lu kept", (unsigned long)answered, (unsigned long)OGPublicSourceCount,
              (unsigned long)merged.count, (unsigned long)lines.count);
    if (!lines.count) return NO;
    BOOL poorer;
    @synchronized (self) { poorer = quickly && _lines.count >= lines.count; }
    if (!poorer) [self storeLines:lines];
    if (!quickly) [self storeValue:[NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]] forKey:OGPublicFetchedKey];
    return YES;
}

- (void)refreshStaleListsWithCancellation:(BOOL (^)(void))cancelled
{
    NSTimeInterval sinceTry;
    @synchronized (self) { sinceTry = [NSDate timeIntervalSinceReferenceDate] - _listTriedAt; }
    if ([self ageOfKey:OGPublicFetchedKey] >= OGPublicListLifetime && (sinceTry < 0 || sinceTry >= OGPublicListRetry))
        [self refreshListsQuickly:NO cancellation:cancelled];
}

- (NSArray *)serversFromLines:(NSArray *)lines
{
    NSMutableArray *servers = [NSMutableArray array];
    for (NSString *line in lines) {
        if ([self failedRecently:line]) continue;
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        VLESSConfig *config = [VLESSConfig configFromURI:line];
        if (OGPublicConfigIsSafe(config)) {
            OGPublicServer *server = [[OGPublicServer alloc] init];
            server->_line = [line copy];
            server->_config = [config retain];
            server->_fitness = OGPublicFitnessForeign;
            server->_order = arc4random();
            server->_milliseconds = OGConnectRaceNoAnswer;
            [servers addObject:server];
            [server release];
        }
        [pool drain];
    }
    return servers;
}

- (NSArray *)locateServers:(NSArray *)servers domestic:(OGCountryTable *)domestic cancellation:(BOOL (^)(void))cancelled
{
    [OGPublicTask performCount:servers.count workers:OGPublicResolvers finished:cancelled interrupt:nil work:^(NSUInteger index) {
        OGPublicServer *server = [servers objectAtIndex:index];
        OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
        OGCoreConnectFailure failure;
        int count = OGCoreSocketResolve([server->_config.host UTF8String], server->_config.port, 3.0, addresses, OGCoreSocketAddressLimit, &failure);
        for (int item = 0; item < count; item++) {
            const struct sockaddr_in *address = (const struct sockaddr_in *)&addresses[item].storage;
            if (address->sin_family != AF_INET || !OGPublicAddressIsReachable(ntohl(address->sin_addr.s_addr))) continue;
            server->_address = addresses[item];
            NSString *name = server->_config.sni.length ? server->_config.sni : server->_config.host;
            if (domestic && OGCountryTableContains(domestic, ntohl(address->sin_addr.s_addr)))
                server->_fitness = server->_config.port != 443 ? OGPublicFitnessDomestic :
                    OGPublicNameIsPermitted(name) ? OGPublicFitnessPermittedName : OGPublicFitnessPermittedPort;
            break;
        }
    }];
    NSMutableArray *located = [NSMutableArray array];
    for (OGPublicServer *server in servers)
        if (server->_address.length) [located addObject:server];
    return located;
}

- (NSArray *)fittingLinesWithCancellation:(BOOL (^)(void))cancelled
{
    NSArray *stored = [self storedLinesForKey:OGPublicFittingKey];
    if (stored.count && [self ageOfKey:OGPublicFittingTimeKey] <= [self ageOfKey:OGPublicFetchedKey]) return stored;
    NSString *path = [[NSBundle mainBundle] pathForResource:@"geoip" ofType:nil inDirectory:@"Tor"];
    OGCountryTable *domestic = path ? OGCountryTableCreate([path fileSystemRepresentation], "RU") : NULL;
    if (!domestic) return stored;
    NSArray *lines = [self lines];
    NSMutableArray *fitting = [NSMutableArray array];
    for (NSUInteger start = 0; start < lines.count && !cancelled(); start += OGPublicChunk) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSArray *chunk = [lines subarrayWithRange:NSMakeRange(start, MIN(OGPublicChunk, lines.count - start))];
        for (OGPublicServer *server in [self locateServers:[self serversFromLines:chunk] domestic:domestic cancellation:cancelled])
            if (server->_fitness != OGPublicFitnessForeign) [fitting addObject:server];
        [pool drain];
    }
    OGCountryTableDestroy(domestic);
    if (cancelled()) return stored;
    [fitting sortUsingSelector:@selector(compareFitness:)];
    NSMutableArray *found = [NSMutableArray array];
    for (OGPublicServer *server in fitting) [found addObject:server->_line];
    [self storeValue:found forKey:OGPublicFittingKey];
    [self storeValue:[NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]] forKey:OGPublicFittingTimeKey];
    OGCoreLog(@"[public] servers fit for approved-only networks: %lu", (unsigned long)found.count);
    return found;
}

- (NSArray *)answeringAmong:(NSArray *)servers inOrder:(BOOL)inOrder cancellation:(BOOL (^)(void))cancelled
{
    NSMutableData *storage = [NSMutableData dataWithLength:servers.count * sizeof(OGConnectRaceEntry)];
    OGConnectRaceEntry *entries = storage.mutableBytes;
    for (NSUInteger index = 0; index < servers.count; index++)
        entries[index].address = ((OGPublicServer *)[servers objectAtIndex:index])->_address;
    OGConnectRace(entries, servers.count, OGPublicConnectMilliseconds, OGPublicRaceCancelled, cancelled);
    NSMutableArray *answering = [NSMutableArray array];
    NSMutableArray *silent = [NSMutableArray array];
    for (NSUInteger index = 0; index < servers.count; index++) {
        OGPublicServer *server = [servers objectAtIndex:index];
        server->_milliseconds = entries[index].milliseconds;
        if (server->_milliseconds != OGConnectRaceNoAnswer) [answering addObject:server];
        else [silent addObject:server->_line];
    }
    if (answering.count && !cancelled()) [self rememberFailures:silent];
    if (!inOrder) [answering sortUsingSelector:@selector(compareAnswer:)];
    return answering;
}

static NSNumber *OGPublicNetworkOfServer(OGPublicServer *server)
{
    const struct sockaddr_in *address = (const struct sockaddr_in *)&server->_address.storage;
    return server->_address.length && address->sin_family == AF_INET ? [NSNumber numberWithUnsignedInt:ntohl(address->sin_addr.s_addr) >> 16] : nil;
}

- (BOOL)networkIsSilent:(NSNumber *)network
{
    @synchronized (self) { return network && ![_livingNetworks containsObject:network] && [_silentNetworks countForObject:network] >= OGPublicSilentLimit; }
}

- (void)rememberNetwork:(NSNumber *)network answers:(BOOL)answers
{
    if (!network) return;
    @synchronized (self) { [answers ? _livingNetworks : _silentNetworks addObject:network]; }
}

- (void)forgetNetworks
{
    @synchronized (self) {
        [_silentNetworks removeAllObjects];
        [_livingNetworks removeAllObjects];
    }
}

- (void)countProbeResult:(VLProbeResult)result
{
    static NSString *const names[] = {@"open", @"silent", @"TLS refused", @"rejected", @"unsupported"};
    @synchronized (self) { [_probeResults addObject:(NSUInteger)result < sizeof(names) / sizeof(names[0]) ? names[result] : @"other"]; }
}

- (NSString *)takeProbeResults
{
    NSMutableArray *parts = [NSMutableArray array];
    @synchronized (self) {
        for (NSString *name in _probeResults) [parts addObject:[NSString stringWithFormat:@"%@ %lu", name, (unsigned long)[_probeResults countForObject:name]]];
        [_probeResults removeAllObjects];
    }
    return parts.count ? [parts componentsJoinedByString:@", "] : @"none answered";
}

static NSTimeInterval OGPublicProbeTime(int milliseconds)
{
    if (milliseconds == OGConnectRaceNoAnswer) return OGPublicProbeLimit;
    return MIN(OGPublicProbeLimit, MAX(OGPublicShortestProbe, 1.0 + milliseconds * 8 / 1000.0));
}

- (NSArray *)workingAmong:(NSArray *)servers wanted:(NSUInteger)wanted spares:(NSMutableArray *)spares cancellation:(BOOL (^)(void))cancelled
{
    return [self workingAmong:servers wanted:wanted patience:0 spares:spares cancellation:cancelled];
}

- (NSArray *)workingAmong:(NSArray *)servers wanted:(NSUInteger)wanted patience:(NSTimeInterval)patience spares:(NSMutableArray *)spares
             cancellation:(BOOL (^)(void))cancelled
{
    __block NSTimeInterval foundAt = 0, spareAt = 0;
    NSMutableArray *working = [NSMutableArray array];
    NSMutableSet *sessions = [NSMutableSet set];
    NSMutableArray *failed = [NSMutableArray array];
    __block BOOL interrupted = NO;
    BOOL (^finished)(void) = ^BOOL {
        if (cancelled()) return YES;
        @synchronized (working) {
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            BOOL settles = patience > 0 && !working.count && spares.count && (now < spareAt || now - spareAt >= OGPublicSparePatience);
            return working.count >= wanted || settles || (patience > 0 && working.count && (now < foundAt || now - foundAt >= patience));
        }
    };
    void (^interrupt)(void) = ^{
        @synchronized (working) {
            interrupted = YES;
            for (VLESSSession *session in sessions) [session cancel];
        }
    };
    [OGPublicTask performCount:servers.count workers:OGPublicWorkers() finished:finished interrupt:interrupt work:^(NSUInteger index) {
        OGPublicServer *server = [servers objectAtIndex:index];
        NSNumber *network = OGPublicNetworkOfServer(server);
        if ([self networkIsSilent:network]) return;
        VLESSSession *session = [[[VLESSSession alloc] initWithConfig:server->_config] autorelease];
        session.quiet = YES;
        @synchronized (working) {
            if (interrupted) return;
            [sessions addObject:session];
        }
        int milliseconds = OGConnectRaceNoAnswer;
        NSTimeInterval limit = OGPublicProbeTime(server->_milliseconds), startedAt = [NSDate timeIntervalSinceReferenceDate];
        VLProbeResult result = [session probeTelegramWithTimeout:limit latencyMillis:&milliseconds];
        BOOL works = result == VLProbeOK;
        if (!cancelled()) [self countProbeResult:result];
        BOOL silent = !works && [NSDate timeIntervalSinceReferenceDate] - startedAt >= limit * 0.9;
        double speed = works && spares ? [self pageSpeedOfConfig:server->_config cancellation:finished] : 0;
        BOOL playsVideo = speed > 0 && [self serverPlaysVideo:server->_config cancellation:finished];
        @synchronized (working) {
            [sessions removeObject:session];
            if (works || (silent && !interrupted)) [self rememberNetwork:network answers:works];
            BOOL suits = works && (!spares || playsVideo);
            if (!suits && (interrupted || cancelled() || working.count >= wanted)) return;
            if (works && (!spares || speed > 0)) {
                server->_milliseconds = milliseconds;
                server->_speed = speed;
                server->_playsVideo = playsVideo;
                if (suits && !working.count) foundAt = [NSDate timeIntervalSinceReferenceDate];
                if (!suits && !spares.count) spareAt = [NSDate timeIntervalSinceReferenceDate];
                [suits ? working : spares addObject:server];
            } else [failed addObject:server->_line];
        }
    }];
    if (working.count || spares.count) [self rememberFailures:failed];
    if (working.count)
        for (OGPublicServer *server in spares) [self rememberFailures:[NSArray arrayWithObject:server->_line] lifetime:OGPublicRefusalLifetime];
    return working;
}

- (NSTimeInterval)performRequest:(OGCoreFetchRequest *)request head:(OGCoreFetchHead *)head status:(OGCoreFetchStatus *)status
                   throughConfig:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled
{
    struct sockaddr_in address;
    socklen_t length = sizeof(address);
    memset(&address, 0, sizeof(address));
    memset(head, 0, sizeof(*head));
    *status = OGCoreFetchStatusConnect;
    address.sin_len = sizeof(address);
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0) return 0;
    if (bind(listener, (struct sockaddr *)&address, sizeof(address)) != 0 || listen(listener, 1) != 0 ||
        getsockname(listener, (struct sockaddr *)&address, &length) != 0) {
        close(listener);
        return 0;
    }
    request->port = 443;
    request->idleTimeoutSeconds = (int)OGPublicPageLimit;
    request->isCancelled = OGPublicTransferCancelled;
    request->socksPort = ntohs(address.sin_port);
    VLESSSession *session = [[[VLESSSession alloc] initWithConfig:config] autorelease];
    session.quiet = YES;
    __block NSTimeInterval elapsed = 0;
    [OGPublicTask performCount:2 workers:2 finished:cancelled interrupt:^{ [session cancel]; } work:^(NSUInteger index) {
        if (index == 0) {
            struct pollfd item = {listener, POLLIN, 0};
            int client = poll(&item, 1, (int)(OGPublicPageLimit * 1000)) > 0 ? accept(listener, NULL, NULL) : -1;
            OGCoreSOCKSRequest destination;
            const uint8_t accepted[] = {5, 0, 0, 1, 0, 0, 0, 0, 0, 0};
            if (client >= 0 && !(OGCoreReadSOCKSRequest(client, &destination) && [session relayClient:client host:[NSString stringWithUTF8String:destination.host]
                port:destination.port okReply:[NSData dataWithBytes:accepted length:sizeof(accepted)] initialData:nil])) close(client);
            return;
        }
        NSTimeInterval started = [NSDate timeIntervalSinceReferenceDate];
        *status = OGCoreHTTPSFetch(request, head);
        elapsed = [NSDate timeIntervalSinceReferenceDate] - started;
        [session cancel];
    }];
    close(listener);
    return elapsed;
}

- (double)pageSpeedOfConfig:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled
{
    OGPublicTransfer transfer = {nil, 0, [NSDate timeIntervalSinceReferenceDate] + OGPublicPageLimit, cancelled};
    OGCoreFetchRequest request;
    OGCoreFetchHead head;
    memset(&request, 0, sizeof(request));
    OGCoreFetchStatus status;
    request.host = OGPublicPageHost;
    request.path = "/";
    request.receiveBody = OGPublicPageReceive;
    request.context = &transfer;
    NSTimeInterval elapsed = [self performRequest:&request head:&head status:&status throughConfig:config cancellation:cancelled];
    return transfer.received >= OGPublicPageBytes && elapsed > 0 ? (double)transfer.received / elapsed : 0;
}

- (BOOL)server:(VLESSConfig *)config playsVideo:(const char *)video cancellation:(BOOL (^)(void))cancelled
{
    static const char *const headers[] = {"Content-Type: application/json", NULL};
    NSString *question = [NSString stringWithFormat:@"{\"context\":{\"client\":{\"clientName\":\"WEB\",\"clientVersion\":\"2.20261222.00.00\",\"hl\":\"en\"}},\"videoId\":\"%s\"}", video];
    NSData *encoded = [question dataUsingEncoding:NSASCIIStringEncoding];
    NSMutableData *body = [NSMutableData data];
    OGPublicTransfer transfer = {body, 0, [NSDate timeIntervalSinceReferenceDate] + OGPublicPageLimit, cancelled};
    OGCoreFetchRequest request;
    OGCoreFetchHead head;
    memset(&request, 0, sizeof(request));
    OGCoreFetchStatus fetched;
    request.host = OGPublicPageHost;
    request.method = "POST";
    request.path = OGPublicVideoPath;
    request.headers = headers;
    request.body = encoded.bytes;
    request.bodyLength = encoded.length;
    request.maximumBodyLength = OGPublicVideoAnswerBytes;
    request.receiveBody = OGPublicTransferReceive;
    request.context = &transfer;
    [self performRequest:&request head:&head status:&fetched throughConfig:config cancellation:cancelled];
    if (head.statusCode != 200 || !body.length) return NO;
    id answer = OGCoreJSONObjectWithData(body, NULL);
    id playability = [answer isKindOfClass:[NSDictionary class]] ? [answer objectForKey:@"playabilityStatus"] : nil;
    id status = [playability isKindOfClass:[NSDictionary class]] ? [playability objectForKey:@"status"] : nil;
    return [status isKindOfClass:[NSString class]] && ![status isEqualToString:@"LOGIN_REQUIRED"];
}

- (BOOL)serverPlaysVideo:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled
{
    NSUInteger start = OGCoreRandomUniform((uint32_t)OGPublicVideoCount);
    for (NSUInteger check = 0; check < OGPublicVideoChecks; check++) {
        const char *video = OGPublicVideos[(start + check) % OGPublicVideoCount];
        if (cancelled() || ![self server:config playsVideo:video cancellation:cancelled]) return NO;
    }
    return YES;
}

- (BOOL)serverLoadsPages:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled
{
    return [self pageSpeedOfConfig:config cancellation:cancelled] > 0;
}

- (NSArray *)rankedServers:(NSArray *)servers
{
    NSArray *ranked = [servers sortedArrayUsingSelector:@selector(compareSpeed:)];
    for (OGPublicServer *server in ranked)
        OGCoreLog(@"[public] working server: %d ms, %@, fitness %ld", server->_milliseconds, server->_speed > 0 ?
                  [NSString stringWithFormat:@"%.0f KB/s, video %d", server->_speed / 1024.0, server->_playsVideo ? 1 : 0] : @"speed not measured", (long)server->_fitness);
    return ranked;
}

- (NSArray *)searchLines:(NSArray *)lines restricted:(BOOL)restricted wanted:(NSUInteger)wanted patience:(NSTimeInterval)patience cancellation:(BOOL (^)(void))cancelled
{
    NSTimeInterval started = [NSDate timeIntervalSinceReferenceDate];
    NSMutableArray *found = [NSMutableArray array];
    NSUInteger checked = 0;
    for (; checked < lines.count && found.count < wanted && !cancelled(); checked += OGPublicChunk) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSArray *chunk = [lines subarrayWithRange:NSMakeRange(checked, MIN(OGPublicChunk, lines.count - checked))];
        NSArray *located = [self locateServers:[self serversFromLines:chunk] domestic:NULL cancellation:cancelled];
        NSArray *answering = [self answeringAmong:located inOrder:restricted cancellation:cancelled];
        NSMutableArray *spares = restricted ? nil : [NSMutableArray array];
        [found addObjectsFromArray:[self workingAmong:answering wanted:wanted - found.count patience:patience spares:spares cancellation:cancelled]];
        BOOL settles = !found.count && spares.count;
        if (settles) [found addObjectsFromArray:spares];
        [pool drain];
        if (settles || (patience > 0 && found.count)) {
            checked += OGPublicChunk;
            break;
        }
    }
    OGCoreLog(@"[public] search%@: %lu of %lu servers, %lu working, %.1f s, probes: %@", restricted ? @" for approved-only networks" : @"",
              (unsigned long)MIN(checked, lines.count), (unsigned long)lines.count, (unsigned long)found.count,
              [NSDate timeIntervalSinceReferenceDate] - started, [self takeProbeResults]);
    return [self rankedServers:found];
}

- (NSArray *)searchRestricted:(BOOL)restricted wanted:(NSUInteger)wanted patience:(NSTimeInterval)patience excluding:(NSArray *)excluded cancellation:(BOOL (^)(void))cancelled
{
    NSMutableArray *lines = [NSMutableArray arrayWithArray:restricted ? [self fittingLinesWithCancellation:cancelled] : [self mixedLines:[self lines]]];
    [lines removeObjectsInArray:excluded];
    if (patience <= 0 && lines.count > OGPublicReserveSearchLimit) [lines removeObjectsInRange:NSMakeRange(OGPublicReserveSearchLimit, lines.count - OGPublicReserveSearchLimit)];
    return [self searchLines:lines restricted:restricted wanted:wanted patience:patience cancellation:cancelled];
}

- (NSString *)reserveKeyForRestricted:(BOOL)restricted
{
    return restricted ? OGPublicRestrictedReserveKey : OGPublicOpenReserveKey;
}

- (void)storeServers:(NSArray *)servers restricted:(BOOL)restricted
{
    NSMutableArray *lines = [NSMutableArray array];
    for (OGPublicServer *server in servers)
        if (![lines containsObject:server->_line] && lines.count < OGPublicReserveSize) [lines addObject:server->_line];
    [self storeValue:lines forKey:[self reserveKeyForRestricted:restricted]];
}

- (OGPublicServer *)serverFromReserve:(BOOL)restricted cancellation:(BOOL (^)(void))cancelled
{
    NSArray *reserve = [self serversFromLines:[self storedLinesForKey:[self reserveKeyForRestricted:restricted]]];
    if (!reserve.count) return nil;
    BOOL trusted = restricted || [self ageOfKey:OGPublicCheckedKey] < OGPublicTrustedReserveLifetime;
    NSMutableArray *spares = trusted ? nil : [NSMutableArray array];
    NSArray *working = [self workingAmong:reserve wanted:1 spares:spares cancellation:cancelled];
    for (OGPublicServer *server in spares)
        [self rememberFailures:[NSArray arrayWithObject:server->_line] lifetime:OGPublicRefusalLifetime];
    OGPublicServer *best = nil;
    for (OGPublicServer *server in reserve)
        if (!best && [working containsObject:server]) best = server;
    if (!best) return nil;
    NSMutableArray *ordered = [NSMutableArray arrayWithObject:best];
    for (OGPublicServer *server in reserve)
        if (server != best && ![self failedRecently:server->_line]) [ordered addObject:server];
    [self storeServers:ordered restricted:restricted];
    return best;
}

- (VLESSConfig *)chooseServerWithCancellation:(BOOL (^)(void))cancelled
{
    [self forgetNetworks];
    BOOL restricted = [self currentAccessIsRestricted];
    OGPublicServer *reserved = cancelled() ? nil : [self serverFromReserve:restricted cancellation:cancelled];
    if (reserved) return [[reserved->_config retain] autorelease];
    if (cancelled()) return nil;
    NSArray *none = [NSArray array];
    NSArray *found = [self searchRestricted:restricted wanted:OGPublicFirstChoice patience:OGPublicPatience excluding:none cancellation:cancelled];
    if (!found.count && !cancelled() && (!restricted || !self.hasServers) && [self refreshListsQuickly:!self.hasServers cancellation:cancelled])
        found = [self searchRestricted:restricted wanted:OGPublicFirstChoice patience:OGPublicPatience excluding:none cancellation:cancelled];
    if (!found.count || cancelled()) return nil;
    [self storeServers:found restricted:restricted];
    return [[((OGPublicServer *)[found objectAtIndex:0])->_config retain] autorelease];
}

- (VLESSConfig *)replaceServer:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled
{
    NSString *identity = [config connectionIdentity];
    for (NSString *key in [NSArray arrayWithObjects:OGPublicOpenReserveKey, OGPublicRestrictedReserveKey, nil])
        for (NSString *line in [self storedLinesForKey:key]) {
            NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
            if ([[[VLESSConfig configFromURI:line] connectionIdentity] isEqualToString:identity])
                [self rememberFailures:[NSArray arrayWithObject:line]];
            [pool drain];
        }
    BOOL restricted = [self currentAccessIsRestricted];
    OGPublicServer *server = [self serverFromReserve:restricted cancellation:cancelled];
    OGCoreLog(@"[public] server stopped working, %@", server ? @"replaced from the reserve" : @"the reserve is empty");
    return server ? [[server->_config retain] autorelease] : nil;
}

- (NSUInteger)siteCountOfConfig:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled
{
    __block NSUInteger opened = 0;
    NSObject *lock = [[[NSObject alloc] init] autorelease];
    [OGPublicTask performCount:OGPublicSiteCount workers:2 finished:cancelled interrupt:nil work:^(NSUInteger index) {
        OGPublicTransfer transfer = {nil, 0, [NSDate timeIntervalSinceReferenceDate] + OGPublicPageLimit, cancelled};
        OGCoreFetchRequest request;
        OGCoreFetchHead head;
        memset(&request, 0, sizeof(request));
        request.host = OGPublicSites[index];
        request.path = "/";
        request.receiveBody = OGPublicHeadReceive;
        request.context = &transfer;
        OGCoreFetchStatus status = OGCoreFetchStatusOK;
        [self performRequest:&request head:&head status:&status throughConfig:config cancellation:cancelled];
        BOOL answered = (head.statusCode >= 200 && head.statusCode < 400) || status == OGCoreFetchStatusCertificate;
        @synchronized (lock) { opened += answered ? 1 : 0; }
    }];
    return opened;
}

- (void)fillReserve:(BOOL)restricted cancellation:(BOOL (^)(void))cancelled
{
    NSArray *stored = [self storedLinesForKey:[self reserveKeyForRestricted:restricted]];
    NSArray *known = [self serversFromLines:stored];
    NSMutableArray *spares = restricted ? nil : [NSMutableArray array];
    NSArray *working = [self workingAmong:known wanted:OGPublicReserveSize spares:spares cancellation:cancelled];
    NSMutableArray *reserve = [NSMutableArray array];
    NSMutableArray *limited = [NSMutableArray array];
    for (OGPublicServer *server in known)
        if ([working containsObject:server]) [reserve addObject:server];
    if (reserve.count < OGPublicReserveSize && !cancelled()) {
        NSArray *found = [self searchRestricted:restricted wanted:OGPublicReserveSize - reserve.count patience:0 excluding:stored cancellation:cancelled];
        for (OGPublicServer *server in found) {
            if (cancelled()) break;
            BOOL opensSites = restricted || (server->_playsVideo && [self siteCountOfConfig:server->_config cancellation:cancelled] >= OGPublicSiteMinimum);
            [opensSites ? reserve : limited addObject:server];
        }
    }
    if (reserve.count < OGPublicReserveMinimum) [reserve addObjectsFromArray:limited];
    if (!reserve.count && spares.count) [reserve addObjectsFromArray:spares];
    if (!cancelled() && (reserve.count || !stored.count)) [self storeServers:reserve restricted:restricted];
}

- (void)prepare
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSThread setThreadPriority:0.2];
    BOOL (^cancelled)(void) = ^BOOL {
        return ![OGPublicServers enabled] || [OGOnegramCore sharedCore].mode != OGOnegramCoreModeVLESS;
    };
    OGNetworkAccess access = [OGNetworkAccessCheck currentAccess];
    if (access != OGNetworkAccessUnknown) {
        BOOL restricted = [self currentAccessIsRestricted];
        [self refreshStaleListsWithCancellation:cancelled];
        [self fillReserve:restricted cancellation:cancelled];
        if (!restricted) [self fillReserve:YES cancellation:cancelled];
        if (!cancelled()) [self storeValue:[NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]] forKey:OGPublicCheckedKey];
    }
    @synchronized (self) {
        _preparing = NO;
        if (_preparedAt > 0) _preparedAt = [NSDate timeIntervalSinceReferenceDate];
    }
    [pool drain];
}

- (NSUInteger)listCount
{
    return [self lines].count;
}

- (NSTimeInterval)listTime
{
    @synchronized (self) { return [[_state objectForKey:OGPublicFetchedKey] doubleValue]; }
}

- (void)updateLists
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSThread setThreadPriority:0.2];
    BOOL (^cancelled)(void) = ^BOOL { return ![OGPublicServers enabled]; };
    if ([OGNetworkAccessCheck currentAccess] == OGNetworkAccessOpen) {
        [self refreshStaleListsWithCancellation:cancelled];
        [self fittingLinesWithCancellation:cancelled];
    }
    @synchronized (self) { _updating = NO; }
    [pool drain];
}

- (void)updateListsOnMobileNetwork:(BOOL)mobile
{
    if ([self ageOfKey:OGPublicFetchedKey] < (mobile ? OGPublicMobileListLifetime : OGPublicListLifetime)) return;
    @synchronized (self) {
        if (_updating || _preparing) return;
        _updating = YES;
    }
    [NSThread detachNewThreadSelector:@selector(updateLists) toTarget:self withObject:nil];
}

- (VLESSConfig *)videoServerInsteadOf:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled
{
    NSString *identity = [config connectionIdentity];
    NSMutableArray *others = [NSMutableArray array];
    OGPublicServer *current = nil;
    for (OGPublicServer *server in [self serversFromLines:[self storedLinesForKey:OGPublicOpenReserveKey]]) {
        if ([[server->_config connectionIdentity] isEqualToString:identity]) current = server;
        else [others addObject:server];
    }
    NSMutableArray *spares = [NSMutableArray array];
    NSArray *working = [self workingAmong:others wanted:1 spares:spares cancellation:cancelled];
    if (cancelled()) return nil;
    OGPublicServer *better = working.count ? [working objectAtIndex:0] : nil;
    OGCoreLog(@"[public] video is refused on this server, %@", better ? @"moving to another" : @"no better one in the reserve");
    NSMutableArray *reserve = [NSMutableArray array];
    if (better) {
        [reserve addObject:better];
        for (OGPublicServer *server in others)
            if (server != better && ![spares containsObject:server] && ![self failedRecently:server->_line]) [reserve addObject:server];
        if (current) [self rememberFailures:[NSArray arrayWithObject:current->_line] lifetime:OGPublicRefusalLifetime];
    } else if (current) [reserve addObject:current];
    [self storeServers:reserve restricted:NO];
    if (!better) @synchronized (self) { _preparedAt = 0; }
    return better ? [[better->_config retain] autorelease] : nil;
}

- (void)prepareReserve
{
    @synchronized (self) {
        NSUInteger count = [self storedLinesForKey:[self reserveKeyForRestricted:_restricted]].count;
        if (count >= OGPublicReserveMinimum && [self ageOfKey:OGPublicCheckedKey] < OGPublicReserveLifetime) return;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (_preparing || (now >= _preparedAt && now - _preparedAt < OGPublicPrepareInterval)) return;
        _preparing = YES;
        _preparedAt = now;
    }
    [NSThread detachNewThreadSelector:@selector(prepare) toTarget:self withObject:nil];
}

@end
