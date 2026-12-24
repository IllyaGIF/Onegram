#import "OGMASQUEIdentity.h"
#import "OGCoreJSON.h"
#import "OGCoreTLSIdentity.h"
#include <arpa/inet.h>
#include <stdlib.h>
#include <sys/socket.h>

static NSString * const OGMASQUEDefaultHTTP2Endpoint = @"162.159.198.2";

static NSError *OGMASQUEIdentityError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"OGMASQUEIdentity" code:code
                           userInfo:[NSDictionary dictionaryWithObject:message forKey:NSLocalizedDescriptionKey]];
}

static NSString *OGMASQUEEndpointHost(id value) {
    if (![value isKindOfClass:[NSString class]] || [(NSString *)value length] == 0) return nil;
    NSString *text = value;
    if ([text hasPrefix:@"["]) {
        NSRange close = [text rangeOfString:@"]"];
        return close.location != NSNotFound && close.location > 1 ? [text substringWithRange:NSMakeRange(1, close.location - 1)] : nil;
    }
    NSRange colon = [text rangeOfString:@":" options:NSBackwardsSearch];
    if (colon.location != NSNotFound && [text rangeOfString:@":"].location == colon.location) return [text substringToIndex:colon.location];
    return text;
}

static BOOL OGMASQUEIsAddress(NSString *text, int family) {
    uint8_t address[16];
    return [text length] > 0 && inet_pton(family, [text UTF8String], address) == 1;
}

@implementation OGMASQUEIdentity

+ (OGMASQUEIdentity *)identityWithEnrollmentData:(NSData *)data
                                        deviceID:(NSString *)deviceID
                                     accessToken:(NSString *)accessToken
                                      privateKey:(NSData *)privateKey
                                           error:(NSError **)error {
    NSError *jsonError = nil;
    id root = OGCoreJSONObjectWithData(data, &jsonError);
    NSDictionary *config = [root isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)root objectForKey:@"config"] : nil;
    if (![config isKindOfClass:[NSDictionary class]]) {
        if (error) *error = jsonError ? jsonError : OGMASQUEIdentityError(1, @"MASQUE enrollment response carries no config");
        return nil;
    }
    NSArray *peers = [config objectForKey:@"peers"];
    NSDictionary *peer = [peers isKindOfClass:[NSArray class]] && [peers count] > 0 ? [peers objectAtIndex:0] : nil;
    if (![peer isKindOfClass:[NSDictionary class]]) {
        if (error) *error = OGMASQUEIdentityError(2, @"MASQUE enrollment response carries no peer");
        return nil;
    }
    NSString *pem = [peer objectForKey:@"public_key"];
    size_t publicKeyLength = 0;
    uint8_t *publicKey = [pem isKindOfClass:[NSString class]] ? OGCoreTLSIdentityDecodePublicKey([pem UTF8String], &publicKeyLength) : NULL;
    if (!publicKey) {
        if (error) *error = OGMASQUEIdentityError(3, @"MASQUE enrollment response carries no endpoint key");
        return nil;
    }
    NSDictionary *endpoint = [peer objectForKey:@"endpoint"];
    NSDictionary *interface = [config objectForKey:@"interface"];
    NSDictionary *addresses = [interface isKindOfClass:[NSDictionary class]] ? [interface objectForKey:@"addresses"] : nil;
    OGMASQUEIdentity *identity = [[[OGMASQUEIdentity alloc] init] autorelease];
    identity.deviceID = deviceID;
    identity.accessToken = accessToken;
    identity.privateKey = privateKey;
    identity.peerPublicKey = [NSData dataWithBytes:publicKey length:publicKeyLength];
    free(publicKey);
    if ([endpoint isKindOfClass:[NSDictionary class]]) {
        identity.endpointV4 = OGMASQUEEndpointHost([endpoint objectForKey:@"v4"]);
        identity.endpointV6 = OGMASQUEEndpointHost([endpoint objectForKey:@"v6"]);
    }
    identity.endpointHTTP2V4 = OGMASQUEDefaultHTTP2Endpoint;
    if ([addresses isKindOfClass:[NSDictionary class]]) {
        id v4 = [addresses objectForKey:@"v4"];
        id v6 = [addresses objectForKey:@"v6"];
        if ([v4 isKindOfClass:[NSString class]]) identity.ipv4Address = v4;
        if ([v6 isKindOfClass:[NSString class]]) identity.ipv6Address = v6;
    }
    if (![identity isUsable]) {
        if (error) *error = OGMASQUEIdentityError(4, @"MASQUE enrollment response is incomplete");
        return nil;
    }
    return identity;
}

- (BOOL)isUsable {
    return [self.deviceID length] > 0 && [self.accessToken length] > 0 && [self.privateKey length] > 0 &&
        [self.peerPublicKey length] > 0 && OGMASQUEIsAddress(self.endpointV4, AF_INET) &&
        OGMASQUEIsAddress(self.endpointHTTP2V4, AF_INET) && OGMASQUEIsAddress(self.ipv4Address, AF_INET);
}

- (id)initWithCoder:(NSCoder *)coder {
    self = [super init];
    if (self) {
        _deviceID = [[coder decodeObjectForKey:@"deviceID"] copy];
        _accessToken = [[coder decodeObjectForKey:@"accessToken"] copy];
        _privateKey = [[coder decodeObjectForKey:@"privateKey"] copy];
        _peerPublicKey = [[coder decodeObjectForKey:@"peerPublicKey"] copy];
        _endpointV4 = [[coder decodeObjectForKey:@"endpointV4"] copy];
        _endpointV6 = [[coder decodeObjectForKey:@"endpointV6"] copy];
        _endpointHTTP2V4 = [[coder decodeObjectForKey:@"endpointHTTP2V4"] copy];
        _ipv4Address = [[coder decodeObjectForKey:@"ipv4Address"] copy];
        _ipv6Address = [[coder decodeObjectForKey:@"ipv6Address"] copy];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.deviceID forKey:@"deviceID"];
    [coder encodeObject:self.accessToken forKey:@"accessToken"];
    [coder encodeObject:self.privateKey forKey:@"privateKey"];
    [coder encodeObject:self.peerPublicKey forKey:@"peerPublicKey"];
    [coder encodeObject:self.endpointV4 forKey:@"endpointV4"];
    [coder encodeObject:self.endpointV6 forKey:@"endpointV6"];
    [coder encodeObject:self.endpointHTTP2V4 forKey:@"endpointHTTP2V4"];
    [coder encodeObject:self.ipv4Address forKey:@"ipv4Address"];
    [coder encodeObject:self.ipv6Address forKey:@"ipv6Address"];
}

- (void)dealloc {
    [_deviceID release];
    [_accessToken release];
    [_privateKey release];
    [_peerPublicKey release];
    [_endpointV4 release];
    [_endpointV6 release];
    [_endpointHTTP2V4 release];
    [_ipv4Address release];
    [_ipv6Address release];
    [super dealloc];
}

@end
