

#import "MTTcpConnection.h"

#import "MTLogging.h"
#import "MTQueue.h"
#import "MTTimer.h"
#import "MTTime.h"
#import "MTNetworkUsageCalculationInfo.h"

#import "GCDAsyncSocket.h"
#import "MTOnegramCoreTLSRoots.h"
#import "MTOnegramWebSocketRelayDomains.h"
#import <sys/socket.h>
#import <netinet/in.h>
#import <netinet/tcp.h>
#import <arpa/inet.h>
#import <errno.h>

#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
#import "../../../Telegraph/OGNotificationProbe.h"
#import "../../../OnegramPlatform/OGPlatformVersion.h"
#endif

#import "MTInternalId.h"

#import "MTContext.h"
#import "MTApiEnvironment.h"
#import "MTDatacenterAddress.h"

#import "MTAes.h"
#import "MTEncryption.h"
#import "../../../OnegramPlatform/OGPlatformDispatch.h"

#if defined(MtProtoKitDynamicFramework)
#   import <MTProtoKitDynamic/MTSignal.h>
#   import <MTProtoKitDynamic/MTDNS.h>
#elif defined(MtProtoKitMacFramework)
#   import <MTProtoKitMac/MTSignal.h>
#   import <MTProtoKitMac/MTDNS.h>
#else
#   import <MTProtoKit/MTSignal.h>
#   import <MTProtoKit/MTDNS.h>
#endif

@interface MTTcpConnectionData : NSObject

@property (nonatomic, strong, readonly) NSString *ip;
@property (nonatomic, readonly) int32_t port;
@property (nonatomic, readonly) bool isSocks;

@end

@implementation MTTcpConnectionData

- (instancetype)initWithIp:(NSString *)ip port:(int32_t)port isSocks:(bool)isSocks {
    self = [super init];
    if (self != nil) {
        _ip = ip;
        _port = port;
        _isSocks = isSocks;
    }
    return self;
}

@end

MTInternalIdClass(MTTcpConnection)

struct socks5_ident_req
{
    unsigned char Version;
    unsigned char NumberOfMethods;
    unsigned char Methods[256];
};

struct socks5_ident_resp
{
    unsigned char Version;
    unsigned char Method;
};

struct socks5_req
{
    unsigned char Version;
    unsigned char Cmd;
    unsigned char Reserved;
    unsigned char AddrType;
    union {
        struct in_addr IPv4;
        struct in6_addr IPv6;
        struct {
            unsigned char DomainLen;
            char Domain[256];
        };
    } DestAddr;
    unsigned short DestPort;
};

struct socks5_resp
{
    unsigned char Version;
    unsigned char Reply;
    unsigned char Reserved;
    unsigned char AddrType;
    union {
        struct in_addr IPv4;
        struct in6_addr IPv6;
        struct {
            unsigned char DomainLen;
            char Domain[256];
        };
    } BindAddr;
    unsigned short BindPort;
};

typedef enum {
    MTTcpReadTagPacketShortLength,
    MTTcpReadTagPacketLongLength,
    MTTcpReadTagPacketFullLength,
    MTTcpReadTagPacketBody,
    MTTcpReadTagPacketHead,
    MTTcpReadTagQuickAck,
    MTTcpReadTagFullQuickAck,
    MTTcpSocksLogin,
    MTTcpSocksRequest,
    MTTcpSocksReceiveBindAddr4,
    MTTcpSocksReceiveBindAddr6,
    MTTcpSocksReceiveBindAddrDomainNameLength,
    MTTcpSocksReceiveBindAddrDomainName,
    MTTcpSocksReceiveBindAddrPort,
    MTTcpSocksReceiveAuthResponse,
    MTTcpOnegramWebSocketHttpHeader = 1000,
    MTTcpOnegramWebSocketFrameHeader,
    MTTcpOnegramWebSocketFrameLength16,
    MTTcpOnegramWebSocketFrameLength64,
    MTTcpOnegramWebSocketFramePayload
} MTTcpReadTags;

static const NSTimeInterval MTMinTcpResponseTimeout = 12.0;
static const NSTimeInterval MTLocalCoreTcpResponseTimeout = 25.0;
static const NSTimeInterval MTMaxTcpResponseTimeout = 600.0;
static const NSTimeInterval MTTcpResponseTimeoutExtensionStep = 1.0;
static const NSUInteger MTTcpProgressCalculationThreshold = 4096;
static const NSUInteger MTOnegramWebSocketMaxMessageLength = 16 * 1024 * 1024;
static NSArray *MTOnegramWebSocketRelayDomainOverride = nil;

static NSString *const MTOnegramPrimaryTransportDataNotification = @"TGIOS6PrimaryTransportReceivedData";

static int MTOnegramSetSocketOption(int descriptor, int level, int option, int value, int *failureErrno)
{
    int status = setsockopt(descriptor, level, option, &value, sizeof(value));
    if (status != 0 && failureErrno != NULL)
        *failureErrno = errno;
    return status;
}

static NSString *MTOnegramErrorSummary(NSError *error)
{
    return [NSString stringWithFormat:@"domain=%@ code=%ld description=%@", error.domain ?: @"none", (long)error.code, error.localizedDescription ?: @"none"];
}

static NSString *MTOnegramBase64(NSData *data)
{
    static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ" "abcdefghijklmnopqrstuvwxyz" "0123456789+/";
    NSUInteger inputLength = data.length;
    if (inputLength == 0)
        return @"";

    const uint8_t *input = data.bytes;
    NSMutableData *encoded = [[NSMutableData alloc] initWithLength:((inputLength + 2) / 3) * 4];
    char *output = encoded.mutableBytes;
    NSUInteger position = 0;
    for (NSUInteger offset = 0; offset < inputLength; offset += 3)
    {
        NSUInteger remaining = inputLength - offset;
        uint32_t chunk = ((uint32_t)input[offset]) << 16;
        if (remaining > 1)
            chunk |= ((uint32_t)input[offset + 1]) << 8;
        if (remaining > 2)
            chunk |= input[offset + 2];

        output[position++] = alphabet[(chunk >> 18) & 0x3f];
        output[position++] = alphabet[(chunk >> 12) & 0x3f];
        output[position++] = remaining > 1 ? alphabet[(chunk >> 6) & 0x3f] : '=';
        output[position++] = remaining > 2 ? alphabet[chunk & 0x3f] : '=';
    }
    return [[NSString alloc] initWithData:encoded encoding:NSASCIIStringEncoding];
}

static NSData *MTOnegramWebSocketMask(NSData *payload, const uint8_t mask[4])
{
    NSUInteger length = payload.length;
    NSMutableData *masked = [[NSMutableData alloc] initWithLength:length];
    const uint8_t *source = payload.bytes;
    uint8_t *destination = masked.mutableBytes;
    uint32_t word = 0;
    memcpy(&word, mask, 4);
    NSUInteger index = 0;
    for (; index + 4 <= length; index += 4)
    {
        uint32_t chunk = 0;
        memcpy(&chunk, source + index, 4);
        chunk ^= word;
        memcpy(destination + index, &chunk, 4);
    }
    for (; index < length; index++)
        destination[index] = source[index] ^ mask[index & 3];
    return masked;
}

static NSData *MTOnegramWebSocketFrame(NSData *payload, uint8_t opcode)
{
    NSUInteger length = payload.length;
    NSMutableData *result = [[NSMutableData alloc] initWithCapacity:length + 14];
    uint8_t first = (uint8_t)(0x80 | (opcode & 0x0f));
    [result appendBytes:&first length:1];

    if (length < 126)
    {
        uint8_t second = (uint8_t)(0x80 | length);
        [result appendBytes:&second length:1];
    }
    else if (length <= 0xffff)
    {
        uint8_t second = 0x80 | 126;
        uint16_t value = htons((uint16_t)length);
        [result appendBytes:&second length:1];
        [result appendBytes:&value length:2];
    }
    else
    {
        uint8_t second = 0x80 | 127;
        uint64_t value = (uint64_t)length;
        uint8_t encoded[8];
        for (int index = 0; index < 8; index++)
            encoded[index] = (uint8_t)((value >> ((7 - index) * 8)) & 0xff);
        [result appendBytes:&second length:1];
        [result appendBytes:encoded length:8];
    }

    uint8_t mask[4];
    arc4random_buf(mask, sizeof(mask));
    [result appendBytes:mask length:4];

    if (length != 0)
        [result appendData:MTOnegramWebSocketMask(payload, mask)];
    return result;
}

static bool MTOnegramControlBytesAllowed(const uint8_t *bytes)
{
    if (bytes[0] == 0xef)
        return false;

    uint32_t first = 0;
    memcpy(&first, bytes, 4);
    if (first == 0x44414548 || first == 0x54534f50 || first == 0x20544547 || first == 0xeeeeeeee || first == 0xdddddddd)
        return false;
    if (bytes[0] == 0x16 && bytes[1] == 0x03 && bytes[2] == 0x01 && bytes[3] == 0x02)
        return false;

    uint32_t second = 0;
    memcpy(&second, bytes + 4, 4);
    return second != 0;
}

struct ctr_state {
    unsigned char ivec[16];
    unsigned int num;
    unsigned char ecount[16];
};

static const NSTimeInterval MTOnegramWebSocketStageTimeout = 6.0;
static const NSTimeInterval MTOnegramWebSocketAttemptTimeout = 15.0;
static const NSTimeInterval MTOnegramWebSocketStagger = 0.3;
static const NSUInteger MTOnegramWebSocketParallelAttempts = 3;
static const NSUInteger MTOnegramWebSocketPoolCapacity = 2;
static const NSTimeInterval MTOnegramWebSocketPoolLifetime = 45.0;
static const NSTimeInterval MTOnegramWebSocketPoolDemandWindow = 120.0;
static const int MTOnegramWebSocketSocketBuffer = 256 * 1024;
static const NSTimeInterval MTOnegramWebSocketRouteCooldown = 30.0;
static const NSTimeInterval MTOnegramWebSocketRouteCooldownLimit = 600.0;
static const NSTimeInterval MTOnegramWebSocketRejectedCooldown = 1800.0;
static const uint64_t MTOnegramWebSocketDeliveredLength = 64 * 1024;
static const NSUInteger MTOnegramWebSocketGateConcurrentHandshakes = 2;
static const NSUInteger MTOnegramWebSocketGateHandshakeBudget = 6;
static const NSTimeInterval MTOnegramWebSocketGateWindow = 20.0;
static const NSTimeInterval MTOnegramWebSocketGateStallWindow = 30.0;
static const NSUInteger MTOnegramWebSocketGateStallLimit = 2;
static const NSTimeInterval MTOnegramWebSocketGatePause = 120.0;
static const NSTimeInterval MTOnegramWebSocketUnreachableCooldown = 120.0;
static const NSTimeInterval MTOnegramWebSocketTLSInterferenceMemory = 1800.0;
static const NSTimeInterval MTOnegramWebSocketRouteMemoryLifetime = 7.0 * 24.0 * 3600.0;
static const NSUInteger MTOnegramWebSocketRouteMemoryLimit = 32;
static NSString *const MTOnegramWebSocketRouteMemoryKey = @"MTOnegramWebSocketRouteMemory";
static NSString *const MTOnegramWebSocketTLSInterferenceKey = @"MTOnegramWebSocketTLSInterferenceUntil";
static NSString *const MTOnegramWebSocketFrontingServerName = @"sprinthost.ru";
static NSString *const MTOnegramWebSocketOrigin = @"https://web.telegram.org";
static NSString *const MTOnegramWebSocketUserAgent = @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1";

@interface MTOnegramWebSocketRoute : NSObject

@property (nonatomic, strong, readonly) NSString *domain;
@property (nonatomic, strong, readonly) NSString *target;
@property (nonatomic, strong, readonly) NSString *serverName;
@property (nonatomic, readonly) bool secure;
@property (nonatomic, readonly) uint16_t port;
@property (nonatomic, strong, readonly) NSString *endpoint;
@property (nonatomic, strong, readonly) NSString *key;

- (instancetype)initWithDomain:(NSString *)domain target:(NSString *)target;
- (instancetype)initWithDomain:(NSString *)domain target:(NSString *)target serverName:(NSString *)serverName secure:(bool)secure;
- (MTOnegramWebSocketRoute *)frontedRoute;
- (MTOnegramWebSocketRoute *)plainRoute;

@end

@implementation MTOnegramWebSocketRoute

- (instancetype)initWithDomain:(NSString *)domain target:(NSString *)target
{
    return [self initWithDomain:domain target:target serverName:nil secure:true];
}

- (instancetype)initWithDomain:(NSString *)domain target:(NSString *)target serverName:(NSString *)serverName secure:(bool)secure
{
    self = [super init];
    if (self != nil)
    {
        _domain = domain;
        _target = target;
        _serverName = serverName;
        _secure = secure;
        _port = secure ? 443 : 80;
        _endpoint = [NSString stringWithFormat:@"%@:%d", target, (int)_port];
        NSMutableString *key = [NSMutableString stringWithFormat:@"%@|%@", domain, target];
        if (serverName != nil)
            [key appendFormat:@"|%@", serverName];
        if (!secure)
            [key appendString:@"|plain"];
        _key = key;
    }
    return self;
}

- (MTOnegramWebSocketRoute *)frontedRoute
{
    return [[MTOnegramWebSocketRoute alloc] initWithDomain:_domain target:_target serverName:MTOnegramWebSocketFrontingServerName secure:true];
}

- (MTOnegramWebSocketRoute *)plainRoute
{
    return [[MTOnegramWebSocketRoute alloc] initWithDomain:_domain target:_target serverName:nil secure:false];
}

@end

@interface MTOnegramWebSocketRouteRecord : NSObject

@property (nonatomic) NSTimeInterval latency;
@property (nonatomic) NSUInteger failures;
@property (nonatomic) CFAbsoluteTime blockedUntil;
@property (nonatomic) NSUInteger stalls;
@property (nonatomic) CFAbsoluteTime stalledUntil;

@end

@implementation MTOnegramWebSocketRouteRecord

@end

static CFAbsoluteTime MTOnegramWebSocketTLSInterferenceUntil = 0.0;

static NSMutableDictionary *MTOnegramWebSocketRouteMemory(void)
{
    static NSMutableDictionary *memory = nil;
    if (memory == nil)
    {
        memory = [[NSMutableDictionary alloc] init];
        NSDictionary *stored = [[NSUserDefaults standardUserDefaults] dictionaryForKey:MTOnegramWebSocketRouteMemoryKey];
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        for (NSString *key in stored)
        {
            NSDictionary *entry = stored[key];
            if (![key isKindOfClass:[NSString class]] || ![entry isKindOfClass:[NSDictionary class]])
                continue;
            NSNumber *latency = entry[@"latency"];
            NSNumber *time = entry[@"time"];
            if (![latency isKindOfClass:[NSNumber class]] || ![time isKindOfClass:[NSNumber class]])
                continue;
            if ([latency doubleValue] <= 0.0 || now - [time doubleValue] > MTOnegramWebSocketRouteMemoryLifetime || [time doubleValue] > now + 60.0)
                continue;
            memory[key] = entry;
        }
    }
    return memory;
}

static void MTOnegramWebSocketSaveRouteMemory(void)
{
    NSMutableDictionary *memory = MTOnegramWebSocketRouteMemory();
    while (memory.count > MTOnegramWebSocketRouteMemoryLimit)
    {
        NSString *oldest = nil;
        double oldestTime = 0.0;
        for (NSString *key in memory)
        {
            double time = [memory[key][@"time"] doubleValue];
            if (oldest == nil || time < oldestTime)
            {
                oldest = key;
                oldestTime = time;
            }
        }
        [memory removeObjectForKey:oldest];
    }
    [[NSUserDefaults standardUserDefaults] setObject:[memory copy] forKey:MTOnegramWebSocketRouteMemoryKey];
}

static NSMutableDictionary *MTOnegramWebSocketRouteRecords(void)
{
    static NSMutableDictionary *records = nil;
    if (records == nil)
    {
        records = [[NSMutableDictionary alloc] init];
        NSDictionary *memory = MTOnegramWebSocketRouteMemory();
        for (NSString *key in memory)
        {
            MTOnegramWebSocketRouteRecord *record = [[MTOnegramWebSocketRouteRecord alloc] init];
            record.latency = [memory[key][@"latency"] doubleValue];
            records[key] = record;
        }
        CFAbsoluteTime interference = [[NSUserDefaults standardUserDefaults] doubleForKey:MTOnegramWebSocketTLSInterferenceKey];
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (interference > now && interference <= now + MTOnegramWebSocketTLSInterferenceMemory)
            MTOnegramWebSocketTLSInterferenceUntil = interference;
    }
    return records;
}

static MTOnegramWebSocketRouteRecord *MTOnegramWebSocketRecordForRoute(MTOnegramWebSocketRoute *route)
{
    NSMutableDictionary *records = MTOnegramWebSocketRouteRecords();
    MTOnegramWebSocketRouteRecord *record = records[route.key];
    if (record == nil)
    {
        record = [[MTOnegramWebSocketRouteRecord alloc] init];
        records[route.key] = record;
    }
    return record;
}

static void MTOnegramWebSocketNoteRouteSuccess(MTOnegramWebSocketRoute *route, NSTimeInterval latency)
{
    MTOnegramWebSocketRouteRecord *record = MTOnegramWebSocketRecordForRoute(route);
    record.latency = record.latency > 0.0 ? record.latency * 0.7 + latency * 0.3 : latency;
    record.failures = 0;
    record.blockedUntil = 0.0;
    if (record.latency > 0.0 && record.stalls == 0)
    {
        MTOnegramWebSocketRouteMemory()[route.key] = @{@"latency": @(record.latency), @"time": @(CFAbsoluteTimeGetCurrent())};
        MTOnegramWebSocketSaveRouteMemory();
    }
}

static NSTimeInterval MTOnegramWebSocketCooldownAfterFailures(NSUInteger failures)
{
    NSTimeInterval cooldown = MTOnegramWebSocketRouteCooldown;
    for (NSUInteger step = 1; step < failures && cooldown < MTOnegramWebSocketRouteCooldownLimit; step++)
        cooldown *= 2.0;
    return MIN(cooldown, MTOnegramWebSocketRouteCooldownLimit);
}

static void MTOnegramWebSocketForgetRoute(MTOnegramWebSocketRoute *route)
{
    if (MTOnegramWebSocketRouteMemory()[route.key] == nil)
        return;
    [MTOnegramWebSocketRouteMemory() removeObjectForKey:route.key];
    MTOnegramWebSocketSaveRouteMemory();
}

static void MTOnegramWebSocketNoteRouteFailure(MTOnegramWebSocketRoute *route, bool rejected)
{
    MTOnegramWebSocketRouteRecord *record = MTOnegramWebSocketRecordForRoute(route);
    record.failures += 1;
    NSTimeInterval cooldown = MTOnegramWebSocketCooldownAfterFailures(record.failures);
    if (rejected)
        cooldown = MAX(cooldown, MTOnegramWebSocketRejectedCooldown);
    record.blockedUntil = CFAbsoluteTimeGetCurrent() + cooldown;
    if (rejected || record.failures >= 2)
        MTOnegramWebSocketForgetRoute(route);
}

static void MTOnegramWebSocketNoteRouteStalled(MTOnegramWebSocketRoute *route)
{
    MTOnegramWebSocketRouteRecord *record = MTOnegramWebSocketRecordForRoute(route);
    record.stalls += 1;
    record.stalledUntil = CFAbsoluteTimeGetCurrent() + MTOnegramWebSocketCooldownAfterFailures(record.stalls);
    if (record.stalls >= 2)
        MTOnegramWebSocketForgetRoute(route);
}

static void MTOnegramWebSocketNoteRouteDelivered(MTOnegramWebSocketRoute *route)
{
    MTOnegramWebSocketRouteRecord *record = MTOnegramWebSocketRecordForRoute(route);
    record.stalls = 0;
    record.stalledUntil = 0.0;
}

static NSMutableDictionary *MTOnegramWebSocketUnreachableEndpoints(void)
{
    static NSMutableDictionary *endpoints = nil;
    if (endpoints == nil)
        endpoints = [[NSMutableDictionary alloc] init];
    return endpoints;
}

static CFAbsoluteTime MTOnegramWebSocketEndpointUnreachableUntil(MTOnegramWebSocketRoute *route)
{
    return [MTOnegramWebSocketUnreachableEndpoints()[route.endpoint] doubleValue];
}

static void MTOnegramWebSocketNoteEndpointUnreachable(MTOnegramWebSocketRoute *route)
{
    MTOnegramWebSocketUnreachableEndpoints()[route.endpoint] = @(CFAbsoluteTimeGetCurrent() + MTOnegramWebSocketUnreachableCooldown);
}

static void MTOnegramWebSocketNoteEndpointReachable(MTOnegramWebSocketRoute *route)
{
    [MTOnegramWebSocketUnreachableEndpoints() removeObjectForKey:route.endpoint];
}

static void MTOnegramWebSocketNoteTLSInterference(void)
{
    MTOnegramWebSocketTLSInterferenceUntil = CFAbsoluteTimeGetCurrent() + MTOnegramWebSocketTLSInterferenceMemory;
    [[NSUserDefaults standardUserDefaults] setDouble:MTOnegramWebSocketTLSInterferenceUntil forKey:MTOnegramWebSocketTLSInterferenceKey];
}

static NSArray *MTOnegramWebSocketRelayDomains(void)
{
    if (MTOnegramWebSocketRelayDomainOverride.count != 0)
        return MTOnegramWebSocketRelayDomainOverride;
    NSMutableArray *domains = [[NSMutableArray alloc] initWithCapacity:MTOnegramCfProxyDomainCount];
    for (NSInteger index = 0; index < MTOnegramCfProxyDomainCount; index++)
        [domains addObject:MTOnegramCfProxyDomains[index]];
    return domains;
}

static NSArray *MTOnegramWebSocketCandidateRoutes(NSInteger datacenterId, bool media, bool testing)
{
    NSMutableArray *routes = [[NSMutableArray alloc] init];
    NSString *primaryDomain = [NSString stringWithFormat:@"kws%d.web.telegram.org", (int)datacenterId];
    NSString *mediaDomain = [NSString stringWithFormat:@"kws%d-1.web.telegram.org", (int)datacenterId];
    NSString *firstDomain = media ? mediaDomain : primaryDomain;
    NSString *secondDomain = media ? primaryDomain : mediaDomain;
    bool established = datacenterId == 2 || datacenterId == 4;
    NSString *relay = nil;
    if (established)
        relay = @"149.154.167.220";
    else if (datacenterId == 1 || datacenterId == 3)
        relay = @"149.154.174.100";
    else if (datacenterId == 5)
        relay = @"149.154.170.100";

    MTOnegramWebSocketRoute *firstRelay = relay != nil ? [[MTOnegramWebSocketRoute alloc] initWithDomain:firstDomain target:relay] : nil;
    MTOnegramWebSocketRoute *secondRelay = relay != nil ? [[MTOnegramWebSocketRoute alloc] initWithDomain:secondDomain target:relay] : nil;
    if (established)
    {
        [routes addObject:firstRelay];
        [routes addObject:secondRelay];
#if TARGET_OS_IPHONE
        [routes addObject:[firstRelay frontedRoute]];
        [routes addObject:[secondRelay frontedRoute]];
#endif
    }
    if (testing)
        return routes;

    NSArray *relayDomains = MTOnegramWebSocketRelayDomains();
    NSInteger relayDomainCount = (NSInteger)relayDomains.count;
    for (NSInteger index = 0; index < relayDomainCount; index++)
    {
        NSString *domain = [NSString stringWithFormat:@"kws%d.%@", (int)datacenterId, relayDomains[(datacenterId * 3 + index) % relayDomainCount]];
        MTOnegramWebSocketRoute *relayRoute = [[MTOnegramWebSocketRoute alloc] initWithDomain:domain target:domain];
        [routes addObject:relayRoute];
        [routes addObject:[relayRoute plainRoute]];
        if (!established && firstRelay != nil && index == 0)
        {
            [routes addObject:firstRelay];
#if TARGET_OS_IPHONE
            [routes addObject:[firstRelay frontedRoute]];
#endif
        }
        if (!established && secondRelay != nil && index == 1)
        {
            [routes addObject:secondRelay];
#if TARGET_OS_IPHONE
            [routes addObject:[secondRelay frontedRoute]];
#endif
        }
    }
    return routes;
}

static NSArray *MTOnegramWebSocketOrderedRoutes(NSArray *candidates)
{
    NSDictionary *records = MTOnegramWebSocketRouteRecords();
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    bool preferPlain = MTOnegramWebSocketTLSInterferenceUntil > now;
    NSMutableArray *proven = [[NSMutableArray alloc] init];
    NSMutableArray *untried = [[NSMutableArray alloc] init];
    NSMutableArray *untriedFallback = [[NSMutableArray alloc] init];
    NSMutableArray *cooling = [[NSMutableArray alloc] init];
    NSMutableDictionary *coolingUntil = [[NSMutableDictionary alloc] init];
    for (MTOnegramWebSocketRoute *route in candidates)
    {
        MTOnegramWebSocketRouteRecord *record = records[route.key];
        CFAbsoluteTime blockedUntil = MAX(MAX(record.blockedUntil, record.stalledUntil), MTOnegramWebSocketEndpointUnreachableUntil(route));
        if (blockedUntil > now)
        {
            [cooling addObject:route];
            coolingUntil[route.key] = @(blockedUntil);
        }
        else if (record.latency > 0.0)
            [proven addObject:route];
        else if (preferPlain ? !route.secure : route.secure)
            [untried addObject:route];
        else
            [untriedFallback addObject:route];
    }
    [proven sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(MTOnegramWebSocketRoute *left, MTOnegramWebSocketRoute *right)
    {
        NSTimeInterval leftLatency = ((MTOnegramWebSocketRouteRecord *)records[left.key]).latency;
        NSTimeInterval rightLatency = ((MTOnegramWebSocketRouteRecord *)records[right.key]).latency;
        return leftLatency < rightLatency ? NSOrderedAscending : leftLatency > rightLatency ? NSOrderedDescending : NSOrderedSame;
    }];
    [cooling sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(MTOnegramWebSocketRoute *left, MTOnegramWebSocketRoute *right)
    {
        CFAbsoluteTime leftUntil = [coolingUntil[left.key] doubleValue];
        CFAbsoluteTime rightUntil = [coolingUntil[right.key] doubleValue];
        return leftUntil < rightUntil ? NSOrderedAscending : leftUntil > rightUntil ? NSOrderedDescending : NSOrderedSame;
    }];
    [proven addObjectsFromArray:untried];
    [proven addObjectsFromArray:untriedFallback];
    [proven addObjectsFromArray:cooling];
    return proven;
}

@class MTOnegramWebSocketAttempt;

@protocol MTOnegramWebSocketAttemptDelegate <NSObject>

- (void)onegramWebSocketAttemptOpened:(MTOnegramWebSocketAttempt *)attempt;
- (void)onegramWebSocketAttemptFailed:(MTOnegramWebSocketAttempt *)attempt;

@end

@interface MTOnegramWebSocketAttempt : NSObject <GCDAsyncSocketDelegate>

@property (nonatomic, weak) id<MTOnegramWebSocketAttemptDelegate> delegate;
@property (nonatomic, strong, readonly) MTOnegramWebSocketRoute *route;
@property (nonatomic, strong, readonly) NSError *error;
@property (nonatomic, readonly) bool rejected;
@property (nonatomic, readonly) bool skipped;
@property (nonatomic, readonly) NSTimeInterval latency;
@property (nonatomic, strong, readonly) NSString *serverName;
@property (nonatomic, strong) NSString *poolKey;

- (instancetype)initWithRoute:(MTOnegramWebSocketRoute *)route path:(NSString *)path interface:(NSString *)interface verificationTime:(NSTimeInterval)verificationTime usageCalculationInfo:(MTNetworkUsageCalculationInfo *)usageCalculationInfo;
- (void)start;
- (void)begin;
- (void)skipUnreachableEndpoint;
- (void)cancel;
- (GCDAsyncSocket *)detachSocket;

@end

@interface MTOnegramWebSocketGateState : NSObject

@property (nonatomic, strong, readonly) NSMutableArray *waiting;
@property (nonatomic, strong, readonly) NSMutableArray *running;
@property (nonatomic, strong, readonly) NSMutableArray *starts;
@property (nonatomic, strong, readonly) NSMutableDictionary *stalls;
@property (nonatomic, strong, readonly) NSMutableDictionary *pausedUntil;
@property (nonatomic) bool pumpScheduled;

- (CFAbsoluteTime)pausedUntilForServerName:(NSString *)serverName;

@end

@implementation MTOnegramWebSocketGateState

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _waiting = [[NSMutableArray alloc] init];
        _running = [[NSMutableArray alloc] init];
        _starts = [[NSMutableArray alloc] init];
        _stalls = [[NSMutableDictionary alloc] init];
        _pausedUntil = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (CFAbsoluteTime)pausedUntilForServerName:(NSString *)serverName
{
    return [_pausedUntil[serverName] doubleValue];
}

@end

static void MTOnegramWebSocketForgetTimesBefore(NSMutableArray *times, CFAbsoluteTime limit)
{
    while (times.count != 0 && [times[0] doubleValue] <= limit)
        [times removeObjectAtIndex:0];
}

@interface MTOnegramWebSocketHandshakeGate : NSObject

+ (MTOnegramWebSocketHandshakeGate *)sharedGate;
- (void)enqueueAttempt:(MTOnegramWebSocketAttempt *)attempt;
- (void)attemptFinished:(MTOnegramWebSocketAttempt *)attempt stalled:(bool)stalled succeeded:(bool)succeeded;
- (void)dropWaitingAttemptsForServer:(NSString *)server;

@end

@implementation MTOnegramWebSocketHandshakeGate
{
    NSMutableDictionary *_states;
}

+ (MTOnegramWebSocketHandshakeGate *)sharedGate
{
    static MTOnegramWebSocketHandshakeGate *gate = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        gate = [[MTOnegramWebSocketHandshakeGate alloc] init];
    });
    return gate;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _states = [[NSMutableDictionary alloc] init];
    return self;
}

- (MTOnegramWebSocketGateState *)stateForServer:(NSString *)server
{
    MTOnegramWebSocketGateState *state = _states[server];
    if (state == nil)
    {
        state = [[MTOnegramWebSocketGateState alloc] init];
        _states[server] = state;
    }
    return state;
}

- (void)enqueueAttempt:(MTOnegramWebSocketAttempt *)attempt
{
    [[self stateForServer:attempt.route.target].waiting addObject:attempt];
    [self pumpServer:attempt.route.target];
}

- (void)attemptFinished:(MTOnegramWebSocketAttempt *)attempt stalled:(bool)stalled succeeded:(bool)succeeded
{
    NSString *server = attempt.route.target;
    MTOnegramWebSocketGateState *state = _states[server];
    if (state == nil)
        return;
    bool wasRunning = [state.running containsObject:attempt];
    [state.waiting removeObject:attempt];
    [state.running removeObject:attempt];
    if (wasRunning)
    {
        NSString *serverName = attempt.serverName;
        CFAbsoluteTime now = MTAbsoluteSystemTime();
        if (succeeded)
        {
            [state.stalls removeObjectForKey:serverName];
        }
        else if (stalled)
        {
            NSMutableArray *stalls = state.stalls[serverName];
            if (stalls == nil)
            {
                stalls = [[NSMutableArray alloc] init];
                state.stalls[serverName] = stalls;
            }
            [stalls addObject:@(now)];
            MTOnegramWebSocketForgetTimesBefore(stalls, now - MTOnegramWebSocketGateStallWindow);
            if (stalls.count >= MTOnegramWebSocketGateStallLimit && [state pausedUntilForServerName:serverName] <= now)
            {
                state.pausedUntil[serverName] = @(now + MTOnegramWebSocketGatePause);
                [state.stalls removeObjectForKey:serverName];
                MTLog(@"WSTRACE gate server=%@ sni=%@ stage=pause seconds=%.0f waiting=%lu", server, serverName, MTOnegramWebSocketGatePause, (unsigned long)state.waiting.count);
            }
        }
    }
    [self pumpServer:server];
}

- (void)dropWaitingAttemptsForServer:(NSString *)server
{
    MTOnegramWebSocketGateState *state = _states[server];
    if (state.waiting.count == 0)
        return;
    NSArray *waiting = [state.waiting copy];
    [state.waiting removeAllObjects];
    for (MTOnegramWebSocketAttempt *attempt in waiting)
        [attempt skipUnreachableEndpoint];
}

- (MTOnegramWebSocketAttempt *)nextAttemptInState:(MTOnegramWebSocketGateState *)state now:(CFAbsoluteTime)now
{
    MTOnegramWebSocketAttempt *background = nil;
    for (MTOnegramWebSocketAttempt *attempt in state.waiting)
    {
        if ([state pausedUntilForServerName:attempt.serverName] > now)
            continue;
        if (attempt.poolKey == nil)
            return attempt;
        if (background == nil)
            background = attempt;
    }
    return background;
}

- (void)pumpServer:(NSString *)server
{
    MTOnegramWebSocketGateState *state = _states[server];
    if (state == nil)
        return;
    CFAbsoluteTime now = MTAbsoluteSystemTime();
    MTOnegramWebSocketForgetTimesBefore(state.starts, now - MTOnegramWebSocketGateWindow);
    while (state.running.count < MTOnegramWebSocketGateConcurrentHandshakes && state.starts.count < MTOnegramWebSocketGateHandshakeBudget)
    {
        MTOnegramWebSocketAttempt *attempt = [self nextAttemptInState:state now:now];
        if (attempt == nil)
            break;
        [state.waiting removeObject:attempt];
        [state.running addObject:attempt];
        [state.starts addObject:@(now)];
        [attempt begin];
    }
    if (state.waiting.count == 0 || state.pumpScheduled || state.running.count >= MTOnegramWebSocketGateConcurrentHandshakes)
        return;

    CFAbsoluteTime resumeAt = 0.0;
    if (state.starts.count >= MTOnegramWebSocketGateHandshakeBudget)
    {
        resumeAt = [state.starts[0] doubleValue] + MTOnegramWebSocketGateWindow;
    }
    else
    {
        for (MTOnegramWebSocketAttempt *attempt in state.waiting)
        {
            CFAbsoluteTime pausedUntil = [state pausedUntilForServerName:attempt.serverName];
            if (resumeAt == 0.0 || pausedUntil < resumeAt)
                resumeAt = pausedUntil;
        }
    }
    if (resumeAt <= now)
        return;
    state.pumpScheduled = true;
    __weak MTOnegramWebSocketHandshakeGate *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((resumeAt - now) * NSEC_PER_SEC)), [[MTTcpConnection tcpQueue] nativeQueue], ^
    {
        state.pumpScheduled = false;
        [weakSelf pumpServer:server];
    });
}

@end

static bool MTOnegramWebSocketErrorMeansUnreachable(NSError *error)
{
    if ([error.domain isEqualToString:NSPOSIXErrorDomain])
        return error.code == ETIMEDOUT || error.code == ECONNREFUSED;
    return [error.domain isEqualToString:GCDAsyncSocketErrorDomain] && error.code == GCDAsyncSocketConnectTimeoutError;
}

static NSDictionary *MTOnegramWebSocketTLSSettings(MTOnegramWebSocketRoute *route, NSTimeInterval verificationTime)
{
#if defined(ONEGRAM_ARMV6)
    NSMutableDictionary *settings = [NSMutableDictionary dictionaryWithObject:route.domain forKey:GCDAsyncSocketOpenSSLPeerName];
#else
    NSMutableDictionary *settings = [NSMutableDictionary dictionaryWithObject:route.domain forKey:(NSString *)kCFStreamSSLPeerName];
#endif
#if TARGET_OS_IPHONE
    NSData *trustedCertificates = [NSData dataWithBytes:MTOnegramCoreTLSRoots length:sizeof(MTOnegramCoreTLSRoots) - 1];
#if defined(ONEGRAM_ARMV6)
    [settings setObject:[NSNumber numberWithBool:YES] forKey:GCDAsyncSocketUseOpenSSL];
    [settings setObject:trustedCertificates forKey:GCDAsyncSocketOpenSSLTrustedCertificates];
    [settings setObject:[NSNumber numberWithDouble:verificationTime] forKey:GCDAsyncSocketOpenSSLVerificationTime];
    [settings setObject:[NSNumber numberWithBool:YES] forKey:GCDAsyncSocketOpenSSLSplitClientHello];
#else
    [settings setObject:@(YES) forKey:GCDAsyncSocketUseOpenSSL];
    [settings setObject:trustedCertificates forKey:GCDAsyncSocketOpenSSLTrustedCertificates];
    [settings setObject:@(verificationTime) forKey:GCDAsyncSocketOpenSSLVerificationTime];
    [settings setObject:@(YES) forKey:GCDAsyncSocketOpenSSLSplitClientHello];
#endif
    if (route.serverName != nil)
    {
        [settings setObject:route.serverName forKey:GCDAsyncSocketOpenSSLServerName];
        [settings setObject:[NSArray arrayWithObjects:@"web.telegram.org", @"telegram.org", nil] forKey:GCDAsyncSocketOpenSSLAlternatePeerNames];
    }
#endif
    return settings;
}

@implementation MTOnegramWebSocketAttempt
{
    NSString *_path;
    NSString *_interface;
    NSTimeInterval _verificationTime;
    MTNetworkUsageCalculationInfo *_usageCalculationInfo;
    GCDAsyncSocket *_socket;
    MTTimer *_timer;
    NSString *_key;
    CFAbsoluteTime _startedAt;
    CFAbsoluteTime _begunAt;
    bool _begun;
    bool _gated;
    bool _tcpConnected;
    bool _secured;
    bool _stalled;
    bool _finished;
}

- (instancetype)initWithRoute:(MTOnegramWebSocketRoute *)route path:(NSString *)path interface:(NSString *)interface verificationTime:(NSTimeInterval)verificationTime usageCalculationInfo:(MTNetworkUsageCalculationInfo *)usageCalculationInfo
{
    self = [super init];
    if (self != nil)
    {
        _route = route;
        _path = path;
        _interface = interface;
        _verificationTime = verificationTime;
        _usageCalculationInfo = usageCalculationInfo;
        _serverName = route.secure ? (route.serverName ?: route.domain) : nil;
    }
    return self;
}

- (void)trace:(NSString *)stage detail:(NSString *)detail
{
    MTLog(@"WSTRACE attempt=%p domain=%@ target=%@ sni=%@ stage=%@ %@", self, _route.domain, _route.target, _serverName ?: @"none", stage, detail ?: @"");
}

- (NSTimeInterval)armTimer
{
    NSTimeInterval timeout = MTOnegramWebSocketStageTimeout;
    if (_begun)
    {
        NSTimeInterval remaining = MTOnegramWebSocketAttemptTimeout - (MTAbsoluteSystemTime() - _begunAt);
        timeout = MIN(timeout, remaining);
    }
    if (timeout <= 0.0)
    {
        [self handshakeTimedOut];
        return 0.0;
    }
    [_timer invalidate];
    __weak MTOnegramWebSocketAttempt *weakSelf = self;
    _timer = [[MTTimer alloc] initWithTimeout:timeout repeat:false completion:^
    {
        [weakSelf handshakeTimedOut];
    } queue:[[MTTcpConnection tcpQueue] nativeQueue]];
    [_timer start];
    return timeout;
}

- (void)start
{
    _startedAt = MTAbsoluteSystemTime();
    if (!_route.secure)
    {
        [self begin];
        return;
    }
    _gated = true;
    [[MTOnegramWebSocketHandshakeGate sharedGate] enqueueAttempt:self];
    if (!_begun && !_finished)
    {
        [self armTimer];
        [self trace:@"wait" detail:nil];
    }
}

- (void)begin
{
    if (_finished || _begun)
        return;
    _begun = true;
    _begunAt = MTAbsoluteSystemTime();
    NSTimeInterval timeout = [self armTimer];
    if (timeout <= 0.0) return;
    _socket = [[GCDAsyncSocket alloc] initWithDelegate:self delegateQueue:[[MTTcpConnection tcpQueue] nativeQueue]];
    _socket.usageCalculationInfo = _usageCalculationInfo;
    [self trace:@"connect" detail:_begunAt - _startedAt >= 0.05 ? [NSString stringWithFormat:@"waited=%.0fms", (_begunAt - _startedAt) * 1000.0] : nil];

    NSError *error = nil;
    if (![_socket connectToHost:_route.target onPort:_route.port viaInterface:_interface withTimeout:timeout error:&error] || error != nil)
        [self failWithError:error rejected:false];
}

- (void)handshakeTimedOut
{
    if (_finished)
        return;
    if (!_begun)
    {
        _skipped = true;
        [self failWithError:[NSError errorWithDomain:@"MTTcpConnectionOnegramWebSocket" code:5 userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"WebSocket handshake to %@ postponed to stay under the network's TLS handshake limit", _route.target]}] rejected:false];
        return;
    }
    if (!_tcpConnected)
        [self endpointUnreachable];
    _stalled = _route.secure && _tcpConnected && !_secured;
    [self failWithError:[NSError errorWithDomain:@"MTTcpConnectionOnegramWebSocket" code:3 userInfo:@{NSLocalizedDescriptionKey: _stalled ? @"WebSocket TLS handshake timed out" : @"WebSocket handshake timed out"}] rejected:false];
}

- (void)endpointUnreachable
{
    MTOnegramWebSocketNoteEndpointUnreachable(_route);
    if (_gated)
        [[MTOnegramWebSocketHandshakeGate sharedGate] dropWaitingAttemptsForServer:_route.target];
}

- (void)skipUnreachableEndpoint
{
    if (_finished)
        return;
    _skipped = true;
    [self failWithError:[NSError errorWithDomain:@"MTTcpConnectionOnegramWebSocket" code:6 userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"%@ does not accept connections on this network", _route.endpoint]}] rejected:false];
}

- (void)cancel
{
    if (_finished)
        return;
    _finished = true;
    [_timer invalidate];
    _timer = nil;
    _socket.delegate = nil;
    [_socket disconnect];
    _socket = nil;
    if (_gated)
        [[MTOnegramWebSocketHandshakeGate sharedGate] attemptFinished:self stalled:false succeeded:false];
}

- (GCDAsyncSocket *)detachSocket
{
    GCDAsyncSocket *socket = _socket;
    _socket = nil;
    return socket;
}

- (void)failWithError:(NSError *)error rejected:(bool)rejected
{
    if (_finished)
        return;
    _finished = true;
    _error = error;
    _rejected = rejected;
    [_timer invalidate];
    _timer = nil;
    _socket.delegate = nil;
    [_socket disconnect];
    _socket = nil;
    if (_stalled)
        MTOnegramWebSocketNoteTLSInterference();
    if (_gated)
        [[MTOnegramWebSocketHandshakeGate sharedGate] attemptFinished:self stalled:_stalled succeeded:false];
    [self trace:@"fail" detail:error.localizedDescription];
    [_delegate onegramWebSocketAttemptFailed:self];
}

- (void)socket:(GCDAsyncSocket *)socket didConnectToHost:(NSString *)host port:(uint16_t)port
{
    if (_finished || socket != _socket)
        return;

    [_socket performBlock:^{
        int socketFd = [_socket socketFD];
        if (socketFd >= 0)
        {
            MTOnegramSetSocketOption(socketFd, IPPROTO_TCP, TCP_NODELAY, 1, NULL);
            MTOnegramSetSocketOption(socketFd, SOL_SOCKET, SO_RCVBUF, MTOnegramWebSocketSocketBuffer, NULL);
            MTOnegramSetSocketOption(socketFd, SOL_SOCKET, SO_SNDBUF, MTOnegramWebSocketSocketBuffer, NULL);
        }
    }];
    _tcpConnected = true;
    MTOnegramWebSocketNoteEndpointReachable(_route);
    [self trace:@"tcp" detail:[NSString stringWithFormat:@"host=%@ port=%d", host ?: @"none", (int)port]];
    if (_route.secure)
    {
        if ([self armTimer] > 0.0)
            [_socket startTLS:MTOnegramWebSocketTLSSettings(_route, _verificationTime)];
    }
    else
        [self requestUpgrade];
}

- (void)socketDidSecure:(GCDAsyncSocket *)socket
{
    if (_finished || socket != _socket)
        return;

    _secured = true;
    [self trace:@"tls" detail:nil];
    [self requestUpgrade];
}

- (void)requestUpgrade
{
    uint8_t randomBytes[16];
    arc4random_buf(randomBytes, sizeof(randomBytes));
    _key = MTOnegramBase64([NSData dataWithBytes:randomBytes length:sizeof(randomBytes)]);

    NSString *request = [NSString stringWithFormat:@"GET %@ HTTP/1.1\r\nHost: %@\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: %@\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Protocol: binary\r\nOrigin: %@\r\nUser-Agent: %@\r\n\r\n", _path, _route.domain, _key, MTOnegramWebSocketOrigin, MTOnegramWebSocketUserAgent];
    NSTimeInterval remaining = [self armTimer];
    if (remaining <= 0.0) return;
    [_socket writeData:[request dataUsingEncoding:NSUTF8StringEncoding] withTimeout:remaining tag:0];
    NSData *headerTerminator = [@"\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
    [_socket readDataToData:headerTerminator withTimeout:remaining maxLength:32768 tag:MTTcpOnegramWebSocketHttpHeader];
}

- (void)socket:(GCDAsyncSocket *)socket didReadData:(NSData *)rawData withTag:(long)tag
{
    if (_finished || socket != _socket || tag != MTTcpOnegramWebSocketHttpHeader)
        return;

    NSString *response = [[NSString alloc] initWithData:rawData encoding:NSUTF8StringEncoding];
    NSArray *lines = [response componentsSeparatedByString:@"\r\n"];
    NSString *statusLine = lines.count == 0 ? @"" : [lines objectAtIndex:0];
    NSString *accept = nil;
    for (NSString *line in lines)
    {
        NSRange separator = [line rangeOfString:@":"];
        if (separator.location == NSNotFound)
            continue;
        NSString *name = [[line substringToIndex:separator.location] lowercaseString];
        if ([name isEqualToString:@"sec-websocket-accept"])
            accept = [[line substringFromIndex:separator.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }

    NSString *source = [NSString stringWithFormat:@"%@258EAFA5-E914-47DA-95CA-C5AB0DC85B11", _key ?: @""];
    NSData *expectedDigest = MTSha1([source dataUsingEncoding:NSUTF8StringEncoding]);
    NSString *expectedAccept = MTOnegramBase64(expectedDigest);
    bool valid = [statusLine rangeOfString:@" 101 "].location != NSNotFound && accept.length != 0 && [accept isEqualToString:expectedAccept];
    [self trace:@"http" detail:[NSString stringWithFormat:@"status=%@ acceptValid=%d", statusLine.length != 0 ? statusLine : @"empty", valid ? 1 : 0]];
    if (!valid)
    {
        [self failWithError:[NSError errorWithDomain:@"MTTcpConnectionOnegramWebSocket" code:2 userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"WebSocket handshake rejected by %@: %@", _route.domain, statusLine.length != 0 ? statusLine : @"empty response"]}] rejected:true];
        return;
    }

    _finished = true;
    [_timer invalidate];
    _timer = nil;
    _latency = MTAbsoluteSystemTime() - _begunAt;
    [self trace:@"open" detail:[NSString stringWithFormat:@"latency=%.0fms", _latency * 1000.0]];
    if (_gated)
        [[MTOnegramWebSocketHandshakeGate sharedGate] attemptFinished:self stalled:false succeeded:true];
    [_delegate onegramWebSocketAttemptOpened:self];
}

- (void)socketDidDisconnect:(GCDAsyncSocket *)socket withError:(NSError *)error
{
    if (_finished || socket != _socket)
        return;
    if (!_tcpConnected && MTOnegramWebSocketErrorMeansUnreachable(error))
        [self endpointUnreachable];
    else if (_route.secure && _tcpConnected && !_secured)
    {
        bool reset = [error.domain isEqualToString:NSPOSIXErrorDomain] && (error.code == ECONNRESET || error.code == EPIPE);
        bool closed = error == nil || ([error.domain isEqualToString:GCDAsyncSocketErrorDomain] && error.code == GCDAsyncSocketClosedError);
        _stalled = reset || closed;
    }
    [self failWithError:error ?: [NSError errorWithDomain:@"MTTcpConnectionOnegramWebSocket" code:4 userInfo:@{NSLocalizedDescriptionKey: @"WebSocket connection closed during handshake"}] rejected:false];
}

@end

@interface MTOnegramWebSocketPoolEntry : NSObject <GCDAsyncSocketDelegate>

@property (nonatomic, strong) GCDAsyncSocket *socket;
@property (nonatomic, strong) MTOnegramWebSocketRoute *route;
@property (nonatomic, strong) NSString *key;
@property (nonatomic) CFAbsoluteTime createdAt;

@end

@interface MTOnegramWebSocketPoolDemand : NSObject

@property (nonatomic, strong) NSArray *candidates;
@property (nonatomic, strong) NSString *path;
@property (nonatomic, strong) NSString *interface;
@property (nonatomic) NSTimeInterval verificationTime;
@property (nonatomic) CFAbsoluteTime lastDemand;

@end

@implementation MTOnegramWebSocketPoolDemand

@end

@interface MTOnegramWebSocketPool : NSObject <MTOnegramWebSocketAttemptDelegate>

+ (MTOnegramWebSocketPool *)sharedPool;
- (void)noteDemandForKey:(NSString *)key candidates:(NSArray *)candidates path:(NSString *)path interface:(NSString *)interface verificationTime:(NSTimeInterval)verificationTime;
- (GCDAsyncSocket *)takeSocketForKey:(NSString *)key route:(MTOnegramWebSocketRoute **)route;
- (MTOnegramWebSocketAttempt *)takeAttemptForKey:(NSString *)key route:(MTOnegramWebSocketRoute *)route;
- (void)adoptAttempt:(MTOnegramWebSocketAttempt *)attempt key:(NSString *)key;
- (void)storeSocket:(GCDAsyncSocket *)socket route:(MTOnegramWebSocketRoute *)route key:(NSString *)key;
- (void)entryDisconnected:(MTOnegramWebSocketPoolEntry *)entry;

@end

@implementation MTOnegramWebSocketPoolEntry

- (void)socketDidDisconnect:(GCDAsyncSocket *)socket withError:(NSError *)__unused error
{
    if (socket != _socket)
        return;
    [[MTOnegramWebSocketPool sharedPool] entryDisconnected:self];
}

@end

@implementation MTOnegramWebSocketPool
{
    NSMutableDictionary *_entries;
    NSMutableDictionary *_attempts;
    NSMutableDictionary *_demands;
}

+ (MTOnegramWebSocketPool *)sharedPool
{
    static MTOnegramWebSocketPool *pool = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        pool = [[MTOnegramWebSocketPool alloc] init];
    });
    return pool;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _entries = [[NSMutableDictionary alloc] init];
        _attempts = [[NSMutableDictionary alloc] init];
        _demands = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (NSMutableArray *)entriesForKey:(NSString *)key
{
    NSMutableArray *entries = _entries[key];
    if (entries == nil)
    {
        entries = [[NSMutableArray alloc] init];
        _entries[key] = entries;
    }
    return entries;
}

- (NSMutableArray *)attemptsForKey:(NSString *)key
{
    NSMutableArray *attempts = _attempts[key];
    if (attempts == nil)
    {
        attempts = [[NSMutableArray alloc] init];
        _attempts[key] = attempts;
    }
    return attempts;
}

- (void)discardEntry:(MTOnegramWebSocketPoolEntry *)entry
{
    [[self entriesForKey:entry.key] removeObject:entry];
    entry.socket.delegate = nil;
    [entry.socket disconnect];
    entry.socket = nil;
}

- (void)entryDisconnected:(MTOnegramWebSocketPoolEntry *)entry
{
    [self discardEntry:entry];
}

- (bool)demandIsRecentForKey:(NSString *)key
{
    MTOnegramWebSocketPoolDemand *demand = _demands[key];
    return demand != nil && CFAbsoluteTimeGetCurrent() - demand.lastDemand < MTOnegramWebSocketPoolDemandWindow;
}

- (void)refillKey:(NSString *)key
{
    MTOnegramWebSocketPoolDemand *demand = _demands[key];
    if (demand == nil || ![self demandIsRecentForKey:key])
        return;
    NSMutableArray *attempts = [self attemptsForKey:key];
    NSArray *routes = MTOnegramWebSocketOrderedRoutes(demand.candidates);
    if (routes.count == 0)
        return;
    NSUInteger occupied = [self entriesForKey:key].count + attempts.count;
    for (NSUInteger slot = occupied; slot < MTOnegramWebSocketPoolCapacity; slot++)
    {
        MTOnegramWebSocketAttempt *attempt = [[MTOnegramWebSocketAttempt alloc] initWithRoute:routes[0] path:demand.path interface:demand.interface verificationTime:demand.verificationTime usageCalculationInfo:nil];
        attempt.delegate = self;
        attempt.poolKey = key;
        [attempts addObject:attempt];
        [attempt start];
    }
}

- (void)noteDemandForKey:(NSString *)key candidates:(NSArray *)candidates path:(NSString *)path interface:(NSString *)interface verificationTime:(NSTimeInterval)verificationTime
{
    MTOnegramWebSocketPoolDemand *demand = _demands[key];
    if (demand == nil)
    {
        demand = [[MTOnegramWebSocketPoolDemand alloc] init];
        _demands[key] = demand;
    }
    demand.candidates = candidates;
    demand.path = path;
    demand.interface = interface;
    demand.verificationTime = verificationTime;
    demand.lastDemand = CFAbsoluteTimeGetCurrent();
    [self refillKey:key];
}

- (GCDAsyncSocket *)takeSocketForKey:(NSString *)key route:(MTOnegramWebSocketRoute **)route
{
    NSMutableArray *entries = [self entriesForKey:key];
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    while (entries.count != 0)
    {
        MTOnegramWebSocketPoolEntry *entry = [entries lastObject];
        [entries removeLastObject];
        GCDAsyncSocket *socket = entry.socket;
        entry.socket = nil;
        bool stalled = MTOnegramWebSocketRecordForRoute(entry.route).stalledUntil > now;
        if (!stalled && now - entry.createdAt < MTOnegramWebSocketPoolLifetime && socket != nil && ![socket isDisconnected])
        {
            [socket synchronouslySetDelegate:nil delegateQueue:[[MTTcpConnection tcpQueue] nativeQueue]];
            if (route != NULL)
                *route = entry.route;
            return socket;
        }
        socket.delegate = nil;
        [socket disconnect];
    }
    return nil;
}

- (void)storeSocket:(GCDAsyncSocket *)socket route:(MTOnegramWebSocketRoute *)route key:(NSString *)key
{
    if (socket == nil)
        return;
    NSMutableArray *entries = [self entriesForKey:key];
    if (entries.count >= MTOnegramWebSocketPoolCapacity)
    {
        socket.delegate = nil;
        [socket disconnect];
        return;
    }
    MTOnegramWebSocketPoolEntry *entry = [[MTOnegramWebSocketPoolEntry alloc] init];
    entry.socket = socket;
    entry.route = route;
    entry.key = key;
    entry.createdAt = CFAbsoluteTimeGetCurrent();
    socket.usageCalculationInfo = nil;
    [socket synchronouslySetDelegate:entry delegateQueue:[[MTTcpConnection tcpQueue] nativeQueue]];
    [entries addObject:entry];

    __weak MTOnegramWebSocketPoolEntry *weakEntry = entry;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MTOnegramWebSocketPoolLifetime * NSEC_PER_SEC)), [[MTTcpConnection tcpQueue] nativeQueue], ^
    {
        MTOnegramWebSocketPoolEntry *expired = weakEntry;
        if (expired == nil || expired.socket == nil)
            return;
        [self discardEntry:expired];
        [self refillKey:key];
    });
}

- (MTOnegramWebSocketAttempt *)takeAttemptForKey:(NSString *)key route:(MTOnegramWebSocketRoute *)route
{
    NSMutableArray *attempts = _attempts[key];
    for (NSUInteger i = 0; i < attempts.count; i++)
    {
        MTOnegramWebSocketAttempt *attempt = attempts[i];
        if (![attempt.route.key isEqualToString:route.key])
            continue;
        [attempts removeObjectAtIndex:i];
        attempt.poolKey = nil;
        return attempt;
    }
    return nil;
}

- (void)adoptAttempt:(MTOnegramWebSocketAttempt *)attempt key:(NSString *)key
{
    NSMutableArray *attempts = [self attemptsForKey:key];
    if ([self entriesForKey:key].count + attempts.count >= MTOnegramWebSocketPoolCapacity)
    {
        [attempt cancel];
        return;
    }
    attempt.delegate = self;
    attempt.poolKey = key;
    [attempts addObject:attempt];
}

- (void)onegramWebSocketAttemptOpened:(MTOnegramWebSocketAttempt *)attempt
{
    [[self attemptsForKey:attempt.poolKey] removeObject:attempt];
    MTOnegramWebSocketNoteRouteSuccess(attempt.route, attempt.latency);
    [self storeSocket:[attempt detachSocket] route:attempt.route key:attempt.poolKey];
}

- (void)onegramWebSocketAttemptFailed:(MTOnegramWebSocketAttempt *)attempt
{
    [[self attemptsForKey:attempt.poolKey] removeObject:attempt];
    if (!attempt.skipped)
        MTOnegramWebSocketNoteRouteFailure(attempt.route, attempt.rejected);
}

@end


@interface MTTcpConnection () <GCDAsyncSocketDelegate, MTOnegramWebSocketAttemptDelegate>
{   
    GCDAsyncSocket *_socket;
    bool _closed;
    
    bool _useIntermediateFormat;
    
    int32_t _datacenterTag;
    
    uint8_t _quickAckByte;
    
    MTTimer *_responseTimeoutTimer;
    NSTimeInterval _minResponseTimeout;
    
    bool _readingPartialData;
    NSData *_packetHead;
    NSUInteger _packetRestLength;
    NSUInteger _packetRestReceivedLength;
    
    bool _delegateImplementsProgressUpdated;
    NSData *_firstPacketControlByte;
    
    bool _addedControlHeader;
    
    MTAesCtr *_outgoingAesCtr;
    MTAesCtr *_incomingAesCtr;
    
    MTNetworkUsageCalculationInfo *_usageCalculationInfo;
    
    NSString *_socksIp;
    int32_t _socksPort;
    NSString *_socksUsername;
    NSString *_socksPassword;
    
    NSString *_mtpIp;
    int32_t _mtpPort;
    NSData *_mtpSecret;

    __weak MTContext *_context;
    bool _onegramWebSocket;
    bool _onegramWebSocketReady;
    bool _onegramWebSocketReportedOpen;
    NSError *_onegramWebSocketLastError;
    MTOnegramWebSocketRoute *_onegramWebSocketRoute;
    uint64_t _onegramWebSocketReceivedLength;
    NSString *_onegramWebSocketPoolKey;
    NSArray *_onegramWebSocketCandidates;
    NSMutableSet *_onegramWebSocketTriedRoutes;
    NSMutableArray *_onegramWebSocketAttempts;
    MTTimer *_onegramWebSocketStaggerTimer;
    uint8_t _onegramWebSocketFrameOpcode;
    uint8_t _onegramWebSocketFragmentOpcode;
    bool _onegramWebSocketFrameFin;
    NSUInteger _onegramWebSocketFrameLength;
    NSMutableData *_onegramWebSocketFragment;
    NSMutableData *_onegramWebSocketTransportBuffer;
    
    MTMetaDisposable *_resolveDisposable;
}

@property (nonatomic) int64_t packetHeadDecodeToken;
@property (nonatomic, strong) id packetProgressToken;

- (NSInteger)onegramWebSocketDatacenterId;
- (bool)onegramWebSocketTesting;
- (NSString *)onegramWebSocketPath;
- (void)onegramPrepareSocket;
- (void)onegramWebSocketAttemptsExhausted;
- (void)onegramStartDirectFallback;
- (void)onegramStartWebSocket;
- (void)onegramLaunchWebSocketAttempt;
- (void)onegramCancelWebSocketAttempts;
- (void)onegramAdoptWebSocket:(GCDAsyncSocket *)socket route:(MTOnegramWebSocketRoute *)route;
- (void)onegramWebSocketOpened;
- (void)onegramPostWebSocketEvent:(MTTcpConnectionOnegramWebSocketEvent)event error:(NSError *)error;
- (void)onegramWebSocketTrace:(NSString *)stage detail:(NSString *)detail;
- (void)onegramReadNextWebSocketFrame;
- (void)onegramReadWebSocketPayload;
- (void)onegramSendWebSocketPayload:(NSData *)payload opcode:(uint8_t)opcode;
- (void)onegramDeliverPacketData:(NSData *)packetData;
- (void)onegramProcessTransportFrame:(NSData *)rawData;
- (void)onegramHandleWebSocketFramePayload:(NSData *)payload;

@end

NSString *const MTTcpConnectionOnegramWebSocketStatusNotification = @"MTTcpConnectionOnegramWebSocketStatusNotification";
NSString *const MTTcpConnectionOnegramWebSocketEventKey = @"event";
NSString *const MTTcpConnectionOnegramWebSocketConnectionKey = @"connection";
NSString *const MTTcpConnectionOnegramWebSocketErrorKey = @"error";

@implementation MTTcpConnection

+ (MTQueue *)tcpQueue
{
    static MTQueue *queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = [[MTQueue alloc] initWithName:"org.mtproto.tcpQueue" targetPriority:DISPATCH_QUEUE_PRIORITY_HIGH];
    });
    return queue;
}

+ (void)setOnegramWebSocketRelayDomains:(NSArray *)domains
{
    NSArray *relayDomains = [domains copy];
    [[MTTcpConnection tcpQueue] dispatchOnQueue:^
    {
        MTOnegramWebSocketRelayDomainOverride = relayDomains;
    }];
}

- (instancetype)initWithContext:(MTContext *)context datacenterId:(NSInteger)datacenterId address:(MTDatacenterAddress *)address interface:(NSString *)interface usageCalculationInfo:(MTNetworkUsageCalculationInfo *)usageCalculationInfo
{
#ifdef DEBUG
    NSAssert(address != nil, @"address should not be nil");
#endif
    
    self = [super init];
    if (self != nil)
    {
        _internalId = [[MTInternalId(MTTcpConnection) alloc] init];
        
        _address = address;
        _context = context;
        
        _interface = interface;
        _usageCalculationInfo = usageCalculationInfo;
        
        if (context.apiEnvironment.datacenterAddressOverrides[@(datacenterId)] != nil) {
            _firstPacketControlByte = [context.apiEnvironment tcpPayloadPrefix];
        }
        
        if (context.apiEnvironment.onegramWebSocketEnabled) {
            _onegramWebSocket = true;
        } else if (context.apiEnvironment.socksProxySettings != nil) {
            if (context.apiEnvironment.socksProxySettings.secret != nil) {
                _mtpIp = context.apiEnvironment.socksProxySettings.ip;
                _mtpPort = context.apiEnvironment.socksProxySettings.port;
                _mtpSecret = context.apiEnvironment.socksProxySettings.secret;
            } else {
                _socksIp = context.apiEnvironment.socksProxySettings.ip;
                _socksPort = context.apiEnvironment.socksProxySettings.port;
                _socksUsername = context.apiEnvironment.socksProxySettings.username;
                _socksPassword = context.apiEnvironment.socksProxySettings.password;
            }
        }
        _minResponseTimeout = [_socksIp isEqualToString:@"127.0.0.1"] ? MTLocalCoreTcpResponseTimeout : MTMinTcpResponseTimeout;
        
        if (_mtpSecret != nil) {
            if ([MTSocksProxySettings secretSupportsExtendedPadding:_mtpSecret]) {
                _useIntermediateFormat = true;
            }
        } else if ([MTSocksProxySettings secretSupportsExtendedPadding:_address.secret]) {
            _useIntermediateFormat = true;
        }
        if (_onegramWebSocket)
            _useIntermediateFormat = false;
        
        _resolveDisposable = [[MTMetaDisposable alloc] init];
        
        if (context.isTestingEnvironment) {
            if (address.preferForMedia) {
                _datacenterTag = -(int32_t)(10000 + datacenterId);
            } else {
                _datacenterTag = (int32_t)(10000 + datacenterId);
            }
        } else {
            if (address.preferForMedia) {
                _datacenterTag = -(int32_t)datacenterId;
            } else {
                _datacenterTag = (int32_t)datacenterId;
            }
        }
    }
    return self;
}

- (void)dealloc
{
    GCDAsyncSocket *socket = _socket;
    socket.delegate = nil;
    _socket = nil;
    
    MTTimer *responseTimeoutTimer = _responseTimeoutTimer;
    
    MTMetaDisposable *resolveDisposable = _resolveDisposable;
    MTTimer *staggerTimer = _onegramWebSocketStaggerTimer;
    NSArray *attempts = _onegramWebSocketAttempts;
    
    [[MTTcpConnection tcpQueue] dispatchOnQueue:^
    {
        [responseTimeoutTimer invalidate];
        [staggerTimer invalidate];
        for (MTOnegramWebSocketAttempt *attempt in attempts)
        {
            attempt.delegate = nil;
            [attempt cancel];
        }
        
        [socket disconnect];
        [resolveDisposable dispose];
    }];
}

- (void)setUsageCalculationInfo:(MTNetworkUsageCalculationInfo *)usageCalculationInfo {
    [[MTTcpConnection tcpQueue] dispatchOnQueue:^{
        _usageCalculationInfo = usageCalculationInfo;
        _socket.usageCalculationInfo = usageCalculationInfo;
    }];
}

- (void)setDelegate:(id<MTTcpConnectionDelegate>)delegate
{
    [[MTTcpConnection tcpQueue] dispatchOnQueue:^{
        _delegate = delegate;
        
        _delegateImplementsProgressUpdated = [delegate respondsToSelector:@selector(tcpConnectionProgressUpdated:packetProgressToken:packetLength:progress:)];
    } synchronous:true];
}

- (NSInteger)onegramWebSocketDatacenterId
{
    NSInteger value = _datacenterTag;
    if (value < 0)
        value = -value;
    if (value >= 10000)
        value -= 10000;
    return value;
}

- (bool)onegramWebSocketTesting
{
    NSInteger value = _datacenterTag;
    if (value < 0)
        value = -value;
    return value >= 10000;
}

- (NSString *)onegramWebSocketPath
{
    return [self onegramWebSocketTesting] ? @"/apiws_test" : @"/apiws";
}

- (void)onegramPrepareSocket
{
    GCDAsyncSocket *oldSocket = _socket;
    if (oldSocket != nil)
    {
        oldSocket.delegate = nil;
        [oldSocket disconnect];
    }

    _socket = [[GCDAsyncSocket alloc] initWithDelegate:self delegateQueue:[[MTTcpConnection tcpQueue] nativeQueue]];
    _socket.usageCalculationInfo = _usageCalculationInfo;
}

- (void)onegramWebSocketAttemptsExhausted
{
    if (_closed)
        return;

    NSError *error = _onegramWebSocketLastError;
    if (error == nil)
        error = [NSError errorWithDomain:@"MTTcpConnectionOnegramWebSocket" code:1 userInfo:@{NSLocalizedDescriptionKey: @"No WebSocket endpoint is reachable"}];
    [self onegramWebSocketTrace:@"exhausted" detail:error.localizedDescription];
    [self onegramPostWebSocketEvent:MTTcpConnectionOnegramWebSocketEventUnavailable error:error];
    [self onegramStartDirectFallback];
}

- (void)onegramWebSocketTrace:(NSString *)stage detail:(NSString *)detail
{
    MTLog(@"WSTRACE connection=%p primary=%d attempts=%lu domain=%@ target=%@ stage=%@ %@", self, _usageCalculationInfo.primaryConnection ? 1 : 0, (unsigned long)_onegramWebSocketTriedRoutes.count, _onegramWebSocketRoute.domain ?: @"none", _onegramWebSocketRoute.target ?: @"none", stage, detail ?: @"");
}

- (void)onegramPostWebSocketEvent:(MTTcpConnectionOnegramWebSocketEvent)event error:(NSError *)error
{
    NSMutableDictionary *userInfo = [[NSMutableDictionary alloc] init];
    userInfo[MTTcpConnectionOnegramWebSocketEventKey] = @(event);
    userInfo[MTTcpConnectionOnegramWebSocketConnectionKey] = _internalId;
    if (error != nil)
        userInfo[MTTcpConnectionOnegramWebSocketErrorKey] = error;
    [[NSNotificationCenter defaultCenter] postNotificationName:MTTcpConnectionOnegramWebSocketStatusNotification object:nil userInfo:userInfo];
}

- (void)onegramStartDirectFallback
{
    if (_closed)
        return;

    [self onegramCancelWebSocketAttempts];
    _onegramWebSocket = false;
    _onegramWebSocketReady = false;
    _onegramWebSocketRoute = nil;
    _onegramWebSocketFragment = nil;
    _onegramWebSocketTransportBuffer = nil;
    _addedControlHeader = false;
    _outgoingAesCtr = nil;
    _incomingAesCtr = nil;
    _useIntermediateFormat = [MTSocksProxySettings secretSupportsExtendedPadding:_address.secret];

    [self onegramPrepareSocket];

    NSError *error = nil;
    if (![_socket connectToHost:_address.ip onPort:_address.port viaInterface:_interface withTimeout:12 error:&error] || error != nil)
    {
        [self closeAndNotify];
        return;
    }

    if (_useIntermediateFormat)
        [_socket readDataToLength:4 withTimeout:-1 tag:MTTcpReadTagPacketFullLength];
    else
        [_socket readDataToLength:1 withTimeout:-1 tag:MTTcpReadTagPacketShortLength];
}

- (void)onegramStartWebSocket
{
    if (_closed)
        return;

    NSInteger dc = [self onegramWebSocketDatacenterId];
    bool testing = [self onegramWebSocketTesting];
    bool media = _datacenterTag < 0;
    _onegramWebSocketCandidates = MTOnegramWebSocketCandidateRoutes(dc, media, testing);
    _onegramWebSocketTriedRoutes = [[NSMutableSet alloc] init];
    _onegramWebSocketAttempts = [[NSMutableArray alloc] init];
    _onegramWebSocketPoolKey = [NSString stringWithFormat:@"%d|%d|%d|%@", (int)dc, media ? 1 : 0, testing ? 1 : 0, _interface ?: @""];
    if (_onegramWebSocketCandidates.count == 0)
    {
        [self onegramWebSocketAttemptsExhausted];
        return;
    }

    MTOnegramWebSocketPool *pool = [MTOnegramWebSocketPool sharedPool];
    MTOnegramWebSocketRoute *pooledRoute = nil;
    GCDAsyncSocket *pooledSocket = [pool takeSocketForKey:_onegramWebSocketPoolKey route:&pooledRoute];
    if (pooledSocket != nil)
    {
        [self onegramWebSocketTrace:@"pool" detail:nil];
        [self onegramAdoptWebSocket:pooledSocket route:pooledRoute];
        return;
    }
    [self onegramLaunchWebSocketAttempt];
}

- (void)onegramLaunchWebSocketAttempt
{
    [_onegramWebSocketStaggerTimer invalidate];
    _onegramWebSocketStaggerTimer = nil;
    if (_closed || !_onegramWebSocket || _onegramWebSocketReady)
        return;

    MTOnegramWebSocketRoute *route = nil;
    for (MTOnegramWebSocketRoute *candidate in MTOnegramWebSocketOrderedRoutes(_onegramWebSocketCandidates))
    {
        if (![_onegramWebSocketTriedRoutes containsObject:candidate.key])
        {
            route = candidate;
            break;
        }
    }
    if (route == nil)
    {
        if (_onegramWebSocketAttempts.count == 0)
            [self onegramWebSocketAttemptsExhausted];
        return;
    }

    [_onegramWebSocketTriedRoutes addObject:route.key];
    MTOnegramWebSocketAttempt *attempt = [[MTOnegramWebSocketPool sharedPool] takeAttemptForKey:_onegramWebSocketPoolKey route:route];
    bool reused = attempt != nil;
    if (!reused)
        attempt = [[MTOnegramWebSocketAttempt alloc] initWithRoute:route path:[self onegramWebSocketPath] interface:_interface verificationTime:[_context globalTime] usageCalculationInfo:_usageCalculationInfo];
    attempt.delegate = self;
    [_onegramWebSocketAttempts addObject:attempt];
    if (!reused)
    {
        [attempt start];
        if (![_onegramWebSocketAttempts containsObject:attempt])
            return;
    }

    if (!_onegramWebSocketReady && _onegramWebSocketAttempts.count < MTOnegramWebSocketParallelAttempts && _onegramWebSocketTriedRoutes.count < _onegramWebSocketCandidates.count)
    {
        __weak MTTcpConnection *weakSelf = self;
        _onegramWebSocketStaggerTimer = [[MTTimer alloc] initWithTimeout:MTOnegramWebSocketStagger repeat:false completion:^
        {
            [weakSelf onegramLaunchWebSocketAttempt];
        } queue:[MTTcpConnection tcpQueue].nativeQueue];
        [_onegramWebSocketStaggerTimer start];
    }
}

- (void)onegramCancelWebSocketAttempts
{
    [_onegramWebSocketStaggerTimer invalidate];
    _onegramWebSocketStaggerTimer = nil;
    NSArray *attempts = _onegramWebSocketAttempts;
    _onegramWebSocketAttempts = nil;
    for (MTOnegramWebSocketAttempt *attempt in attempts)
    {
        attempt.delegate = nil;
        [attempt cancel];
    }
}

- (void)onegramWebSocketAttemptOpened:(MTOnegramWebSocketAttempt *)attempt
{
    [_onegramWebSocketAttempts removeObject:attempt];
    MTOnegramWebSocketNoteRouteSuccess(attempt.route, attempt.latency);
    GCDAsyncSocket *socket = [attempt detachSocket];
    if (_closed || !_onegramWebSocket || _onegramWebSocketReady)
    {
        [[MTOnegramWebSocketPool sharedPool] storeSocket:socket route:attempt.route key:_onegramWebSocketPoolKey];
        return;
    }

    [_onegramWebSocketStaggerTimer invalidate];
    _onegramWebSocketStaggerTimer = nil;
    NSArray *others = _onegramWebSocketAttempts;
    _onegramWebSocketAttempts = nil;
    MTOnegramWebSocketPool *pool = [MTOnegramWebSocketPool sharedPool];
    for (MTOnegramWebSocketAttempt *other in others)
        [pool adoptAttempt:other key:_onegramWebSocketPoolKey];
    [self onegramAdoptWebSocket:socket route:attempt.route];
}

- (void)onegramWebSocketAttemptFailed:(MTOnegramWebSocketAttempt *)attempt
{
    [_onegramWebSocketAttempts removeObject:attempt];
    if (!attempt.skipped)
        MTOnegramWebSocketNoteRouteFailure(attempt.route, attempt.rejected);
    if (attempt.error != nil)
        _onegramWebSocketLastError = attempt.error;
    if (_closed || !_onegramWebSocket || _onegramWebSocketReady)
        return;
    [self onegramLaunchWebSocketAttempt];
}

- (void)onegramAdoptWebSocket:(GCDAsyncSocket *)socket route:(MTOnegramWebSocketRoute *)route
{
    _socket = socket;
    _socket.usageCalculationInfo = _usageCalculationInfo;
    [_socket synchronouslySetDelegate:self delegateQueue:[[MTTcpConnection tcpQueue] nativeQueue]];
    _onegramWebSocketRoute = route;
    _onegramWebSocketReceivedLength = 0;
#if TARGET_OS_IPHONE
    if ([self og_isBackgroundPrimaryTransport])
        [self og_prepareBackgroundPrimarySocketForHost:route.target port:route.port];
#endif
    [self onegramWebSocketOpened];
    if (!_closed && _onegramWebSocketReady)
        [[MTOnegramWebSocketPool sharedPool] noteDemandForKey:_onegramWebSocketPoolKey candidates:_onegramWebSocketCandidates path:[self onegramWebSocketPath] interface:_interface verificationTime:[_context globalTime]];
}

- (void)onegramWebSocketOpened
{
    _onegramWebSocketReady = true;
    _onegramWebSocketLastError = nil;
    _onegramWebSocketReportedOpen = true;
    [self onegramWebSocketTrace:@"open" detail:nil];
    [self onegramPostWebSocketEvent:MTTcpConnectionOnegramWebSocketEventOpened error:nil];
    if (_connectionOpened)
        _connectionOpened();
    id<MTTcpConnectionDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(tcpConnectionOpened:)])
        [delegate tcpConnectionOpened:self];
    [self onegramReadNextWebSocketFrame];
}

- (void)onegramReadNextWebSocketFrame
{
    if (_closed || !_onegramWebSocketReady || _socket == nil)
        return;
    [_socket readDataToLength:2 withTimeout:-1 tag:MTTcpOnegramWebSocketFrameHeader];
}

- (void)onegramReadWebSocketPayload
{
    if (_onegramWebSocketFrameLength > MTOnegramWebSocketMaxMessageLength)
    {
        [self closeAndNotify];
        return;
    }

    if (_onegramWebSocketFrameLength == 0)
        [self onegramHandleWebSocketFramePayload:[NSData data]];
    else
        [_socket readDataToLength:_onegramWebSocketFrameLength withTimeout:-1 tag:MTTcpOnegramWebSocketFramePayload];
}

- (void)onegramSendWebSocketPayload:(NSData *)payload opcode:(uint8_t)opcode
{
    if (_socket == nil || !_onegramWebSocketReady)
        return;
    [_socket writeData:MTOnegramWebSocketFrame(payload ?: [NSData data], opcode) withTimeout:-1 tag:0];
}

- (void)onegramDeliverPacketData:(NSData *)packetData
{
    [_responseTimeoutTimer invalidate];
    _responseTimeoutTimer = nil;
    _packetHeadDecodeToken = -1;
    _packetProgressToken = nil;

    if (packetData.length % 4 != 0)
    {
        int32_t realLength = ((int32_t)packetData.length) & (~3);
        packetData = [packetData subdataWithRange:NSMakeRange(0, (NSUInteger)realLength)];
    }

    bool ignorePacket = false;
    if (packetData.length >= 4)
    {
        int32_t header = 0;
        [packetData getBytes:&header length:4];
        if (header == 0xffffffff)
        {
            if (packetData.length >= 8)
            {
                int32_t ackId = 0;
                [packetData getBytes:&ackId range:NSMakeRange(4, 4)];
                ackId &= ((uint32_t)0xffffffff ^ (uint32_t)(((uint32_t)1) << 31));
                ackId = (int32_t)OSSwapInt32(ackId);
                id<MTTcpConnectionDelegate> delegate = _delegate;
                if ([delegate respondsToSelector:@selector(tcpConnectionReceivedQuickAck:quickAck:)])
                    [delegate tcpConnectionReceivedQuickAck:self quickAck:ackId];
                ignorePacket = true;
            }
        }
        else if (header == 0 && packetData.length < 16)
        {
            ignorePacket = true;
        }
    }

    if (!ignorePacket)
    {
        if (_connectionReceivedData)
            _connectionReceivedData(packetData);
        id<MTTcpConnectionDelegate> delegate = _delegate;
        if ([delegate respondsToSelector:@selector(tcpConnectionReceivedData:data:)])
            [delegate tcpConnectionReceivedData:self data:packetData];
    }
}

- (void)onegramProcessTransportFrame:(NSData *)rawData
{
    if (_incomingAesCtr == nil || rawData.length == 0)
        return;

    bool delivered = _onegramWebSocketReceivedLength >= MTOnegramWebSocketDeliveredLength;
    _onegramWebSocketReceivedLength += rawData.length;
    if (!delivered && _onegramWebSocketReceivedLength >= MTOnegramWebSocketDeliveredLength)
        MTOnegramWebSocketNoteRouteDelivered(_onegramWebSocketRoute);

    if (_onegramWebSocketTransportBuffer == nil)
        _onegramWebSocketTransportBuffer = [[NSMutableData alloc] init];
    NSUInteger bufferedLength = _onegramWebSocketTransportBuffer.length;
    [_onegramWebSocketTransportBuffer increaseLengthBy:rawData.length];
    [_incomingAesCtr encryptIn:rawData.bytes out:(uint8_t *)_onegramWebSocketTransportBuffer.mutableBytes + bufferedLength len:rawData.length];
    if (_onegramWebSocketTransportBuffer.length > MTOnegramWebSocketMaxMessageLength)
    {
        [self closeAndNotify];
        return;
    }

    const uint8_t *bytes = _onegramWebSocketTransportBuffer.bytes;
    NSUInteger totalLength = _onegramWebSocketTransportBuffer.length;
    NSUInteger offset = 0;

    while (offset < totalLength)
    {
        NSUInteger remaining = totalLength - offset;
        if (_useIntermediateFormat)
        {
            if (remaining < 4)
                break;

            int32_t length = 0;
            memcpy(&length, bytes + offset, 4);
            if ((length & 0x80000000) != 0)
            {
                int32_t ackId = length & 0x7fffffff;
                ackId = (int32_t)OSSwapInt32(ackId);
                id<MTTcpConnectionDelegate> delegate = _delegate;
                if ([delegate respondsToSelector:@selector(tcpConnectionReceivedQuickAck:quickAck:)])
                    [delegate tcpConnectionReceivedQuickAck:self quickAck:ackId];
                offset += 4;
                continue;
            }

            if (length <= 0 || (NSUInteger)length > MTOnegramWebSocketMaxMessageLength)
            {
                [self closeAndNotify];
                return;
            }
            if ((NSUInteger)length > remaining - 4)
                break;

            NSData *packet = [_onegramWebSocketTransportBuffer subdataWithRange:NSMakeRange(offset + 4, (NSUInteger)length)];
            [self onegramDeliverPacketData:packet];
            offset += 4 + (NSUInteger)length;
        }
        else
        {
            if (remaining < 1)
                break;

            uint8_t marker = bytes[offset];
            if ((marker & 0x80) != 0)
            {
                if (remaining < 4)
                    break;
                int32_t ackId = 0;
                ((uint8_t *)&ackId)[0] = bytes[offset];
                memcpy(((uint8_t *)&ackId) + 1, bytes + offset + 1, 3);
                ackId = (int32_t)OSSwapInt32(ackId);
                ackId &= 0x7fffffff;
                id<MTTcpConnectionDelegate> delegate = _delegate;
                if ([delegate respondsToSelector:@selector(tcpConnectionReceivedQuickAck:quickAck:)])
                    [delegate tcpConnectionReceivedQuickAck:self quickAck:ackId];
                offset += 4;
                continue;
            }

            NSUInteger headerLength = 1;
            NSUInteger packetLength = 0;
            if (marker == 0x7f)
            {
                if (remaining < 4)
                    break;
                uint32_t quarterLength = 0;
                memcpy(&quarterLength, bytes + offset + 1, 3);
                packetLength = (NSUInteger)quarterLength * 4;
                headerLength = 4;
            }
            else if (marker >= 1 && marker <= 0x7e)
            {
                packetLength = (NSUInteger)marker * 4;
            }
            else
            {
                [self closeAndNotify];
                return;
            }

            if (packetLength == 0 || packetLength > MTOnegramWebSocketMaxMessageLength)
            {
                [self closeAndNotify];
                return;
            }
            if (packetLength > remaining - headerLength)
                break;

            NSData *packet = [_onegramWebSocketTransportBuffer subdataWithRange:NSMakeRange(offset + headerLength, packetLength)];
            [self onegramDeliverPacketData:packet];
            offset += headerLength + packetLength;
        }
    }

    if (offset != 0)
        [_onegramWebSocketTransportBuffer replaceBytesInRange:NSMakeRange(0, offset) withBytes:NULL length:0];
}

- (void)onegramHandleWebSocketFramePayload:(NSData *)payload
{
    NSData *effectivePayload = payload;

    uint8_t opcode = _onegramWebSocketFrameOpcode;
    if (opcode == 0x8)
    {
        if (_socket != nil && _onegramWebSocketReady)
            [_socket writeData:MTOnegramWebSocketFrame(effectivePayload.length <= 125 ? effectivePayload : [NSData data], 0x8) withTimeout:2 tag:0];
        [self closeAndNotify];
        return;
    }
    if (opcode == 0x9)
    {
        [self onegramSendWebSocketPayload:effectivePayload opcode:0xA];
        [self onegramReadNextWebSocketFrame];
        return;
    }
    if (opcode == 0xA)
    {
        [self onegramReadNextWebSocketFrame];
        return;
    }

    if (opcode == 0x1 || opcode == 0x2)
    {
        if (_onegramWebSocketFrameFin)
        {
            [self onegramProcessTransportFrame:effectivePayload];
        }
        else
        {
            _onegramWebSocketFragmentOpcode = opcode;
            _onegramWebSocketFragment = [[NSMutableData alloc] initWithData:effectivePayload];
        }
    }
    else if (opcode == 0x0 && _onegramWebSocketFragment != nil)
    {
        [_onegramWebSocketFragment appendData:effectivePayload];
        if (_onegramWebSocketFragment.length > MTOnegramWebSocketMaxMessageLength)
        {
            [self closeAndNotify];
            return;
        }
        if (_onegramWebSocketFrameFin)
        {
            NSData *message = [_onegramWebSocketFragment copy];
            uint8_t fragmentOpcode = _onegramWebSocketFragmentOpcode;
            _onegramWebSocketFragment = nil;
            _onegramWebSocketFragmentOpcode = 0;
            if (fragmentOpcode == 0x1 || fragmentOpcode == 0x2)
                [self onegramProcessTransportFrame:message];
        }
    }

    if (!_closed)
        [self onegramReadNextWebSocketFrame];
}

- (void)start
{
    [[MTTcpConnection tcpQueue] dispatchOnQueue:^
    {
        if (_socket == nil)
        {
            if (_onegramWebSocket)
            {
                [self onegramStartWebSocket];
                return;
            }

            _socket = [[GCDAsyncSocket alloc] initWithDelegate:self delegateQueue:[[MTTcpConnection tcpQueue] nativeQueue]];
            _socket.usageCalculationInfo = _usageCalculationInfo;
            
            NSString *addressIp = _address.ip;
            MTSignal *resolveSignal = [MTSignal single:[[MTTcpConnectionData alloc] initWithIp:addressIp port:_address.port isSocks:false]];
            
            if (_socksIp != nil) {
                bool isHostname = true;
                struct in_addr ip4;
                struct in6_addr ip6;
                if (inet_aton(_socksIp.UTF8String, &ip4) != 0) {
                    isHostname = false;
                } else if (inet_pton(AF_INET6, _socksIp.UTF8String, &ip6) != 0) {
                    isHostname = false;
                }
                
                    resolveSignal = [MTSignal single:[[MTTcpConnectionData alloc] initWithIp:_socksIp port:_socksPort isSocks:true]];
            } else if (_mtpIp != nil) {
                bool isHostname = true;
                struct in_addr ip4;
                struct in6_addr ip6;
                if (inet_aton(_mtpIp.UTF8String, &ip4) != 0) {
                    isHostname = false;
                } else if (inet_pton(AF_INET6, _mtpIp.UTF8String, &ip6) != 0) {
                    isHostname = false;
                }
                
                    resolveSignal = [MTSignal single:[[MTTcpConnectionData alloc] initWithIp:_mtpIp port:_mtpPort isSocks:false]];
            }
            
            MTTcpConnection *connection = self;
            [_resolveDisposable setDisposable:[resolveSignal startWithNext:^(MTTcpConnectionData *connectionData) {
                [[MTTcpConnection tcpQueue] dispatchOnQueue:^{
                    MTTcpConnection *strongSelf = connection;
                    if (connectionData == nil) {
                        return;
                    }
                    if (![connectionData.ip respondsToSelector:@selector(characterAtIndex:)]) {
                        return;
                    }
                    
                    if (connectionData.isSocks) {
                        strongSelf->_socksIp = connectionData.ip;
                        strongSelf->_socksPort = connectionData.port;
                    }
                    
                    if (MTLogEnabled()) {
                    }
                    
                    __autoreleasing NSError *error = nil;
                    if (![strongSelf->_socket connectToHost:connectionData.ip onPort:connectionData.port viaInterface:strongSelf->_interface withTimeout:12 error:&error] || error != nil) {
                        [strongSelf closeAndNotify];
                    } else if (strongSelf->_socksIp == nil) {
                        if (_useIntermediateFormat) {
                            [strongSelf->_socket readDataToLength:4 withTimeout:-1 tag:MTTcpReadTagPacketFullLength];
                        } else {
                            [strongSelf->_socket readDataToLength:1 withTimeout:-1 tag:MTTcpReadTagPacketShortLength];
                        }
                    } else {
                        struct socks5_ident_req req;
                        req.Version = 5;
                        req.NumberOfMethods = 1;
                        req.Methods[0] = 0x00;
                        
                        if (_socksUsername != nil) {
                            req.NumberOfMethods += 1;
                            req.Methods[1] = 0x02;
                        }
                        [strongSelf->_socket writeData:[NSData dataWithBytes:&req length:2 + req.NumberOfMethods] withTimeout:-1 tag:0];
                        [strongSelf->_socket readDataToLength:sizeof(struct socks5_ident_resp) withTimeout:_minResponseTimeout tag:MTTcpSocksLogin];
                    }
                }];
            }]];
        }
    }];
}

- (void)stop
{
    [[MTTcpConnection tcpQueue] dispatchOnQueue:^
    {
        if (!_closed)
            [self closeAndNotify];
    }];
}

- (void)closeAndNotify
{
    [[MTTcpConnection tcpQueue] dispatchOnQueue:^
    {
        if (!_closed)
        {
            _closed = true;
            [self onegramCancelWebSocketAttempts];
            [_responseTimeoutTimer invalidate];
            _responseTimeoutTimer = nil;
            
            if (_onegramWebSocketReportedOpen)
            {
                _onegramWebSocketReportedOpen = false;
                [self onegramPostWebSocketEvent:MTTcpConnectionOnegramWebSocketEventClosed error:nil];
            }
            
            _socket.delegate = nil;
            [_socket disconnect];
            _socket = nil;
            
            if (_connectionClosed)
                _connectionClosed();
            id<MTTcpConnectionDelegate> delegate = _delegate;
            if ([delegate respondsToSelector:@selector(tcpConnectionClosed:)])
                [delegate tcpConnectionClosed:self];
        }
    }];
}

- (void)sendDatas:(NSArray *)datas completion:(void (^)(bool success))completion requestQuickAck:(bool)requestQuickAck expectDataInResponse:(bool)expectDataInResponse
{
    if (datas.count == 0)
    {
        completion(false);
        
        return;
    }
    
    [[MTTcpConnection tcpQueue] dispatchOnQueue:^
    {
        if (!_closed)
        {
            if (_socket != nil && (!_onegramWebSocket || _onegramWebSocketReady))
            {
                NSUInteger completeDataLength = 0;
                NSMutableData *webSocketBatch = _onegramWebSocket ? [[NSMutableData alloc] init] : nil;
                
                for (NSData *data in datas)
                {
                    NSMutableData *packetData = [[NSMutableData alloc] initWithCapacity:data.length + 8];
                    
                    uint8_t padding[16];
                    uint32_t paddingSize = 0;
                    
                    if (_useIntermediateFormat) {
                        int32_t length = (int32_t)data.length;
                        
                        paddingSize = arc4random_uniform(16);
                        if (paddingSize != 0) {
                            arc4random_buf(padding, paddingSize);
                        }
                        length += (int32_t)paddingSize;
                        
                        if (requestQuickAck) {
                            length |= 0x80000000;
                        }
                        [packetData appendBytes:&length length:4];
                    } else {
                        int32_t quarterLength = (int32_t)(data.length / 4);
                        
                        if (quarterLength <= 0x7e)
                        {
                            uint8_t quarterLengthMarker = (uint8_t)quarterLength;
                            if (requestQuickAck)
                                quarterLengthMarker |= 0x80;
                            [packetData appendBytes:&quarterLengthMarker length:1];
                        }
                        else
                        {
                            uint8_t quarterLengthMarker = 0x7f;
                            if (requestQuickAck)
                                quarterLengthMarker |= 0x80;
                            [packetData appendBytes:&quarterLengthMarker length:1];
                            [packetData appendBytes:((uint8_t *)&quarterLength) length:3];
                        }
                    }
                    
                    [packetData appendData:data];
                    
                    if (paddingSize != 0) {
                        [packetData appendBytes:padding length:paddingSize];
                    }
                    
                    completeDataLength += packetData.length;
                    
                    if (!_addedControlHeader) {
                        _addedControlHeader = true;
                        uint8_t controlBytes[64];
                        do
                        {
                            arc4random_buf(controlBytes, 64);
                        } while (_onegramWebSocket && !MTOnegramControlBytesAllowed(controlBytes));
                        
                        int32_t controlVersion;
                        if (_useIntermediateFormat) {
                            controlVersion = 0xdddddddd;
                        } else {
                            controlVersion = 0xefefefef;
                        }
                        
                        memcpy(controlBytes + 56, &controlVersion, 4);
                        NSInteger datacenterValue = _datacenterTag;
                        if (_onegramWebSocket)
                        {
                            datacenterValue = [self onegramWebSocketDatacenterId];
                            if (_datacenterTag < 0)
                                datacenterValue = -datacenterValue;
                        }
                        int16_t datacenterTag = (int16_t)datacenterValue;
                        memcpy(controlBytes + 60, &datacenterTag, 2);
                        
                        uint8_t controlBytesReversed[64];
                        for (int i = 0; i < 64; i++) {
                            controlBytesReversed[i] = controlBytes[64 - 1 - i];
                        }
                        
                        NSData *aesKey = [[NSData alloc] initWithBytes:controlBytes + 8 length:32];
                        NSData *aesIv = [[NSData alloc] initWithBytes:controlBytes + 8 + 32 length:16];
                        
                        NSData *incomingAesKey = [[NSData alloc] initWithBytes:controlBytesReversed + 8 length:32];
                        NSData *incomingAesIv = [[NSData alloc] initWithBytes:controlBytesReversed + 8 + 32 length:16];

                        NSData *effectiveSecret = nil;
                        if (!_onegramWebSocket) {
                            if (_mtpSecret != nil) {
                                effectiveSecret = _mtpSecret;
                            } else if (_address.secret != nil) {
                                effectiveSecret = _address.secret;
                            }
                        }
                        if (effectiveSecret.length != 16 && effectiveSecret.length != 17) {
                            effectiveSecret = nil;
                        }
                        
                        if (effectiveSecret) {
                            NSMutableData *aesKeyData = [[NSMutableData alloc] init];
                            [aesKeyData appendData:aesKey];
                            if (effectiveSecret.length == 16) {
                                [aesKeyData appendData:effectiveSecret];
                            } else if (effectiveSecret.length == 17) {
                                [aesKeyData appendData:[effectiveSecret subdataWithRange:NSMakeRange(1, effectiveSecret.length - 1)]];
                            }
                            NSData *aesKeyHash = MTSha256(aesKeyData);
                            aesKey = [aesKeyHash subdataWithRange:NSMakeRange(0, 32)];
                            
                            NSMutableData *incomingAesKeyData = [[NSMutableData alloc] init];
                            [incomingAesKeyData appendData:incomingAesKey];
                            if (effectiveSecret.length == 16) {
                                [incomingAesKeyData appendData:effectiveSecret];
                            } else if (effectiveSecret.length == 17) {
                                [incomingAesKeyData appendData:[effectiveSecret subdataWithRange:NSMakeRange(1, effectiveSecret.length - 1)]];
                            }
                            NSData *incomingAesKeyHash = MTSha256(incomingAesKeyData);
                            incomingAesKey = [incomingAesKeyHash subdataWithRange:NSMakeRange(0, 32)];
                         }
                        
                        _outgoingAesCtr = [[MTAesCtr alloc] initWithKey:aesKey.bytes keyLength:32 iv:aesIv.bytes decrypt:false];
                        _incomingAesCtr = [[MTAesCtr alloc] initWithKey:incomingAesKey.bytes keyLength:32 iv:incomingAesIv.bytes decrypt:false];
                        
                        uint8_t encryptedControlBytes[64];
                        [_outgoingAesCtr encryptIn:controlBytes out:encryptedControlBytes len:64];
                        
                        NSMutableData *outData = [[NSMutableData alloc] initWithLength:64 + packetData.length];
                        memcpy(outData.mutableBytes, controlBytes, 56);
                        memcpy(outData.mutableBytes + 56, encryptedControlBytes + 56, 8);
                        
                        [_outgoingAesCtr encryptIn:packetData.bytes out:outData.mutableBytes + 64 len:packetData.length];
                        
                        if (_onegramWebSocket)
                        {
                            [webSocketBatch appendData:MTOnegramWebSocketFrame([outData subdataWithRange:NSMakeRange(0, 64)], 0x2)];
                            if (outData.length > 64)
                                [webSocketBatch appendData:MTOnegramWebSocketFrame([outData subdataWithRange:NSMakeRange(64, outData.length - 64)], 0x2)];
                        }
                        else
                        {
                            [_socket writeData:outData withTimeout:-1 tag:0];
                        }
                    } else {
                        NSMutableData *encryptedData = [[NSMutableData alloc] initWithLength:packetData.length];
                        [_outgoingAesCtr encryptIn:packetData.bytes out:encryptedData.mutableBytes len:packetData.length];
                        
                        if (_onegramWebSocket)
                            [webSocketBatch appendData:MTOnegramWebSocketFrame(encryptedData, 0x2)];
                        else
                            [_socket writeData:encryptedData withTimeout:-1 tag:0];
                    }
                }
                
                if (webSocketBatch.length != 0)
                    [_socket writeData:webSocketBatch withTimeout:-1 tag:0];
                
                if (expectDataInResponse && _responseTimeoutTimer == nil)
                {
                    MTTcpConnection *connection = self;
                    _responseTimeoutTimer = [[MTTimer alloc] initWithTimeout:_minResponseTimeout + completeDataLength / (12.0 * 1024) repeat:false completion:^
                    {
                        [connection responseTimeout];
                    } queue:[MTTcpConnection tcpQueue].nativeQueue];
                    [_responseTimeoutTimer start];
                }
                else if (_responseTimeoutTimer != nil && completeDataLength != 0)
                {
                    NSTimeInterval remaining = MIN(MAX([_responseTimeoutTimer remainingTime], _minResponseTimeout), MTMaxTcpResponseTimeout);
                    [_responseTimeoutTimer resetTimeout:remaining + completeDataLength / (12.0 * 1024)];
                }
                
                if (completion)
                    completion(true);
            }
            else
            {
                if (MTLogEnabled()) {
                    MTLog(@"***** %s: can't send data: connection is not opened", __PRETTY_FUNCTION__);
                }
                
                if (completion)
                    completion(false);
            }
        }
        else
        {
            if (completion)
                completion(false);
        }
    }];
}

- (void)responseTimeout
{
    OGPlatformDiagnosticLog(@"NETSTATE response timeout connection=%p primary=%d route=%@ received=%llu", self, _usageCalculationInfo.primaryConnection ? 1 : 0, _onegramWebSocketRoute.key ?: @"direct", (unsigned long long)_onegramWebSocketReceivedLength);
    if (_onegramWebSocketRoute != nil && !_closed)
        MTOnegramWebSocketNoteRouteStalled(_onegramWebSocketRoute);
    [_responseTimeoutTimer invalidate];
    _responseTimeoutTimer = nil;
    
    if (MTLogEnabled()) {
        MTLog(@"[MTTcpConnection#%p response timeout]", (__bridge void *)self);
    }
    [self stop];
}

- (void)socket:(GCDAsyncSocket *)socket didReadPartialDataOfLength:(NSUInteger)partialLength tag:(long)__unused tag
{
    if (_closed || socket != _socket)
        return;
    
    if (_responseTimeoutTimer != nil)
    {
        NSTimeInterval remaining = [_responseTimeoutTimer remainingTime];
        if (remaining < _minResponseTimeout)
            [_responseTimeoutTimer resetTimeout:_minResponseTimeout + MTTcpResponseTimeoutExtensionStep];
        else if (remaining > MTMaxTcpResponseTimeout)
            [_responseTimeoutTimer resetTimeout:MTMaxTcpResponseTimeout];
    }
    
    if (_packetRestLength != 0)
    {
        NSUInteger previousApproximateProgress = _packetRestReceivedLength * 100 / _packetRestLength;
        _packetRestReceivedLength = MIN(_packetRestReceivedLength + partialLength, _packetRestLength);
        NSUInteger currentApproximateProgress = _packetRestReceivedLength * 100 / _packetRestLength;
        
        if (previousApproximateProgress != currentApproximateProgress && _packetProgressToken != nil && _delegateImplementsProgressUpdated)
        {
            id<MTTcpConnectionDelegate> delegate = _delegate;
            [delegate tcpConnectionProgressUpdated:self packetProgressToken:_packetProgressToken packetLength:_packetRestLength progress:currentApproximateProgress / 100.0f];
        }
    }
}

- (void)requestSocksConnection {
    struct socks5_req req;
    
    req.Version = 5;
    req.Cmd = 1;
    req.Reserved = 0;

    struct in_addr ip4;
    struct in6_addr ip6;
    if (inet_aton(_address.ip.UTF8String, &ip4) != 0) {
        req.AddrType = 1;
        req.DestAddr.IPv4 = ip4;
    } else if (inet_pton(AF_INET6, _address.ip.UTF8String, &ip6) == 1) {
        req.AddrType = 4;
        req.DestAddr.IPv6 = ip6;
    } else {
        NSData *domain = [_address.ip dataUsingEncoding:NSUTF8StringEncoding];
        if (domain.length == 0 || domain.length > 255) {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid socks request address", __PRETTY_FUNCTION__);
            }
            [self closeAndNotify];
            return;
        }
        req.AddrType = 3;
        req.DestAddr.DomainLen = (unsigned char)domain.length;
        memcpy(req.DestAddr.Domain, domain.bytes, domain.length);
    }
    req.DestPort = _address.port;
    
    NSMutableData *reqData = [[NSMutableData alloc] init];
    [reqData appendBytes:&req length:4];
    
    switch (req.AddrType) {
        case 1: {
            [reqData appendBytes:&req.DestAddr.IPv4 length:sizeof(struct in_addr)];
            break;
        }
        case 3: {
            [reqData appendBytes:&req.DestAddr.DomainLen length:1];
            [reqData appendBytes:&req.DestAddr.Domain length:req.DestAddr.DomainLen];
            break;
        }
        case 4: {
            [reqData appendBytes:&req.DestAddr.IPv6 length:sizeof(struct in6_addr)];
            break;
        }
        default: {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid socks request address type", __PRETTY_FUNCTION__);
            }
            [self closeAndNotify];
            return;
        }
    }
    
    unsigned short port = htons(req.DestPort);
    [reqData appendBytes:&port length:2];
    
    [_socket writeData:reqData withTimeout:-1 tag:0];
    [_socket readDataToLength:4 withTimeout:_minResponseTimeout tag:MTTcpSocksRequest];
}

#if TARGET_OS_IPHONE
- (BOOL)og_isBackgroundPrimaryTransport
{
    if (!OGPlatformSupportsBackgroundVoipTransport())
        return NO;
    return _usageCalculationInfo.primaryConnection;
}

- (void)og_prepareBackgroundPrimarySocketForHost:(NSString *)host port:(uint16_t)port
{
#if defined(ONEGRAM_ARMV6)
    BOOL wantsBackgrounding = NO;
#else
    BOOL wantsBackgrounding = [UIApplication sharedApplication].applicationState == UIApplicationStateBackground;
#endif
    __block BOOL backgrounded = NO;
    __block int descriptor = -1;
    __block int aliveStatus = -2;
    __block int aliveErrno = 0;
    __block int idleStatus = -2;
    __block int idleErrno = 0;
    [_socket performBlock:^{
        if (wantsBackgrounding)
            backgrounded = OGPlatformMajorVersion() <= 4 ? [_socket enableBackgroundingOnSocketWithCaveat] : [_socket enableBackgroundingOnSocket];

        descriptor = [_socket socketFD];
        if (descriptor >= 0) {
            aliveStatus = MTOnegramSetSocketOption(descriptor, SOL_SOCKET, SO_KEEPALIVE, 1, &aliveErrno);
#ifdef TCP_KEEPALIVE
            idleStatus = MTOnegramSetSocketOption(descriptor, IPPROTO_TCP, TCP_KEEPALIVE, 60, &idleErrno);
#endif
        }
    }];
    OGNotificationProbe(@"SOCKET", @"primary_connected host=%@ port=%d backgroundRequested=%d background=%d fd=%d soKeepAlive=%d/%d tcpKeepAlive=%d/%d",
                          host ?: @"none", (int)port, wantsBackgrounding ? 1 : 0, backgrounded ? 1 : 0, descriptor,
                          aliveStatus, aliveErrno, idleStatus, idleErrno);
}

- (void)og_announcePrimaryTransportData
{
    static CFAbsoluteTime nextAnnouncement = 0.0;
    CFAbsoluteTime currentMoment = CFAbsoluteTimeGetCurrent();
    if (currentMoment < nextAnnouncement)
        return;

    nextAnnouncement = currentMoment + 30.0;
    [[NSNotificationCenter defaultCenter] postNotificationName:MTOnegramPrimaryTransportDataNotification object:nil];
}
#endif

- (void)socket:(GCDAsyncSocket *)socket didReadData:(NSData *)rawData withTag:(long)tag
{
    if (_closed || socket != _socket)
        return;

#if TARGET_OS_IPHONE
    if ([self og_isBackgroundPrimaryTransport])
        [self og_announcePrimaryTransportData];
#endif
    
    if (tag == MTTcpOnegramWebSocketFrameHeader)
    {
        if (rawData.length != 2)
        {
            [self closeAndNotify];
            return;
        }
        const uint8_t *bytes = rawData.bytes;
        if ((bytes[0] & 0x70) != 0 || (bytes[1] & 0x80) != 0)
        {
            [self closeAndNotify];
            return;
        }

        _onegramWebSocketFrameFin = (bytes[0] & 0x80) != 0;
        _onegramWebSocketFrameOpcode = bytes[0] & 0x0f;
        uint8_t opcode = _onegramWebSocketFrameOpcode;
        if (opcode != 0x0 && opcode != 0x1 && opcode != 0x2 && opcode != 0x8 && opcode != 0x9 && opcode != 0xA)
        {
            [self closeAndNotify];
            return;
        }
        if ((opcode == 0x0 && _onegramWebSocketFragment == nil) || ((opcode == 0x1 || opcode == 0x2) && _onegramWebSocketFragment != nil))
        {
            [self closeAndNotify];
            return;
        }

        uint8_t length = bytes[1] & 0x7f;
        if (opcode >= 0x8 && (!_onegramWebSocketFrameFin || length >= 126))
        {
            [self closeAndNotify];
            return;
        }
        if (length < 126)
        {
            _onegramWebSocketFrameLength = length;
            [self onegramReadWebSocketPayload];
        }
        else if (length == 126)
        {
            [_socket readDataToLength:2 withTimeout:-1 tag:MTTcpOnegramWebSocketFrameLength16];
        }
        else
        {
            [_socket readDataToLength:8 withTimeout:-1 tag:MTTcpOnegramWebSocketFrameLength64];
        }
        return;
    }
    else if (tag == MTTcpOnegramWebSocketFrameLength16)
    {
        if (rawData.length != 2)
        {
            [self closeAndNotify];
            return;
        }
        uint16_t value = 0;
        memcpy(&value, rawData.bytes, 2);
        _onegramWebSocketFrameLength = ntohs(value);
        [self onegramReadWebSocketPayload];
        return;
    }
    else if (tag == MTTcpOnegramWebSocketFrameLength64)
    {
        if (rawData.length != 8)
        {
            [self closeAndNotify];
            return;
        }
        const uint8_t *bytes = rawData.bytes;
        if ((bytes[0] & 0x80) != 0)
        {
            [self closeAndNotify];
            return;
        }
        uint64_t value = 0;
        for (int index = 0; index < 8; index++)
            value = (value << 8) | bytes[index];
        if (value > MTOnegramWebSocketMaxMessageLength)
        {
            [self closeAndNotify];
            return;
        }
        _onegramWebSocketFrameLength = (NSUInteger)value;
        [self onegramReadWebSocketPayload];
        return;
    }
    else if (tag == MTTcpOnegramWebSocketFramePayload)
    {
        [self onegramHandleWebSocketFramePayload:rawData];
        return;
    }

    if (tag == MTTcpSocksLogin) {
        if (rawData.length != sizeof(struct socks5_ident_resp)) {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid socks5 login response length", __PRETTY_FUNCTION__);
            }
            [self closeAndNotify];
            return;
        }
        
        struct socks5_ident_resp resp;
        [rawData getBytes:&resp length:sizeof(struct socks5_ident_resp)];
        if (resp.Version != 5) {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid socks response version", __PRETTY_FUNCTION__);
            }
            [self closeAndNotify];
            return;
        }
        
        if (resp.Method == 0xFF)
        {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid socks response method", __PRETTY_FUNCTION__);
            }
            [self closeAndNotify];
            return;
        }
        
        if (resp.Method == 0x02) {
            NSMutableData *reqData = [[NSMutableData alloc] init];
            uint8_t version = 1;
            [reqData appendBytes:&version length:1];
            
            NSData *usernameData = [_socksUsername dataUsingEncoding:NSUTF8StringEncoding];
            NSData *passwordData = [_socksPassword dataUsingEncoding:NSUTF8StringEncoding];
            
            uint8_t usernameLength = (uint8_t)(MIN(usernameData.length, 255));
            [reqData appendBytes:&usernameLength length:1];
            [reqData appendData:usernameData];
            
            uint8_t passwordLength = (uint8_t)(MIN(passwordData.length, 255));
            [reqData appendBytes:&passwordLength length:1];
            [reqData appendData:passwordData];
            
            [_socket writeData:reqData withTimeout:-1 tag:0];
            [_socket readDataToLength:2 withTimeout:_minResponseTimeout tag:MTTcpSocksReceiveAuthResponse];
        } else {
            [self requestSocksConnection];
        }
        
        return;
    } else if (tag == MTTcpSocksRequest) {
        struct socks5_resp resp;
        if (rawData.length != 4) {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid socks5 response length", __PRETTY_FUNCTION__);
            }
            [self closeAndNotify];
            return;
        }
        [rawData getBytes:&resp length:4];
        
        if (resp.Reply != 0x00) {
            if (MTLogEnabled()) {
                MTLog(@"***** %p %s: socks5 connect failed, error 0x%02x", (__bridge void *)self, __PRETTY_FUNCTION__, resp.Reply);
            }
            [self closeAndNotify];
            return;
        }
        
        switch (resp.AddrType) {
            case 1: {
                [_socket readDataToLength:sizeof(struct in_addr) withTimeout:_minResponseTimeout tag:MTTcpSocksReceiveBindAddr4];
                break;
            }
            case 3: {
                [_socket readDataToLength:1 withTimeout:_minResponseTimeout tag:MTTcpSocksReceiveBindAddrDomainNameLength];
                break;
            }
            case 4: {
                [_socket readDataToLength:sizeof(struct in6_addr) withTimeout:_minResponseTimeout tag:MTTcpSocksReceiveBindAddr6];
                break;
            }
            default: {
                if (MTLogEnabled()) {
                    MTLog(@"***** %s: socks bound to unknown address type", __PRETTY_FUNCTION__);
                }
                [self closeAndNotify];
                return;
            }
        }
        
        return;
    } else if (tag == MTTcpSocksReceiveBindAddrDomainNameLength) {
        if (rawData.length != 1) {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid socks5 response domain name data length", __PRETTY_FUNCTION__);
            }
            [self closeAndNotify];
            return;
        }
        
        uint8_t length = 0;
        [rawData getBytes:&length length:1];
        
        if (length == 0)
            [_socket readDataToLength:2 withTimeout:_minResponseTimeout tag:MTTcpSocksReceiveBindAddrPort];
        else
            [_socket readDataToLength:length withTimeout:_minResponseTimeout tag:MTTcpSocksReceiveBindAddrDomainName];
        
        return;
    } else if (tag == MTTcpSocksReceiveBindAddrDomainName || tag == MTTcpSocksReceiveBindAddr4 || tag == MTTcpSocksReceiveBindAddr6) {
        [_socket readDataToLength:2 withTimeout:_minResponseTimeout tag:MTTcpSocksReceiveBindAddrPort];
        
        return;
    } else if (tag == MTTcpSocksReceiveBindAddrPort) {
        if (_connectionOpened)
            _connectionOpened();
        id<MTTcpConnectionDelegate> delegate = _delegate;
        if ([delegate respondsToSelector:@selector(tcpConnectionOpened:)])
            [delegate tcpConnectionOpened:self];
        
        if (_useIntermediateFormat) {
            [_socket readDataToLength:4 withTimeout:-1 tag:MTTcpReadTagPacketFullLength];
        } else {
            [_socket readDataToLength:1 withTimeout:-1 tag:MTTcpReadTagPacketShortLength];
        }
        
        return;
    } else if (tag == MTTcpSocksReceiveAuthResponse) {
        int8_t version = 0;
        int8_t status = 0;
        [rawData getBytes:&version range:NSMakeRange(0, 1)];
        [rawData getBytes:&status range:NSMakeRange(1, 1)];
        
        if (version != 1 || status != 0) {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid socks5 auth response", __PRETTY_FUNCTION__);
            }
            [self closeAndNotify];
            return;
        }
        
        [self requestSocksConnection];
        
        return;
    }
    
    NSData *packetHead = tag == MTTcpReadTagPacketBody ? _packetHead : nil;
    NSUInteger packetHeadLength = packetHead.length;
    NSMutableData *decryptedData = [[NSMutableData alloc] initWithLength:packetHeadLength + rawData.length];
    uint8_t *decryptedBytes = decryptedData.mutableBytes;
    if (packetHeadLength != 0)
        memcpy(decryptedBytes, packetHead.bytes, packetHeadLength);
    [_incomingAesCtr encryptIn:rawData.bytes out:decryptedBytes + packetHeadLength len:rawData.length];
    
    NSData *data = decryptedData;
    
    if (tag == MTTcpReadTagPacketShortLength)
    {
#ifdef DEBUG
        NSAssert(data.length == 1, @"data length should be equal to 1");
#endif
        
        uint8_t quarterLengthMarker = 0;
        [data getBytes:&quarterLengthMarker length:1];
        
        if ((quarterLengthMarker & 0x80) == 0x80)
        {
            _quickAckByte = quarterLengthMarker;
            [_socket readDataToLength:3 withTimeout:-1 tag:MTTcpReadTagQuickAck];
        }
        else
        {
            if (quarterLengthMarker >= 0x01 && quarterLengthMarker <= 0x7e)
            {
                NSUInteger packetBodyLength = ((NSUInteger)quarterLengthMarker) * 4;
                if (packetBodyLength >= MTTcpProgressCalculationThreshold)
                {
                    _packetRestLength = packetBodyLength - 128;
                    _packetRestReceivedLength = 0;
                    [_socket readDataToLength:128 withTimeout:-1 tag:MTTcpReadTagPacketHead];
                }
                else
                    [_socket readDataToLength:packetBodyLength withTimeout:-1 tag:MTTcpReadTagPacketBody];
            }
            else if (quarterLengthMarker == 0x7f)
                [_socket readDataToLength:3 withTimeout:-1 tag:MTTcpReadTagPacketLongLength];
            else
            {
                if (MTLogEnabled()) {
                    MTLog(@"***** %s: invalid quarter length marker (%" PRIu8 ")", __PRETTY_FUNCTION__, quarterLengthMarker);
                }
                [self closeAndNotify];
            }
        }
    }
    else if (tag == MTTcpReadTagPacketLongLength)
    {
#ifdef DEBUG
        NSAssert(data.length == 3, @"data length should be equal to 3");
#endif
        
        uint32_t quarterLength = 0;
        [data getBytes:(((uint8_t *)&quarterLength)) length:3];
        
        if (quarterLength <= 0 || quarterLength > (4 * 1024 * 1024) / 4)
        {
            if (MTLogEnabled()) {
                MTLog(@"***** %s: invalid quarter length (%" PRIu32 ")", __PRETTY_FUNCTION__, quarterLength);
            }
            [self closeAndNotify];
        }
        else
        {
            NSUInteger packetBodyLength = quarterLength * 4;
            if (packetBodyLength >= MTTcpProgressCalculationThreshold)
            {
                _packetRestLength = packetBodyLength - 128;
                _packetRestReceivedLength = 0;
                [_socket readDataToLength:128 withTimeout:-1 tag:MTTcpReadTagPacketHead];
            }
            else
                [_socket readDataToLength:packetBodyLength withTimeout:-1 tag:MTTcpReadTagPacketBody];
        }
    } else if (tag == MTTcpReadTagPacketFullLength) {
#ifdef DEBUG
        NSAssert(data.length == 4, @"data length should be equal to 4");
#endif
        
        int32_t length = 0;
        [data getBytes:&length length:4];
        
        if ((length & 0x80000000) == 0x80000000) {
            int32_t ackId = length;
            ackId &= ((uint32_t)0xffffffff ^ (uint32_t)(((uint32_t)1) << 31));
            ackId = (int32_t)OSSwapInt32(ackId);
            
            id<MTTcpConnectionDelegate> delegate = _delegate;
            if ([delegate respondsToSelector:@selector(tcpConnectionReceivedQuickAck:quickAck:)])
                [delegate tcpConnectionReceivedQuickAck:self quickAck:ackId];
            
            if (_useIntermediateFormat) {
                [_socket readDataToLength:4 withTimeout:-1 tag:MTTcpReadTagPacketFullLength];
            } else {
                [_socket readDataToLength:1 withTimeout:-1 tag:MTTcpReadTagPacketShortLength];
            }
        } else {
            if (length > 16 * 1024 * 1024) {
                if (MTLogEnabled()) {
                    MTLog(@"[MTTcpConnection#%p received invalid length %d]", (__bridge void *)self, length);
                }
                [self closeAndNotify];
            } else {
                NSUInteger packetBodyLength = (NSUInteger)length;
                
                if (packetBodyLength >= MTTcpProgressCalculationThreshold) {
                    _packetRestLength = packetBodyLength - 128;
                    _packetRestReceivedLength = 0;
                    [_socket readDataToLength:128 withTimeout:-1 tag:MTTcpReadTagPacketHead];
                } else {
                    [_socket readDataToLength:packetBodyLength withTimeout:-1 tag:MTTcpReadTagPacketBody];
                }
            }
        }
    }
    else if (tag == MTTcpReadTagPacketHead)
    {
        _packetHead = data;
        
        static int64_t nextToken = 0;
        _packetHeadDecodeToken = nextToken;
        nextToken++;
        
        id<MTTcpConnectionDelegate> delegate = _delegate;
        if ([delegate respondsToSelector:@selector(tcpConnectionDecodePacketProgressToken:data:token:completion:)])
        {
            MTTcpConnection *connection = self;
            [delegate tcpConnectionDecodePacketProgressToken:self data:data token:_packetHeadDecodeToken completion:^(int64_t token, id packetProgressToken)
            {
                [[MTTcpConnection tcpQueue] dispatchOnQueue:^{
                    if (token == connection.packetHeadDecodeToken)
                        connection.packetProgressToken = packetProgressToken;
                }];
            }];
        }
        
        [_socket readDataToLength:_packetRestLength withTimeout:-1 tag:MTTcpReadTagPacketBody];
    }
    else if (tag == MTTcpReadTagPacketBody)
    {
        [_responseTimeoutTimer invalidate];
        _responseTimeoutTimer = nil;
        
        _packetHeadDecodeToken = -1;
        _packetProgressToken = nil;
        
        NSData *packetData = data;
        _packetHead = nil;
        
        if (packetData.length % 4 != 0) {
            int32_t realLength = ((int32_t)packetData.length) & (~3);
            packetData = [packetData subdataWithRange:NSMakeRange(0, (NSUInteger)realLength)];
        }
        
        bool ignorePacket = false;
        if (packetData.length >= 4) {
            int32_t header = 0;
            [packetData getBytes:&header length:4];
            if (header == 0xffffffff) {
                if (packetData.length >= 8) {
                    int32_t ackId = 0;
                    [packetData getBytes:&ackId range:NSMakeRange(4, 4)];
                    ackId &= ((uint32_t)0xffffffff ^ (uint32_t)(((uint32_t)1) << 31));
                    ackId = (int32_t)OSSwapInt32(ackId);
                    
                    id<MTTcpConnectionDelegate> delegate = _delegate;
                    if ([delegate respondsToSelector:@selector(tcpConnectionReceivedQuickAck:quickAck:)]) {
                        [delegate tcpConnectionReceivedQuickAck:self quickAck:ackId];
                    }
                    
                    ignorePacket = true;
                }
            } else if (header == 0 && packetData.length < 16) {
                ignorePacket = true;
            }
        }
        
        if (!ignorePacket) {
            if (_connectionReceivedData)
                _connectionReceivedData(packetData);
            id<MTTcpConnectionDelegate> delegate = _delegate;
            if ([delegate respondsToSelector:@selector(tcpConnectionReceivedData:data:)])
                [delegate tcpConnectionReceivedData:self data:packetData];
        }
        
        if (_useIntermediateFormat) {
            [_socket readDataToLength:4 withTimeout:-1 tag:MTTcpReadTagPacketFullLength];
        } else {
            [_socket readDataToLength:1 withTimeout:-1 tag:MTTcpReadTagPacketShortLength];
        }
    }
    else if (tag == MTTcpReadTagQuickAck)
    {
#ifdef DEBUG
        NSAssert(data.length == 3, @"data length should be equal to 3");
#endif
        
        int32_t ackId = 0;
        ((uint8_t *)&ackId)[0] = _quickAckByte;
        memcpy(((uint8_t *)&ackId) + 1, data.bytes, 3);
        ackId = (int32_t)OSSwapInt32(ackId);
        ackId &= ((uint32_t)0xffffffff ^ (uint32_t)(((uint32_t)1) << 31));
        
        id<MTTcpConnectionDelegate> delegate = _delegate;
        if ([delegate respondsToSelector:@selector(tcpConnectionReceivedQuickAck:quickAck:)])
            [delegate tcpConnectionReceivedQuickAck:self quickAck:ackId];
        
        if (_useIntermediateFormat) {
            [_socket readDataToLength:4 withTimeout:-1 tag:MTTcpReadTagPacketFullLength];
        } else {
            [_socket readDataToLength:1 withTimeout:-1 tag:MTTcpReadTagPacketShortLength];
        }
    }
}
             
- (void)socket:(GCDAsyncSocket *)socket didConnectToHost:(NSString *)__unused host port:(uint16_t)__unused port
{
    if (_closed || socket != _socket)
        return;

    [_socket performBlock:^{
        int socketFd = [_socket socketFD];
        if (socketFd >= 0)
            MTOnegramSetSocketOption(socketFd, IPPROTO_TCP, TCP_NODELAY, 1, NULL);
    }];
#if TARGET_OS_IPHONE
    if ([self og_isBackgroundPrimaryTransport])
        [self og_prepareBackgroundPrimarySocketForHost:host port:port];
#endif
    
    if (_socksIp == nil) {
        if (_connectionOpened)
            _connectionOpened();
        id<MTTcpConnectionDelegate> delegate = _delegate;
        if ([delegate respondsToSelector:@selector(tcpConnectionOpened:)])
            [delegate tcpConnectionOpened:self];
    }
}

- (void)socketDidDisconnect:(GCDAsyncSocket *)socket withError:(NSError *)error
{
    if (_closed || socket != _socket)
        return;

    NSString *failureSummary = MTOnegramErrorSummary(error);
    OGPlatformDiagnosticLog(@"NETSTATE disconnected connection=%p primary=%d closed=%d %@", self, _usageCalculationInfo.primaryConnection ? 1 : 0, _closed ? 1 : 0, failureSummary);
#if TARGET_OS_IPHONE
    if ([self og_isBackgroundPrimaryTransport])
        OGNotificationProbe(@"SOCKET", @"primary_disconnected %@", failureSummary);
#endif

    [self closeAndNotify];
}

@end
