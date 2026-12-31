#ifndef ONEGRAM_ARMV6
#import "OGTorCircumvention.h"
#import "OGTorBridges.h"
#import "OGTorSettings.h"
#import "OGMeek.h"
#import "OGDnstt.h"
#import "OGCoreJSON.h"
#import "OGCoreSupport.h"
#import "OGCoreTLS.h"
#import "OGCoreTLSRoots.h"
#import "OGCoreHTTPSFetch.h"
#import "OGCoreSocket.h"
#import "OGCoreStream.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTOnegramCoreTLSRoots.h"
#import <Security/Security.h>
#include <arpa/inet.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>
#include <string.h>

static NSString * const OGMoatHost = @"bridges.torproject.org";
static NSString * const OGMoatReflector = @"1723079976.rsc.cdn77.org";
static NSString * const OGMoatFront = @"www.phpmyadmin.net";
static const NSTimeInterval OGBuiltinLifetime = 7 * 86400.0;
static const NSTimeInterval OGDistributedLifetime = 86400.0;
static const NSTimeInterval OGRouteLifetime = 14 * 86400.0;
static const NSUInteger OGRouteBridgeLimit = 6;
static const NSTimeInterval OGDirectBlockedLifetime = 12 * 3600.0;
static NSArray *OGDnsttRegionalResolvers(NSString *region)
{
    static const char *const table[][5] = {
        {"ru", "46.44.18.12", "80.87.144.111", "85.143.104.195", "91.108.41.76"},
        {"ir", "109.230.223.170", "185.164.72.97", "2.189.44.44", "5.145.112.39"},
        {"cn", "114.114.114.114", "223.5.5.5", "1.12.13.53", "114.114.115.115"},
        {"tr", "78.186.60.77", "194.27.192.5", "81.8.11.130", "46.221.14.44"},
        {"uz", "213.230.111.13", "91.90.216.190", "89.104.102.252", "87.237.236.154"},
        {"pk", "202.83.175.182", "103.86.135.166", "125.209.111.119", "202.142.189.98"},
        {"ae", "20.203.17.58", "94.200.240.129", "91.74.90.206", "5.32.90.30"},
        {"bd", "103.235.162.20", "103.112.207.159", "45.117.63.107", "103.173.106.176"},
        {"id", "103.172.172.51", "58.147.186.242", "103.177.176.139", "103.152.238.212"},
        {"co", "190.127.251.5", "201.184.187.98", "181.129.74.58", "200.122.212.148"},
        {"af", "180.94.94.195", "180.94.94.194", NULL, NULL},
        {"sy", "91.144.22.198", "82.137.245.41", NULL, NULL},
        {"kw", "62.150.77.106", "83.96.104.7", NULL, NULL},
        {"ug", "154.72.202.86", NULL, NULL, NULL}
    };
    NSMutableArray *resolvers = [NSMutableArray array];
    for (size_t i = 0; i < sizeof(table) / sizeof(table[0]); ++i) {
        if (![region isEqualToString:[NSString stringWithUTF8String:table[i][0]]]) continue;
        for (size_t k = 1; k < 5 && table[i][k]; ++k) [resolvers addObject:[NSString stringWithFormat:@"udp=%s:53", table[i][k]]];
    }
    return resolvers;
}

static NSString * const OGDnsttResolvers[] = {
    @"doh=https://dns.google/dns-query", @"doh=https://doh.dns.sb/dns-query", @"doh=https://doh.libredns.gr/dns-query",
    @"dot=dns.google:853", @"udp=8.8.8.8:53", @"udp=1.1.1.1:53", @"udp=77.88.8.8:53", @"udp=9.9.9.9:53"
};

typedef enum {
    OGMoatRouteTor,
    OGMoatRouteDirect,
    OGMoatRouteMeek
} OGMoatRoute;

static NSArray *OGEmbeddedLines(NSString *transport)
{
    if ([transport isEqualToString:@"obfs4"])
        return [NSArray arrayWithObjects:
            @"obfs4 51.222.13.177:80 5EDAC3B810E12B01F6FD8050D2FD3E277B289A08 cert=2uplIpLQ0q9+0qMFrK5pkaYRDOe460LL9WHBvatgkuRr/SL31wBOEupaMMJ6koRE6Ld0ew iat-mode=0",
            @"obfs4 45.145.95.6:27015 C5B7CD6946FF10C5B3E89691A7D3F2C122D2117C cert=TD7PbUO0/0k6xYHMPW3vJxICfkMZNdkRrb63Zhl5j9dW3iRGiCx0A7mPhe5T2EDzQ35+Zw iat-mode=0",
            @"obfs4 212.83.43.74:443 39562501228A4D5E27FCA4C0C81A01EE23AE3EE4 cert=PBwr+S8JTVZo6MPdHnkTwXJPILWADLqfMGoVvhZClMq/Urndyd42BwX9YFJHZnBB3H0XCw iat-mode=1",
            @"obfs4 146.57.248.225:22 10A6CD36A537FCE513A322361547444B393989F0 cert=K1gDtDAIcUfeLqbstggjIw2rtgIKqdIhUlHp82XRqNSq/mtAjp1BIC9vHKJ2FAEpGssTPw iat-mode=0",
            nil];
    if ([transport isEqualToString:@"meek_lite"])
        return [NSArray arrayWithObject:
            @"meek_lite 192.0.2.20:80 url=https://1603026938.rsc.cdn77.org front=www.phpmyadmin.net utls=HelloRandomizedALPN"];
    if ([transport isEqualToString:@"snowflake"])
        return [NSArray arrayWithObjects:
            @"snowflake 192.0.2.3:80 2B280B23E1107BB62ABFC40DDCC8824814F80A72 fingerprint=2B280B23E1107BB62ABFC40DDCC8824814F80A72 "
             "url=https://1098762253.rsc.cdn77.org/ fronts=app.datapacket.com,www.datapacket.com "
             "ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,"
             "stun:stun.telnyx.com:3478,stun:stun.hot-chilli.net:3478,stun:stun.fitauto.ru:3478,stun:stun.m-online.net:3478 "
             "utls-imitate=hellorandomizedalpn",
            @"snowflake 192.0.2.4:80 8838024498816A039FCBBAB14E6F40A0843051FA fingerprint=8838024498816A039FCBBAB14E6F40A0843051FA "
             "url=https://1098762253.rsc.cdn77.org/ fronts=app.datapacket.com,www.datapacket.com "
             "ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,"
             "stun:stun.telnyx.com:3478,stun:stun.hot-chilli.net:3478,stun:stun.fitauto.ru:3478,stun:stun.m-online.net:3478 "
             "utls-imitate=hellorandomizedalpn",
            nil];
    if ([transport isEqualToString:@"snowflake-alternate"])
        return [NSArray arrayWithObjects:
            @"snowflake 192.0.2.5:80 2B280B23E1107BB62ABFC40DDCC8824814F80A72 fingerprint=2B280B23E1107BB62ABFC40DDCC8824814F80A72 "
             "url=https://snowflake-broker.torproject.net/ ampcache=https://cdn.ampproject.org/ front=www.google.com "
             "ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,"
             "stun:stun.telnyx.com:3478,stun:stun.hot-chilli.net:3478,stun:stun.fitauto.ru:3478,stun:stun.m-online.net:3478 "
             "utls-imitate=hellorandomizedalpn",
            @"snowflake 192.0.2.6:80 8838024498816A039FCBBAB14E6F40A0843051FA fingerprint=8838024498816A039FCBBAB14E6F40A0843051FA "
             "sqsqueue=https://sqs.us-east-1.amazonaws.com/893902434899/snowflake-broker "
             "sqscreds=eyJhd3MtYWNjZXNzLWtleS1pZCI6IkFLSUE1QUlGNFdKSlhTN1lIRUczIiwiYXdzLXNlY3JldC1rZXkiOiI3U0RNc0pBNHM1RitXZWJ1L3pMOHZrMFFXV0lsa1c2Y1dOZlVsQ0tRIn0= "
             "ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,"
             "stun:stun.telnyx.com:3478,stun:stun.hot-chilli.net:3478,stun:stun.fitauto.ru:3478,stun:stun.m-online.net:3478 "
             "utls-imitate=hellorandomizedalpn",
            nil];
    if ([transport isEqualToString:@"dnstt"])
        return [NSArray arrayWithObjects:
            @"dnstt 192.0.2.4:1 A998F319ADB60EE344540EC4B21524CC484F96BE doh=https://dns.google/dns-query "
             "pubkey=241169008830694749fe96bb070c4855c5bb5b9c47b3833ed7d88521ba30a43f domain=t.ruhnama.net",
            @"dnstt 192.0.2.4:2 80EEFA4F4875ED2B7B5A86DF2D7588AD32E29F15 doh=https://dns.google/dns-query "
             "pubkey=a2fb71077eeaa54a02cda7a90be306af5d299ab21822a8b277d4eacbc9168631 domain=t2.bypasscensorship.org",
            nil];
    return [NSArray array];
}

static NSString *OGTransportName(NSString *type)
{
    if (![type isKindOfClass:[NSString class]]) return nil;
    if ([type isEqualToString:@"meek"] || [type isEqualToString:@"meek_lite"]) return @"meek_lite";
    if ([type isEqualToString:@"obfs4"] || [type isEqualToString:@"webtunnel"] || [type isEqualToString:@"snowflake"] ||
        [type isEqualToString:@"dnstt"]) return type;
    return nil;
}

static NSMutableDictionary *OGCircumventionQuery(void)
{
    return [NSMutableDictionary dictionaryWithObjectsAndKeys:
            (id)kSecClassGenericPassword, (id)kSecClass, @"Onegram.Tor", (id)kSecAttrService,
            @"circumvention", (id)kSecAttrAccount, nil];
}

static NSMutableDictionary *OGCircumventionLoad(void)
{
    NSMutableDictionary *query = OGCircumventionQuery();
    [query setObject:(id)kCFBooleanTrue forKey:(id)kSecReturnData];
    CFTypeRef value = NULL;
    NSMutableDictionary *state = [NSMutableDictionary dictionary];
    if (SecItemCopyMatching((CFDictionaryRef)query, &value) == errSecSuccess && value) {
        id object = OGCoreJSONObjectWithData((NSData *)value, NULL);
        if ([object isKindOfClass:[NSDictionary class]]) [state addEntriesFromDictionary:object];
        CFRelease(value);
    }
    return state;
}

static void OGCircumventionSave(NSDictionary *state)
{
    NSData *data = OGCoreJSONDataWithObject(state, NULL);
    if (!data) return;
    NSMutableDictionary *query = OGCircumventionQuery();
    NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:data, (id)kSecValueData,
        (id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, (id)kSecAttrAccessible, nil];
    OSStatus result = SecItemUpdate((CFDictionaryRef)query, (CFDictionaryRef)attributes);
    if (result == errSecItemNotFound) {
        [query addEntriesFromDictionary:attributes];
        result = SecItemAdd((CFDictionaryRef)query, NULL);
    }
    if (result != errSecSuccess) DLog(@"[tor] circumvention state not saved (%d)", (int)result);
}

static NSArray *OGStringArray(id object)
{
    if (![object isKindOfClass:[NSArray class]]) return [NSArray array];
    NSMutableArray *strings = [NSMutableArray array];
    for (id item in object)
        if ([item isKindOfClass:[NSString class]] && ![strings containsObject:item]) [strings addObject:item];
    return strings;
}

static OGCoreTLSTrust *OGMoatTrust(void)
{
    const char *roots[] = {MTOnegramCoreTLSRoots, OGCoreTLSRoots};
    return OGCoreTLSTrustCreate(roots, 2);
}

static int OGMoatReceive(void *context, const uint8_t *bytes, size_t length, int64_t expected)
{
    [(NSMutableData *)context appendBytes:bytes length:length];
    return 0;
}

static NSData *OGMoatFetch(NSString *path, NSData *body, uint16_t socksPort)
{
    const char *headers[] = {"Content-Type: application/vnd.api+json", "Accept: application/json", NULL};
    NSMutableData *response = [NSMutableData data];
    OGCoreFetchRequest request;
    memset(&request, 0, sizeof(request));
    request.host = [OGMoatHost UTF8String];
    request.port = 443;
    request.path = [path UTF8String];
    request.headers = headers;
    request.idleTimeoutSeconds = 20;
    request.maximumBodyLength = 1024 * 1024;
    request.receiveBody = OGMoatReceive;
    request.context = response;
    request.socksPort = socksPort;
    request.receivesEveryBody = 1;
    if (body) {
        request.method = "POST";
        request.body = body.bytes;
        request.bodyLength = body.length;
    }
    OGCoreFetchHead head;
    OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
    if (status != OGCoreFetchStatusOK) {
        DLog(@"[tor] moat request failed (%d)", (int)status);
        return nil;
    }
    return response;
}

@interface OGMoatTunnel : NSObject {
@public
    OGCoreTLSTrust *_trust;
    BOOL _finished;
}
@end

static int OGMoatTunnelFinished(void *context)
{
    @synchronized ((OGMoatTunnel *)context) { return ((OGMoatTunnel *)context)->_finished; }
}

@implementation OGMoatTunnel

- (void)dealloc
{
    OGCoreTLSTrustDestroy(_trust);
    [super dealloc];
}

- (void)relay:(NSNumber *)socketId
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    OGMeekTarget target = {[OGMoatReflector UTF8String], "/", [OGMoatFront UTF8String], 443, _trust, OGMoatTunnelFinished, self};
    OGMeekRelay(socketId.intValue, &target);
    close(socketId.intValue);
    [pool drain];
}

- (void)finish
{
    @synchronized (self) { _finished = YES; }
}

@end

static NSData *OGMoatBody(NSData *raw)
{
    const uint8_t *bytes = raw.bytes;
    NSUInteger length = raw.length;
    NSUInteger end = NSNotFound;
    for (NSUInteger i = 0; i + 4 <= length; ++i)
        if (!memcmp(bytes + i, "\r\n\r\n", 4)) {
            end = i;
            break;
        }
    if (end == NSNotFound || length < 12 || memcmp(bytes, "HTTP/1.", 7)) return nil;
    NSString *head = [[[NSString alloc] initWithBytes:bytes length:end encoding:NSISOLatin1StringEncoding] autorelease];
    NSData *body = [raw subdataWithRange:NSMakeRange(end + 4, length - end - 4)];
    if ([[head lowercaseString] rangeOfString:@"\r\ntransfer-encoding: chunked"].location == NSNotFound) return body;
    NSMutableData *decoded = [NSMutableData data];
    const char *cursor = body.bytes;
    const char *limit = cursor + body.length;
    while (cursor < limit) {
        char *after = NULL;
        unsigned long size = strtoul(cursor, &after, 16);
        const char *line = memchr(cursor, '\n', (size_t)(limit - cursor));
        if (!line || after == cursor) return nil;
        cursor = line + 1;
        if (!size) return decoded;
        if (limit - cursor < 2 || size > (unsigned long)(limit - cursor) - 2) return nil;
        [decoded appendBytes:cursor length:size];
        cursor += size + 2;
    }
    return nil;
}

static NSData *OGMoatFetchThroughMeek(NSString *path, NSData *body)
{
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) return nil;
    OGMoatTunnel *tunnel = [[[OGMoatTunnel alloc] init] autorelease];
    tunnel->_trust = OGMoatTrust();
    struct timeval timeout = {45, 0};
    if (!tunnel->_trust || OGCoreSocketPrepare(pair[0]) || OGCoreSocketPrepare(pair[1]) ||
        setsockopt(pair[0], SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) ||
        setsockopt(pair[0], SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout))) {
        close(pair[0]);
        close(pair[1]);
        return nil;
    }
    [NSThread detachNewThreadSelector:@selector(relay:) toTarget:tunnel withObject:[NSNumber numberWithInt:pair[1]]];
    static const char *const protocols[] = {"http/1.1"};
    OGCoreTLSOptions options = {0};
    OGCoreTLSReport report;
    options.serverName = [OGMoatHost UTF8String];
    options.names = protocols;
    options.nameCount = 1;
    options.trust = tunnel->_trust;
    options.timeoutSeconds = 45;
    OGCoreTLS *tls = OGCoreTLSConnect(pair[0], &options, &report);
    NSMutableData *raw = nil;
    if (tls && report.verified) {
        NSString *request = [NSString stringWithFormat:@"%@ %@ HTTP/1.1\r\nHost: %@\r\nContent-Type: application/vnd.api+json\r\n"
                             "Accept: application/json\r\nContent-Length: %lu\r\nConnection: close\r\n\r\n",
                             body ? @"POST" : @"GET", path, OGMoatHost, (unsigned long)body.length];
        NSMutableData *bytes = [NSMutableData dataWithData:[request dataUsingEncoding:NSASCIIStringEncoding]];
        if (body) [bytes appendData:body];
        if (OGCoreTLSWrite(tls, bytes.bytes, bytes.length)) {
            raw = [NSMutableData data];
            uint8_t buffer[16384];
            for (;;) {
                ssize_t n = OGCoreTLSRead(tls, buffer, sizeof(buffer));
                if (n == OGCoreStreamAgain) continue;
                if (n <= 0 || raw.length > 1024 * 1024) break;
                [raw appendBytes:buffer length:(NSUInteger)n];
            }
        }
    }
    OGCoreTLSClose(tls);
    [tunnel finish];
    shutdown(pair[0], SHUT_RDWR);
    close(pair[0]);
    return raw ? OGMoatBody(raw) : nil;
}

static id OGMoatCall(OGMoatRoute route, uint16_t socksPort, NSString *path, NSDictionary *payload)
{
    NSData *body = payload ? OGCoreJSONDataWithObject(payload, NULL) : nil;
    if (payload && !body) return nil;
    NSData *response = route == OGMoatRouteMeek ? OGMoatFetchThroughMeek(path, body) :
        OGMoatFetch(path, body, route == OGMoatRouteTor ? socksPort : 0);
    return response.length ? OGCoreJSONObjectWithData(response, NULL) : nil;
}

static BOOL OGMoatCollect(id response, NSMutableDictionary *builtin, NSMutableArray *distributed)
{
    if (![response isKindOfClass:[NSDictionary class]]) return NO;
    id settings = [response objectForKey:@"settings"];
    if (![settings isKindOfClass:[NSArray class]]) return NO;
    BOOL found = NO;
    for (id setting in settings) {
        if (![setting isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *bridges = [setting objectForKey:@"bridges"];
        if (![bridges isKindOfClass:[NSDictionary class]]) continue;
        NSString *transport = OGTransportName([bridges objectForKey:@"type"]);
        NSArray *lines = OGStringArray([bridges objectForKey:@"bridge_strings"]);
        if (!transport || !lines.count) continue;
        found = YES;
        if ([@"builtin" isEqual:[bridges objectForKey:@"source"]]) [builtin setObject:lines forKey:transport];
        else
            for (NSString *line in lines)
                if (![distributed containsObject:line]) [distributed addObject:line];
    }
    return found;
}

@implementation OGTorCircumvention

+ (NSString *)networkKeyMobile:(BOOL)mobile
{
    return OGCoreNetworkKey(mobile);
}

+ (NSArray *)builtinLinesForTransport:(NSString *)transport
{
    @synchronized (self) {
        NSArray *stored = OGStringArray([[OGCircumventionLoad() objectForKey:@"builtin"] objectForKey:transport]);
        return stored.count ? stored : OGEmbeddedLines(transport);
    }
}

+ (NSArray *)distributedLines
{
    @synchronized (self) {
        return OGStringArray([OGCircumventionLoad() objectForKey:@"distributed"]);
    }
}

+ (BOOL)refreshThroughSOCKSPort:(uint16_t)port force:(BOOL)force
{
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSDictionary *state;
    @synchronized (self) { state = OGCircumventionLoad(); }
    BOOL needsBuiltin = force || now - [[state objectForKey:@"builtinTime"] doubleValue] > OGBuiltinLifetime;
    BOOL needsSettings = force || now - [[state objectForKey:@"distributedTime"] doubleValue] > OGDistributedLifetime ||
        !OGStringArray([state objectForKey:@"distributed"]).count;
    if (!needsBuiltin && !needsSettings) return NO;
    NSMutableDictionary *builtin = [NSMutableDictionary dictionary];
    NSMutableArray *distributed = [NSMutableArray array];
    NSArray *transports = [NSArray arrayWithObjects:@"obfs4", @"webtunnel", @"snowflake", @"meek", nil];
    NSString *region = [[[NSLocale currentLocale] objectForKey:NSLocaleCountryCode] lowercaseString];
    BOOL reached = NO, received = NO;
    OGMoatRoute routes[] = {OGMoatRouteTor, OGMoatRouteDirect, OGMoatRouteMeek};
    for (size_t i = 0; i < sizeof(routes) / sizeof(routes[0]) && !reached; ++i) {
        OGMoatRoute route = routes[i];
        if (route == OGMoatRouteTor && !port) continue;
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        if (needsSettings) {
            id response = OGMoatCall(route, port, @"/moat/circumvention/settings",
                                     [NSDictionary dictionaryWithObject:transports forKey:@"transports"]);
            reached = response != nil;
            BOOL found = OGMoatCollect(response, builtin, distributed);
            if (reached && !found && region.length == 2) {
                response = OGMoatCall(route, port, @"/moat/circumvention/settings",
                    [NSDictionary dictionaryWithObjectsAndKeys:transports, @"transports", region, @"country", nil]);
                found = OGMoatCollect(response, builtin, distributed);
            }
            if (reached && !found)
                found = OGMoatCollect(OGMoatCall(route, port, @"/moat/circumvention/defaults",
                    [NSDictionary dictionaryWithObject:transports forKey:@"transports"]), builtin, distributed);
            received |= found;
        }
        if (needsBuiltin && (reached || !needsSettings)) {
            id response = OGMoatCall(route, port, @"/moat/circumvention/builtin", nil);
            if ([response isKindOfClass:[NSDictionary class]]) {
                reached = YES;
                for (NSString *type in response) {
                    NSString *transport = OGTransportName(type);
                    NSArray *lines = OGStringArray([response objectForKey:type]);
                    if (transport && lines.count) {
                        [builtin setObject:lines forKey:transport];
                        received = YES;
                    }
                }
            }
        }
        DLog(@"[tor] moat route %d %@", (int)route, reached ? @"answered" : @"unavailable");
        [pool drain];
    }
    if (!received) return NO;
    @synchronized (self) {
        NSMutableDictionary *current = OGCircumventionLoad();
        if (builtin.count) {
            NSMutableDictionary *merged = [NSMutableDictionary dictionaryWithDictionary:
                [[current objectForKey:@"builtin"] isKindOfClass:[NSDictionary class]] ? [current objectForKey:@"builtin"] : [NSDictionary dictionary]];
            [merged addEntriesFromDictionary:builtin];
            [current setObject:merged forKey:@"builtin"];
            [current setObject:[NSNumber numberWithDouble:now] forKey:@"builtinTime"];
        }
        if (distributed.count) {
            [current setObject:distributed forKey:@"distributed"];
            [current setObject:[NSNumber numberWithDouble:now] forKey:@"distributedTime"];
        }
        OGCircumventionSave(current);
    }
    DLog(@"[tor] moat refreshed: %lu distributed bridges", (unsigned long)distributed.count);
    return YES;
}

+ (NSArray *)rememberedLinesForNetwork:(NSString *)network direct:(BOOL *)direct
{
    *direct = NO;
    NSDictionary *route;
    @synchronized (self) {
        NSDictionary *routes = [OGCircumventionLoad() objectForKey:@"routes"];
        route = [routes objectForKey:network];
        if (!route && [network hasPrefix:@"mobile:"]) route = [routes objectForKey:@"mobile"];
    }
    if (![route isKindOfClass:[NSDictionary class]]) return nil;
    NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - [[route objectForKey:@"time"] doubleValue];
    if (age < 0 || age > OGRouteLifetime) return nil;
    NSArray *lines = OGStringArray([route objectForKey:@"lines"]);
    *direct = !lines.count;
    return lines;
}

+ (void)rememberLines:(NSArray *)lines network:(NSString *)network
{
    if (!network.length) return;
    @synchronized (self) {
        NSMutableDictionary *state = OGCircumventionLoad();
        NSMutableDictionary *routes = [NSMutableDictionary dictionaryWithDictionary:
            [[state objectForKey:@"routes"] isKindOfClass:[NSDictionary class]] ? [state objectForKey:@"routes"] : [NSDictionary dictionary]];
        [routes setObject:[NSDictionary dictionaryWithObjectsAndKeys:lines ?: [NSArray array], @"lines",
                           [NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]], @"time", nil] forKey:network];
        while (routes.count > 16) {
            NSString *oldest = nil;
            double oldestTime = 0;
            for (NSString *key in routes) {
                double time = [[[routes objectForKey:key] objectForKey:@"time"] doubleValue];
                if (!oldest || time < oldestTime) {
                    oldest = key;
                    oldestTime = time;
                }
            }
            [routes removeObjectForKey:oldest];
        }
        [state setObject:routes forKey:@"routes"];
        OGCircumventionSave(state);
    }
}

+ (void)forgetRouteForNetwork:(NSString *)network
{
    @synchronized (self) {
        NSMutableDictionary *state = OGCircumventionLoad();
        NSDictionary *stored = [state objectForKey:@"routes"];
        if (![stored isKindOfClass:[NSDictionary class]]) return;
        NSMutableDictionary *routes = [NSMutableDictionary dictionaryWithDictionary:stored];
        NSUInteger count = routes.count;
        [routes removeObjectForKey:network];
        if ([network hasPrefix:@"mobile:"]) [routes removeObjectForKey:@"mobile"];
        if (routes.count == count) return;
        [state setObject:routes forKey:@"routes"];
        OGCircumventionSave(state);
    }
}

+ (void)forgetRoutes
{
    @synchronized (self) {
        NSMutableDictionary *state = OGCircumventionLoad();
        if (![state objectForKey:@"routes"]) return;
        [state removeObjectForKey:@"routes"];
        OGCircumventionSave(state);
    }
}

@end

typedef enum {
    OGTorStepRemembered,
    OGTorStepDirect,
    OGTorStepAlternateFamily,
    OGTorStepBridges,
    OGTorStepRefreshed,
    OGTorStepSnowflake,
    OGTorStepSnowflakeAlternate,
    OGTorStepMeek,
    OGTorStepDnstt,
    OGTorStepFinished
} OGTorStep;

@implementation OGTorPlan {
    NSString *_network;
    BOOL _mobile;
    BOOL _dual;
    BOOL _conceal;
    BOOL _custom;
    OGTorStep _step;
    NSInteger _family;
    BOOL _directTried;
    OGTorBridges *_remembered;
    NSMutableSet *_tried;
    NSCondition *_condition;
    NSArray *_prepared;
    BOOL _preparing;
    BOOL _cancelled;
}

- (id)initWithNetwork:(NSString *)network mobile:(BOOL)mobile dual:(BOOL)dual
{
    self = [super init];
    if (self) {
        _network = [network copy];
        _mobile = mobile;
        _dual = dual;
        _conceal = [OGTorSettings concealsTor];
        _custom = [OGTorSettings bridgeMode] == OGTorBridgeModeCustom && [OGTorBridges loadBridges].count;
        _tried = [[NSMutableSet alloc] init];
        _condition = [[NSCondition alloc] init];
        if (dual) {
            NSDictionary *last = [[NSUserDefaults standardUserDefaults] dictionaryForKey:[self familyKey]];
            NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - [[last objectForKey:@"time"] doubleValue];
            NSInteger saved = [[last objectForKey:@"preference"] integerValue];
            if (age >= 0 && age < 86400 && (saved == 4 || saved == 6)) _family = saved;
        }
    }
    return self;
}

- (void)dealloc
{
    [_network release];
    [_tried release];
    [_condition release];
    [_prepared release];
    [super dealloc];
}

- (NSString *)directKey
{
    return [@"OGTor.direct." stringByAppendingString:_network ?: @""];
}

- (BOOL)directBlocked
{
    NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - [[NSUserDefaults standardUserDefaults] doubleForKey:[self directKey]];
    return age >= 0 && age < OGDirectBlockedLifetime;
}

- (void)directFailed
{
    [[NSUserDefaults standardUserDefaults] setDouble:[NSDate timeIntervalSinceReferenceDate] forKey:[self directKey]];
    DLog(@"[tor] direct connection is blocked here, going straight to bridges on this network for %.0f hours",
         OGDirectBlockedLifetime / 3600.0);
}

- (NSString *)familyKey
{
    return _mobile ? @"OGTor.mobile.family" : @"OGTor.wifi.family";
}

- (void)cancel
{
    [_condition lock];
    _cancelled = YES;
    [_condition broadcast];
    [_condition unlock];
}

- (NSArray *)candidateLines
{
    NSMutableArray *lines = [NSMutableArray array];
    OGTorBridges *custom = [OGTorBridges loadBridges];
    if (custom) [lines addObjectsFromArray:custom.sourceLines];
    [lines addObjectsFromArray:[OGTorCircumvention distributedLines]];
    [lines addObjectsFromArray:[OGTorCircumvention builtinLinesForTransport:@"obfs4"]];
    [lines addObjectsFromArray:[OGTorCircumvention builtinLinesForTransport:@"webtunnel"]];
    NSMutableArray *fresh = [NSMutableArray array];
    for (NSString *line in lines)
        if (![_tried containsObject:line] && ![fresh containsObject:line]) [fresh addObject:line];
    return fresh;
}

- (void)prepare:(NSArray *)lines
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSArray *ranked = [OGTorBridges rankedLines:lines timeout:8.0];
    [_condition lock];
    [_prepared release];
    _prepared = [ranked retain];
    _preparing = NO;
    [_condition broadcast];
    [_condition unlock];
    [pool drain];
}

- (void)prepareInBackground
{
    [_condition lock];
    BOOL start = !_preparing && !_prepared;
    if (start) _preparing = YES;
    [_condition unlock];
    if (start) [NSThread detachNewThreadSelector:@selector(prepare:) toTarget:self withObject:[self candidateLines]];
}

- (NSArray *)takePrepared
{
    [self prepareInBackground];
    [_condition lock];
    while (_preparing && !_cancelled) [_condition wait];
    NSArray *ranked = [[_prepared retain] autorelease];
    [_prepared release];
    _prepared = nil;
    [_condition unlock];
    return ranked ?: [NSArray array];
}

- (OGTorBridges *)bridgesFromLines:(NSArray *)lines
{
    NSMutableArray *chosen = [NSMutableArray array];
    for (NSString *line in lines) {
        if ([_tried containsObject:line]) continue;
        [chosen addObject:line];
        if (chosen.count == OGRouteBridgeLimit) break;
    }
    [_tried addObjectsFromArray:chosen];
    OGTorBridges *bridges = [OGTorBridges bridgesWithLines:chosen];
    return bridges.count ? bridges : nil;
}

- (NSArray *)dnsttLines
{
    NSMutableArray *variants = [NSMutableArray array];
    NSMutableArray *resolvers = [NSMutableArray array];
    char local[4][64];
    int localCount = OGDnsttSystemResolvers(local, 4);
    for (int i = 0; i < localCount; ++i) [resolvers addObject:[NSString stringWithFormat:@"udp=%s", local[i]]];
    [resolvers addObjectsFromArray:OGDnsttRegionalResolvers([[[NSLocale currentLocale] objectForKey:NSLocaleCountryCode] lowercaseString])];
    for (size_t i = 0; i < sizeof(OGDnsttResolvers) / sizeof(OGDnsttResolvers[0]); ++i)
        if (![resolvers containsObject:OGDnsttResolvers[i]]) [resolvers addObject:OGDnsttResolvers[i]];
    NSUInteger port = 100;
    for (NSString *line in [OGTorCircumvention builtinLinesForTransport:@"dnstt"]) {
        NSMutableArray *fields = [[[line componentsSeparatedByString:@" "] mutableCopy] autorelease];
        NSUInteger resolver = NSNotFound;
        for (NSUInteger i = 0; i < fields.count; ++i) {
            NSString *field = [fields objectAtIndex:i];
            if ([field hasPrefix:@"doh="] || [field hasPrefix:@"dot="] || [field hasPrefix:@"udp="]) resolver = i;
        }
        if (fields.count < 3 || resolver == NSNotFound) continue;
        NSString *endpoint = [fields objectAtIndex:1];
        NSRange colon = [endpoint rangeOfString:@":" options:NSBackwardsSearch];
        if (colon.location == NSNotFound) continue;
        NSString *original = [fields objectAtIndex:resolver];
        [variants addObject:line];
        for (NSString *candidate in resolvers) {
            if ([original isEqualToString:candidate]) continue;
            [fields replaceObjectAtIndex:1 withObject:[NSString stringWithFormat:@"%@:%lu", [endpoint substringToIndex:colon.location],
                                                       (unsigned long)port++]];
            [fields replaceObjectAtIndex:resolver withObject:candidate];
            [variants addObject:[fields componentsJoinedByString:@" "]];
        }
    }
    NSMutableArray *chosen = [NSMutableArray array];
    NSMutableSet *servers = [NSMutableSet set];
    for (NSString *line in [OGTorBridges rankedLines:variants timeout:20.0]) {
        NSArray *fields = [line componentsSeparatedByString:@" "];
        if (fields.count < 3 || [servers containsObject:[fields objectAtIndex:2]]) continue;
        [servers addObject:[fields objectAtIndex:2]];
        [chosen addObject:line];
    }
    return chosen;
}

- (OGTorBridges *)nextBridgesWithPreference:(NSInteger *)preference budget:(NSTimeInterval *)budget
{
    *preference = 0;
    _remembered = nil;
    if (_custom) {
        if (_step == OGTorStepFinished) return nil;
        _step = OGTorStepFinished;
        *budget = 60.0;
        return [OGTorBridges loadBridges];
    }
    while (_step < OGTorStepFinished) {
        OGTorStep step = _step++;
        [_condition lock];
        BOOL cancelled = _cancelled;
        [_condition unlock];
        if (cancelled) return nil;
        if (step == OGTorStepRemembered) {
            BOOL direct = NO;
            NSArray *lines = [OGTorCircumvention rememberedLinesForNetwork:_network direct:&direct];
            if (direct && !_conceal && ![self directBlocked]) {
                _directTried = YES;
                *preference = _dual ? _family : 0;
                *budget = 30.0;
                return [OGTorBridges bridgesWithLines:[NSArray array]];
            }
            OGTorBridges *bridges = lines.count ? [self bridgesFromLines:lines] : nil;
            if (bridges) {
                _remembered = bridges;
                *budget = 45.0;
                return bridges;
            }
        } else if (step == OGTorStepDirect) {
            if (_conceal) continue;
            [self prepareInBackground];
            if (_directTried || [self directBlocked]) continue;
            _directTried = YES;
            *preference = _dual ? _family : 0;
            *budget = 30.0;
            return [OGTorBridges bridgesWithLines:[NSArray array]];
        } else if (step == OGTorStepAlternateFamily) {
            if (_conceal || !_dual || [self directBlocked]) continue;
            *preference = _family == 6 ? 4 : 6;
            *budget = 25.0;
            return [OGTorBridges bridgesWithLines:[NSArray array]];
        } else if (step == OGTorStepBridges) {
            OGTorBridges *bridges = [self bridgesFromLines:[self takePrepared]];
            if (bridges) {
                *budget = 45.0;
                return bridges;
            }
        } else if (step == OGTorStepRefreshed) {
            if (![OGTorCircumvention refreshThroughSOCKSPort:0 force:YES]) continue;
            OGTorBridges *bridges = [self bridgesFromLines:[OGTorBridges rankedLines:[self candidateLines] timeout:8.0]];
            if (bridges) {
                *budget = 45.0;
                return bridges;
            }
        } else if (step == OGTorStepSnowflake) {
            OGTorBridges *bridges = [self bridgesFromLines:[OGTorCircumvention builtinLinesForTransport:@"snowflake"]];
            if (bridges) {
                *budget = 90.0;
                return bridges;
            }
        } else if (step == OGTorStepSnowflakeAlternate) {
            OGTorBridges *bridges = [self bridgesFromLines:[OGTorCircumvention builtinLinesForTransport:@"snowflake-alternate"]];
            if (bridges) {
                *budget = 90.0;
                return bridges;
            }
        } else if (step == OGTorStepDnstt) {
            OGTorBridges *bridges = [self bridgesFromLines:[self dnsttLines]];
            if (bridges) {
                *budget = 120.0;
                return bridges;
            }
        } else if (step == OGTorStepMeek) {
            OGTorBridges *bridges = [self bridgesFromLines:
                [OGTorBridges rankedLines:[OGTorCircumvention builtinLinesForTransport:@"meek_lite"] timeout:12.0]];
            if (bridges) {
                *budget = 75.0;
                return bridges;
            }
        }
    }
    return nil;
}

- (void)refresh:(NSNumber *)port
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [OGTorCircumvention refreshThroughSOCKSPort:(uint16_t)port.unsignedIntValue force:NO];
    [pool drain];
}

- (void)failedWithBridges:(OGTorBridges *)bridges
{
    if (!bridges || bridges != _remembered) return;
    _remembered = nil;
    DLog(@"[tor] the remembered route failed, forgetting it");
    [OGTorCircumvention forgetRouteForNetwork:_network];
}

- (void)connectedWithBridges:(OGTorBridges *)bridges fingerprints:(NSArray *)fingerprints
                  preference:(NSInteger)preference socksPort:(uint16_t)port
{
    if (!bridges.count) [[NSUserDefaults standardUserDefaults] removeObjectForKey:[self directKey]];
    if (!bridges.count && _dual && (preference == 4 || preference == 6)) {
        NSDictionary *last = [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInteger:preference], @"preference",
                              [NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]], @"time", nil];
        [[NSUserDefaults standardUserDefaults] setObject:last forKey:[self familyKey]];
    }
    if (!_custom) {
        NSMutableArray *used = [NSMutableArray array];
        for (NSString *fingerprint in fingerprints) {
            NSString *line = [bridges sourceLineForFingerprint:fingerprint];
            if (line && ![used containsObject:line]) [used addObject:line];
        }
        [OGTorCircumvention rememberLines:used.count ? used : bridges.sourceLines network:_network];
    }
    if (port) [NSThread detachNewThreadSelector:@selector(refresh:) toTarget:self withObject:[NSNumber numberWithUnsignedInt:port]];
}

@end
#endif
