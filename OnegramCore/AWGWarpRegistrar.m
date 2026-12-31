#import "AWGWarpRegistrar.h"
#import "AWGConfig.h"
#import "AWGCrypto.h"
#import "monocypher.h"
#import "AWGHTTPSTransport.h"
#import "OGCoreJSON.h"
#import "OGCoreSupport.h"
#import "OGCoreQUIC.h"
#import "OGCoreTLSIdentity.h"
#import "OGMASQUEIdentity.h"
#include <unistd.h>
#include <arpa/inet.h>

NSString * const kAWGWarpErrorDomain = @"AWGWarpRegistrar";

static NSString * const kWarpRegURL = @"https://api.devices.cloudflare.com/v0a4471/reg";
static NSString * const kWarpAPIHosts[] = {@"api.devices.cloudflare.com", @"api.cloudflareclient.com"};
static const NSUInteger kWarpAPIHostCount = sizeof(kWarpAPIHosts) / sizeof(kWarpAPIHosts[0]);
static NSString * const kWarpClientVer = @"a-6.38-4471";
static NSString * const kWarpUserAgent = @"okhttp/3.12.1";
static NSString * const kWarpRelayDefaultsKey = @"awg_warp_relay_url";
static const NSUInteger kWarpRelayAttempts = 2;
static NSString * const kWarpAttemptDefaultsKey = @"awg_warp_obfuscation";

typedef enum {
    AWGWarpObfuscationQUIC = 0,
    AWGWarpObfuscationDNS,
    AWGWarpObfuscationSTUN,
    AWGWarpObfuscationSIP
} AWGWarpObfuscationKind;

typedef struct {
    AWGWarpObfuscationKind kind;
    const char *serverName;
} AWGWarpObfuscation;

static const AWGWarpObfuscation kWarpObfuscations[] = {
    {AWGWarpObfuscationSIP, NULL},
    {AWGWarpObfuscationQUIC, "www.google.com"},
    {AWGWarpObfuscationQUIC, "vk.com"},
    {AWGWarpObfuscationDNS, "www.google.com"},
    {AWGWarpObfuscationQUIC, "yandex.ru"},
    {AWGWarpObfuscationSTUN, NULL}
};
static const NSUInteger kWarpObfuscationCount = sizeof(kWarpObfuscations) / sizeof(kWarpObfuscations[0]);

static const AWGWarpTransport kWarpTransportCycle[] = {
    AWGWarpTransportWireGuard, AWGWarpTransportMASQUEHTTP2, AWGWarpTransportWireGuard, AWGWarpTransportMASQUEHTTP3
};
static const NSUInteger kWarpTransportCycleCount = sizeof(kWarpTransportCycle) / sizeof(kWarpTransportCycle[0]);

static const char * const kWarpMASQUEServerNames[] = {
    "consumer-masque.cloudflareclient.com", "cdnjs.cloudflare.com", "www.apple.com", "vk.com", "yandex.ru", "ok.ru", "mail.ru",
    "gosuslugi.ru", "www.cloudflare.com"
};
static const uint16_t kWarpMASQUEPorts[] = {443, 500, 1701, 4500, 4443, 8443, 8095};

static const NSTimeInterval kWarpRecentFailure = 120;
static const NSTimeInterval kWarpCutPenalty = 600;
static const NSTimeInterval kWarpTransportRest = 300;
static const NSTimeInterval kWarpStatsHalfLife = 21600;
static const NSUInteger kWarpStatsLimit = 256;

static NSString * const kWarpAPIPinnedIPs[] = {
    @"104.16.192.82", @"104.16.24.84"
};
#define kWarpAPIPinnedCount (sizeof(kWarpAPIPinnedIPs) / sizeof(kWarpAPIPinnedIPs[0]))

static NSString * const kWarpPrefixes[] = {
    @"162.159.192", @"162.159.193", @"162.159.195",
    @"188.114.96", @"188.114.97", @"188.114.98", @"188.114.99",
    @"8.6.112", @"8.34.70", @"8.34.146", @"8.35.211",
    @"8.39.125", @"8.39.204", @"8.39.214", @"8.47.69"
};
static const NSUInteger kWarpPrefixCount = sizeof(kWarpPrefixes) / sizeof(kWarpPrefixes[0]);

static NSString * const kWarpIPv6Prefix = @"2606:4700:d0::a29f:c0";
static NSString * const kWarpPrimaryHost = @"162.159.192.1";
static NSString * const kWarpIngress[] = {
    @"8.6.112.0:854", @"162.159.192.2:2408", @"8.6.112.0:859", @"162.159.192.7:2408", @"162.159.192.9:2408", @"162.159.192.3:2408"
};
static const NSUInteger kWarpIngressCount = sizeof(kWarpIngress) / sizeof(kWarpIngress[0]);

static const uint16_t kWarpPorts[] = {
    500, 854, 859, 864, 878, 880, 890, 891, 894, 903,
    908, 928, 934, 939, 942, 945, 946, 955, 968, 987,
    988, 1002, 1010, 1014, 1018, 1070, 1074, 1180, 1387, 1701,
    1843, 2371, 2408, 2506, 3138, 3476, 3581, 3854, 4177, 4198,
    4500, 5279, 5956, 7103, 7152, 7156, 7281, 7559, 8319, 8742,
    8854, 8886
};
static const NSUInteger kWarpPortCount = sizeof(kWarpPorts) / sizeof(kWarpPorts[0]);

static NSError *AWGWarpError(NSInteger code, NSString *message) {
    NSDictionary *info = [NSDictionary dictionaryWithObject:(message ? message : @"WARP registration failed")
                                                       forKey:NSLocalizedDescriptionKey];
    return [NSError errorWithDomain:kAWGWarpErrorDomain code:code userInfo:info];
}

static NSDictionary *AWGWarpRoute(NSString *host, NSString *ip, AWGFragmentMode mode, uint16_t socks) {
    NSString *name = socks ? @"through the live tunnel" : [NSString stringWithFormat:@"%@ via %@ + %@", host,
                                                          [ip length] ? ip : @"system DNS", AWGFragmentModeName(mode)];
    return [NSDictionary dictionaryWithObjectsAndKeys:
            host, @"host",
            (ip ? ip : @""), @"ip",
            [NSNumber numberWithInteger:(NSInteger)mode], @"mode",
            [NSNumber numberWithUnsignedInt:(unsigned int)socks], @"socks",
            name, @"name",
            nil];
}

static NSString *hexSignature(NSData *data) {
    NSMutableString *hex = [NSMutableString stringWithString:@"<b 0x"];
    const uint8_t *b = [data bytes];
    NSUInteger i;
    for (i = 0; i < [data length]; i++) [hex appendFormat:@"%02x", b[i]];
    [hex appendString:@">"];
    return hex;
}

static NSData *AWGWarpQUICInitial(const char *serverName) {
    OGQUICOptions options;
    memset(&options, 0, sizeof(options));
    options.serverName = serverName;
    options.alpn = "h3";
    OGQUICConnection *connection = OGQUICConnectionCreate(&options, 0);
    if (!connection) return nil;
    uint8_t datagram[OGQUICDatagramLimit];
    size_t length = OGQUICConnectionSend(connection, datagram, sizeof(datagram), 0);
    OGQUICConnectionDestroy(connection);
    return length ? [NSData dataWithBytes:datagram length:length] : nil;
}

static NSData *AWGWarpDNSQuery(const char *name) {
    uint16_t identifier = (uint16_t)OGCoreRandomUniform(65536);
    uint8_t header[12] = {(uint8_t)(identifier >> 8), (uint8_t)identifier, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 1};
    NSMutableData *packet = [NSMutableData dataWithBytes:header length:sizeof(header)];
    for (NSString *label in [[NSString stringWithUTF8String:name] componentsSeparatedByString:@"."]) {
        NSData *bytes = [label dataUsingEncoding:NSASCIIStringEncoding];
        if ([bytes length] == 0 || [bytes length] > 63) continue;
        uint8_t length = (uint8_t)[bytes length];
        [packet appendBytes:&length length:1];
        [packet appendData:bytes];
    }
    static const uint8_t question[] = {0, 0, 1, 0, 1};
    static const uint8_t extension[] = {0, 0, 41, 0x10, 0, 0, 0, 0, 0, 0, 0};
    [packet appendBytes:question length:sizeof(question)];
    [packet appendBytes:extension length:sizeof(extension)];
    return packet;
}

static NSData *AWGWarpSTUNBindingRequest(void) {
    uint8_t request[20] = {0x00, 0x01, 0x00, 0x00, 0x21, 0x12, 0xa4, 0x42};
    NSUInteger i;
    for (i = 8; i < sizeof(request); i++) request[i] = (uint8_t)OGCoreRandomUniform(256);
    return [NSData dataWithBytes:request length:sizeof(request)];
}

static NSData *AWGWarpSIPMessage(BOOL request) {
    NSString *text = request ?
        @"INVITE sip:bob@biloxi.com SIP/2.0\r\n"
        @"Via: SIP/2.0/UDP pc33.atlanta.com;branch=z9hG4bK776asdhds\r\n"
        @"Max-Forwards: 70\r\n"
        @"To: Bob <sip:bob@biloxi.com>\r\n"
        @"From: Alice <sip:alice@atlanta.com>;tag=1928301774\r\n"
        @"Call-ID: a84b4c76e66710@pc33.atlanta.com\r\n"
        @"CSeq: 314159 INVITE\r\n"
        @"Contact: <sip:alice@pc33.atlanta.com>\r\n"
        @"Content-Type: application/sdp\r\n"
        @"Content-Length: 0\r\n\r\n" :
        @"SIP/2.0 100 Trying\r\n"
        @"Via: SIP/2.0/UDP pc33.atlanta.com;branch=z9hG4bK776asdhds\r\n"
        @"To: Bob <sip:bob@biloxi.com>\r\n"
        @"From: Alice <sip:alice@atlanta.com>;tag=1928301774\r\n"
        @"Call-ID: a84b4c76e66710@pc33.atlanta.com\r\n"
        @"CSeq: 314159 INVITE\r\n"
        @"Content-Length: 0\r\n\r\n";
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

static NSString *AWGWarpObfuscationName(NSUInteger index) {
    AWGWarpObfuscation obfuscation = kWarpObfuscations[index % kWarpObfuscationCount];
    switch (obfuscation.kind) {
        case AWGWarpObfuscationQUIC: return [NSString stringWithFormat:@"QUIC %s", obfuscation.serverName];
        case AWGWarpObfuscationDNS: return @"DNS";
        case AWGWarpObfuscationSTUN: return @"STUN";
        case AWGWarpObfuscationSIP: return @"SIP";
    }
    return @"";
}

static NSString *AWGWarpTransportName(AWGWarpTransport transport) {
    if (transport == AWGWarpTransportMASQUEHTTP3) return @"MASQUE HTTP/3";
    if (transport == AWGWarpTransportMASQUEHTTP2) return @"MASQUE HTTP/2";
    return @"WireGuard";
}

static NSUInteger AWGWarpRememberedObfuscation(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (![defaults objectForKey:kWarpAttemptDefaultsKey]) return 0;
    NSInteger index = [defaults integerForKey:kWarpAttemptDefaultsKey];
    return index >= 0 && (NSUInteger)index < kWarpObfuscationCount ? (NSUInteger)index : 0;
}

static void AWGWarpApplyObfuscation(AWGConfig *config, NSUInteger index) {
    AWGWarpObfuscation obfuscation = kWarpObfuscations[index % kWarpObfuscationCount];
    NSData *first = nil;
    NSData *second = nil;
    switch (obfuscation.kind) {
        case AWGWarpObfuscationQUIC:
            first = AWGWarpQUICInitial(obfuscation.serverName);
            break;
        case AWGWarpObfuscationDNS:
            first = AWGWarpDNSQuery(obfuscation.serverName);
            break;
        case AWGWarpObfuscationSTUN:
            first = AWGWarpSTUNBindingRequest();
            break;
        case AWGWarpObfuscationSIP:
            first = AWGWarpSIPMessage(YES);
            second = AWGWarpSIPMessage(NO);
            break;
    }
    config.junkCount = 4;
    config.junkMin = 40;
    config.junkMax = 70;
    config.i1 = first ? hexSignature(first) : nil;
    config.i2 = second ? hexSignature(second) : nil;
    config.i3 = nil;
    config.i4 = nil;
    config.i5 = nil;
}

static AWGConfig *AWGWarpCopyConfig(AWGConfig *config) {
    id copy = nil;
    @try {
        copy = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:config]];
    } @catch (NSException *exception) {
        copy = nil;
    }
    return [copy isKindOfClass:[AWGConfig class]] ? copy : nil;
}

static NSString *randomInstallID(void) {
    static const char *alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    NSMutableString *s = [NSMutableString stringWithCapacity:22];
    NSUInteger i;
    for (i = 0; i < 22; i++) [s appendFormat:@"%c", alphabet[OGCoreRandomUniform(62)]];
    return s;
}

static NSString *tosTimestamp(void) {
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    NSLocale *locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    [fmt setDateFormat:@"yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"];
    [fmt setTimeZone:[NSTimeZone timeZoneWithAbbreviation:@"UTC"]];
    [fmt setLocale:locale];
    NSString *result = [[fmt stringFromDate:[NSDate date]] retain];
    [locale release];
    [fmt release];
    return [result autorelease];
}

static NSString *AWGWarpEndpointHost(NSString *endpoint) {
    if (!endpoint.length) return nil;
    if ([endpoint hasPrefix:@"["]) {
        NSRange close = [endpoint rangeOfString:@"]:"];
        return close.location != NSNotFound && close.location > 1 ? [endpoint substringWithRange:NSMakeRange(1, close.location - 1)] : nil;
    }
    NSRange colon = [endpoint rangeOfString:@":" options:NSBackwardsSearch];
    return colon.location != NSNotFound && colon.location > 0 ? [endpoint substringToIndex:colon.location] : nil;
}

static NSInteger AWGWarpEndpointPort(NSString *endpoint) {
    NSRange colon = [endpoint rangeOfString:@":" options:NSBackwardsSearch];
    if (colon.location == NSNotFound) return 0;
    NSString *suffix = [endpoint substringFromIndex:colon.location + 1];
    NSInteger port = suffix.integerValue;
    return port > 0 && port <= 65535 && [suffix isEqualToString:[NSString stringWithFormat:@"%ld", (long)port]] ? port : 0;
}

static NSString *AWGWarpEndpointString(NSString *host, NSInteger port) {
    if ([host rangeOfString:@":"].location != NSNotFound) return [NSString stringWithFormat:@"[%@]:%ld", host, (long)port];
    return [NSString stringWithFormat:@"%@:%ld", host, (long)port];
}

static NSString *AWGWarpEndpointPrefix(NSString *endpoint) {
    NSString *host = AWGWarpEndpointHost(endpoint);
    if (!host.length) return nil;
    if ([host rangeOfString:@":"].location != NSNotFound) {
        NSRange tail = [host rangeOfString:@":" options:NSBackwardsSearch];
        return tail.location != NSNotFound ? [host substringToIndex:tail.location] : host;
    }
    NSRange dot = [host rangeOfString:@"." options:NSBackwardsSearch];
    return dot.location != NSNotFound ? [host substringToIndex:dot.location] : nil;
}

static BOOL AWGWarpKnownEndpoint(NSString *endpoint, NSArray *ports) {
    if (![endpoint isKindOfClass:[NSString class]]) return NO;
    NSString *host = AWGWarpEndpointHost(endpoint);
    NSInteger port = AWGWarpEndpointPort(endpoint);
    if (!host.length || !port) return NO;
    struct in_addr address;
    struct in6_addr address6;
    if (inet_pton(AF_INET, [host UTF8String], &address) == 1) {
        if (![[AWGWarpRegistrar warpPrefixes] containsObject:AWGWarpEndpointPrefix(endpoint)]) return NO;
    } else if (inet_pton(AF_INET6, [host UTF8String], &address6) != 1 || ![host hasPrefix:kWarpIPv6Prefix]) {
        return NO;
    }
    if ([ports containsObject:[NSNumber numberWithInteger:port]]) return YES;
    for (NSUInteger i = 0; i < kWarpPortCount; ++i)
        if (kWarpPorts[i] == port) return YES;
    return NO;
}

@implementation AWGWarpEndpointPlan {
    NSArray *_ports;
    NSString *_network;
    NSString *_family;
    BOOL _ipv6;
    NSMutableDictionary *_stats;
    NSMutableDictionary *_familyStats;
    NSMutableDictionary *_recent;
    NSMutableArray *_candidates;
    NSMutableArray *_candidateObfuscations;
    AWGConfig *_registered;
    NSUInteger _step;
    NSString *_frozenRoute;
}

- (instancetype)initWithConfig:(AWGConfig *)config network:(NSString *)network family:(NSString *)family ipv6:(BOOL)ipv6 {
    self = [super init];
    if (self) {
        NSMutableArray *ports = [NSMutableArray arrayWithObjects:
            [NSNumber numberWithInt:2408], [NSNumber numberWithInt:500],
            [NSNumber numberWithInt:1701], [NSNumber numberWithInt:4500], nil];
        for (NSNumber *port in config.preferredPorts)
            if (![ports containsObject:port]) [ports addObject:port];
        _ports = [ports copy];
        _network = [network copy];
        _family = [(family ?: network) copy];
        _ipv6 = ipv6;
        _registered = [config retain];
        _recent = [[NSMutableDictionary alloc] init];
        _candidates = [[NSMutableArray alloc] init];
        _candidateObfuscations = [[NSMutableArray alloc] init];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        _stats = [[NSMutableDictionary alloc] initWithDictionary:[defaults dictionaryForKey:[_network stringByAppendingString:@".stats"]] ?: [NSDictionary dictionary]];
        _familyStats = [[NSMutableDictionary alloc] initWithDictionary:[defaults dictionaryForKey:[_family stringByAppendingString:@".stats"]] ?: [NSDictionary dictionary]];
        NSDictionary *success = [defaults dictionaryForKey:[_network stringByAppendingString:@".last"]];
        if (!success) success = [defaults dictionaryForKey:[_family stringByAppendingString:@".last"]];
        NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - [[success objectForKey:@"time"] doubleValue];
        NSNumber *transport = [success objectForKey:@"transport"];
        if (age >= 0 && age < 86400 && [transport isKindOfClass:[NSNumber class]]) {
            for (NSUInteger i = 0; i < kWarpTransportCycleCount; ++i) {
                if (kWarpTransportCycle[i] != (AWGWarpTransport)[transport integerValue]) continue;
                _step = i;
                break;
            }
        }
    }
    return self;
}

- (void)dealloc {
    [_ports release];
    [_network release];
    [_family release];
    [_stats release];
    [_familyStats release];
    [_recent release];
    [_frozenRoute release];
    [_candidates release];
    [_candidateObfuscations release];
    [_registered release];
    [super dealloc];
}

- (NSString *)network {
    return _network;
}

- (NSArray *)entryForKey:(NSString *)key {
    NSArray *entry = [_stats objectForKey:key];
    if (![entry isKindOfClass:[NSArray class]] || entry.count != 3) entry = [_familyStats objectForKey:key];
    return [entry isKindOfClass:[NSArray class]] && entry.count == 3 ? entry : nil;
}

- (double)scoreForKey:(NSString *)key {
    NSArray *entry = [self entryForKey:key];
    if (!entry) return 0.5;
    NSTimeInterval age = MAX(0.0, [NSDate timeIntervalSinceReferenceDate] - [[entry objectAtIndex:2] doubleValue]);
    double weight = pow(0.5, age / kWarpStatsHalfLife);
    double successes = [[entry objectAtIndex:0] doubleValue] * weight;
    double failures = [[entry objectAtIndex:1] doubleValue] * weight;
    return (successes + 1.0) / (successes + failures + 2.0);
}

- (void)record:(NSString *)key success:(BOOL)success weight:(double)amount into:(NSMutableDictionary *)stats {
    if (!key) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSArray *entry = [stats objectForKey:key];
    double successes = 0, failures = 0;
    if ([entry isKindOfClass:[NSArray class]] && entry.count == 3) {
        double weight = pow(0.5, MAX(0.0, now - [[entry objectAtIndex:2] doubleValue]) / kWarpStatsHalfLife);
        successes = [[entry objectAtIndex:0] doubleValue] * weight;
        failures = [[entry objectAtIndex:1] doubleValue] * weight;
    }
    if (success) successes += amount;
    else failures += amount;
    [stats setObject:[NSArray arrayWithObjects:[NSNumber numberWithDouble:successes], [NSNumber numberWithDouble:failures],
                      [NSNumber numberWithDouble:now], nil] forKey:key];
    while (stats.count > kWarpStatsLimit) {
        NSString *oldest = nil;
        double oldestTime = 0;
        for (NSString *candidate in stats) {
            id value = [stats objectForKey:candidate];
            double time = [value isKindOfClass:[NSArray class]] && [value count] == 3 ? [[value objectAtIndex:2] doubleValue] : [value doubleValue];
            if (!oldest || time < oldestTime) {
                oldest = candidate;
                oldestTime = time;
            }
        }
        [stats removeObjectForKey:oldest];
    }
}

- (void)record:(NSString *)key success:(BOOL)success {
    [self record:key success:success weight:1.0 into:_stats];
    if (![_family isEqualToString:_network]) [self record:key success:success weight:1.0 into:_familyStats];
}

- (void)saveStats {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:_stats forKey:[_network stringByAppendingString:@".stats"]];
    if (![_family isEqualToString:_network]) [defaults setObject:_familyStats forKey:[_family stringByAppendingString:@".stats"]];
}

- (void)saveSuccess:(AWGWarpTransport)transport route:(NSString *)route {
    NSDictionary *success = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithInteger:transport], @"transport", route ?: @"", @"route",
        [NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]], @"time", nil];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:success forKey:[_network stringByAppendingString:@".last"]];
    if (![_family isEqualToString:_network]) [defaults setObject:success forKey:[_family stringByAppendingString:@".last"]];
}

- (void)cut:(NSString *)key {
    NSNumber *until = [NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate] + kWarpCutPenalty];
    [_stats setObject:until forKey:[@"c:" stringByAppendingString:key]];
}

- (BOOL)isCut:(NSString *)key {
    NSNumber *until = [_stats objectForKey:[@"c:" stringByAppendingString:key]];
    return [until isKindOfClass:[NSNumber class]] && [until doubleValue] > [NSDate timeIntervalSinceReferenceDate];
}

- (BOOL)recentlyFailed:(NSString *)route {
    NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - [[_recent objectForKey:route] doubleValue];
    return [_recent objectForKey:route] && age >= 0 && age < kWarpRecentFailure;
}

- (void)markFailed:(NSString *)route {
    if (!route) return;
    if (_recent.count >= 64) {
        NSArray *keys = [_recent keysSortedByValueUsingSelector:@selector(compare:)];
        [_recent removeObjectForKey:[keys objectAtIndex:0]];
    }
    [_recent setObject:[NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]] forKey:route];
}

static NSString *AWGWarpEndpointKey(NSString *endpoint) {
    NSString *prefix = AWGWarpEndpointPrefix(endpoint);
    return prefix ? [NSString stringWithFormat:@"e:%@/%ld", prefix, (long)AWGWarpEndpointPort(endpoint)] : nil;
}

static NSString *AWGWarpMASQUENameKey(NSString *kind, const char *serverName) {
    return [NSString stringWithFormat:@"mn:%@/%s", kind, serverName];
}

static NSString *AWGWarpMASQUEHostKey(NSString *kind, NSString *host) {
    return [NSString stringWithFormat:@"mh:%@/%@", kind, host];
}

static NSString *AWGWarpObfuscationKey(NSUInteger index) {
    return [NSString stringWithFormat:@"ob:%lu", (unsigned long)index];
}

static NSString * const kWarpProvenSuffix = @".proven";
static const NSUInteger kWarpProvenLimit = 4;

static NSString *AWGWarpCutKey(NSUInteger obfuscation, NSString *endpoint) {
    return [NSString stringWithFormat:@"o%lu/%@", (unsigned long)obfuscation, AWGWarpEndpointPrefix(endpoint) ?: @""];
}

- (NSString *)randomEndpointWithIPv6:(BOOL)ipv6 {
    uint16_t port = OGCoreRandomUniform(3) ? kWarpPorts[OGCoreRandomUniform((uint32_t)kWarpPortCount)] :
        (uint16_t)[[_ports objectAtIndex:OGCoreRandomUniform((uint32_t)_ports.count)] unsignedShortValue];
    if (ipv6) return AWGWarpEndpointString([NSString stringWithFormat:@"%@%02x", kWarpIPv6Prefix, 1 + OGCoreRandomUniform(10)], port);
    return [AWGWarpRegistrar randomWarpEndpoint];
}

- (NSArray *)provenPairs {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSArray *stored = [defaults arrayForKey:[_network stringByAppendingString:kWarpProvenSuffix]];
    if (!stored.count) stored = [defaults arrayForKey:[_family stringByAppendingString:kWarpProvenSuffix]];
    NSMutableArray *pairs = [NSMutableArray arrayWithCapacity:stored.count];
    for (NSArray *pair in stored) {
        if (![pair isKindOfClass:[NSArray class]] || pair.count != 2 || ![[pair objectAtIndex:1] isKindOfClass:[NSNumber class]]) continue;
        NSString *endpoint = [pair objectAtIndex:0];
        NSUInteger obfuscation = [[pair objectAtIndex:1] unsignedIntegerValue];
        if (!AWGWarpKnownEndpoint(endpoint, _ports) || (!_ipv6 && [endpoint hasPrefix:@"["]) || obfuscation >= kWarpObfuscationCount) continue;
        if ([self recentlyFailed:[@"wg/" stringByAppendingString:endpoint]] || [self isCut:AWGWarpCutKey(obfuscation, endpoint)]) continue;
        [pairs addObject:pair];
    }
    return pairs;
}

- (void)rememberProvenEndpoint:(NSString *)endpoint obfuscation:(NSUInteger)obfuscation {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSArray *keys = [_family isEqualToString:_network] ? [NSArray arrayWithObject:_network] : [NSArray arrayWithObjects:_network, _family, nil];
    for (NSString *network in keys) {
        NSString *key = [network stringByAppendingString:kWarpProvenSuffix];
        NSMutableArray *pairs = [NSMutableArray arrayWithObject:[NSArray arrayWithObjects:endpoint, [NSNumber numberWithUnsignedInteger:obfuscation], nil]];
        for (NSArray *pair in [defaults arrayForKey:key])
            if (pairs.count < kWarpProvenLimit && [pair isKindOfClass:[NSArray class]] && pair.count == 2 && ![[pair objectAtIndex:0] isEqual:endpoint]) [pairs addObject:pair];
        [defaults setObject:pairs forKey:key];
    }
}

- (NSArray *)rankedEndpointsExcluding:(NSString *)excluded limit:(NSUInteger)limit {
    NSMutableArray *pool = [NSMutableArray array];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSArray *history = [defaults stringArrayForKey:[_network stringByAppendingString:@".wireguard"]];
    if (!history.count) history = [defaults stringArrayForKey:[_family stringByAppendingString:@".wireguard"]];
    for (NSString *endpoint in history) {
        BOOL ipv6 = [endpoint hasPrefix:@"["];
        if (AWGWarpKnownEndpoint(endpoint, _ports) && (_ipv6 || !ipv6) && ![pool containsObject:endpoint]) [pool addObject:endpoint];
    }
    NSMutableSet *primary = [NSMutableSet setWithCapacity:_ports.count];
    for (NSNumber *port in _ports) {
        NSString *endpoint = AWGWarpEndpointString(kWarpPrimaryHost, [port integerValue]);
        [primary addObject:endpoint];
        if (![pool containsObject:endpoint]) [pool addObject:endpoint];
    }
    NSString *registered = _registered.peerEndpoint;
    if (registered.length && ![pool containsObject:registered]) [pool addObject:registered];
    NSMutableSet *ingress = [NSMutableSet setWithCapacity:kWarpIngressCount];
    for (NSUInteger i = 0; i < kWarpIngressCount; ++i) {
        [ingress addObject:kWarpIngress[i]];
        if (![pool containsObject:kWarpIngress[i]]) [pool addObject:kWarpIngress[i]];
    }
    if (_ipv6) {
        for (NSUInteger i = 0; i < 2; ++i) {
            NSString *endpoint = [self randomEndpointWithIPv6:YES];
            if (![pool containsObject:endpoint]) [pool addObject:endpoint];
        }
    }
    NSString *host = AWGWarpEndpointHost(registered);
    for (NSNumber *port in _ports) {
        NSString *endpoint = host.length ? AWGWarpEndpointString(host, [port integerValue]) : nil;
        if (endpoint && ![pool containsObject:endpoint]) [pool addObject:endpoint];
    }
    NSMutableSet *poolHosts = [NSMutableSet set];
    for (NSString *endpoint in pool) {
        NSString *endpointHost = AWGWarpEndpointHost(endpoint);
        if (endpointHost) [poolHosts addObject:endpointHost];
    }
    for (NSUInteger tries = 0; poolHosts.count < limit * 3 && tries < limit * 8; ++tries) {
        NSString *endpoint = [self randomEndpointWithIPv6:(_ipv6 && OGCoreRandomUniform(4) == 0)];
        NSString *endpointHost = AWGWarpEndpointHost(endpoint);
        if ([pool containsObject:endpoint] || !endpointHost) continue;
        [pool addObject:endpoint];
        [poolHosts addObject:endpointHost];
    }
    if (excluded) [pool removeObject:excluded];
    NSMutableArray *fresh = [NSMutableArray array];
    for (NSString *endpoint in pool)
        if (![self recentlyFailed:[@"wg/" stringByAppendingString:endpoint]]) [fresh addObject:endpoint];
    if (fresh.count) pool = fresh;
    NSMutableArray *ranked = [NSMutableArray arrayWithCapacity:pool.count];
    NSMutableArray *scores = [NSMutableArray arrayWithCapacity:pool.count];
    for (NSString *endpoint in pool) {
        double score = [self scoreForKey:AWGWarpEndpointKey(endpoint)] + ([history containsObject:endpoint] ? 0.1 : 0) +
            ([primary containsObject:endpoint] ? 0.25 : [endpoint isEqualToString:registered] ? 0.2 : [ingress containsObject:endpoint] ? 0.1 : 0);
        NSUInteger index = 0;
        while (index < scores.count && [[scores objectAtIndex:index] doubleValue] >= score) ++index;
        [scores insertObject:[NSNumber numberWithDouble:score] atIndex:index];
        [ranked insertObject:endpoint atIndex:index];
    }
    return ranked;
}

- (NSArray *)rankedObfuscations {
    NSUInteger remembered = AWGWarpRememberedObfuscation();
    NSMutableArray *ranked = [NSMutableArray arrayWithCapacity:kWarpObfuscationCount];
    NSMutableArray *scores = [NSMutableArray arrayWithCapacity:kWarpObfuscationCount];
    for (NSUInteger i = 0; i < kWarpObfuscationCount; ++i) {
        NSUInteger obfuscation = (remembered + i) % kWarpObfuscationCount;
        double score = [self scoreForKey:AWGWarpObfuscationKey(obfuscation)];
        NSUInteger index = 0;
        while (index < scores.count && [[scores objectAtIndex:index] doubleValue] >= score) ++index;
        [scores insertObject:[NSNumber numberWithDouble:score] atIndex:index];
        [ranked insertObject:[NSNumber numberWithUnsignedInteger:obfuscation] atIndex:index];
    }
    return ranked;
}

- (AWGConfig *)candidateFrom:(AWGConfig *)config endpoint:(NSString *)endpoint obfuscation:(NSUInteger)obfuscation {
    AWGConfig *candidate = AWGWarpCopyConfig(config);
    if (!candidate) return nil;
    candidate.peerEndpoint = endpoint;
    AWGWarpApplyObfuscation(candidate, obfuscation);
    if (_candidates.count >= 96) {
        [_candidates removeObjectsInRange:NSMakeRange(0, 32)];
        [_candidateObfuscations removeObjectsInRange:NSMakeRange(0, 32)];
    }
    [_candidates addObject:candidate];
    [_candidateObfuscations addObject:[NSNumber numberWithUnsignedInteger:obfuscation]];
    return candidate;
}

- (NSInteger)obfuscationOf:(AWGConfig *)config {
    NSUInteger index = [_candidates indexOfObjectIdenticalTo:config];
    return index == NSNotFound ? -1 : (NSInteger)[[_candidateObfuscations objectAtIndex:index] unsignedIntegerValue];
}

- (NSArray *)wireGuardCandidates:(AWGConfig *)config count:(NSUInteger)count {
    [_candidates removeAllObjects];
    [_candidateObfuscations removeAllObjects];
    NSArray *endpoints = [self rankedEndpointsExcluding:nil limit:count];
    NSArray *obfuscations = [self rankedObfuscations];
    NSNumber *proven = [NSNumber numberWithUnsignedInteger:AWGWarpRememberedObfuscation()];
    NSNumber *standard = [NSNumber numberWithUnsignedInteger:0];
    NSMutableArray *alternatives = [NSMutableArray arrayWithArray:obfuscations];
    [alternatives removeObject:proven];
    [alternatives removeObject:standard];
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:count];
    NSMutableSet *hosts = [NSMutableSet set];
    NSUInteger slot = 0;
    for (NSArray *pair in [self provenPairs]) {
        if (result.count + 1 >= count) break;
        NSString *endpoint = [pair objectAtIndex:0];
        NSString *host = AWGWarpEndpointHost(endpoint);
        if ([hosts containsObject:host]) continue;
        AWGConfig *candidate = [self candidateFrom:config endpoint:endpoint obfuscation:[[pair objectAtIndex:1] unsignedIntegerValue]];
        if (!candidate) continue;
        [hosts addObject:host];
        [result addObject:candidate];
        ++slot;
    }
    for (NSString *endpoint in endpoints) {
        if (result.count >= count) break;
        NSString *host = AWGWarpEndpointHost(endpoint);
        if (!host || [hosts containsObject:host]) continue;
        NSNumber *preferred = slot == 0 ? proven : slot == 1 ? standard : [alternatives objectAtIndex:(slot - 2) % alternatives.count];
        NSInteger chosen = -1;
        for (NSNumber *option in [[NSArray arrayWithObject:preferred] arrayByAddingObjectsFromArray:obfuscations]) {
            if ([self isCut:AWGWarpCutKey([option unsignedIntegerValue], endpoint)]) continue;
            chosen = [option integerValue];
            break;
        }
        if (chosen < 0) continue;
        AWGConfig *candidate = [self candidateFrom:config endpoint:endpoint obfuscation:(NSUInteger)chosen];
        if (!candidate) continue;
        [hosts addObject:host];
        [result addObject:candidate];
        ++slot;
    }
    NSMutableArray *names = [NSMutableArray array];
    for (AWGConfig *candidate in result)
        [names addObject:[NSString stringWithFormat:@"%@ %@", candidate.peerEndpoint, AWGWarpObfuscationName((NSUInteger)[self obfuscationOf:candidate])]];
    DLog(@"[warp] racing %@", [names componentsJoinedByString:@", "]);
    return result;
}

- (NSArray *)roamingCandidates:(AWGConfig *)current count:(NSUInteger)count {
    NSInteger obfuscation = [self obfuscationOf:current];
    if (obfuscation < 0) obfuscation = (NSInteger)[[[self rankedObfuscations] objectAtIndex:0] unsignedIntegerValue];
    NSArray *endpoints = [self rankedEndpointsExcluding:current.peerEndpoint limit:count];
    NSString *currentPrefix = AWGWarpEndpointPrefix(current.peerEndpoint);
    NSMutableArray *ordered = [NSMutableArray array];
    for (NSString *endpoint in endpoints)
        if (![AWGWarpEndpointPrefix(endpoint) isEqualToString:currentPrefix]) [ordered addObject:endpoint];
    for (NSString *endpoint in endpoints)
        if (![ordered containsObject:endpoint]) [ordered addObject:endpoint];
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:count];
    NSMutableSet *hosts = [NSMutableSet setWithObject:AWGWarpEndpointHost(current.peerEndpoint) ?: @""];
    for (NSString *endpoint in ordered) {
        if (result.count >= count) break;
        NSString *host = AWGWarpEndpointHost(endpoint);
        if (!host || [hosts containsObject:host] || [self isCut:AWGWarpCutKey((NSUInteger)obfuscation, endpoint)]) continue;
        AWGConfig *candidate = [self candidateFrom:current endpoint:endpoint obfuscation:(NSUInteger)obfuscation];
        if (!candidate) continue;
        [hosts addObject:host];
        [result addObject:candidate];
    }
    return result;
}

- (void)noteRace:(NSArray *)candidates outcomes:(NSArray *)outcomes {
    AWGConfig *winner = nil;
    NSInteger winnerObfuscation = -1;
    for (NSUInteger i = 0; i < candidates.count && i < outcomes.count; ++i) {
        if ([[outcomes objectAtIndex:i] integerValue] != 1) continue;
        winner = [candidates objectAtIndex:i];
        winnerObfuscation = [self obfuscationOf:winner];
    }
    for (NSUInteger i = 0; i < candidates.count && i < outcomes.count; ++i) {
        NSInteger outcome = [[outcomes objectAtIndex:i] integerValue];
        if (outcome >= 0) continue;
        AWGConfig *candidate = [candidates objectAtIndex:i];
        if (outcome == -2) {
            [self markFailed:[@"wg/" stringByAppendingString:candidate.peerEndpoint]];
            continue;
        }
        NSInteger obfuscation = [self obfuscationOf:candidate];
        [self markFailed:[@"wg/" stringByAppendingString:candidate.peerEndpoint]];
        if (!winner || obfuscation == winnerObfuscation) [self record:AWGWarpEndpointKey(candidate.peerEndpoint) success:NO];
        if (obfuscation >= 0 && (!winner || [AWGWarpEndpointKey(candidate.peerEndpoint) isEqualToString:AWGWarpEndpointKey(winner.peerEndpoint)]))
            [self record:AWGWarpObfuscationKey((NSUInteger)obfuscation) success:NO];
    }
    if (winner) {
        DLog(@"[warp] %@ (%@) answered the handshake", winner.peerEndpoint, AWGWarpObfuscationName((NSUInteger)winnerObfuscation));
    }
    [self saveStats];
}

- (void)rememberEndpoint:(NSString *)endpoint {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSArray *keys = [_family isEqualToString:_network] ? [NSArray arrayWithObject:_network] : [NSArray arrayWithObjects:_network, _family, nil];
    for (NSString *network in keys) {
        NSString *key = [network stringByAppendingString:@".wireguard"];
        NSMutableArray *history = [NSMutableArray arrayWithArray:[defaults stringArrayForKey:key] ?: [NSArray array]];
        [history removeObject:endpoint];
        [history insertObject:endpoint atIndex:0];
        while (history.count > 4) [history removeLastObject];
        [defaults setObject:history forKey:key];
    }
}

- (void)noteWorkingConfig:(AWGConfig *)config {
    NSInteger obfuscation = [self obfuscationOf:config];
    [self record:AWGWarpEndpointKey(config.peerEndpoint) success:YES];
    if (obfuscation >= 0) [self record:AWGWarpObfuscationKey((NSUInteger)obfuscation) success:YES];
    [_recent removeObjectForKey:[@"wg/" stringByAppendingString:config.peerEndpoint]];
    [self rememberEndpoint:config.peerEndpoint];
    if (obfuscation >= 0) [self rememberProvenEndpoint:config.peerEndpoint obfuscation:(NSUInteger)obfuscation];
    [self saveSuccess:AWGWarpTransportWireGuard route:[@"wg/" stringByAppendingString:config.peerEndpoint]];
    [self saveStats];
    if (obfuscation >= 0 && AWGWarpRememberedObfuscation() != (NSUInteger)obfuscation) {
        [[NSUserDefaults standardUserDefaults] setInteger:obfuscation forKey:kWarpAttemptDefaultsKey];
    }
    [[NSUserDefaults standardUserDefaults] synchronize];
    DLog(@"[warp] %@ carries traffic (%@)", config.peerEndpoint, obfuscation >= 0 ? AWGWarpObfuscationName((NSUInteger)obfuscation) : @"WireGuard");
}

- (void)noteRoamFrom:(NSString *)previous to:(AWGConfig *)config {
    if (previous.length) {
        [self record:AWGWarpEndpointKey(previous) success:NO];
        [self markFailed:[@"wg/" stringByAppendingString:previous]];
    }
    [self noteWorkingConfig:config];
}

- (void)noteCutConfig:(AWGConfig *)config {
    NSInteger obfuscation = [self obfuscationOf:config];
    if (obfuscation < 0) obfuscation = (NSInteger)AWGWarpRememberedObfuscation();
    [self cut:AWGWarpCutKey((NSUInteger)obfuscation, config.peerEndpoint)];
    [self record:AWGWarpEndpointKey(config.peerEndpoint) success:NO];
    [self record:AWGWarpObfuscationKey((NSUInteger)obfuscation) success:NO];
    [self markFailed:[@"wg/" stringByAppendingString:config.peerEndpoint]];
    [self saveStats];
    DLog(@"[warp] %@ (%@) is cut after the handshake, avoiding it on this network for %.0f minutes",
         config.peerEndpoint, AWGWarpObfuscationName((NSUInteger)obfuscation), kWarpCutPenalty / 60);
}

- (NSDictionary *)chooseMASQUERoute:(NSArray *)hosts http3:(BOOL)http3 {
    NSString *kind = http3 ? @"h3" : @"h2";
    NSUInteger portCount = sizeof(kWarpMASQUEPorts) / sizeof(kWarpMASQUEPorts[0]);
    NSUInteger nameCount = sizeof(kWarpMASQUEServerNames) / sizeof(kWarpMASQUEServerNames[0]);
    NSString *preferred = [[NSUserDefaults standardUserDefaults] stringForKey:[_network stringByAppendingString:(http3 ? @".h3" : @".h2")]];
    if ([_frozenRoute hasPrefix:[NSString stringWithFormat:@"m:%@/", kind]]) {
        NSArray *parts = [_frozenRoute componentsSeparatedByString:@"/"];
        NSString *route = [[_frozenRoute retain] autorelease];
        [_frozenRoute release];
        _frozenRoute = nil;
        if (parts.count == 4 && [hosts containsObject:[parts objectAtIndex:1]] && ![self isCut:route])
            return [NSDictionary dictionaryWithObjectsAndKeys:[parts objectAtIndex:1], @"host",
                    [NSNumber numberWithInt:[[parts objectAtIndex:2] intValue]], @"port", [parts objectAtIndex:3], @"serverName", route, @"route", nil];
    }
    NSDictionary *best = nil;
    double bestScore = -1e9;
    NSUInteger order = 0;
    for (NSUInteger i = 0; i < portCount; ++i) {
        for (NSString *host in hosts) {
            for (NSUInteger n = 0; n < nameCount; ++n) {
                NSString *route = [NSString stringWithFormat:@"m:%@/%@/%u/%s", kind, host, (unsigned)kWarpMASQUEPorts[i], kWarpMASQUEServerNames[n]];
                ++order;
                if ([self isCut:route]) continue;
                double score = [self scoreForKey:route] + [self scoreForKey:AWGWarpMASQUENameKey(kind, kWarpMASQUEServerNames[n])] +
                    [self scoreForKey:AWGWarpMASQUEHostKey(kind, host)] - order * 0.0001;
                if ([self recentlyFailed:route]) score -= 1.0;
                if ([route isEqualToString:preferred]) score += 0.25;
                if (best && score <= bestScore) continue;
                bestScore = score;
                best = [NSDictionary dictionaryWithObjectsAndKeys:host, @"host", [NSNumber numberWithInt:kWarpMASQUEPorts[i]], @"port",
                        [NSString stringWithUTF8String:kWarpMASQUEServerNames[n]], @"serverName", route, @"route", nil];
            }
        }
    }
    return best;
}

- (void)noteMASQUERoute:(NSString *)route working:(BOOL)working cut:(BOOL)cut {
    if (!route) return;
    [self record:route success:working];
    NSArray *parts = [route componentsSeparatedByString:@"/"];
    if (parts.count == 4 && (working || !cut)) {
        NSString *kind = [[parts objectAtIndex:0] substringFromIndex:2];
        [self record:AWGWarpMASQUEHostKey(kind, [parts objectAtIndex:1]) success:working];
        [self record:AWGWarpMASQUENameKey(kind, [[parts objectAtIndex:3] UTF8String]) success:working];
    }
    if (working || !cut) {
        NSString *transportKey = [route hasPrefix:@"m:h3/"] ? @"t:h3" : @"t:h2";
        [self record:transportKey success:working weight:1.0 into:_stats];
    }
    if (working) {
        [_recent removeObjectForKey:route];
        BOOL http3 = [route hasPrefix:@"m:h3/"];
        [[NSUserDefaults standardUserDefaults] setObject:route forKey:[_network stringByAppendingString:(http3 ? @".h3" : @".h2")]];
        [self saveSuccess:(http3 ? AWGWarpTransportMASQUEHTTP3 : AWGWarpTransportMASQUEHTTP2) route:route];
        DLog(@"[warp] %@ carries traffic", route);
    } else {
        [self markFailed:route];
        if (cut) [self cut:route];
        DLog(@"[warp] %@ %@", route, cut ? @"is cut after connecting" : @"did not establish confirmed traffic");
    }
    [self saveStats];
}

- (void)noteMASQUERouteFroze:(NSString *)route {
    if (!route) return;
    BOOL http3 = [route hasPrefix:@"m:h3/"];
    NSString *kind = http3 ? @"h3" : @"h2";
    NSArray *parts = [route componentsSeparatedByString:@"/"];
    if (parts.count == 4) {
        [self record:AWGWarpMASQUEHostKey(kind, [parts objectAtIndex:1]) success:YES];
        [self record:AWGWarpMASQUENameKey(kind, [[parts objectAtIndex:3] UTF8String]) success:YES];
    }
    [self record:(http3 ? @"t:h3" : @"t:h2") success:YES weight:1.0 into:_stats];
    [_recent removeObjectForKey:route];
    [_frozenRoute release];
    _frozenRoute = [route copy];
    AWGWarpTransport transport = http3 ? AWGWarpTransportMASQUEHTTP3 : AWGWarpTransportMASQUEHTTP2;
    for (NSUInteger i = 0; i < kWarpTransportCycleCount; ++i)
        if (kWarpTransportCycle[i] == transport) _step = i;
    [self saveStats];
    DLog(@"[warp] %@ froze after carrying data, reconnecting through it", route);
}

- (AWGWarpTransport)upcomingTransport {
    return kWarpTransportCycle[_step % kWarpTransportCycleCount];
}

- (BOOL)transportResting:(AWGWarpTransport)transport {
    if (transport == AWGWarpTransportWireGuard) return NO;
    NSArray *entry = [_stats objectForKey:(transport == AWGWarpTransportMASQUEHTTP3 ? @"t:h3" : @"t:h2")];
    if (![entry isKindOfClass:[NSArray class]] || entry.count != 3) return NO;
    NSTimeInterval age = MAX(0.0, [NSDate timeIntervalSinceReferenceDate] - [[entry objectAtIndex:2] doubleValue]);
    double weight = pow(0.5, age / kWarpStatsHalfLife);
    double successes = [[entry objectAtIndex:0] doubleValue] * weight;
    double failures = [[entry objectAtIndex:1] doubleValue] * weight;
    if (failures < 2.0 || successes >= 0.5 * failures) return NO;
    return age < MIN(kWarpCutPenalty, kWarpTransportRest * (failures - 1.0));
}

- (void)advanceTransport {
    _step = (_step + 1) % kWarpTransportCycleCount;
    for (NSUInteger i = 0; i < kWarpTransportCycleCount && [self transportResting:[self upcomingTransport]]; ++i) {
        DLog(@"[warp] %@ gets no handshake answer on this network, resting it", AWGWarpTransportName([self upcomingTransport]));
        _step = (_step + 1) % kWarpTransportCycleCount;
    }
    DLog(@"[warp] next: %@", AWGWarpTransportName([self upcomingTransport]));
}

- (void)skipUnavailableTransport {
    DLog(@"[warp] %@ is unavailable right now, moving on", AWGWarpTransportName([self upcomingTransport]));
    _step = (_step + 1) % kWarpTransportCycleCount;
}

@end

@implementation AWGWarpRegistrar

+ (NSString *)randomWarpEndpoint {
    NSString *prefix = kWarpPrefixes[OGCoreRandomUniform((uint32_t)kWarpPrefixCount)];
    uint32_t host = 1 + OGCoreRandomUniform(10);
    uint16_t port = kWarpPorts[OGCoreRandomUniform((uint32_t)kWarpPortCount)];
    return [NSString stringWithFormat:@"%@.%u:%u", prefix, (unsigned)host, (unsigned)port];
}

+ (NSArray *)warpPrefixes {
    NSMutableArray *all = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < kWarpPrefixCount; i++) [all addObject:kWarpPrefixes[i]];
    return all;
}


+ (void)applyWarpObfuscationProfile:(AWGConfig *)config {
    if (!config) return;
    config.s1 = 0;
    config.s2 = 0;
    config.s3 = 0;
    config.s4 = 0;
    config.h1 = 1;
    config.h2 = 2;
    config.h3 = 3;
    config.h4 = 4;
    config.mtu = 1280;
    config.allowedIPs = @"0.0.0.0/0, ::/0";
    config.dnsServers = @"1.1.1.1, 1.0.0.1, 2606:4700:4700::1111, 2606:4700:4700::1001";
    AWGWarpApplyObfuscation(config, AWGWarpRememberedObfuscation());
}

+ (AWGConfig *)generateConfigWithError:(NSError **)error {
    return [self generateConfigWithPrivateKey:nil error:error];
}

+ (AWGConfig *)generateConfigWithPrivateKey:(NSString *)privateKeyBase64 error:(NSError **)error {
    return [self generateConfigWithPrivateKey:privateKeyBase64 socksPort:0 error:error];
}

+ (AWGConfig *)generateConfigWithPrivateKey:(NSString *)privateKeyBase64 socksPort:(uint16_t)socksPort error:(NSError **)error {
    return [self registerWithPrivateKey:privateKeyBase64 socksPort:socksPort socketOpener:nil error:error];
}

+ (AWGConfig *)generateConfigThroughSOCKS:(int (^)(NSError **error))openSocket error:(NSError **)error {
    return [self registerWithPrivateKey:nil socksPort:0 socketOpener:openSocket error:error];
}

+ (NSData *)performRequest:(NSString *)method
                pathSuffix:(NSString *)pathSuffix
                      body:(NSData *)payload
               accessToken:(NSString *)accessToken
                 socksPort:(uint16_t)socksPort
              socketOpener:(int (^)(NSError **error))openSocket
                     error:(NSError **)error {
    NSString *urlString = [[NSUserDefaults standardUserDefaults] stringForKey:kWarpRelayDefaultsKey];
    if ([urlString length] == 0) urlString = kWarpRegURL;

    NSURL *url = [NSURL URLWithString:urlString];
    if (![[[url scheme] lowercaseString] isEqualToString:@"https"] || !url.host.length) {
        if (error) *error = AWGWarpError(-14, @"WARP API requires HTTPS");
        return nil;
    }
    NSString *reqHost = [url host];
    NSString *reqPath = [url path];
    if ([reqPath length] == 0) reqPath = @"/v0a4471/reg";
    if ([pathSuffix length] > 0) reqPath = [reqPath stringByAppendingString:pathSuffix];
    if ([[url query] length] > 0) reqPath = [NSString stringWithFormat:@"%@?%@", reqPath, [url query]];
    uint16_t reqPort = [url port] ? (uint16_t)[[url port] unsignedShortValue] : ([[url scheme] isEqualToString:@"http"] ? 80 : 443);

    NSMutableDictionary *hdrs = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                           @"application/json; charset=UTF-8", @"Content-Type",
                           kWarpClientVer, @"CF-Client-Version",
                           kWarpUserAgent, @"User-Agent",
                           @"application/json", @"Accept",
                           nil];

    if ([accessToken length] > 0) [hdrs setObject:[@"Bearer " stringByAppendingString:accessToken] forKey:@"Authorization"];

    DLog(@"[AWG] %@ %@%@", method, urlString, pathSuffix ? pathSuffix : @"");

    NSData *response = nil;
    NSError *lastError = nil;
    if (openSocket) {
        NSUInteger attempt;
        for (attempt = 0; attempt < kWarpRelayAttempts && !response; attempt++) {
            NSError *attemptError = nil;
            NSInteger attemptStatus = 0;
            int fd = openSocket(&attemptError);
            NSData *data = fd >= 0 ? [AWGHTTPSTransport sendRequest:method
                                                 throughSOCKSSocket:fd
                                                               host:reqHost
                                                               port:reqPort
                                                               path:reqPath
                                                               body:payload
                                                            headers:hdrs
                                                         statusCode:&attemptStatus
                                                              error:&attemptError] : nil;
            if (data && attemptStatus >= 200 && attemptStatus < 300) {
                response = data;
                DLog(@"[AWG] registration path: relay (HTTP %ld)", (long)attemptStatus);
            } else {
                lastError = attemptError ? attemptError : AWGWarpError(attemptStatus, [NSString stringWithFormat:@"HTTP %ld", (long)attemptStatus]);
                DLog(@"[AWG] relay attempt %lu failed: %@", (unsigned long)(attempt + 1), [lastError localizedDescription]);
            }
        }
    } else {
        NSArray *hosts = [reqHost isEqualToString:kWarpAPIHosts[0]] ?
            [NSArray arrayWithObjects:kWarpAPIHosts count:kWarpAPIHostCount] : [NSArray arrayWithObject:reqHost];
        NSMutableArray *plan = [NSMutableArray array];
        if (socksPort) [plan addObject:AWGWarpRoute(reqHost, nil, AWGFragmentNone, socksPort)];
        for (NSString *host in hosts) [plan addObject:AWGWarpRoute(host, nil, AWGFragmentNone, 0)];
        for (NSString *host in hosts) [plan addObject:AWGWarpRoute(host, nil, AWGFragmentTiny, 0)];
        if (hosts.count > 1) {
            for (NSUInteger pin = 0; pin < kWarpAPIPinnedCount; pin++)
                [plan addObject:AWGWarpRoute([hosts objectAtIndex:pin % hosts.count], kWarpAPIPinnedIPs[pin], AWGFragmentTiny, 0)];
        }

        for (NSDictionary *route in plan) {
            NSError *attemptError = nil;
            NSInteger attemptStatus = 0;
            NSString *pinned = [route objectForKey:@"ip"];
            uint16_t routeSocks = (uint16_t)[[route objectForKey:@"socks"] unsignedShortValue];
            AWGFragmentMode mode = (AWGFragmentMode)[[route objectForKey:@"mode"] integerValue];

            NSData *data = [AWGHTTPSTransport sendRequest:method
                                                   toHost:[route objectForKey:@"host"]
                                               connectIP:[pinned length] ? pinned : nil
                                               socksPort:routeSocks
                                                    port:reqPort
                                                    path:reqPath
                                                    body:payload
                                                 headers:hdrs
                                            fragmentMode:mode
                                              statusCode:&attemptStatus
                                                   error:&attemptError];
            if (data && attemptStatus >= 200 && attemptStatus < 300) {
                response = data;
                DLog(@"[AWG] registration path: %@ (HTTP %ld)", [route objectForKey:@"name"], (long)attemptStatus);
                break;
            }

            if (attemptError) {
                lastError = attemptError;
            } else {
                lastError = AWGWarpError(attemptStatus, [NSString stringWithFormat:@"HTTP %ld", (long)attemptStatus]);
            }
            DLog(@"[AWG] route \"%@\" failed: %@", [route objectForKey:@"name"], [lastError localizedDescription]);
        }
    }

    if (!response && error) *error = lastError ? lastError : AWGWarpError(-13, @"WARP API produced no response");
    return response;
}

+ (AWGConfig *)registerWithPrivateKey:(NSString *)privateKeyBase64
                            socksPort:(uint16_t)socksPort
                         socketOpener:(int (^)(NSError **error))openSocket
                                error:(NSError **)error {
    NSString *privateKey = privateKeyBase64;
    NSString *publicKey = nil;

    if ([privateKey length] > 0) {
        NSData *priv = [AWGCrypto base64Decode:privateKey];
        if ([priv length] != 32) privateKey = nil;
        else publicKey = [AWGCrypto base64Encode:[AWGCrypto publicKeyFromPrivateKey:priv]];
    }
    if ([privateKey length] == 0) {
        NSData *priv = [AWGCrypto generatePrivateKey];
        if (!priv) {
            if (error) *error = AWGWarpError(-13, @"Unable to generate WARP identity");
            return nil;
        }
        privateKey = [AWGCrypto base64Encode:priv];
        publicKey = [AWGCrypto base64Encode:[AWGCrypto publicKeyFromPrivateKey:priv]];
    }

    NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:
                          (publicKey ? publicKey : @""), @"key",
                          randomInstallID(), @"install_id",
                          @"", @"fcm_token",
                          tosTimestamp(), @"tos",
                          @"iPhone", @"model",
                          @"", @"serial_number",
                          @"en_US", @"locale",
                          @"Android", @"type",
                          nil];

    NSError *jsonError = nil;
    NSData *payload = OGCoreJSONDataWithObject(body, &jsonError);
    if (!payload) {
        if (error) *error = jsonError;
        return nil;
    }

    NSError *lastError = nil;
    NSData *response = [self performRequest:@"POST" pathSuffix:nil body:payload accessToken:nil
                                  socksPort:socksPort socketOpener:openSocket error:&lastError];

    AWGConfig *config = nil;
    NSError *finalError = lastError;
    if (response) {
        NSError *parseError = nil;
        config = [AWGWarpRegistrar configFromRegistrationData:response privateKey:privateKey error:&parseError];
        if (!config) {
            finalError = parseError;
            DLog(@"[AWG] WARP response unusable: %@", [parseError localizedDescription]);
        }
    }

    if (!config && !finalError) finalError = AWGWarpError(-13, @"WARP registration produced no usable response");
    if (!config && error) *error = finalError;
    return config;
}

+ (OGMASQUEIdentity *)enrollMASQUEWithSocksPort:(uint16_t)socksPort
                                  socketOpener:(int (^)(NSError **error))openSocket
                                         error:(NSError **)error {
    AWGConfig *account = [self registerWithPrivateKey:nil socksPort:socksPort socketOpener:openSocket error:error];
    if (!account) return nil;
    if ([account.warpDeviceID length] == 0 || [account.warpAccessToken length] == 0) {
        if (error) *error = AWGWarpError(-17, @"WARP registration returned no device credentials");
        return nil;
    }
    struct evp_pkey_st *key = OGCoreTLSIdentityGenerateKey();
    size_t privateLength = 0, publicLength = 0;
    uint8_t *privateBytes = key ? OGCoreTLSIdentityExportKey(key, &privateLength) : NULL;
    uint8_t *publicBytes = key ? OGCoreTLSIdentityExportPublicKey(key, &publicLength) : NULL;
    OGCoreTLSIdentityReleaseKey(key);
    if (!privateBytes || !publicBytes) {
        free(privateBytes);
        free(publicBytes);
        if (error) *error = AWGWarpError(-18, @"Unable to generate the MASQUE key");
        return nil;
    }
    NSData *privateKey = [NSData dataWithBytes:privateBytes length:privateLength];
    NSData *publicKey = [NSData dataWithBytes:publicBytes length:publicLength];
    memset(privateBytes, 0, privateLength);
    free(privateBytes);
    free(publicBytes);

    NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:
                          [AWGCrypto base64Encode:publicKey], @"key",
                          @"secp256r1", @"key_type",
                          @"masque", @"tunnel_type",
                          nil];
    NSError *jsonError = nil;
    NSData *payload = OGCoreJSONDataWithObject(body, &jsonError);
    if (!payload) {
        if (error) *error = jsonError;
        return nil;
    }
    DLog(@"[warp] enrolling a MASQUE key for device %@", account.warpDeviceID);
    NSData *response = [self performRequest:@"PATCH"
                                 pathSuffix:[@"/" stringByAppendingString:account.warpDeviceID]
                                       body:payload
                                accessToken:account.warpAccessToken
                                  socksPort:socksPort
                               socketOpener:openSocket
                                      error:error];
    if (!response) return nil;
    OGMASQUEIdentity *identity = [OGMASQUEIdentity identityWithEnrollmentData:response
                                                                     deviceID:account.warpDeviceID
                                                                  accessToken:account.warpAccessToken
                                                                   privateKey:privateKey
                                                                        error:error];
    if (identity) DLog(@"[warp] MASQUE identity ready, endpoint %@, HTTP/2 endpoint %@", identity.endpointV4, identity.endpointHTTP2V4);
    return identity;
}

+ (AWGConfig *)configFromRegistrationData:(NSData *)data
                               privateKey:(NSString *)privateKey
                                    error:(NSError **)error {
    NSError *jsonError = nil;
    id root = OGCoreJSONObjectWithData(data, &jsonError);
    if (![root isKindOfClass:[NSDictionary class]]) {
        if (error) *error = jsonError ? jsonError : AWGWarpError(-10, @"Malformed registration response");
        return nil;
    }

    NSDictionary *cfg = [(NSDictionary *)root objectForKey:@"config"];
    if (![cfg isKindOfClass:[NSDictionary class]]) {
        if (error) *error = AWGWarpError(-11, @"Response carries no config");
        return nil;
    }

    NSArray *peers = [cfg objectForKey:@"peers"];
    NSDictionary *peer = nil;
    if ([peers isKindOfClass:[NSArray class]] && [peers count] > 0) {
        id firstPeer = [peers objectAtIndex:0];
        if ([firstPeer isKindOfClass:[NSDictionary class]]) peer = firstPeer;
    }

    NSString *peerPub = [peer objectForKey:@"public_key"];
    if (![peerPub isKindOfClass:[NSString class]] || [AWGCrypto base64Decode:peerPub].length != 32) {
        if (error) *error = AWGWarpError(-12, @"Response carries no peer key");
        return nil;
    }

    AWGConfig *config = [AWGConfig configWithDefaults];
    config.label = @"Cloudflare WARP";
    NSString *deviceID = [(NSDictionary *)root objectForKey:@"id"];
    NSString *accessToken = [(NSDictionary *)root objectForKey:@"token"];
    if ([deviceID isKindOfClass:[NSString class]]) config.warpDeviceID = deviceID;
    if ([accessToken isKindOfClass:[NSString class]]) config.warpAccessToken = accessToken;
    NSData *privateBytes = [AWGCrypto base64Decode:privateKey];
    if (privateBytes.length != 32) {
        if (error) *error = AWGWarpError(-16, @"Invalid WARP private key");
        return nil;
    }
    config.privateKey = privateKey;
    config.publicKey = [AWGCrypto base64Encode:[AWGCrypto publicKeyFromPrivateKey:privateBytes]];
    config.peerPublicKey = peerPub;

    NSString *clientID = [cfg objectForKey:@"client_id"];
    if ([clientID isKindOfClass:[NSString class]]) config.warpClientID = clientID;

    NSDictionary *iface = [cfg objectForKey:@"interface"];
    NSDictionary *addrs = [iface isKindOfClass:[NSDictionary class]] ? [iface objectForKey:@"addresses"] : nil;
    if ([addrs isKindOfClass:[NSDictionary class]]) {
        NSString *v4Address = [addrs objectForKey:@"v4"];
        NSString *v6Address = [addrs objectForKey:@"v6"];
        if ([v4Address isKindOfClass:[NSString class]] && [v4Address length] > 0) {
            config.ipv4Address = [v4Address stringByAppendingString:@"/32"];
        }
        if ([v6Address isKindOfClass:[NSString class]] && [v6Address length] > 0) {
            config.ipv6Address = [v6Address stringByAppendingString:@"/128"];
        }
    }

    id interfaceValue = [cfg objectForKey:@"interface"];
    if (interfaceValue && ![interfaceValue isKindOfClass:[NSDictionary class]]) {
        if (error) *error = AWGWarpError(-15, @"Invalid WARP interface");
        return nil;
    }
    NSDictionary *endpoint = [peer objectForKey:@"endpoint"];
    NSString *v4Endpoint = [endpoint isKindOfClass:[NSDictionary class]] ? [endpoint objectForKey:@"v4"] : nil;
    NSString *host = nil;
    NSInteger registeredPort = 0;
    if ([v4Endpoint isKindOfClass:[NSString class]]) {
        NSRange colon = [v4Endpoint rangeOfString:@":" options:NSBackwardsSearch];
        if (colon.location != NSNotFound) {
            NSInteger value = [[v4Endpoint substringFromIndex:colon.location + 1] integerValue];
            if (value > 0 && value <= 65535) registeredPort = value;
        }
        host = colon.location != NSNotFound ? [v4Endpoint substringToIndex:colon.location] : v4Endpoint;
    }

    NSArray *returnedPorts = [endpoint isKindOfClass:[NSDictionary class]] ? [endpoint objectForKey:@"ports"] : nil;
    NSMutableArray *ports = [NSMutableArray array];
    if ([returnedPorts isKindOfClass:[NSArray class]]) {
        for (id candidate in returnedPorts) {
            if (![candidate isKindOfClass:[NSNumber class]]) continue;
            NSInteger number = [candidate integerValue];
            if (number > 0 && number <= 65535) [ports addObject:candidate];
        }
    }
    if ([host length] > 0 && [ports isKindOfClass:[NSArray class]] && [ports count] > 0) {
        config.preferredPorts = ports;
        NSNumber *port = [NSNumber numberWithInteger:registeredPort ?: 2408];
        if (![ports containsObject:port]) port = [NSNumber numberWithInt:2408];
        if (![ports containsObject:port]) port = [ports objectAtIndex:0];
        config.peerEndpoint = [NSString stringWithFormat:@"%@:%@", host, port];
    } else if ([host length] > 0) {
        uint16_t port = (uint16_t)(registeredPort ?: 2408);
        config.peerEndpoint = [NSString stringWithFormat:@"%@:%u", host, (unsigned)port];
    } else {
        config.peerEndpoint = [self randomWarpEndpoint];
    }

    uint8_t shared[32], zero[32] = {0};
    crypto_x25519(shared, privateBytes.bytes, [AWGCrypto base64Decode:peerPub].bytes);
    BOOL usablePeer = crypto_verify32(shared, zero) != 0;
    crypto_wipe(shared, sizeof(shared));
    if (!usablePeer) {
        if (error) *error = AWGWarpError(-12, @"Invalid WARP peer key");
        return nil;
    }
    struct in_addr address;
    NSString *ipv4 = [[config.ipv4Address componentsSeparatedByString:@"/"] objectAtIndex:0];
    if (![config hasReservedBytes] || !ipv4 || inet_pton(AF_INET, [ipv4 UTF8String], &address) != 1 || ![addrs isKindOfClass:[NSDictionary class]] || ![[addrs objectForKey:@"v4"] isKindOfClass:[NSString class]]) {
        if (error) *error = AWGWarpError(-15, @"Incomplete WARP registration response");
        return nil;
    }
    [self applyWarpObfuscationProfile:config];
    DLog(@"[AWG] WARP identity ready via %@", config.peerEndpoint);
    return config;
}

@end
