#ifndef ONEGRAM_ARMV6
#import "OGTorBridges.h"
#import "OGObfs4.h"
#import "OGMeek.h"
#import "OGSnowflake.h"
#import "OGDnstt.h"
#import "OGCoreSupport.h"
#import "VLESSEncoding.h"
#import "OGCoreSocket.h"
#import "OGCoreStream.h"
#import "OGCoreSOCKS.h"
#import "OGCoreTLS.h"
#import "OGCoreTLSRoots.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTOnegramCoreTLSRoots.h"
#import <Security/Security.h>
#include <arpa/inet.h>
#include <sys/time.h>
#include <unistd.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <string.h>

static NSMutableDictionary *OGBridgeQuery(void)
{
    return [NSMutableDictionary dictionaryWithObjectsAndKeys:
            (id)kSecClassGenericPassword, (id)kSecClass, @"Onegram.Tor", (id)kSecAttrService,
            @"bridges", (id)kSecAttrAccount, nil];
}

static BOOL OGBridgeDecimalPort(NSString *text)
{
    NSInteger port = [text integerValue];
    return port > 0 && port <= 65535 && [text isEqualToString:[NSString stringWithFormat:@"%ld", (long)port]];
}

static NSString *OGBridgeEndpoint(NSString *host, unsigned port)
{
    if (!host.length || ![host UTF8String]) return nil;
    struct in_addr ipv4;
    struct in6_addr ipv6;
    char address[INET6_ADDRSTRLEN];
    if (inet_pton(AF_INET, [host UTF8String], &ipv4) == 1 && inet_ntop(AF_INET, &ipv4, address, sizeof(address)))
        return [NSString stringWithFormat:@"%s:%u", address, port];
    if (inet_pton(AF_INET6, [host UTF8String], &ipv6) == 1 && inet_ntop(AF_INET6, &ipv6, address, sizeof(address)))
        return [NSString stringWithFormat:@"[%s]:%u", address, port];
    return nil;
}

static NSString *OGBridgeNormalize(NSString *endpoint)
{
    NSRange colon = [endpoint rangeOfString:@":" options:NSBackwardsSearch];
    if (colon.location == NSNotFound) return nil;
    NSString *port = [endpoint substringFromIndex:NSMaxRange(colon)];
    if (!OGBridgeDecimalPort(port)) return nil;
    NSString *host = [endpoint substringToIndex:colon.location];
    if ([host hasPrefix:@"["] && [host hasSuffix:@"]"])
        host = [host substringWithRange:NSMakeRange(1, host.length - 2)];
    else if ([host rangeOfString:@":"].location != NSNotFound) return nil;
    return OGBridgeEndpoint(host, (unsigned)[port integerValue]);
}

static BOOL OGBridgeHostname(NSString *name)
{
    if (!name.length || name.length > 253) return NO;
    NSCharacterSet *other = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"] invertedSet];
    for (NSString *part in [name componentsSeparatedByString:@"."])
        if (!part.length || part.length > 63 || [part hasPrefix:@"-"] || [part hasSuffix:@"-"] ||
            [part rangeOfCharacterFromSet:other].location != NSNotFound) return NO;
    return YES;
}

static NSDictionary *OGBridgeWebTarget(NSArray *fields, NSUInteger index)
{
    NSString *url = nil;
    NSString *server = nil;
    BOOL version = NO;
    for (; index < fields.count; ++index) {
        NSString *field = [fields objectAtIndex:index];
        if ([field hasPrefix:@"url="] && !url) url = [field substringFromIndex:4];
        else if ([field hasPrefix:@"servername="] && !server) server = [field substringFromIndex:11];
        else if (!version && [field hasPrefix:@"ver="] && field.length > 4) version = YES;
        else return nil;
    }
    if (![url hasPrefix:@"https://"] || url.length > 4096) return nil;
    NSString *location = [url substringFromIndex:8];
    NSRange slash = [location rangeOfString:@"/"];
    if (slash.location == NSNotFound) return nil;
    NSString *path = [location substringFromIndex:slash.location];
    if ([path rangeOfString:@"#"].location != NSNotFound || [path rangeOfString:@"?"].location != NSNotFound) return nil;
    NSArray *parts = [[location substringToIndex:slash.location] componentsSeparatedByString:@":"];
    if (parts.count > 2) return nil;
    NSString *host = [parts objectAtIndex:0];
    NSString *port = parts.count == 2 ? [parts lastObject] : @"443";
    if (!OGBridgeHostname(host) || !OGBridgeHostname(server ?: host) || !OGBridgeDecimalPort(port)) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:host, @"host", port, @"port", path, @"path", server ?: host, @"server", nil];
}

static NSDictionary *OGBridgeObfsTarget(NSArray *fields, NSUInteger index, NSString *endpoint)
{
    NSData *cert = nil;
    NSNumber *iat = nil;
    for (; index < fields.count; ++index) {
        NSString *field = [fields objectAtIndex:index];
        if ([field hasPrefix:@"cert="] && !cert) {
            NSString *value = [field substringFromIndex:5];
            uint8_t decoded[52];
            size_t size = 0;
            if (!VLDecodeBase64Bytes(value.UTF8String, value.length, decoded, sizeof(decoded), &size) || size != sizeof(decoded)) return nil;
            cert = [NSData dataWithBytes:decoded length:size];
        } else if ([field hasPrefix:@"iat-mode="] && !iat) {
            if (field.length != 10) return nil;
            unichar digit = [field characterAtIndex:9];
            if (digit < '0' || digit > '2') return nil;
            iat = [NSNumber numberWithInt:digit - '0'];
        } else return nil;
    }
    if (!cert || !iat) return nil;
    NSRange colon = [endpoint rangeOfString:@":" options:NSBackwardsSearch];
    NSString *host = [endpoint substringToIndex:colon.location];
    if ([host hasPrefix:@"["]) host = [host substringWithRange:NSMakeRange(1, host.length - 2)];
    return [NSDictionary dictionaryWithObjectsAndKeys:host, @"host", [endpoint substringFromIndex:NSMaxRange(colon)], @"port",
            cert, @"cert", iat, @"iat", nil];
}

static NSDictionary *OGBridgeMeekTarget(NSArray *fields, NSUInteger index)
{
    NSString *url = nil;
    NSString *front = nil;
    for (; index < fields.count; ++index) {
        NSString *field = [fields objectAtIndex:index];
        if ([field hasPrefix:@"url="] && !url) url = [field substringFromIndex:4];
        else if ([field hasPrefix:@"front="] && !front) front = [field substringFromIndex:6];
        else if ([field hasPrefix:@"fronts="] && !front) front = [[[field substringFromIndex:7] componentsSeparatedByString:@","] objectAtIndex:0];
        else if (![field hasPrefix:@"utls="] && ![field hasPrefix:@"utls-imitate="]) return nil;
    }
    if (![url hasPrefix:@"https://"] || url.length > 4096) return nil;
    NSString *location = [url substringFromIndex:8];
    NSRange slash = [location rangeOfString:@"/"];
    NSString *host = slash.location == NSNotFound ? location : [location substringToIndex:slash.location];
    NSString *path = slash.location == NSNotFound ? @"/" : [location substringFromIndex:slash.location];
    if ([path rangeOfString:@"#"].location != NSNotFound || [path rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]].location != NSNotFound) return nil;
    if (!OGBridgeHostname(host) || !OGBridgeHostname(front ?: host)) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:@"meek", @"type", host, @"host", path, @"path", front ?: host, @"front", nil];
}

static NSString * const OGBridgeSnowflakeIce = @"stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,"
    "stun:stun.mixvoip.com:3478,stun:stun.telnyx.com:3478,stun:stun.hot-chilli.net:3478,stun:stun.fitauto.ru:3478,stun:stun.m-online.net:3478";

static NSDictionary *OGBridgeSnowflakeTarget(NSArray *fields, NSUInteger index, NSString *fingerprint)
{
    NSString *url = nil, *fronts = nil, *ice = nil, *peer = nil, *cache = nil, *queue = nil, *credentials = nil;
    for (; index < fields.count; ++index) {
        NSString *field = [fields objectAtIndex:index];
        if ([field hasPrefix:@"url="] && !url) url = [field substringFromIndex:4];
        else if ([field hasPrefix:@"ampcache="] && !cache) cache = [field substringFromIndex:9];
        else if ([field hasPrefix:@"sqsqueue="] && !queue) queue = [field substringFromIndex:9];
        else if ([field hasPrefix:@"sqscreds="] && !credentials) credentials = [field substringFromIndex:9];
        else if ([field hasPrefix:@"fronts="] && !fronts) fronts = [field substringFromIndex:7];
        else if ([field hasPrefix:@"front="] && !fronts) fronts = [field substringFromIndex:6];
        else if ([field hasPrefix:@"ice="] && !ice) ice = [field substringFromIndex:4];
        else if ([field hasPrefix:@"fingerprint="] && !peer) peer = [field substringFromIndex:12];
    }
    if (queue) {
        if (![queue hasPrefix:@"https://sqs."] || queue.length > 512 || !credentials.length || credentials.length > 1024) return nil;
    } else {
        for (NSString *address in [NSArray arrayWithObjects:url ?: @"", cache ?: @"https://localhost/", nil]) {
            if (![address hasPrefix:@"https://"] || address.length > 1024) return nil;
            NSString *location = [address substringFromIndex:8];
            NSRange slash = [location rangeOfString:@"/"];
            NSArray *authority = [(slash.location == NSNotFound ? location : [location substringToIndex:slash.location])
                                  componentsSeparatedByString:@":"];
            if (authority.count > 2 || !OGBridgeHostname([authority objectAtIndex:0]) ||
                (authority.count == 2 && !OGBridgeDecimalPort([authority lastObject]))) return nil;
        }
    }
    for (NSString *front in [fronts componentsSeparatedByString:@","])
        if (!OGBridgeHostname(front)) return nil;
    if (!ice.length) ice = OGBridgeSnowflakeIce;
    if (peer.length != 40 || ![[peer uppercaseString] isEqualToString:fingerprint]) peer = fingerprint;
    return [NSDictionary dictionaryWithObjectsAndKeys:@"snowflake", @"type", url ?: @"", @"url", fronts ?: @"", @"fronts", ice, @"ice",
            [peer uppercaseString], @"fingerprint", cache ?: @"", @"ampCache", queue ?: @"", @"sqsQueue",
            credentials ?: @"", @"sqsCredentials", nil];
}

static NSDictionary *OGBridgeDnsttTarget(NSArray *fields, NSUInteger index)
{
    NSString *resolver = nil, *domain = nil;
    NSData *key = nil;
    OGDnsttResolverKind kind = OGDnsttResolverUDP;
    NSCharacterSet *nonHex = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    for (; index < fields.count; ++index) {
        NSString *field = [fields objectAtIndex:index];
        NSRange equals = [field rangeOfString:@"="];
        if (equals.location == NSNotFound) return nil;
        NSString *name = [field substringToIndex:equals.location];
        NSString *value = [field substringFromIndex:NSMaxRange(equals)];
        if (([name isEqualToString:@"doh"] || [name isEqualToString:@"dot"] || [name isEqualToString:@"udp"]) && !resolver) {
            resolver = value;
            kind = [name isEqualToString:@"doh"] ? OGDnsttResolverHTTPS : [name isEqualToString:@"dot"] ? OGDnsttResolverTLS : OGDnsttResolverUDP;
        } else if ([name isEqualToString:@"pubkey"] && !key) {
            if (value.length != 64 || [value rangeOfCharacterFromSet:nonHex].location != NSNotFound) return nil;
            NSMutableData *bytes = [NSMutableData dataWithLength:32];
            for (NSUInteger i = 0; i < 32; ++i) {
                unsigned byte = 0;
                sscanf([[value substringWithRange:NSMakeRange(i * 2, 2)] UTF8String], "%2x", &byte);
                ((uint8_t *)bytes.mutableBytes)[i] = (uint8_t)byte;
            }
            key = bytes;
        } else if ([name isEqualToString:@"domain"] && !domain) {
            domain = value;
        } else return nil;
    }
    if (!resolver.length || resolver.length > 1024 || !key || !OGBridgeHostname(domain)) return nil;
    if (kind == OGDnsttResolverHTTPS && ![resolver hasPrefix:@"https://"]) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:@"dnstt", @"type", resolver, @"resolver", [NSNumber numberWithInt:kind], @"kind",
            key, @"key", domain, @"domain", nil];
}

static BOOL OGBridgeNeedsTrust(NSDictionary *target)
{
    NSString *type = [target objectForKey:@"type"];
    if ([type isEqualToString:@"dnstt"]) return [[target objectForKey:@"kind"] intValue] != OGDnsttResolverUDP;
    return [type isEqualToString:@"meek"] || [type isEqualToString:@"snowflake"] || [target objectForKey:@"server"] != nil;
}

static BOOL OGBridgeRelayTarget(int local, NSDictionary *target, const OGCoreTLSTrust *trust, int (*cancelled)(void *), void *context)
{
    NSString *type = [target objectForKey:@"type"];
    if ([type isEqualToString:@"meek"]) {
        OGMeekTarget meek = {[[target objectForKey:@"host"] UTF8String], [[target objectForKey:@"path"] UTF8String],
                             [[target objectForKey:@"front"] UTF8String], 443, trust, cancelled, context};
        return local >= 0 ? OGMeekRelay(local, &meek) != 0 : OGMeekProbe(&meek) != 0;
    }
    if ([type isEqualToString:@"snowflake"]) {
        OGSnowflakeTarget snowflake = {[[target objectForKey:@"url"] UTF8String], [[target objectForKey:@"fronts"] UTF8String],
                                       [[target objectForKey:@"ice"] UTF8String], [[target objectForKey:@"fingerprint"] UTF8String],
                                       [[target objectForKey:@"ampCache"] UTF8String], [[target objectForKey:@"sqsQueue"] UTF8String],
                                       [[target objectForKey:@"sqsCredentials"] UTF8String], trust, cancelled, context};
        return local >= 0 ? OGSnowflakeRelay(local, &snowflake) != 0 : OGSnowflakeProbe(&snowflake) != 0;
    }
    OGDnsttTarget dnstt = {[[target objectForKey:@"domain"] UTF8String], [[target objectForKey:@"key"] bytes],
                           (OGDnsttResolverKind)[[target objectForKey:@"kind"] intValue], [[target objectForKey:@"resolver"] UTF8String],
                           trust, cancelled, context};
    return local >= 0 ? OGDnsttRelay(local, &dnstt) != 0 : OGDnsttProbe(&dnstt) != 0;
}

@interface OGTorBridges ()
- (BOOL)parse:(NSString *)text invalidLine:(NSUInteger *)line;
@end

@interface OGBridgeProbe : NSObject {
@public
    NSString *_line;
    NSDictionary *_target;
    NSString *_host;
    uint16_t _port;
    NSTimeInterval _deadline;
    NSTimeInterval _elapsed;
    BOOL _passed;
    const OGCoreTLSTrust *_trust;
    NSCondition *_condition;
    NSUInteger *_pending;
}
@end

static BOOL OGBridgeSend(int fd, const uint8_t *bytes, size_t count)
{
    while (count) {
        ssize_t n = OGCoreSocketSend(fd, bytes, count);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return NO;
        count -= n;
        bytes += n;
    }
    return YES;
}

static BOOL OGBridgeValidUpgrade(const uint8_t *bytes, size_t length)
{
    NSString *text = [[[NSString alloc] initWithBytes:bytes length:length encoding:NSISOLatin1StringEncoding] autorelease];
    NSArray *lines = [text componentsSeparatedByString:@"\r\n"];
    if (!lines.count || ![[lines objectAtIndex:0] hasPrefix:@"HTTP/1.1 101 "]) return NO;
    BOOL upgraded = NO, websocket = NO;
    for (NSString *header in lines) {
        NSRange colon = [header rangeOfString:@":"];
        if (colon.location == NSNotFound) continue;
        NSString *key = [[header substringToIndex:colon.location] lowercaseString];
        NSString *value = [[header substringFromIndex:NSMaxRange(colon)] lowercaseString];
        for (NSString *token in [value componentsSeparatedByString:@","]) {
            NSString *word = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([key isEqualToString:@"connection"] && [word isEqualToString:@"upgrade"]) upgraded = YES;
            if ([key isEqualToString:@"upgrade"] && [word isEqualToString:@"websocket"]) websocket = YES;
        }
    }
    return upgraded && websocket;
}

static OGCoreTLS *OGBridgeWebConnect(int remote, NSDictionary *target, const OGCoreTLSTrust *trust,
                                     int (*cancelled)(void *), void *context)
{
    static const char *const protocols[] = {"http/1.1"};
    OGCoreTLSOptions options = {0};
    OGCoreTLSReport report;
    options.serverName = [[target objectForKey:@"server"] UTF8String];
    options.trust = trust;
    options.names = protocols;
    options.nameCount = 1;
    options.timeoutSeconds = 15;
    options.cancelled = cancelled;
    options.cancelContext = context;
    OGCoreTLS *tls = OGCoreTLSConnect(remote, &options, &report);
    if (tls && report.verified) return tls;
    OGCoreTLSClose(tls);
    return NULL;
}

static BOOL OGBridgeWebHandshake(OGCoreTLS *tls, NSDictionary *target, uint8_t *response, size_t capacity,
                                 size_t *headerEnd, size_t *used)
{
    NSString *request = [NSString stringWithFormat:@"GET %@ HTTP/1.1\r\nHost: %@\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n",
                         [target objectForKey:@"path"], [target objectForKey:@"server"]];
    NSData *bytes = [request dataUsingEncoding:NSASCIIStringEncoding];
    if (!bytes.length || !OGCoreTLSWrite(tls, bytes.bytes, bytes.length)) return NO;
    *used = 0;
    NSTimeInterval deadline = [NSDate timeIntervalSinceReferenceDate] + 15.0;
    while (*used < capacity && [NSDate timeIntervalSinceReferenceDate] < deadline) {
        ssize_t n = OGCoreTLSRead(tls, response + *used, capacity - *used);
        if (n == OGCoreStreamAgain) continue;
        if (n <= 0) return NO;
        size_t start = *used > 3 ? *used - 3 : 0;
        *used += n;
        for (size_t i = start; i + 4 <= *used; ++i) {
            if (memcmp(response + i, "\r\n\r\n", 4)) continue;
            *headerEnd = i + 4;
            return OGBridgeValidUpgrade(response, i);
        }
    }
    return NO;
}

static BOOL OGBridgeUpgrade(int client, OGCoreTLS *tls, NSDictionary *target)
{
    uint8_t response[16384];
    size_t headerEnd = 0, used = 0;
    if (!OGBridgeWebHandshake(tls, target, response, sizeof(response), &headerEnd, &used)) return NO;
    if (!OGCoreSendSOCKSReply(client, 0, 0)) return NO;
    return OGBridgeSend(client, response + headerEnd, used - headerEnd);
}

static void OGBridgePump(int client, int remote, OGCoreTLS *tls)
{
    uint8_t buffer[16384];
    struct pollfd pair[2] = {{client, POLLIN, 0}, {remote, POLLIN, 0}};
    for (;;) {
        BOOL pending = OGCoreTLSPending(tls);
        int result = poll(pair, 2, pending ? 0 : -1);
        if (result < 0 && errno == EINTR) continue;
        if (result < 0) break;
        if (pair[0].revents & POLLIN) {
            ssize_t n = recv(client, buffer, sizeof(buffer), 0);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0 || !OGCoreTLSWrite(tls, buffer, (size_t)n)) break;
        }
        if (pending || (pair[1].revents & POLLIN)) {
            ssize_t n = OGCoreTLSRead(tls, buffer, sizeof(buffer));
            if (n == OGCoreStreamAgain) continue;
            if (n <= 0 || !OGBridgeSend(client, buffer, (size_t)n)) break;
        }
        if ((pair[0].revents | pair[1].revents) & (POLLERR | POLLNVAL)) break;
        if ((pair[0].revents & POLLHUP) && !(pair[0].revents & POLLIN)) break;
        if ((pair[1].revents & POLLHUP) && !(pair[1].revents & POLLIN) && !OGCoreTLSPending(tls)) break;
    }
}

static OGCoreTLSTrust *OGBridgeCreateTrust(void)
{
    const char *roots[] = {MTOnegramCoreTLSRoots, OGCoreTLSRoots};
    return OGCoreTLSTrustCreate(roots, 2);
}

static int OGBridgeProbeExpired(void *context)
{
    return [NSDate timeIntervalSinceReferenceDate] >= ((OGBridgeProbe *)context)->_deadline;
}

@implementation OGBridgeProbe

- (void)dealloc
{
    [_line release];
    [_target release];
    [_host release];
    [super dealloc];
}

- (void)run:(id)unused
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSTimeInterval started = [NSDate timeIntervalSinceReferenceDate];
    if ([_target objectForKey:@"type"]) {
        _passed = OGBridgeRelayTarget(-1, _target, _trust, OGBridgeProbeExpired, self);
    } else {
        NSString *host = [_target objectForKey:@"host"] ?: _host;
        uint16_t port = _target ? (uint16_t)[[_target objectForKey:@"port"] integerValue] : _port;
        int remote = OGCoreSocketConnectCancellable([host UTF8String], port, MAX(1.0, _deadline - started), NULL, NULL,
                                                    OGBridgeProbeExpired, self);
        if (remote >= 0) {
            NSTimeInterval left = MAX(1.0, _deadline - [NSDate timeIntervalSinceReferenceDate]);
            struct timeval timeout = {(time_t)left, 0};
            BOOL configured = setsockopt(remote, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) == 0 &&
                setsockopt(remote, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout)) == 0;
            NSData *certificate = [_target objectForKey:@"cert"];
            if (!configured) {
                _passed = NO;
            } else if (certificate) {
                _passed = OGObfs4Probe(remote, certificate.bytes) != 0;
            } else if (_target) {
                OGCoreTLS *tls = OGBridgeWebConnect(remote, _target, _trust, OGBridgeProbeExpired, self);
                uint8_t response[4096];
                size_t headerEnd = 0, used = 0;
                _passed = tls && OGBridgeWebHandshake(tls, _target, response, sizeof(response), &headerEnd, &used);
                OGCoreTLSClose(tls);
            } else {
                _passed = YES;
            }
            close(remote);
        }
    }
    _elapsed = [NSDate timeIntervalSinceReferenceDate] - started;
    [_condition lock];
    --*_pending;
    [_condition signal];
    [_condition unlock];
    [pool drain];
}

- (NSComparisonResult)compareSpeed:(OGBridgeProbe *)other
{
    if (_elapsed < other->_elapsed) return NSOrderedAscending;
    return _elapsed > other->_elapsed ? NSOrderedDescending : NSOrderedSame;
}

@end

@implementation OGTorBridges {
    NSMutableArray *_lines;
    NSMutableArray *_sources;
    NSMutableDictionary *_fingerprints;
    NSMutableDictionary *_targets;
    BOOL _hasObfs;
    BOOL _hasWeb;
    BOOL _hasMeek;
    BOOL _hasSnow;
    BOOL _hasNativeSnow;
    BOOL _hasDnstt;
    BOOL _hasPlain;
    NSUInteger _snowPort;
    NSMutableSet *_clients;
    OGCoreTLSTrust *_trust;
    int _listener;
    BOOL _stopped;
}

- (id)init
{
    self = [super init];
    if (self) {
        _listener = -1;
        _lines = [[NSMutableArray alloc] init];
        _sources = [[NSMutableArray alloc] init];
        _fingerprints = [[NSMutableDictionary alloc] init];
        _targets = [[NSMutableDictionary alloc] init];
        _clients = [[NSMutableSet alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_lines release];
    [_sources release];
    [_fingerprints release];
    [_targets release];
    [_clients release];
    if (_listener >= 0) close(_listener);
    OGCoreTLSTrustDestroy(_trust);
    [super dealloc];
}

+ (NSString *)storedText
{
    NSMutableDictionary *query = OGBridgeQuery();
    [query setObject:(id)kCFBooleanTrue forKey:(id)kSecReturnData];
    CFTypeRef value = NULL;
    OSStatus result = SecItemCopyMatching((CFDictionaryRef)query, &value);
    if (result == errSecItemNotFound) return @"";
    if (result != errSecSuccess || !value) return nil;
    NSString *text = [[[NSString alloc] initWithData:(NSData *)value encoding:NSUTF8StringEncoding] autorelease];
    CFRelease(value);
    return text;
}

+ (BOOL)saveText:(NSString *)text invalidLine:(NSUInteger *)line
{
    if (line) *line = 0;
    OGTorBridges *set = [[[self alloc] init] autorelease];
    if (![set parse:text invalidLine:line]) return NO;
    NSMutableDictionary *query = OGBridgeQuery();
    if (!set->_lines.count) {
        OSStatus result = SecItemDelete((CFDictionaryRef)query);
        return result == errSecSuccess || result == errSecItemNotFound;
    }
    NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:
        [text dataUsingEncoding:NSUTF8StringEncoding], (id)kSecValueData,
        (id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, (id)kSecAttrAccessible, nil];
    OSStatus result = SecItemUpdate((CFDictionaryRef)query, (CFDictionaryRef)attributes);
    if (result == errSecItemNotFound) {
        [query addEntriesFromDictionary:attributes];
        result = SecItemAdd((CFDictionaryRef)query, NULL);
    }
    return result == errSecSuccess;
}

+ (instancetype)loadBridges
{
    OGTorBridges *set = [[[self alloc] init] autorelease];
    return [set parse:[self storedText] invalidLine:NULL] ? set : nil;
}

+ (instancetype)bridgesWithLines:(NSArray *)lines
{
    OGTorBridges *set = [[[self alloc] init] autorelease];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSString *line in lines) {
        OGTorBridges *single = [[[self alloc] init] autorelease];
        if (![single parse:line invalidLine:NULL] || single->_lines.count != 1 || (single->_hasSnow && !single->_hasNativeSnow)) continue;
        NSString *endpoint = [[[single->_lines objectAtIndex:0] componentsSeparatedByString:@" "] objectAtIndex:single->_hasPlain ? 0 : 1];
        if ([seen containsObject:endpoint]) continue;
        [seen addObject:endpoint];
        [set->_lines addObjectsFromArray:single->_lines];
        [set->_sources addObjectsFromArray:single->_sources];
        [set->_fingerprints addEntriesFromDictionary:single->_fingerprints];
        [set->_targets addEntriesFromDictionary:single->_targets];
        set->_hasObfs |= single->_hasObfs;
        set->_hasWeb |= single->_hasWeb;
        set->_hasMeek |= single->_hasMeek;
        set->_hasSnow |= single->_hasSnow;
        set->_hasNativeSnow |= single->_hasNativeSnow;
        set->_hasDnstt |= single->_hasDnstt;
        set->_hasPlain |= single->_hasPlain;
    }
    return set;
}

+ (NSArray *)rankedLines:(NSArray *)lines timeout:(NSTimeInterval)timeout
{
    NSMutableArray *probes = [NSMutableArray array];
    NSCondition *condition = [[[NSCondition alloc] init] autorelease];
    NSTimeInterval deadline = [NSDate timeIntervalSinceReferenceDate] + timeout;
    OGCoreTLSTrust *trust = NULL;
    NSMutableSet *seen = [NSMutableSet set];
    for (NSString *line in lines) {
        OGTorBridges *single = [OGTorBridges bridgesWithLines:[NSArray arrayWithObject:line]];
        if (single->_lines.count != 1) continue;
        NSString *source = [single->_sources objectAtIndex:0];
        if ([seen containsObject:source]) continue;
        [seen addObject:source];
        OGBridgeProbe *probe = [[[OGBridgeProbe alloc] init] autorelease];
        probe->_line = [source retain];
        probe->_target = [[[single->_targets allValues] lastObject] retain];
        if (!probe->_target) {
            NSString *endpoint = [[[single->_lines objectAtIndex:0] componentsSeparatedByString:@" "] objectAtIndex:0];
            NSRange colon = [endpoint rangeOfString:@":" options:NSBackwardsSearch];
            NSString *host = [endpoint substringToIndex:colon.location];
            if ([host hasPrefix:@"["]) host = [host substringWithRange:NSMakeRange(1, host.length - 2)];
            probe->_host = [host retain];
            probe->_port = (uint16_t)[[endpoint substringFromIndex:NSMaxRange(colon)] integerValue];
        }
        if (OGBridgeNeedsTrust(probe->_target) && !trust) {
            trust = OGBridgeCreateTrust();
            if (!trust) continue;
        }
        probe->_deadline = deadline;
        probe->_condition = condition;
        [probes addObject:probe];
    }
    NSUInteger pending = probes.count;
    for (OGBridgeProbe *probe in probes) {
        probe->_trust = trust;
        probe->_pending = &pending;
        [NSThread detachNewThreadSelector:@selector(run:) toTarget:probe withObject:nil];
    }
    [condition lock];
    while (pending) [condition wait];
    [condition unlock];
    OGCoreTLSTrustDestroy(trust);
    NSMutableArray *passed = [NSMutableArray array];
    for (OGBridgeProbe *probe in probes)
        if (probe->_passed) [passed addObject:probe];
    [passed sortUsingSelector:@selector(compareSpeed:)];
    NSMutableArray *ranked = [NSMutableArray arrayWithCapacity:passed.count];
    NSTimeInterval slowest = passed.count ? MAX(1.5, 3.0 * ((OGBridgeProbe *)[passed objectAtIndex:0])->_elapsed) : 0;
    for (OGBridgeProbe *probe in passed) {
        if (probe->_elapsed > slowest) {
            DLog(@"[tor] bridge probe passed in %.0f ms, held back as too slow", probe->_elapsed * 1000.0);
            continue;
        }
        DLog(@"[tor] bridge probe passed in %.0f ms", probe->_elapsed * 1000.0);
        [ranked addObject:probe->_line];
    }
    DLog(@"[tor] bridge probes: %lu of %lu reachable", (unsigned long)ranked.count, (unsigned long)probes.count);
    return ranked;
}

- (NSUInteger)count
{
    return _lines.count;
}

- (NSArray *)sourceLines
{
    return [[_sources copy] autorelease];
}

- (NSString *)sourceLineForFingerprint:(NSString *)fingerprint
{
    return [_fingerprints objectForKey:[fingerprint uppercaseString]];
}

- (NSArray *)transports
{
    NSMutableArray *names = [NSMutableArray array];
    if (_hasObfs) [names addObject:@"obfs4"];
    if (_hasWeb) [names addObject:@"WebTunnel"];
    if (_hasMeek) [names addObject:@"meek"];
    if (_hasSnow) [names addObject:@"Snowflake"];
    if (_hasDnstt) [names addObject:@"DNSTT"];
    if (_hasPlain) [names addObject:@"Tor"];
    return names;
}

- (BOOL)parse:(NSString *)text invalidLine:(NSUInteger *)line
{
    if (!text || text.length > 65536) return NO;
    NSCharacterSet *spaces = [NSCharacterSet whitespaceCharacterSet];
    NSCharacterSet *nonHex = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    NSMutableSet *seen = [NSMutableSet set];
    NSUInteger number = 0, external = 0;
    NSString *normalized = [text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    for (NSString *row in [normalized componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        ++number;
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *part in [row componentsSeparatedByCharactersInSet:spaces])
            if (part.length) [parts addObject:part];
        if (!row.length) continue;
        if (line) *line = number;
        for (NSUInteger i = 0; i < row.length; ++i) {
            unichar c = [row characterAtIndex:i];
            if ((c < 32 && c != 9) || c > 126) return NO;
        }
        if (!parts.count) continue;
        if ([[[parts objectAtIndex:0] lowercaseString] isEqualToString:@"bridge"]) [parts removeObjectAtIndex:0];
        if (!parts.count) return NO;
        NSString *method = [parts objectAtIndex:0];
        if ([method isEqualToString:@"ClientTransportPlugin"]) {
            if (_snowPort || parts.count != 4 || ![[parts objectAtIndex:1] isEqualToString:@"snowflake"] ||
                ![[parts objectAtIndex:2] isEqualToString:@"socks5"]) return NO;
            NSString *local = OGBridgeNormalize([parts lastObject]);
            if (![local hasPrefix:@"127.0.0.1:"]) return NO;
            _snowPort = [[local substringFromIndex:10] integerValue];
            continue;
        }
        if ([method isEqualToString:@"meek"]) {
            method = @"meek_lite";
            [parts replaceObjectAtIndex:0 withObject:method];
        }
        BOOL web = [method isEqualToString:@"webtunnel"];
        BOOL obfs = [method isEqualToString:@"obfs4"];
        BOOL meek = [method isEqualToString:@"meek_lite"];
        BOOL snow = [method isEqualToString:@"snowflake"];
        BOOL dnstt = [method isEqualToString:@"dnstt"];
        NSUInteger index = (web || obfs || meek || snow || dnstt) ? 1 : 0;
        if (index >= parts.count) return NO;
        NSString *endpoint = OGBridgeNormalize([parts objectAtIndex:index++]);
        if (!endpoint || [seen containsObject:endpoint]) return NO;
        [seen addObject:endpoint];
        NSString *fingerprint = @"";
        if (index < parts.count) {
            NSString *hex = [parts objectAtIndex:index];
            if (hex.length == 40 && [hex rangeOfCharacterFromSet:nonHex].location == NSNotFound) {
                fingerprint = [@" " stringByAppendingString:[hex uppercaseString]];
                ++index;
            }
        }
        NSString *source = [parts componentsJoinedByString:@" "];
        if (fingerprint.length) [_fingerprints setObject:source forKey:[fingerprint substringFromIndex:1]];
        if (snow) {
            if (!fingerprint.length) return NO;
            for (NSUInteger i = index; i < parts.count; ++i) {
                NSString *arg = [parts objectAtIndex:i];
                NSRange equals = [arg rangeOfString:@"="];
                if (!equals.location || equals.location == NSNotFound || NSMaxRange(equals) == arg.length ||
                    [arg rangeOfString:@"\""].location != NSNotFound || [arg rangeOfString:@"\\"].location != NSNotFound) return NO;
            }
            if (source.length > 1500) return NO;
            NSDictionary *target = OGBridgeSnowflakeTarget(parts, index, [fingerprint substringFromIndex:1]);
            if (target) [_targets setObject:target forKey:endpoint];
            else if (!external) external = number;
            [_lines addObject:[NSString stringWithFormat:@"snowflake %@%@", endpoint, fingerprint]];
            [_sources addObject:source];
            _hasSnow = YES;
            continue;
        }
        if (web || obfs || meek || dnstt) {
            NSDictionary *target = web ? OGBridgeWebTarget(parts, index) : meek ? OGBridgeMeekTarget(parts, index) :
                dnstt ? OGBridgeDnsttTarget(parts, index) : OGBridgeObfsTarget(parts, index, endpoint);
            if (!target) return NO;
            _hasObfs |= obfs;
            _hasWeb |= web;
            _hasMeek |= meek;
            _hasDnstt |= dnstt;
            [_targets setObject:target forKey:endpoint];
        } else if (index != parts.count) {
            return NO;
        } else {
            _hasPlain = YES;
        }
        [_lines addObject:[NSString stringWithFormat:@"%@%@%@", web ? @"webtunnel " : obfs ? @"obfs4 " : meek ? @"meek_lite " :
                           dnstt ? @"dnstt " : @"",
                           endpoint, fingerprint]];
        [_sources addObject:source];
    }
    if (_snowPort && !_hasSnow) return NO;
    if (external && !_snowPort) {
        if (line) *line = external;
        return NO;
    }
    _hasNativeSnow = _hasSnow && !_snowPort;
    if (_snowPort) {
        for (NSUInteger i = 0; i < _lines.count; ++i)
            if ([[_lines objectAtIndex:i] hasPrefix:@"snowflake "]) [_lines replaceObjectAtIndex:i withObject:[_sources objectAtIndex:i]];
        for (NSString *endpoint in [_targets allKeys])
            if ([[[_targets objectForKey:endpoint] objectForKey:@"type"] isEqualToString:@"snowflake"]) [_targets removeObjectForKey:endpoint];
    }
    if (line) *line = 0;
    return YES;
}

- (BOOL)stopped
{
    @synchronized (self) { return _stopped; }
}

static int OGBridgeCancelled(void *context)
{
    return [(OGTorBridges *)context stopped];
}

- (void)forward:(int)client
{
    OGCoreSOCKSRequest request;
    if (!OGCoreReadSOCKSRequest(client, &request)) return;
    NSString *key = OGBridgeEndpoint([NSString stringWithUTF8String:request.host], request.port);
    NSDictionary *target = key ? [_targets objectForKey:key] : nil;
    if (!target || request.command != OGCoreSOCKSCommandConnect) {
        OGCoreRejectSOCKSRequest(client, OGCoreSOCKSReplyCommandNotSupported);
        return;
    }
    if ([target objectForKey:@"type"]) {
        if (OGCoreSendSOCKSReply(client, 0, 0)) OGBridgeRelayTarget(client, target, _trust, OGBridgeCancelled, self);
        return;
    }
    int remote = OGCoreSocketConnectCancellable([[target objectForKey:@"host"] UTF8String],
        (uint16_t)[[target objectForKey:@"port"] integerValue], 12, NULL, NULL, OGBridgeCancelled, self);
    if (remote < 0) {
        OGCoreRejectSOCKSRequest(client, OGCoreSOCKSReplyGeneralFailure);
        return;
    }
    NSNumber *socketId = [NSNumber numberWithInt:remote];
    @synchronized (self) {
        if (_stopped) {
            close(remote);
            return;
        }
        [_clients addObject:socketId];
    }
    struct timeval timeout = {15, 0};
    BOOL configured = setsockopt(remote, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) == 0 &&
        setsockopt(remote, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout)) == 0;
    NSData *certificate = [target objectForKey:@"cert"];
    if (certificate && configured) {
        OGObfs4Forward(client, remote, certificate.bytes, [[target objectForKey:@"iat"] intValue]);
    } else if (!configured) {
        OGCoreRejectSOCKSRequest(client, OGCoreSOCKSReplyGeneralFailure);
    } else {
        OGCoreTLS *tls = OGBridgeWebConnect(remote, target, _trust, OGBridgeCancelled, self);
        if (!tls)
            OGCoreRejectSOCKSRequest(client, OGCoreSOCKSReplyGeneralFailure);
        else if (OGBridgeUpgrade(client, tls, target))
            OGBridgePump(client, remote, tls);
        OGCoreTLSClose(tls);
    }
    @synchronized (self) { [_clients removeObject:socketId]; }
    close(remote);
}

- (void)handleClient:(NSNumber *)socketId
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int client = socketId.intValue;
    struct timeval timeout = {15, 0};
    if (OGCoreSocketPrepare(client) == 0 &&
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) == 0 &&
        setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout)) == 0)
        [self forward:client];
    @synchronized (self) { [_clients removeObject:socketId]; }
    close(client);
    [pool drain];
}

- (void)acceptConnections:(id)unused
{
    struct pollfd item = {_listener, POLLIN, 0};
    while (![self stopped]) {
        int rc = poll(&item, 1, 1000);
        if (rc < 0 && errno == EINTR) continue;
        if (rc < 0 || (item.revents & (POLLHUP | POLLERR | POLLNVAL))) break;
        if (!rc) continue;
        int client = accept(_listener, NULL, NULL);
        if (client < 0) {
            if (errno == EAGAIN || errno == EINTR) continue;
            break;
        }
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSNumber *socketId = [NSNumber numberWithInt:client];
        int flags = fcntl(client, F_GETFL, 0);
        BOOL allowed = flags >= 0 && fcntl(client, F_SETFL, flags & ~O_NONBLOCK) == 0;
        @synchronized (self) {
            allowed = allowed && !_stopped && _clients.count < 16;
            if (allowed) [_clients addObject:socketId];
        }
        if (allowed) [NSThread detachNewThreadSelector:@selector(handleClient:) toTarget:self withObject:socketId];
        else close(client);
        [pool drain];
    }
    @synchronized (self) {
        close(_listener);
        _listener = -1;
    }
}

- (NSString *)start
{
    NSMutableString *settings = [NSMutableString stringWithFormat:@"UseBridges=%d", _lines.count ? 1 : 0];
    if (!_lines.count) [settings appendString:@" Bridge"];
    for (NSString *line in _lines) [settings appendFormat:@" Bridge=\"%@\"", line];
    if (_snowPort) [settings appendFormat:@" ClientTransportPlugin=\"snowflake socks5 127.0.0.1:%lu\"", (unsigned long)_snowPort];
    if (!_targets.count) {
        if (!_snowPort) [settings appendString:@" ClientTransportPlugin"];
        return settings;
    }
    BOOL trusted = NO;
    for (NSDictionary *target in [_targets allValues]) trusted |= OGBridgeNeedsTrust(target);
    if (trusted) {
        _trust = OGBridgeCreateTrust();
        if (!_trust) return nil;
    }
    struct sockaddr_in address;
    memset(&address, 0, sizeof(address));
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t size = sizeof(address);
    _listener = socket(AF_INET, SOCK_STREAM, 0);
    if (_listener < 0 || fcntl(_listener, F_SETFL, O_NONBLOCK) < 0 ||
        bind(_listener, (struct sockaddr *)&address, size) || listen(_listener, 16) ||
        getsockname(_listener, (struct sockaddr *)&address, &size)) return nil;
    unsigned port = (unsigned)ntohs(address.sin_port);
    if (_hasWeb) [settings appendFormat:@" ClientTransportPlugin=\"webtunnel socks5 127.0.0.1:%u\"", port];
    if (_hasObfs) [settings appendFormat:@" ClientTransportPlugin=\"obfs4 socks5 127.0.0.1:%u\"", port];
    if (_hasMeek) [settings appendFormat:@" ClientTransportPlugin=\"meek_lite socks5 127.0.0.1:%u\"", port];
    if (_hasNativeSnow) [settings appendFormat:@" ClientTransportPlugin=\"snowflake socks5 127.0.0.1:%u\"", port];
    if (_hasDnstt) [settings appendFormat:@" ClientTransportPlugin=\"dnstt socks5 127.0.0.1:%u\"", port];
    [NSThread detachNewThreadSelector:@selector(acceptConnections:) toTarget:self withObject:nil];
    return settings;
}

- (void)stop
{
    @synchronized (self) {
        _stopped = YES;
        for (NSNumber *socketId in _clients) shutdown(socketId.intValue, SHUT_RDWR);
    }
}

@end
#endif
