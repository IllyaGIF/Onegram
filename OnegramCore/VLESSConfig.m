#import "VLESSConfig.h"
#import "VLESSProtocol.h"
#import "VLESSEncoding.h"
#import "VLESSEncryption.h"
#import "VLESSHapp.h"
#import "VLESSIncy.h"
#import "AWGBundle.h"
#import "OGCoreJSON.h"
#import "OGCoreYAML.h"
#import "AWGConfig.h"
#import "AWGCrypto.h"
#import "VLESSChain.h"
#include <arpa/inet.h>

static NSString *VLUnescape(NSString *s) {
    if (!s.length) return s;
    return [s stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: s;
}

static NSData *VLDecodeBase64(NSString *text) {
    NSData *encoded = [text dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO];
    if (!encoded) return nil;
    NSMutableData *decoded = [NSMutableData dataWithLength:encoded.length];
    size_t length = 0;
    if (!VLDecodeBase64Bytes(encoded.bytes, encoded.length, decoded.mutableBytes, decoded.length, &length)) return nil;
    [decoded setLength:length];
    return decoded;
}

static NSString *VLString(id value) {
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

static NSDictionary *VLDictionary(id value) {
    return [value isKindOfClass:[NSDictionary class]] ? value : nil;
}

static NSArray *VLArray(id value) {
    return [value isKindOfClass:[NSArray class]] ? value : nil;
}

static NSString *VLEscape(NSString *text) {
    return [(NSString *)CFURLCreateStringByAddingPercentEscapes(NULL, (CFStringRef)text, NULL,
        CFSTR(":/?#[]@!$&'()*+,;=%"), kCFStringEncodingUTF8) autorelease];
}

static NSString *VLURIHost(NSString *host) {
    return [host rangeOfString:@":"].location != NSNotFound ? [NSString stringWithFormat:@"[%@]", host] : host;
}

static NSString *VLQueryString(NSDictionary *query) {
    NSMutableArray *pairs = [NSMutableArray array];
    for (NSString *key in [[query allKeys] sortedArrayUsingSelector:@selector(compare:)])
        [pairs addObject:[NSString stringWithFormat:@"%@=%@", key, VLEscape([query objectForKey:key])]];
    return [pairs componentsJoinedByString:@"&"];
}

static void VLAddLine(NSString *line, NSMutableArray *lines) {
    if ([VLESSConfig configFromURI:line] && ![lines containsObject:line]) [lines addObject:line];
}

static NSString *VLText(id value) {
    if ([value isKindOfClass:[NSString class]]) return value;
    if ([value isKindOfClass:[NSNumber class]]) return [value stringValue];
    return nil;
}

enum {
    VLShadowTLSVersionInvalid = -1,
    VLShadowTLSVersionSigned = 3
};

static NSString *VLShadowTLSText(id host, id password, id version, NSString *defaultVersion) {
    NSDictionary *values = [NSDictionary dictionaryWithObjectsAndKeys:VLText(version).length ? VLText(version) : defaultVersion, @"version",
                            VLText(host) ?: @"", @"host", VLText(password) ?: @"", @"password", nil];
    NSData *data = OGCoreJSONDataWithObject(values, NULL);
    return data ? [AWGCrypto base64Encode:data] : nil;
}

static BOOL VLNamesShadowTLS(NSString *plugin) {
    NSString *name = [plugin lowercaseString];
    return [name isEqualToString:@"shadow-tls"] || [name isEqualToString:@"shadowtls"];
}

static NSArray *VLPluginParts(NSString *plugin) {
    NSMutableArray *parts = [NSMutableArray array];
    NSMutableString *current = [NSMutableString string];
    for (NSUInteger i = 0; i < plugin.length; i++) {
        unichar c = [plugin characterAtIndex:i];
        if (c == '\\' && i + 1 < plugin.length) c = [plugin characterAtIndex:++i];
        else if (c == ';') {
            [parts addObject:[NSString stringWithString:current]];
            [current setString:@""];
            continue;
        }
        [current appendString:[NSString stringWithCharacters:&c length:1]];
    }
    [parts addObject:[NSString stringWithString:current]];
    return parts;
}

static NSString *VLPluginShadowTLS(NSString *plugin) {
    NSArray *parts = VLPluginParts(plugin);
    if (!VLNamesShadowTLS([parts objectAtIndex:0])) return nil;
    NSMutableDictionary *options = [NSMutableDictionary dictionary];
    for (NSUInteger i = 1; i < parts.count; i++) {
        NSString *part = [parts objectAtIndex:i];
        NSRange equals = [part rangeOfString:@"="];
        if (equals.location == NSNotFound) {
            NSString *flag = [part lowercaseString];
            if ([flag hasPrefix:@"v"] && [flag integerValue] == 0 && [[flag substringFromIndex:1] integerValue] > 0) [options setObject:[flag substringFromIndex:1] forKey:@"version"];
            continue;
        }
        [options setObject:[part substringFromIndex:equals.location + 1] forKey:[[part substringToIndex:equals.location] lowercaseString]];
    }
    return VLShadowTLSText([options objectForKey:@"host"] ?: [options objectForKey:@"sni"], [options objectForKey:@"password"] ?: [options objectForKey:@"passwd"],
                           [options objectForKey:@"version"] ?: [options objectForKey:@"v"], @"3");
}

static void VLAddProfileLine(NSString *protocol, NSString *host, id portValue, NSString *credential, NSString *secret,
                             NSDictionary *query, NSString *name, NSMutableArray *lines) {
    NSString *portText = VLText(portValue);
    if (!host.length || !portText.length) return;
    NSString *authority = [NSString stringWithFormat:@"%@:%@", VLURIHost(host), portText];
    NSString *fragment = VLEscape(name.length ? name : host);
    NSString *queryText = query.count ? [@"?" stringByAppendingString:VLQueryString(query)] : @"";
    if ([protocol isEqualToString:@"hysteria2"]) {
        NSString *user = credential.length ? [VLEscape(credential) stringByAppendingString:@"@"] : @"";
        VLAddLine([NSString stringWithFormat:@"hysteria2://%@%@/%@#%@", user, authority, queryText, fragment], lines);
    } else if ([protocol isEqualToString:@"tuic"]) {
        if (!credential.length) return;
        VLAddLine([NSString stringWithFormat:@"tuic://%@:%@@%@%@#%@", VLEscape(credential), VLEscape(secret ?: @""), authority, queryText, fragment], lines);
    } else if ([protocol isEqualToString:@"vless"] || [protocol isEqualToString:@"vmess"] || [protocol isEqualToString:@"trojan"] || [protocol isEqualToString:@"anytls"]) {
        if (!credential.length) return;
        VLAddLine([NSString stringWithFormat:@"%@://%@@%@%@#%@", protocol, VLEscape(credential), authority, queryText, fragment], lines);
    } else if ([protocol isEqualToString:@"ss"]) {
        if (!credential.length || !secret.length) return;
        VLAddLine([NSString stringWithFormat:@"ss://%@:%@@%@%@#%@", VLEscape(credential), VLEscape(secret), authority,
                   query.count ? [@"/" stringByAppendingString:queryText] : @"", fragment], lines);
    } else if ([protocol isEqualToString:@"socks"] || [protocol isEqualToString:@"http"] || [protocol isEqualToString:@"https"]) {
        NSString *user = credential.length ? [NSString stringWithFormat:@"%@:%@@", VLEscape(credential), VLEscape(secret ?: @"")] : @"";
        VLAddLine([NSString stringWithFormat:@"%@://%@%@%@#%@", protocol, user, authority, queryText, fragment], lines);
    }
}

static void VLSetQueryValue(NSMutableDictionary *query, NSString *key, id value) {
    NSString *text = VLText(value);
    if ([value isKindOfClass:[NSArray class]]) {
        for (id item in value) if (!VLText(item)) return;
        text = [value componentsJoinedByString:@","];
    }
    if (text.length) [query setObject:text forKey:key];
}

static BOOL VLTruthy(id value) {
    return ([value isKindOfClass:[NSNumber class]] || [value isKindOfClass:[NSString class]]) && [value boolValue];
}

static NSString *VLHopSeconds(id value) {
    NSString *text = VLText(value);
    if (!text.length) return nil;
    NSInteger seconds = [text integerValue];
    if ([text hasSuffix:@"ms"]) seconds = (seconds + 999) / 1000;
    else if ([text hasSuffix:@"m"]) seconds *= 60;
    return seconds > 0 ? [NSString stringWithFormat:@"%ld", (long)seconds] : nil;
}

static uint64_t VLRate(id value, double plainUnit, BOOL allowsBytes) {
    NSCharacterSet *blank = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString *text = [[VLText(value) stringByReplacingOccurrencesOfString:@"+" withString:@" "] stringByTrimmingCharactersInSet:blank];
    NSUInteger digits = 0;
    while (digits < text.length && ([text characterAtIndex:digits] == '.' || ([text characterAtIndex:digits] >= '0' && [text characterAtIndex:digits] <= '9'))) digits++;
    if (!digits || digits > 20) return 0;
    double amount = [[text substringToIndex:digits] doubleValue];
    NSString *unit = [[text substringFromIndex:digits] stringByTrimmingCharactersInSet:blank];
    BOOL bytes = allowsBytes && [unit hasSuffix:@"Bps"];
    double scale = plainUnit;
    if (unit.length) {
        unit = [unit lowercaseString];
        scale = 1;
        NSRange prefix = [@"kmgt" rangeOfString:[unit substringToIndex:1]];
        if (prefix.location != NSNotFound) {
            for (NSUInteger i = 0; i <= prefix.location; i++) scale *= 1000;
            unit = [unit substringFromIndex:1];
        }
        if (unit.length && ![[NSArray arrayWithObjects:@"b", @"bps", @"bit", @"bit/s", nil] containsObject:unit]) return 0;
        if (bytes) scale *= 8;
    }
    double bits = amount * scale;
    return bits >= 65535 && bits <= 1e10 ? (uint64_t)(bits / 8 + 0.5) : 0;
}

static void VLSetRate(NSMutableDictionary *query, NSString *key, uint64_t rate) {
    if (!rate) return;
    unsigned long long bits = rate * 8, whole = bits / 1000000, part = bits % 1000000;
    [query setObject:part ? [NSString stringWithFormat:@"%llu.%06llu", whole, part] : [NSString stringWithFormat:@"%llu", whole] forKey:key];
}

static uint64_t VLQueryRate(NSDictionary *query, NSString *direction) {
    for (NSString *format in [NSArray arrayWithObjects:@"%@mbps", @"%@_mbps", @"%@-mbps", @"%@", nil]) {
        uint64_t rate = VLRate([query objectForKey:[NSString stringWithFormat:format, direction]], 1e6, YES);
        if (rate) return rate;
    }
    return VLRate([query objectForKey:[@"brutal" stringByAppendingString:direction]], 1, NO);
}

static void VLAddClashProxy(NSDictionary *proxy, NSMutableArray *lines) {
    NSString *type = [VLText([proxy objectForKey:@"type"]) lowercaseString];
    NSString *host = VLText([proxy objectForKey:@"server"]);
    id port = [proxy objectForKey:@"port"];
    NSString *name = VLText([proxy objectForKey:@"name"]);
    NSMutableDictionary *query = [NSMutableDictionary dictionary];
    NSDictionary *reality = VLDictionary([proxy objectForKey:@"reality-opts"]);
    BOOL tls = VLTruthy([proxy objectForKey:@"tls"]) || [type isEqualToString:@"trojan"];
    if ([type isEqualToString:@"trojan"] && [proxy objectForKey:@"tls"] && !VLTruthy([proxy objectForKey:@"tls"])) tls = NO;
    NSString *network = [VLText([proxy objectForKey:@"network"]) lowercaseString] ?: @"tcp";
    VLSetQueryValue(query, @"shadow-tls", [proxy objectForKey:@"shadow-tls"]);
    if ([type isEqualToString:@"vless"] || [type isEqualToString:@"vmess"] || [type isEqualToString:@"trojan"]) {
        [query setObject:reality ? @"reality" : tls ? @"tls" : @"none" forKey:@"security"];
        VLSetQueryValue(query, @"sni", [proxy objectForKey:@"servername"] ?: [proxy objectForKey:@"sni"]);
        VLSetQueryValue(query, @"fp", [proxy objectForKey:@"client-fingerprint"]);
        VLSetQueryValue(query, @"alpn", [proxy objectForKey:@"alpn"]);
        VLSetQueryValue(query, @"pbk", [reality objectForKey:@"public-key"]);
        VLSetQueryValue(query, @"sid", [reality objectForKey:@"short-id"]);
        if (VLTruthy([proxy objectForKey:@"skip-cert-verify"])) [query setObject:@"1" forKey:@"allowinsecure"];
        NSDictionary *ws = VLDictionary([proxy objectForKey:@"ws-opts"]);
        NSDictionary *grpc = VLDictionary([proxy objectForKey:@"grpc-opts"]);
        NSDictionary *xhttp = VLDictionary([proxy objectForKey:@"xhttp-opts"]);
        if ([network isEqualToString:@"ws"]) {
            [query setObject:VLTruthy([ws objectForKey:@"v2ray-http-upgrade"]) ? @"httpupgrade" : @"ws" forKey:@"type"];
            VLSetQueryValue(query, @"path", [ws objectForKey:@"path"]);
            VLSetQueryValue(query, @"host", [VLDictionary([ws objectForKey:@"headers"]) objectForKey:@"Host"]);
            VLSetQueryValue(query, @"ed", [ws objectForKey:@"max-early-data"]);
            VLSetQueryValue(query, @"eh", [ws objectForKey:@"early-data-header-name"]);
        } else if ([network isEqualToString:@"grpc"]) {
            [query setObject:@"grpc" forKey:@"type"];
            VLSetQueryValue(query, @"serviceName", [grpc objectForKey:@"grpc-service-name"]);
        } else if ([network isEqualToString:@"xhttp"]) {
            [query setObject:@"xhttp" forKey:@"type"];
            VLSetQueryValue(query, @"path", [xhttp objectForKey:@"path"]);
            VLSetQueryValue(query, @"host", [xhttp objectForKey:@"host"]);
            VLSetQueryValue(query, @"mode", [xhttp objectForKey:@"mode"]);
        } else {
            [query setObject:network forKey:@"type"];
        }
        NSString *credential = VLText([proxy objectForKey:[type isEqualToString:@"trojan"] ? @"password" : @"uuid"]);
        if ([type isEqualToString:@"vless"]) {
            VLSetQueryValue(query, @"flow", [proxy objectForKey:@"flow"]);
            VLSetQueryValue(query, @"packetEncoding", [proxy objectForKey:@"packet-encoding"] ?: (VLTruthy([proxy objectForKey:@"xudp"]) ? @"xudp" : nil));
            [query setObject:VLText([proxy objectForKey:@"encryption"]) ?: @"none" forKey:@"encryption"];
        } else if ([type isEqualToString:@"vmess"]) {
            [query setObject:VLText([proxy objectForKey:@"cipher"]) ?: @"auto" forKey:@"encryption"];
            VLSetQueryValue(query, @"aid", [proxy objectForKey:@"alterId"]);
        }
        VLAddProfileLine(type, host, port, credential, nil, query, name, lines);
    } else if ([type isEqualToString:@"hysteria2"] || [type isEqualToString:@"hy2"]) {
        VLSetQueryValue(query, @"sni", [proxy objectForKey:@"sni"]);
        VLSetQueryValue(query, @"obfs", [proxy objectForKey:@"obfs"]);
        VLSetQueryValue(query, @"obfs-password", [proxy objectForKey:@"obfs-password"]);
        VLSetQueryValue(query, @"obfs-min-packet-size", [proxy objectForKey:@"obfs-min-packet-size"]);
        VLSetQueryValue(query, @"obfs-max-packet-size", [proxy objectForKey:@"obfs-max-packet-size"]);
        VLSetQueryValue(query, @"pinSHA256", [proxy objectForKey:@"fingerprint"]);
        VLSetQueryValue(query, @"alpn", [proxy objectForKey:@"alpn"]);
        VLSetQueryValue(query, @"mport", [proxy objectForKey:@"ports"]);
        VLSetQueryValue(query, @"hopinterval", VLHopSeconds([proxy objectForKey:@"hop-interval"]));
        VLSetRate(query, @"upmbps", VLRate([proxy objectForKey:@"up"], 1e6, YES));
        VLSetRate(query, @"downmbps", VLRate([proxy objectForKey:@"down"], 1e6, YES));
        if (VLTruthy([proxy objectForKey:@"skip-cert-verify"])) [query setObject:@"1" forKey:@"insecure"];
        VLAddProfileLine(@"hysteria2", host, port, VLText([proxy objectForKey:@"password"]) ?: @"", nil, query, name, lines);
    } else if ([type isEqualToString:@"tuic"]) {
        VLSetQueryValue(query, @"sni", [proxy objectForKey:@"sni"]);
        VLSetQueryValue(query, @"alpn", [proxy objectForKey:@"alpn"]);
        VLSetQueryValue(query, @"congestion_control", [proxy objectForKey:@"congestion-controller"]);
        VLSetQueryValue(query, @"udp_relay_mode", [proxy objectForKey:@"udp-relay-mode"]);
        VLSetQueryValue(query, @"pinSHA256", [proxy objectForKey:@"fingerprint"]);
        if (VLTruthy([proxy objectForKey:@"disable-sni"])) [query setObject:@"1" forKey:@"disable_sni"];
        if (VLTruthy([proxy objectForKey:@"skip-cert-verify"])) [query setObject:@"1" forKey:@"allow_insecure"];
        VLAddProfileLine(@"tuic", host, port, VLText([proxy objectForKey:@"uuid"]), VLText([proxy objectForKey:@"password"]), query, name, lines);
    } else if ([type isEqualToString:@"ss"]) {
        NSString *plugin = VLText([proxy objectForKey:@"plugin"]);
        NSDictionary *pluginOptions = VLDictionary([proxy objectForKey:@"plugin-opts"]);
        if (VLNamesShadowTLS(plugin)) {
            VLSetQueryValue(query, @"shadow-tls", VLShadowTLSText([pluginOptions objectForKey:@"host"], [pluginOptions objectForKey:@"password"], [pluginOptions objectForKey:@"version"], @"2"));
            plugin = nil;
        }
        if ([query objectForKey:@"shadow-tls"]) VLSetQueryValue(query, @"fp", [proxy objectForKey:@"client-fingerprint"]);
        if (VLTruthy([proxy objectForKey:@"udp-over-tcp"])) [query setObject:@"1" forKey:@"uot"];
        if (plugin.length && pluginOptions.count) {
            NSMutableArray *parts = [NSMutableArray arrayWithObject:plugin];
            for (NSString *key in [NSArray arrayWithObjects:@"mode", @"host", @"path", nil])
                if (VLText([pluginOptions objectForKey:key]).length) [parts addObject:[NSString stringWithFormat:@"%@=%@", key, VLText([pluginOptions objectForKey:key])]];
            if (VLTruthy([pluginOptions objectForKey:@"tls"])) [parts addObject:@"tls"];
            plugin = [parts componentsJoinedByString:@";"];
        }
        if (plugin.length) [query setObject:plugin forKey:@"plugin"];
        VLAddProfileLine(@"ss", host, port, VLText([proxy objectForKey:@"cipher"]), VLText([proxy objectForKey:@"password"]), query, name, lines);
    } else if ([type isEqualToString:@"anytls"]) {
        VLSetQueryValue(query, @"sni", [proxy objectForKey:@"sni"] ?: [proxy objectForKey:@"servername"]);
        VLSetQueryValue(query, @"fp", [proxy objectForKey:@"client-fingerprint"]);
        VLSetQueryValue(query, @"alpn", [proxy objectForKey:@"alpn"]);
        if (reality) {
            [query setObject:@"reality" forKey:@"security"];
            VLSetQueryValue(query, @"pbk", [reality objectForKey:@"public-key"]);
            VLSetQueryValue(query, @"sid", [reality objectForKey:@"short-id"]);
        }
        if (VLTruthy([proxy objectForKey:@"skip-cert-verify"])) [query setObject:@"1" forKey:@"insecure"];
        VLAddProfileLine(@"anytls", host, port, VLText([proxy objectForKey:@"password"]), nil, query, name, lines);
    } else if ([type isEqualToString:@"socks5"] && !tls) {
        VLAddProfileLine(@"socks", host, port, VLText([proxy objectForKey:@"username"]), VLText([proxy objectForKey:@"password"]), nil, name, lines);
    } else if ([type isEqualToString:@"http"]) {
        if (tls) VLSetQueryValue(query, @"sni", [proxy objectForKey:@"sni"]);
        if (tls && VLTruthy([proxy objectForKey:@"skip-cert-verify"])) [query setObject:@"1" forKey:@"allowinsecure"];
        VLAddProfileLine(tls ? @"https" : @"http", host, port, VLText([proxy objectForKey:@"username"]), VLText([proxy objectForKey:@"password"]), query, name, lines);
    }
}

static NSDictionary *VLSingBoxOutboundWithDetour(NSDictionary *outbound, NSArray *outbounds) {
    NSString *detour = VLString([outbound objectForKey:@"detour"]);
    if (!detour.length || !VLString([outbound objectForKey:@"type"])) return outbound;
    for (id value in outbounds) {
        NSDictionary *carrier = VLDictionary(value);
        if (![[VLString([carrier objectForKey:@"type"]) lowercaseString] isEqualToString:@"shadowtls"] ||
            ![VLString([carrier objectForKey:@"tag"]) isEqualToString:detour]) continue;
        NSDictionary *tls = VLDictionary([carrier objectForKey:@"tls"]);
        NSString *host = VLText([carrier objectForKey:@"server"]), *port = VLText([carrier objectForKey:@"server_port"]);
        NSString *shadow = VLShadowTLSText([tls objectForKey:@"server_name"] ?: host, [carrier objectForKey:@"password"], [carrier objectForKey:@"version"], @"1");
        if (!host.length || !port.length || !shadow) return outbound;
        NSMutableDictionary *joined = [NSMutableDictionary dictionaryWithDictionary:outbound];
        [joined setObject:host forKey:@"server"];
        [joined setObject:port forKey:@"server_port"];
        [joined setObject:shadow forKey:@"shadow-tls"];
        NSString *fingerprint = VLText([VLDictionary([tls objectForKey:@"utls"]) objectForKey:@"fingerprint"]);
        if (fingerprint.length) [joined setObject:fingerprint forKey:@"shadow-fp"];
        return joined;
    }
    return outbound;
}

static void VLAddSingBoxOutbound(NSDictionary *outbound, NSMutableArray *lines) {
    NSString *type = [VLText([outbound objectForKey:@"type"]) lowercaseString];
    NSString *host = VLText([outbound objectForKey:@"server"]);
    id port = [outbound objectForKey:@"server_port"];
    NSString *name = VLText([outbound objectForKey:@"tag"]);
    NSDictionary *tlsSettings = VLDictionary([outbound objectForKey:@"tls"]);
    NSDictionary *reality = VLDictionary([tlsSettings objectForKey:@"reality"]);
    NSDictionary *transport = VLDictionary([outbound objectForKey:@"transport"]);
    BOOL tls = VLTruthy([tlsSettings objectForKey:@"enabled"]);
    NSMutableDictionary *query = [NSMutableDictionary dictionary];
    VLSetQueryValue(query, @"shadow-tls", [outbound objectForKey:@"shadow-tls"]);
    VLSetQueryValue(query, @"fp", [outbound objectForKey:@"shadow-fp"]);
    if ([type isEqualToString:@"vless"] || [type isEqualToString:@"vmess"] || [type isEqualToString:@"trojan"]) {
        [query setObject:VLTruthy([reality objectForKey:@"enabled"]) ? @"reality" : tls ? @"tls" : @"none" forKey:@"security"];
        VLSetQueryValue(query, @"sni", [tlsSettings objectForKey:@"server_name"]);
        VLSetQueryValue(query, @"alpn", [tlsSettings objectForKey:@"alpn"]);
        VLSetQueryValue(query, @"fp", [VLDictionary([tlsSettings objectForKey:@"utls"]) objectForKey:@"fingerprint"]);
        VLSetQueryValue(query, @"pbk", [reality objectForKey:@"public_key"]);
        VLSetQueryValue(query, @"sid", [reality objectForKey:@"short_id"]);
        if (VLTruthy([tlsSettings objectForKey:@"insecure"])) [query setObject:@"1" forKey:@"allowinsecure"];
        NSString *transportType = [VLText([transport objectForKey:@"type"]) lowercaseString] ?: @"tcp";
        [query setObject:transportType forKey:@"type"];
        if ([transportType isEqualToString:@"grpc"]) {
            VLSetQueryValue(query, @"serviceName", [transport objectForKey:@"service_name"]);
        } else {
            VLSetQueryValue(query, @"path", [transport objectForKey:@"path"]);
            id hostValue = [transport objectForKey:@"host"] ?: [VLDictionary([transport objectForKey:@"headers"]) objectForKey:@"Host"];
            if ([hostValue isKindOfClass:[NSArray class]]) hostValue = [hostValue count] ? [hostValue objectAtIndex:0] : nil;
            VLSetQueryValue(query, @"host", hostValue);
            VLSetQueryValue(query, @"ed", [transport objectForKey:@"max_early_data"]);
            VLSetQueryValue(query, @"eh", [transport objectForKey:@"early_data_header_name"]);
        }
        NSString *credential = VLText([outbound objectForKey:[type isEqualToString:@"trojan"] ? @"password" : @"uuid"]);
        if ([type isEqualToString:@"vless"]) {
            VLSetQueryValue(query, @"flow", [outbound objectForKey:@"flow"]);
            VLSetQueryValue(query, @"packetEncoding", [outbound objectForKey:@"packet_encoding"]);
            [query setObject:@"none" forKey:@"encryption"];
        } else if ([type isEqualToString:@"vmess"]) {
            [query setObject:VLText([outbound objectForKey:@"security"]) ?: @"auto" forKey:@"encryption"];
            VLSetQueryValue(query, @"aid", [outbound objectForKey:@"alter_id"]);
        }
        VLAddProfileLine(type, host, port, credential, nil, query, name, lines);
    } else if ([type isEqualToString:@"hysteria2"]) {
        NSDictionary *obfs = VLDictionary([outbound objectForKey:@"obfs"]);
        VLSetQueryValue(query, @"sni", [tlsSettings objectForKey:@"server_name"]);
        if (VLTruthy([tlsSettings objectForKey:@"insecure"])) [query setObject:@"1" forKey:@"insecure"];
        VLSetQueryValue(query, @"obfs", [obfs objectForKey:@"type"]);
        VLSetQueryValue(query, @"obfs-password", [obfs objectForKey:@"password"]);
        VLSetQueryValue(query, @"obfs-min-packet-size", [obfs objectForKey:@"min_packet_size"]);
        VLSetQueryValue(query, @"obfs-max-packet-size", [obfs objectForKey:@"max_packet_size"]);
        NSMutableArray *hops = [NSMutableArray array];
        for (id range in VLArray([outbound objectForKey:@"server_ports"]) ?: [NSArray array])
            if (VLText(range).length) [hops addObject:[VLText(range) stringByReplacingOccurrencesOfString:@":" withString:@"-"]];
        if (hops.count) [query setObject:[hops componentsJoinedByString:@","] forKey:@"mport"];
        VLSetQueryValue(query, @"hopinterval", VLHopSeconds([outbound objectForKey:@"hop_interval"]));
        VLSetRate(query, @"upmbps", VLRate([outbound objectForKey:@"up_mbps"], 1e6, NO));
        VLSetRate(query, @"downmbps", VLRate([outbound objectForKey:@"down_mbps"], 1e6, NO));
        if (!port && hops.count) port = [NSNumber numberWithInteger:[[hops objectAtIndex:0] integerValue]];
        VLAddProfileLine(@"hysteria2", host, port, VLText([outbound objectForKey:@"password"]) ?: @"", nil, query, name, lines);
    } else if ([type isEqualToString:@"tuic"]) {
        VLSetQueryValue(query, @"sni", [tlsSettings objectForKey:@"server_name"]);
        VLSetQueryValue(query, @"alpn", [tlsSettings objectForKey:@"alpn"]);
        VLSetQueryValue(query, @"congestion_control", [outbound objectForKey:@"congestion_control"]);
        VLSetQueryValue(query, @"udp_relay_mode", [outbound objectForKey:@"udp_relay_mode"]);
        if (VLTruthy([tlsSettings objectForKey:@"disable_sni"])) [query setObject:@"1" forKey:@"disable_sni"];
        if (VLTruthy([tlsSettings objectForKey:@"insecure"])) [query setObject:@"1" forKey:@"allow_insecure"];
        VLAddProfileLine(@"tuic", host, port, VLText([outbound objectForKey:@"uuid"]), VLText([outbound objectForKey:@"password"]), query, name, lines);
    } else if ([type isEqualToString:@"shadowsocks"]) {
        NSString *plugin = VLText([outbound objectForKey:@"plugin"]);
        if (plugin.length) {
            NSString *pluginText = VLText([outbound objectForKey:@"plugin_opts"]);
            [query setObject:pluginText.length ? [NSString stringWithFormat:@"%@;%@", plugin, pluginText] : plugin forKey:@"plugin"];
        }
        id overTCP = [outbound objectForKey:@"udp_over_tcp"];
        if (VLTruthy(VLDictionary(overTCP) ? [overTCP objectForKey:@"enabled"] : overTCP)) [query setObject:@"1" forKey:@"uot"];
        VLAddProfileLine(@"ss", host, port, VLText([outbound objectForKey:@"method"]), VLText([outbound objectForKey:@"password"]), query, name, lines);
    } else if ([type isEqualToString:@"anytls"]) {
        VLSetQueryValue(query, @"sni", [tlsSettings objectForKey:@"server_name"]);
        VLSetQueryValue(query, @"alpn", [tlsSettings objectForKey:@"alpn"]);
        VLSetQueryValue(query, @"fp", [VLDictionary([tlsSettings objectForKey:@"utls"]) objectForKey:@"fingerprint"]);
        if (VLTruthy([reality objectForKey:@"enabled"])) {
            [query setObject:@"reality" forKey:@"security"];
            VLSetQueryValue(query, @"pbk", [reality objectForKey:@"public_key"]);
            VLSetQueryValue(query, @"sid", [reality objectForKey:@"short_id"]);
        }
        if (VLTruthy([tlsSettings objectForKey:@"insecure"])) [query setObject:@"1" forKey:@"insecure"];
        VLAddProfileLine(@"anytls", host, port, VLText([outbound objectForKey:@"password"]), nil, query, name, lines);
    } else if ([type isEqualToString:@"socks"]) {
        NSString *version = VLText([outbound objectForKey:@"version"]);
        if (!version.length || [version isEqualToString:@"5"])
            VLAddProfileLine(@"socks", host, port, VLText([outbound objectForKey:@"username"]), VLText([outbound objectForKey:@"password"]), query, name, lines);
    } else if ([type isEqualToString:@"http"]) {
        if (tls) VLSetQueryValue(query, @"sni", [tlsSettings objectForKey:@"server_name"]);
        if (tls && VLTruthy([tlsSettings objectForKey:@"insecure"])) [query setObject:@"1" forKey:@"allowinsecure"];
        VLAddProfileLine(tls ? @"https" : @"http", host, port, VLText([outbound objectForKey:@"username"]), VLText([outbound objectForKey:@"password"]), query, name, lines);
    }
}

static NSMutableDictionary *VLStreamQuery(NSDictionary *stream) {
    NSString *security = VLString([stream objectForKey:@"security"]) ?: @"none";
    NSDictionary *tls = VLDictionary([stream objectForKey:[security isEqualToString:@"reality"] ? @"realitySettings" : @"tlsSettings"]);
    NSMutableDictionary *query = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        security, @"security", VLString([stream objectForKey:@"network"]) ?: @"tcp", @"type", nil];
    NSDictionary *values = [NSDictionary dictionaryWithObjectsAndKeys:
        VLString([tls objectForKey:@"serverName"]) ?: @"", @"sni",
        VLString([tls objectForKey:@"publicKey"]) ?: VLString([tls objectForKey:@"password"]) ?: @"", @"pbk",
        VLString([tls objectForKey:@"shortId"]) ?: @"", @"sid",
        VLString([tls objectForKey:@"fingerprint"]) ?: @"chrome", @"fp", nil];
    [query addEntriesFromDictionary:values];
    NSArray *alpn = VLArray([tls objectForKey:@"alpn"]);
    for (id proto in alpn) if (!VLString(proto)) return nil;
    if (alpn.count) [query setObject:[alpn componentsJoinedByString:@","] forKey:@"alpn"];
    if ([[tls objectForKey:@"allowInsecure"] isKindOfClass:[NSNumber class]] && [[tls objectForKey:@"allowInsecure"] boolValue]) [query setObject:@"1" forKey:@"allowinsecure"];
    NSDictionary *tcp = VLDictionary([stream objectForKey:@"tcpSettings"]) ?: VLDictionary([stream objectForKey:@"rawSettings"]);
    NSString *headerType = VLString([VLDictionary([tcp objectForKey:@"header"]) objectForKey:@"type"]);
    if (headerType) [query setObject:headerType forKey:@"headertype"];
    NSDictionary *upgrade = VLDictionary([stream objectForKey:@"wsSettings"]) ?: VLDictionary([stream objectForKey:@"httpupgradeSettings"]);
    NSString *upgradePath = VLString([upgrade objectForKey:@"path"]);
    NSString *upgradeHost = VLString([upgrade objectForKey:@"host"]) ?: VLString([VLDictionary([upgrade objectForKey:@"headers"]) objectForKey:@"Host"]);
    if (upgradePath.length) [query setObject:upgradePath forKey:@"path"];
    NSString *heartbeat = VLText([VLDictionary([stream objectForKey:@"wsSettings"]) objectForKey:@"heartbeatPeriod"]);
    if ([heartbeat integerValue] > 0) [query setObject:heartbeat forKey:@"heartbeatperiod"];
    NSString *earlyData = VLText([upgrade objectForKey:@"ed"]) ?: VLText([upgrade objectForKey:@"maxEarlyData"]);
    if ([earlyData integerValue] > 0) [query setObject:earlyData forKey:@"ed"];
    if (upgradeHost.length) [query setObject:upgradeHost forKey:@"host"];
    NSDictionary *grpc = VLDictionary([stream objectForKey:@"grpcSettings"]);
    if (grpc) {
        NSString *serviceName = VLString([grpc objectForKey:@"serviceName"]);
        NSString *authority = VLString([grpc objectForKey:@"authority"]);
        if (serviceName.length) [query setObject:serviceName forKey:@"serviceName"];
        if (authority.length) [query setObject:authority forKey:@"authority"];
        if ([[grpc objectForKey:@"multiMode"] isKindOfClass:[NSNumber class]] && [[grpc objectForKey:@"multiMode"] boolValue]) [query setObject:@"multi" forKey:@"mode"];
        NSString *userAgent = VLString([grpc objectForKey:@"user_agent"]);
        if (userAgent.length) [query setObject:userAgent forKey:@"useragent"];
        NSString *idle = VLText([grpc objectForKey:@"idle_timeout"]);
        if ([idle integerValue] > 0) [query setObject:idle forKey:@"idletimeout"];
        NSString *health = VLText([grpc objectForKey:@"health_check_timeout"]);
        if ([health integerValue] > 0) [query setObject:health forKey:@"healthchecktimeout"];
        NSString *window = VLText([grpc objectForKey:@"initial_windows_size"]);
        if ([window integerValue] > 0) [query setObject:window forKey:@"initialwindowssize"];
        if (VLTruthy([grpc objectForKey:@"permit_without_stream"])) [query setObject:@"1" forKey:@"permitwithoutstream"];
    }
    NSDictionary *xhttp = VLDictionary([stream objectForKey:@"xhttpSettings"]) ?: VLDictionary([stream objectForKey:@"splithttpSettings"]);
    if (xhttp) {
        NSMutableDictionary *extra = [NSMutableDictionary dictionaryWithDictionary:VLDictionary([xhttp objectForKey:@"extra"]) ?: [NSDictionary dictionary]];
        for (NSString *key in xhttp) {
            if ([key isEqualToString:@"path"] || [key isEqualToString:@"host"] || [key isEqualToString:@"mode"] || [key isEqualToString:@"extra"]) continue;
            if (![extra objectForKey:key]) [extra setObject:[xhttp objectForKey:key] forKey:key];
        }
        NSString *xhttpPath = VLString([xhttp objectForKey:@"path"]);
        NSString *xhttpHost = VLString([xhttp objectForKey:@"host"]);
        NSString *xhttpMode = VLString([xhttp objectForKey:@"mode"]);
        if (xhttpPath.length) [query setObject:xhttpPath forKey:@"path"];
        if (xhttpHost.length) [query setObject:xhttpHost forKey:@"host"];
        if (xhttpMode.length) [query setObject:xhttpMode forKey:@"mode"];
        if (extra.count) {
            NSData *extraData = OGCoreJSONDataWithObject(extra, NULL);
            NSString *extraText = extraData ? [[[NSString alloc] initWithData:extraData encoding:NSUTF8StringEncoding] autorelease] : nil;
            if (extraText.length) [query setObject:extraText forKey:@"extra"];
        }
    }
    return query;
}

static NSArray *VLXrayProxyProtocols(void) {
    return [NSArray arrayWithObjects:@"vless", @"vmess", @"trojan", @"shadowsocks", @"socks", @"http", @"hysteria", nil];
}

static NSString *VLCertificatePin(id value) {
    if ([value isKindOfClass:[NSArray class]]) value = [value count] ? [value objectAtIndex:0] : nil;
    NSString *text = VLString(value);
    if (!text.length) return nil;
    text = [[[text componentsSeparatedByString:@","] objectAtIndex:0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSString *hex = [[text stringByReplacingOccurrencesOfString:@":" withString:@""] lowercaseString];
    uint8_t digest[32];
    if (hex.length == 64 && VLDecodeHexBytes([hex UTF8String], 64, digest, sizeof(digest))) return hex;
    size_t length = 0;
    if (!VLDecodeBase64Bytes([text UTF8String], [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding], digest, sizeof(digest), &length) || length != sizeof(digest)) return nil;
    NSMutableString *out = [NSMutableString stringWithCapacity:64];
    for (size_t i = 0; i < sizeof(digest); i++) [out appendFormat:@"%02x", digest[i]];
    return out;
}

static void VLAddXrayHysteria(NSDictionary *configuration, NSString *name, NSMutableArray *lines) {
    NSDictionary *settings = VLDictionary([configuration objectForKey:@"settings"]);
    NSArray *servers = VLArray([settings objectForKey:@"servers"]);
    NSDictionary *server = (servers.count ? VLDictionary([servers objectAtIndex:0]) : nil) ?: settings;
    NSDictionary *stream = VLDictionary([configuration objectForKey:@"streamSettings"]);
    NSDictionary *hysteria = VLDictionary([stream objectForKey:@"hysteriaSettings"]);
    NSString *version = VLText([settings objectForKey:@"version"]) ?: VLText([hysteria objectForKey:@"version"]);
    if (version.length && ![version isEqualToString:@"2"]) return;
    NSString *security = VLString([stream objectForKey:@"security"]) ?: @"tls";
    if (![security isEqualToString:@"tls"]) return;
    NSDictionary *tls = VLDictionary([stream objectForKey:@"tlsSettings"]);
    NSArray *users = VLArray([server objectForKey:@"users"]);
    NSDictionary *user = users.count ? VLDictionary([users objectAtIndex:0]) : nil;
    NSString *auth = VLText([hysteria objectForKey:@"auth"]) ?: VLText([hysteria objectForKey:@"password"]) ?: VLText([server objectForKey:@"auth"]) ?:
                     VLText([server objectForKey:@"password"]) ?: VLText([user objectForKey:@"auth"]) ?: VLText([user objectForKey:@"password"]) ?: @"";
    NSMutableDictionary *query = [NSMutableDictionary dictionary];
    VLSetQueryValue(query, @"sni", [tls objectForKey:@"serverName"]);
    NSArray *alpn = VLArray([tls objectForKey:@"alpn"]);
    if (alpn.count) VLSetQueryValue(query, @"alpn", [alpn componentsJoinedByString:@","]);
    if (VLTruthy([tls objectForKey:@"allowInsecure"]) || VLTruthy([tls objectForKey:@"insecure"])) [query setObject:@"1" forKey:@"insecure"];
    VLSetQueryValue(query, @"pinSHA256", VLCertificatePin([tls objectForKey:@"pinnedPeerCertSha256"] ?: [tls objectForKey:@"pinnedPeerCertificateSha256"] ?: [tls objectForKey:@"pinnedPeerCertificateChainSha256"]));
    NSMutableArray *masks = [NSMutableArray arrayWithArray:VLArray([stream objectForKey:@"udpmasks"]) ?: [NSArray array]];
    [masks addObjectsFromArray:VLArray([VLDictionary([stream objectForKey:@"finalmask"]) objectForKey:@"udp"]) ?: [NSArray array]];
    NSDictionary *hysteriaObfs = VLDictionary([hysteria objectForKey:@"obfs"]);
    if (hysteriaObfs) [masks addObject:hysteriaObfs];
    for (id value in masks) {
        NSDictionary *mask = VLDictionary(value);
        NSString *maskType = [VLString([mask objectForKey:@"type"]) lowercaseString];
        if (![maskType isEqualToString:@"salamander"] && ![maskType isEqualToString:@"gecko"]) continue;
        NSDictionary *maskSettings = VLDictionary([mask objectForKey:@"settings"]) ?: VLDictionary([mask objectForKey:maskType]);
        NSArray *packetSize = [VLText([maskSettings objectForKey:@"packetSize"]) componentsSeparatedByString:@"-"];
        VLSetQueryValue(query, @"obfs-password", [maskSettings objectForKey:@"password"] ?: [mask objectForKey:@"password"]);
        if ([[packetSize lastObject] integerValue] > 0) {
            maskType = @"gecko";
            VLSetQueryValue(query, @"obfs-min-packet-size", [packetSize objectAtIndex:0]);
            VLSetQueryValue(query, @"obfs-max-packet-size", [packetSize lastObject]);
        } else if ([maskType isEqualToString:@"gecko"]) {
            VLSetQueryValue(query, @"obfs-min-packet-size", [maskSettings objectForKey:@"minPacketSize"]);
            VLSetQueryValue(query, @"obfs-max-packet-size", [maskSettings objectForKey:@"maxPacketSize"]);
        }
        [query setObject:maskType forKey:@"obfs"];
        break;
    }
    NSDictionary *quic = VLDictionary([VLDictionary([stream objectForKey:@"finalmask"]) objectForKey:@"quicParams"]);
    NSString *congestion = [VLString([quic objectForKey:@"congestion"]) ?: VLString([hysteria objectForKey:@"congestion"]) lowercaseString];
    if (!congestion.length || [congestion hasSuffix:@"brutal"])
        VLSetRate(query, @"upmbps", VLRate([quic objectForKey:@"brutalUp"] ?: [hysteria objectForKey:@"up"], 1, NO));
    VLSetRate(query, @"downmbps", VLRate([quic objectForKey:@"brutalDown"] ?: [hysteria objectForKey:@"down"], 1, NO));
    NSDictionary *hop = VLDictionary([quic objectForKey:@"udpHop"]) ?: VLDictionary([hysteria objectForKey:@"udphop"]);
    VLSetQueryValue(query, @"mport", [hop objectForKey:@"port"] ?: [hop objectForKey:@"ports"]);
    VLSetQueryValue(query, @"hopinterval", VLHopSeconds([hop objectForKey:@"interval"]));
    id port = [server objectForKey:@"port"];
    if (!VLText(port).length && [[query objectForKey:@"mport"] integerValue] > 0) port = [NSNumber numberWithInteger:[[query objectForKey:@"mport"] integerValue]];
    VLAddProfileLine(@"hysteria2", VLString([server objectForKey:@"address"]), port, auth, nil, query, name, lines);
}

static void VLAddXrayOutbound(NSDictionary *configuration, NSString *name, NSMutableArray *lines);

static void VLAddJSONLines(id object, NSMutableArray *lines) {
    if ([object isKindOfClass:[NSArray class]]) {
        for (id entry in object) VLAddJSONLines(entry, lines);
        return;
    }
    NSDictionary *configuration = VLDictionary(object);
    NSArray *outbounds = VLArray([configuration objectForKey:@"outbounds"]);
    if (outbounds) {
        NSString *remarks = VLString([configuration objectForKey:@"remarks"]);
        if (!remarks.length) {
            for (id outbound in outbounds) VLAddJSONLines(VLDictionary(outbound) ? VLSingBoxOutboundWithDetour(outbound, outbounds) : outbound, lines);
            return;
        }
        NSDictionary *main = nil;
        for (id value in outbounds) {
            NSDictionary *outbound = VLDictionary(value);
            if (![VLXrayProxyProtocols() containsObject:VLString([outbound objectForKey:@"protocol"]) ?: @""]) continue;
            if (!main || [VLString([outbound objectForKey:@"tag"]) isEqualToString:@"proxy"]) main = outbound;
            if ([VLString([outbound objectForKey:@"tag"]) isEqualToString:@"proxy"]) break;
        }
        if (main) VLAddXrayOutbound(main, remarks, lines);
        return;
    }
    if (!VLString([configuration objectForKey:@"protocol"]) && VLString([configuration objectForKey:@"type"]) && [configuration objectForKey:@"server"]) {
        VLAddSingBoxOutbound(configuration, lines);
        return;
    }
    VLAddXrayOutbound(configuration, VLString([configuration objectForKey:@"remarks"]) ?: VLString([configuration objectForKey:@"tag"]), lines);
}

static void VLAddXrayOutbound(NSDictionary *configuration, NSString *name, NSMutableArray *lines) {
    NSString *protocol = VLString([configuration objectForKey:@"protocol"]);
    if (!protocol || ![VLXrayProxyProtocols() containsObject:protocol]) return;
    if ([protocol isEqualToString:@"hysteria"]) {
        VLAddXrayHysteria(configuration, name, lines);
        return;
    }
    NSDictionary *stream = VLDictionary([configuration objectForKey:@"streamSettings"]);
    NSMutableDictionary *streamQuery = VLStreamQuery(stream);
    if (!streamQuery) return;
    NSDictionary *settings = VLDictionary([configuration objectForKey:@"settings"]);
    BOOL usesVnext = [protocol isEqualToString:@"vless"] || [protocol isEqualToString:@"vmess"];
    NSArray *servers = VLArray([settings objectForKey:usesVnext ? @"vnext" : @"servers"]);
    if (!servers && [settings objectForKey:@"address"]) servers = [NSArray arrayWithObject:settings];
    for (id item in servers) {
        NSDictionary *server = VLDictionary(item);
        NSString *host = VLString([server objectForKey:@"address"]);
        id portValue = [server objectForKey:@"port"];
        if (!host.length || ![portValue isKindOfClass:[NSNumber class]]) continue;
        NSInteger port = [portValue integerValue];
        if (port < 1 || port > 65535 || [portValue doubleValue] != port) continue;
        NSString *authority = [NSString stringWithFormat:@"%@:%ld", VLURIHost(host), (long)port];
        NSString *fragment = VLEscape(name ?: host);
        NSArray *users = VLArray([server objectForKey:@"users"]);
        if (!users && usesVnext && [server objectForKey:@"id"]) users = [NSArray arrayWithObject:server];
        if ([protocol isEqualToString:@"vless"] || [protocol isEqualToString:@"vmess"]) {
            for (id userValue in users) {
                NSDictionary *user = VLDictionary(userValue);
                NSString *uuid = VLString([user objectForKey:@"id"]);
                if (!uuid.length) continue;
                NSMutableDictionary *query = [NSMutableDictionary dictionaryWithDictionary:streamQuery];
                if ([protocol isEqualToString:@"vless"]) {
                    [query setObject:VLString([user objectForKey:@"flow"]) ?: @"" forKey:@"flow"];
                    [query setObject:VLString([user objectForKey:@"encryption"]) ?: @"none" forKey:@"encryption"];
                } else {
                    [query setObject:VLString([user objectForKey:@"security"]) ?: @"auto" forKey:@"encryption"];
                    NSString *alterID = VLText([user objectForKey:@"alterId"]);
                    if (alterID.length) [query setObject:alterID forKey:@"aid"];
                }
                VLAddLine([NSString stringWithFormat:@"%@://%@@%@?%@#%@", protocol, VLEscape(uuid), authority, VLQueryString(query), fragment], lines);
            }
        } else if ([protocol isEqualToString:@"trojan"]) {
            NSString *password = VLString([server objectForKey:@"password"]);
            if (!password.length) continue;
            NSMutableDictionary *query = [NSMutableDictionary dictionaryWithDictionary:streamQuery];
            NSString *flow = VLString([server objectForKey:@"flow"]);
            if (flow.length) [query setObject:flow forKey:@"flow"];
            VLAddLine([NSString stringWithFormat:@"trojan://%@@%@?%@#%@", VLEscape(password), authority, VLQueryString(query), fragment], lines);
        } else if ([protocol isEqualToString:@"shadowsocks"]) {
            NSString *method = VLString([server objectForKey:@"method"]);
            NSString *password = VLString([server objectForKey:@"password"]);
            if (!method.length || !password.length) continue;
            BOOL plain = [[streamQuery objectForKey:@"type"] isEqualToString:@"tcp"] && [[streamQuery objectForKey:@"security"] isEqualToString:@"none"];
            VLAddLine([NSString stringWithFormat:@"ss://%@:%@@%@%@#%@", VLEscape(method), VLEscape(password), authority,
                       plain ? @"" : [@"?" stringByAppendingString:VLQueryString(streamQuery)], fragment], lines);
        } else {
            BOOL secure = [protocol isEqualToString:@"http"] && ![[streamQuery objectForKey:@"security"] isEqualToString:@"none"];
            NSString *scheme = [protocol isEqualToString:@"socks"] ? @"socks" : secure ? @"https" : @"http";
            NSString *credentials = @"";
            NSDictionary *user = users.count ? VLDictionary([users objectAtIndex:0]) : nil;
            NSString *username = VLString([user objectForKey:@"user"]);
            if (username.length) credentials = [NSString stringWithFormat:@"%@:%@@", VLEscape(username), VLEscape(VLString([user objectForKey:@"pass"]) ?: @"")];
            NSString *query = secure && [[streamQuery objectForKey:@"sni"] length] ? [@"?sni=" stringByAppendingString:VLEscape([streamQuery objectForKey:@"sni"])] : @"";
            VLAddLine([NSString stringWithFormat:@"%@://%@%@%@#%@", scheme, credentials, authority, query, fragment], lines);
        }
    }
}

static NSDictionary *VLParseQuery(NSString *query) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *pair in [query componentsSeparatedByString:@"&"]) {
        if (!pair.length) continue;
        NSRange eq = [pair rangeOfString:@"="];
        if (eq.location == NSNotFound) {
            [out setObject:@"" forKey:[pair lowercaseString]];
            continue;
        }
        NSString *k = [VLUnescape([pair substringToIndex:eq.location]) lowercaseString];
        NSString *v = VLUnescape([pair substringFromIndex:eq.location + 1]);
        if (k.length) [out setObject:v ?: @"" forKey:k];
    }
    return out;
}

static NSArray *VLWireGuardKeys(void) {
    return [NSArray arrayWithObjects:@"address", @"dns", @"mtu", @"jc", @"jmin", @"jmax", @"s1", @"s2", @"s3", @"s4",
            @"h1", @"h2", @"h3", @"h4", @"i1", @"i2", @"i3", @"i4", @"i5", @"publickey", @"presharedkey", @"reserved", nil];
}

static NSString *VLWireGuardLineFromINI(NSString *text, NSString *name) {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    NSString *section = @"";
    for (NSString *rawLine in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *line = [rawLine stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([line hasPrefix:@"#"]) {
            NSRange clientID = [line rangeOfString:@"ClientID" options:NSCaseInsensitiveSearch];
            NSRange equals = [line rangeOfString:@"="];
            if (clientID.location != NSNotFound && equals.location != NSNotFound && equals.location > clientID.location)
                [values setObject:[[line substringFromIndex:equals.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] forKey:@"reserved"];
            continue;
        }
        if ([line hasPrefix:@"["] && [line hasSuffix:@"]"]) {
            section = [[line substringWithRange:NSMakeRange(1, line.length - 2)] lowercaseString];
            continue;
        }
        NSRange equals = [line rangeOfString:@"="];
        if (equals.location == NSNotFound) continue;
        NSString *key = [[[line substringToIndex:equals.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
        NSString *value = [[line substringFromIndex:equals.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([section isEqualToString:@"interface"] && [key isEqualToString:@"privatekey"]) [values setObject:value forKey:@"privatekey"];
        else if ([section isEqualToString:@"peer"] && [key isEqualToString:@"endpoint"]) [values setObject:value forKey:@"endpoint"];
        else if (([section isEqualToString:@"interface"] || [section isEqualToString:@"peer"]) && [VLWireGuardKeys() containsObject:key] && value.length)
            [values setObject:value forKey:key];
    }
    NSString *privateKey = [values objectForKey:@"privatekey"];
    NSString *endpoint = [values objectForKey:@"endpoint"];
    if (!privateKey.length || !endpoint.length) return nil;
    NSMutableDictionary *query = [NSMutableDictionary dictionary];
    for (NSString *key in VLWireGuardKeys()) if ([values objectForKey:key]) [query setObject:[values objectForKey:key] forKey:key];
    NSRange colon = [endpoint rangeOfString:@":" options:NSBackwardsSearch];
    NSString *fragment = name.length ? name : colon.location != NSNotFound ? [endpoint substringToIndex:colon.location] : endpoint;
    return [NSString stringWithFormat:@"wireguard://%@@%@?%@#%@", VLEscape(privateKey), endpoint, VLQueryString(query), VLEscape(fragment)];
}

static void VLAddWireGuardText(NSString *text, NSString *name, NSMutableArray *lines) {
    NSRange interface = [text rangeOfString:@"[Interface]" options:NSCaseInsensitiveSearch];
    while (interface.location != NSNotFound) {
        NSUInteger start = interface.location;
        NSRange next = [text rangeOfString:@"[Interface]" options:NSCaseInsensitiveSearch range:NSMakeRange(start + interface.length, text.length - start - interface.length)];
        NSUInteger commentStart = start;
        while (commentStart > 0) {
            NSRange previousLine = [text lineRangeForRange:NSMakeRange(commentStart - 1, 0)];
            NSString *previous = [[text substringWithRange:previousLine] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (![previous hasPrefix:@"#"] && previous.length) break;
            commentStart = previousLine.location;
        }
        NSUInteger end = next.location == NSNotFound ? text.length : next.location;
        NSString *line = VLWireGuardLineFromINI([text substringWithRange:NSMakeRange(commentStart, end - commentStart)], name);
        if (line) VLAddLine(line, lines);
        interface = next;
    }
}

static void VLAddAmneziaDocument(NSDictionary *root, NSMutableArray *lines) {
    NSString *name = VLString([root objectForKey:@"description"]);
    for (id containerValue in VLArray([root objectForKey:@"containers"])) {
        NSDictionary *container = VLDictionary(containerValue);
        for (NSString *key in container) {
            NSString *lastConfig = VLString([VLDictionary([container objectForKey:key]) objectForKey:@"last_config"]);
            id parsed = lastConfig ? OGCoreJSONObjectWithData([lastConfig dataUsingEncoding:NSUTF8StringEncoding], NULL) : nil;
            NSString *wireGuardText = VLString([VLDictionary(parsed) objectForKey:@"config"]);
            if (wireGuardText && [wireGuardText rangeOfString:@"[Interface]" options:NSCaseInsensitiveSearch].location != NSNotFound)
                VLAddWireGuardText(wireGuardText, name, lines);
            else if (parsed) VLAddJSONLines(parsed, lines);
        }
    }
}

static void VLAddAmneziaLines(NSString *text, NSMutableArray *lines) {
    NSDictionary *root = [AWGBundle documentFromText:text];
    if (root) VLAddAmneziaDocument(root, lines);
}

static NSArray *VLSurgeFields(NSString *text) {
    NSMutableArray *fields = [NSMutableArray array];
    NSMutableString *current = [NSMutableString string];
    BOOL quoted = NO;
    NSInteger depth = 0;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c == '"') quoted = !quoted;
        else if (!quoted && c == '(') depth++;
        else if (!quoted && c == ')' && depth > 0) depth--;
        if (c == ',' && !quoted && depth == 0) {
            [fields addObject:[current stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
            [current setString:@""];
            continue;
        }
        [current appendFormat:@"%C", c];
    }
    NSString *last = [current stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (last.length || fields.count) [fields addObject:last];
    return fields;
}

static NSString *VLSurgeUnquote(NSString *value) {
    NSString *text = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (text.length >= 2 && [text hasPrefix:@"\""] && [text hasSuffix:@"\""]) return [text substringWithRange:NSMakeRange(1, text.length - 2)];
    return text;
}

static NSMutableDictionary *VLSurgeOptions(NSArray *fields, NSUInteger start, NSMutableArray *positional) {
    NSMutableDictionary *options = [NSMutableDictionary dictionary];
    for (NSUInteger i = start; i < fields.count; i++) {
        NSString *field = [fields objectAtIndex:i];
        NSRange equals = [field rangeOfString:@"="];
        if (equals.location == NSNotFound) {
            if (positional) [positional addObject:VLSurgeUnquote(field)];
            continue;
        }
        NSString *key = [[[field substringToIndex:equals.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
        if (key.length) [options setObject:VLSurgeUnquote([field substringFromIndex:equals.location + 1]) forKey:key];
    }
    return options;
}

static NSString *VLSurgeWireGuardLine(NSDictionary *section, NSString *name) {
    NSDictionary *peer = nil;
    NSString *peerText = [section objectForKey:@"peer"];
    if (peerText.length >= 2 && [peerText hasPrefix:@"("] && [peerText hasSuffix:@")"])
        peer = VLSurgeOptions(VLSurgeFields([peerText substringWithRange:NSMakeRange(1, peerText.length - 2)]), 0, nil);
    NSString *privateKey = [section objectForKey:@"private-key"], *endpoint = [peer objectForKey:@"endpoint"];
    if (!privateKey.length || !endpoint.length) return nil;
    NSMutableString *ini = [NSMutableString stringWithFormat:@"[Interface]\nPrivateKey = %@\n", privateKey];
    NSMutableArray *addresses = [NSMutableArray array];
    for (NSString *key in [NSArray arrayWithObjects:@"self-ip", @"self-ip-v6", nil]) if ([[section objectForKey:key] length]) [addresses addObject:[section objectForKey:key]];
    if (addresses.count) [ini appendFormat:@"Address = %@\n", [addresses componentsJoinedByString:@", "]];
    if ([[section objectForKey:@"dns-server"] length]) [ini appendFormat:@"DNS = %@\n", [section objectForKey:@"dns-server"]];
    if ([[section objectForKey:@"mtu"] length]) [ini appendFormat:@"MTU = %@\n", [section objectForKey:@"mtu"]];
    NSString *clientID = [peer objectForKey:@"client-id"];
    NSArray *clientParts = [clientID componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/,"]];
    if (clientParts.count == 3) {
        uint8_t bytes[3];
        for (NSUInteger i = 0; i < 3; i++) bytes[i] = (uint8_t)[[clientParts objectAtIndex:i] intValue];
        clientID = [AWGCrypto base64Encode:[NSData dataWithBytes:bytes length:3]];
    }
    if (clientID.length) [ini appendFormat:@"# ClientID = %@\n", clientID];
    [ini appendFormat:@"[Peer]\nEndpoint = %@\n", endpoint];
    if ([[peer objectForKey:@"public-key"] length]) [ini appendFormat:@"PublicKey = %@\n", [peer objectForKey:@"public-key"]];
    if ([[peer objectForKey:@"preshared-key"] length]) [ini appendFormat:@"PresharedKey = %@\n", [peer objectForKey:@"preshared-key"]];
    return VLWireGuardLineFromINI(ini, name);
}

static BOOL VLLooksLikeSurge(NSString *body) {
    for (NSString *raw in [body componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([line caseInsensitiveCompare:@"[Proxy]"] == NSOrderedSame) return YES;
    }
    return NO;
}

static void VLAddSurgeText(NSString *body, NSMutableArray *lines) {
    NSMutableArray *proxies = [NSMutableArray array];
    NSMutableDictionary *wireGuard = [NSMutableDictionary dictionary];
    NSString *section = @"";
    for (NSString *raw in [body componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (!line.length || [line hasPrefix:@"#"] || [line hasPrefix:@";"] || [line hasPrefix:@"//"]) continue;
        if ([line hasPrefix:@"["] && [line hasSuffix:@"]"]) {
            section = [line substringWithRange:NSMakeRange(1, line.length - 2)];
            continue;
        }
        NSRange equals = [line rangeOfString:@"="];
        if (equals.location == NSNotFound) continue;
        NSString *key = [[line substringToIndex:equals.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *value = [[line substringFromIndex:equals.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([section caseInsensitiveCompare:@"Proxy"] == NSOrderedSame) {
            [proxies addObject:[NSArray arrayWithObjects:key, value, nil]];
        } else if ([[section lowercaseString] hasPrefix:@"wireguard "]) {
            NSString *sectionName = [[section substringFromIndex:10] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSMutableDictionary *values = [wireGuard objectForKey:sectionName];
            if (!values) {
                values = [NSMutableDictionary dictionary];
                [wireGuard setObject:values forKey:sectionName];
            }
            [values setObject:VLSurgeUnquote(value) forKey:[key lowercaseString]];
        }
    }
    for (NSArray *entry in proxies) {
        NSString *name = [entry objectAtIndex:0];
        NSArray *fields = VLSurgeFields([entry objectAtIndex:1]);
        if (fields.count < 1) continue;
        NSString *type = [[fields objectAtIndex:0] lowercaseString];
        if ([type isEqualToString:@"wireguard"]) {
            NSDictionary *options = VLSurgeOptions(fields, 1, nil);
            NSDictionary *values = [wireGuard objectForKey:[options objectForKey:@"section-name"] ?: @""];
            NSString *wireGuardLine = values ? VLSurgeWireGuardLine(values, name) : nil;
            if (wireGuardLine) VLAddLine(wireGuardLine, lines);
            continue;
        }
        if (fields.count < 3) continue;
        NSMutableArray *positional = [NSMutableArray array];
        NSMutableDictionary *options = VLSurgeOptions(fields, 3, positional);
        NSMutableDictionary *proxy = [NSMutableDictionary dictionary];
        NSString *user = positional.count > 0 ? [positional objectAtIndex:0] : nil;
        NSString *pass = positional.count > 1 ? [positional objectAtIndex:1] : nil;
        [proxy setObject:name forKey:@"name"];
        [proxy setObject:[fields objectAtIndex:1] forKey:@"server"];
        [proxy setObject:[fields objectAtIndex:2] forKey:@"port"];
        if ([options objectForKey:@"sni"]) [proxy setObject:[options objectForKey:@"sni"] forKey:@"sni"];
        if ([options objectForKey:@"skip-cert-verify"]) [proxy setObject:[options objectForKey:@"skip-cert-verify"] forKey:@"skip-cert-verify"];
        if ([options objectForKey:@"alpn"]) [proxy setObject:[options objectForKey:@"alpn"] forKey:@"alpn"];
        if ([options objectForKey:@"shadow-tls-password"]) {
            NSString *shadow = VLShadowTLSText([options objectForKey:@"shadow-tls-sni"] ?: [options objectForKey:@"sni"], [options objectForKey:@"shadow-tls-password"], [options objectForKey:@"shadow-tls-version"], @"1");
            if (shadow) [proxy setObject:shadow forKey:@"shadow-tls"];
        }
        if (VLTruthy([options objectForKey:@"ws"])) {
            NSMutableDictionary *ws = [NSMutableDictionary dictionary];
            if ([options objectForKey:@"ws-path"]) [ws setObject:[options objectForKey:@"ws-path"] forKey:@"path"];
            for (NSString *header in [[options objectForKey:@"ws-headers"] componentsSeparatedByString:@"|"]) {
                NSRange colon = [header rangeOfString:@":"];
                if (colon.location == NSNotFound) continue;
                NSString *headerName = [[header substringToIndex:colon.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if ([headerName caseInsensitiveCompare:@"Host"] != NSOrderedSame) continue;
                [ws setObject:[NSDictionary dictionaryWithObject:VLSurgeUnquote([header substringFromIndex:colon.location + 1]) forKey:@"Host"] forKey:@"headers"];
            }
            [proxy setObject:@"ws" forKey:@"network"];
            [proxy setObject:ws forKey:@"ws-opts"];
        }
        if ([type isEqualToString:@"vmess"] || [type isEqualToString:@"vless"]) {
            NSString *uuid = [options objectForKey:@"username"] ?: [options objectForKey:@"uuid"] ?: [options objectForKey:@"password"] ?: (pass.length ? pass : user);
            NSString *cipher = [options objectForKey:@"encrypt-method"] ?: (pass.length && user.length ? user : nil);
            if (!uuid.length) continue;
            [proxy setObject:type forKey:@"type"];
            [proxy setObject:uuid forKey:@"uuid"];
            if (cipher.length && [type isEqualToString:@"vmess"]) [proxy setObject:cipher forKey:@"cipher"];
            if ([options objectForKey:@"flow"]) [proxy setObject:[options objectForKey:@"flow"] forKey:@"flow"];
            if (VLTruthy([options objectForKey:@"tls"]) || VLTruthy([options objectForKey:@"over-tls"])) [proxy setObject:@"true" forKey:@"tls"];
        } else if ([type isEqualToString:@"trojan"]) {
            NSString *password = [options objectForKey:@"password"] ?: user;
            if (!password.length) continue;
            [proxy setObject:@"trojan" forKey:@"type"];
            [proxy setObject:password forKey:@"password"];
        } else if ([type isEqualToString:@"anytls"]) {
            NSString *password = [options objectForKey:@"password"] ?: user;
            if (!password.length) continue;
            [proxy setObject:@"anytls" forKey:@"type"];
            [proxy setObject:password forKey:@"password"];
        } else if ([type isEqualToString:@"ss"] || [type isEqualToString:@"shadowsocks"]) {
            NSString *cipher = [options objectForKey:@"encrypt-method"] ?: [options objectForKey:@"method"] ?: user;
            NSString *password = [options objectForKey:@"password"] ?: pass;
            if (!cipher.length || !password.length) continue;
            [proxy setObject:@"ss" forKey:@"type"];
            [proxy setObject:cipher forKey:@"cipher"];
            [proxy setObject:password forKey:@"password"];
            if ([[options objectForKey:@"obfs"] length]) {
                [proxy setObject:@"obfs" forKey:@"plugin"];
                NSMutableDictionary *pluginOptions = [NSMutableDictionary dictionaryWithObject:[options objectForKey:@"obfs"] forKey:@"mode"];
                if ([options objectForKey:@"obfs-host"]) [pluginOptions setObject:[options objectForKey:@"obfs-host"] forKey:@"host"];
                [proxy setObject:pluginOptions forKey:@"plugin-opts"];
            }
        } else if ([type isEqualToString:@"socks5"] || [type isEqualToString:@"socks5-tls"] || [type isEqualToString:@"http"] || [type isEqualToString:@"https"]) {
            BOOL secure = [type hasSuffix:@"-tls"] || [type isEqualToString:@"https"];
            [proxy setObject:[type hasPrefix:@"socks5"] ? @"socks5" : @"http" forKey:@"type"];
            if (secure) [proxy setObject:@"true" forKey:@"tls"];
            NSString *username = [options objectForKey:@"username"] ?: user;
            NSString *password = [options objectForKey:@"password"] ?: pass;
            if (username.length) [proxy setObject:username forKey:@"username"];
            if (password.length) [proxy setObject:password forKey:@"password"];
        } else if ([type isEqualToString:@"hysteria2"] || [type isEqualToString:@"hy2"]) {
            NSString *password = [options objectForKey:@"password"] ?: user;
            if (!password.length) continue;
            [proxy setObject:@"hysteria2" forKey:@"type"];
            [proxy setObject:password forKey:@"password"];
            NSString *ports = [options objectForKey:@"port-hopping"] ?: [options objectForKey:@"ports"];
            if (ports.length) [proxy setObject:[ports stringByReplacingOccurrencesOfString:@";" withString:@","] forKey:@"ports"];
            NSString *interval = [options objectForKey:@"port-hopping-interval"] ?: [options objectForKey:@"hop-interval"];
            if (interval.length) [proxy setObject:interval forKey:@"hop-interval"];
            if ([[options objectForKey:@"salamander-password"] length]) {
                [proxy setObject:@"salamander" forKey:@"obfs"];
                [proxy setObject:[options objectForKey:@"salamander-password"] forKey:@"obfs-password"];
            } else if ([[options objectForKey:@"obfs"] length]) {
                [proxy setObject:[options objectForKey:@"obfs"] forKey:@"obfs"];
                if ([options objectForKey:@"obfs-password"]) [proxy setObject:[options objectForKey:@"obfs-password"] forKey:@"obfs-password"];
            }
            if ([options objectForKey:@"server-cert-fingerprint-sha256"]) [proxy setObject:[options objectForKey:@"server-cert-fingerprint-sha256"] forKey:@"fingerprint"];
        } else continue;
        VLAddClashProxy(proxy, lines);
    }
}

static BOOL VLParseHostPort(NSString *hostPort, NSInteger defaultPort, NSString **hostOut, uint16_t *portOut) {
    if ([hostPort hasSuffix:@"/"]) hostPort = [hostPort substringToIndex:hostPort.length - 1];
    NSString *host = hostPort;
    NSString *portText = nil;
    NSRange colon = [hostPort rangeOfString:@":" options:NSBackwardsSearch];
    NSRange bracket = [hostPort rangeOfString:@"]" options:NSBackwardsSearch];
    if (colon.location != NSNotFound && (bracket.location == NSNotFound || colon.location > bracket.location)) {
        host = [hostPort substringToIndex:colon.location];
        portText = [hostPort substringFromIndex:colon.location + 1];
    } else if (defaultPort <= 0) {
        return NO;
    }
    BOOL bracketed = [host hasPrefix:@"["] && [host hasSuffix:@"]"] && host.length > 2;
    if (bracketed) host = [host substringWithRange:NSMakeRange(1, host.length - 2)];
    struct in6_addr ipv6;
    if ([host rangeOfString:@":"].location != NSNotFound && (!bracketed || inet_pton(AF_INET6, [host UTF8String], &ipv6) != 1)) return NO;
    if ([host rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location != NSNotFound) return NO;
    if ([host rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@" /?#@[]\\\r\n\t"]].location != NSNotFound) return NO;
    int port = (int)defaultPort;
    if (portText) {
        if (!portText.length || [portText rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location != NSNotFound) return NO;
        NSScanner *portScanner = [NSScanner scannerWithString:portText];
        if (![portScanner scanInt:&port] || !portScanner.isAtEnd) return NO;
    }
    if (!host.length || port <= 0 || port > 65535) return NO;
    *hostOut = host;
    *portOut = (uint16_t)port;
    return YES;
}

static NSString *VLSplitURI(NSString *rest, NSString **fragment, NSDictionary **query, NSString **userInfo) {
    NSRange hash = [rest rangeOfString:@"#"];
    if (hash.location != NSNotFound) {
        *fragment = VLUnescape([rest substringFromIndex:hash.location + 1]);
        rest = [rest substringToIndex:hash.location];
    }
    NSRange question = [rest rangeOfString:@"?"];
    if (question.location != NSNotFound) {
        *query = VLParseQuery([rest substringFromIndex:question.location + 1]);
        rest = [rest substringToIndex:question.location];
    }
    NSRange at = [rest rangeOfString:@"@" options:NSBackwardsSearch];
    if (at.location != NSNotFound) {
        *userInfo = [rest substringToIndex:at.location];
        rest = [rest substringFromIndex:at.location + 1];
    }
    return rest;
}

static NSString *VLDecodeBase64Text(NSString *text) {
    NSData *decoded = VLDecodeBase64(text);
    NSString *string = decoded ? [[[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding] autorelease] : nil;
    return [string rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location == NSNotFound ? string : nil;
}

static BOOL VLValidUUID(NSString *text) {
    uint8_t probe[VL_UUID_LEN];
    return text.length && [text rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location == NSNotFound &&
        VLParseUUID([text UTF8String], probe) == VLESSOk;
}

@implementation VLESSConfig

+ (instancetype)configFromURI:(NSString *)uri {
    if (![uri isKindOfClass:[NSString class]] || uri.length > 16384) return nil;
    NSString *s = [uri stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSRange separator = [s rangeOfString:@"://"];
    if (separator.location == NSNotFound) return nil;
    NSString *scheme = [[s substringToIndex:separator.location] lowercaseString];
    NSString *rest = [s substringFromIndex:separator.location + 3];

    VLESSConfig *c = [[[VLESSConfig alloc] init] autorelease];
    BOOL parsed = NO;
    if ([scheme isEqualToString:@"vless"]) parsed = [c parseStandardURI:rest protocol:VLProtocolVLESS];
    else if ([scheme isEqualToString:@"trojan"]) parsed = [c parseStandardURI:rest protocol:VLProtocolTrojan];
    else if ([scheme isEqualToString:@"vmess"]) parsed = [c parseVMessURI:rest];
    else if ([scheme isEqualToString:@"ss"]) parsed = [c parseShadowsocksURI:rest];
    else if ([scheme isEqualToString:@"socks"] || [scheme isEqualToString:@"socks5"] || [scheme isEqualToString:@"socks5h"])
        parsed = [c parseProxyURI:rest protocol:VLProtocolSOCKS secure:NO];
    else if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"])
        parsed = [c parseProxyURI:rest protocol:VLProtocolHTTP secure:[scheme isEqualToString:@"https"]];
    else if ([scheme isEqualToString:@"wireguard"] || [scheme isEqualToString:@"wg"]) parsed = [c parseWireGuardURI:rest];
    else if ([scheme isEqualToString:@"hysteria2"] || [scheme isEqualToString:@"hy2"]) parsed = [c parseHysteriaURI:rest];
    else if ([scheme isEqualToString:@"tuic"]) parsed = [c parseTUICURI:rest];
    else if ([scheme isEqualToString:@"anytls"]) parsed = [c parseAnyTLSURI:rest];
    if (!parsed) return nil;
    c.identityLine = [self identityOfLine:s];

    if (!c.name.length) c.name = [NSString stringWithFormat:@"%@:%u", c.host, c.port];
    return c;
}

- (void)applyShadowTLS:(NSString *)text {
    self.shadowTLSVersion = 0;
    if (!text.length) return;
    NSData *data = VLDecodeBase64(text);
    NSDictionary *values = data ? VLDictionary(OGCoreJSONObjectWithData(data, NULL)) : nil;
    NSString *version = VLText([values objectForKey:@"version"]), *port = VLText([values objectForKey:@"port"]);
    self.shadowTLSHost = VLText([values objectForKey:@"host"]) ?: VLText([values objectForKey:@"sni"]) ?: @"";
    self.shadowTLSPassword = VLText([values objectForKey:@"password"]) ?: @"";
    self.shadowTLSAddress = VLText([values objectForKey:@"address"]) ?: @"";
    if (port.length || self.shadowTLSAddress.length) {
        NSString *address = nil;
        uint16_t number = 0;
        if (!VLParseHostPort([NSString stringWithFormat:@"%@:%@", VLURIHost(self.shadowTLSAddress.length ? self.shadowTLSAddress : self.host),
                             port.length ? port : [NSString stringWithFormat:@"%u", self.port]], 0, &address, &number)) {
            self.shadowTLSVersion = VLShadowTLSVersionInvalid;
            return;
        }
        self.shadowTLSAddress = address;
        self.shadowTLSPort = number;
    }
    NSInteger number = version.length ? [version integerValue] : VLShadowTLSVersionSigned;
    self.shadowTLSVersion = values && number > 0 ? number : VLShadowTLSVersionInvalid;
}

- (void)applyQuery:(NSDictionary *)q defaultSecurity:(NSString *)defaultSecurity {
    NSString *security = [[q objectForKey:@"security"] lowercaseString];
    if (!security.length) security = defaultSecurity;
    if ([security isEqualToString:@"reality"]) self.security = VLSecurityReality;
    else if ([security isEqualToString:@"tls"]) self.security = VLSecurityTLS;
    else if ([security isEqualToString:@"none"]) self.security = VLSecurityNone;
    else self.security = VLSecurityUnknown;

    NSString *type = [[q objectForKey:@"type"] lowercaseString];
    if (!type.length) type = @"tcp";
    if ([type isEqualToString:@"ws"]) self.transport = VLTransportWS;
    else if ([type isEqualToString:@"xhttp"] || [type isEqualToString:@"splithttp"]) self.transport = VLTransportXHTTP;
    else if ([type isEqualToString:@"grpc"]) self.transport = VLTransportGRPC;
    else if ([type isEqualToString:@"httpupgrade"]) self.transport = VLTransportHTTPUpgrade;
    else if ([type isEqualToString:@"tcp"] || [type isEqualToString:@"raw"]) self.transport = VLTransportTCP;
    else self.transport = VLTransportUnknown;

    NSString *serverName = [q objectForKey:@"sni"];
    if (!serverName.length) serverName = [q objectForKey:@"peer"];
    self.sni         = serverName.length ? serverName : self.host;
    self.flow        = [q objectForKey:@"flow"] ?: @"";
    self.packetEncoding = [[q objectForKey:@"packetencoding"] lowercaseString] ?: @"";
    self.encryption  = [q objectForKey:@"encryption"] ?: @"none";
    self.headerType  = [[q objectForKey:@"headertype"] length] ? [q objectForKey:@"headertype"] : @"none";
    self.path        = [q objectForKey:@"path"] ?: @"/";
    self.earlyData   = [[q objectForKey:@"ed"] integerValue];
    NSRange pathQuery = [self.path rangeOfString:@"?"];
    if (pathQuery.location != NSNotFound) {
        NSMutableArray *kept = [NSMutableArray array];
        for (NSString *pair in [[self.path substringFromIndex:pathQuery.location + 1] componentsSeparatedByString:@"&"]) {
            if ([pair hasPrefix:@"ed="]) self.earlyData = [[pair substringFromIndex:3] integerValue];
            else if (pair.length) [kept addObject:pair];
        }
        NSString *base = [self.path substringToIndex:pathQuery.location];
        self.path = kept.count ? [NSString stringWithFormat:@"%@?%@", base, [kept componentsJoinedByString:@"&"]] : base;
    }
    if (self.earlyData < 0) self.earlyData = 0;
    self.earlyDataHeader = [[q objectForKey:@"eh"] length] ? [q objectForKey:@"eh"] : @"Sec-WebSocket-Protocol";
    self.heartbeatPeriod = MAX(0, [[q objectForKey:@"heartbeatperiod"] integerValue]);
    self.hostHeader  = [q objectForKey:@"host"] ?: @"";
    self.publicKey   = [q objectForKey:@"pbk"] ?: @"";
    self.shortID     = [q objectForKey:@"sid"] ?: @"";
    self.fingerprint = [q objectForKey:@"fp"] ?: @"chrome";
    self.xrayVersion = [q objectForKey:@"xver"] ?: @"";
    NSString *alpn = [q objectForKey:@"alpn"];
    self.alpn = alpn.length ? [alpn componentsSeparatedByString:@","] : nil;
    NSString *insecure = [q objectForKey:@"allowinsecure"] ?: [q objectForKey:@"insecure"];
    self.allowInsecure = [insecure isEqualToString:@"1"] || [[insecure lowercaseString] isEqualToString:@"true"];
    self.serviceName = [q objectForKey:@"servicename"] ?: @"";
    self.authority   = [q objectForKey:@"authority"] ?: @"";
    self.grpcUserAgent = [q objectForKey:@"useragent"] ?: [q objectForKey:@"user_agent"] ?: @"";
    self.grpcIdleTimeout = [([q objectForKey:@"idletimeout"] ?: [q objectForKey:@"idle_timeout"]) integerValue];
    self.grpcHealthCheckTimeout = [([q objectForKey:@"healthchecktimeout"] ?: [q objectForKey:@"health_check_timeout"]) integerValue];
    self.grpcInitialWindowSize = [([q objectForKey:@"initialwindowssize"] ?: [q objectForKey:@"initial_windows_size"]) integerValue];
    self.grpcPermitWithoutStream = VLTruthy([q objectForKey:@"permitwithoutstream"] ?: [q objectForKey:@"permit_without_stream"]);
    self.mode        = [[q objectForKey:@"mode"] lowercaseString] ?: @"";
    self.udpOverTCP  = VLTruthy([q objectForKey:@"uot"] ?: [q objectForKey:@"udp-over-tcp"]);
    [self applyShadowTLS:[q objectForKey:@"shadow-tls"]];
    NSString *extraText = [q objectForKey:@"extra"];
    if (extraText.length) {
        NSData *extraData = [extraText dataUsingEncoding:NSUTF8StringEncoding];
        self.extra = extraData ? VLDictionary(OGCoreJSONObjectWithData(extraData, NULL)) : nil;
        self.extraInvalid = self.extra == nil;
    }
}

- (BOOL)parseStandardURI:(NSString *)rest protocol:(VLProtocol)protocol {
    NSString *fragment = nil, *userInfo = nil;
    NSDictionary *q = nil;
    NSString *hostPort = VLSplitURI(rest, &fragment, &q, &userInfo);
    if (!userInfo) return NO;
    NSString *credential = VLUnescape(userInfo);
    NSString *host = nil;
    uint16_t port = 0;
    if (!VLParseHostPort(hostPort, 0, &host, &port)) return NO;
    self.protocol = protocol;
    self.name = fragment;
    self.host = host;
    self.port = port;
    [self applyQuery:q defaultSecurity:protocol == VLProtocolTrojan ? @"tls" : @"none"];
    if (protocol == VLProtocolTrojan) {
        if (!credential.length) return NO;
        self.password = credential;
        return YES;
    }
    if (!VLValidUUID(credential)) return NO;
    self.uuid = credential;
    if (protocol == VLProtocolVMess) {
        self.method = [[q objectForKey:@"encryption"] lowercaseString] ?: [[q objectForKey:@"scy"] lowercaseString] ?: @"auto";
        self.encryption = @"none";
        self.alterID = [[q objectForKey:@"aid"] integerValue];
    }
    return YES;
}

- (BOOL)parseVMessURI:(NSString *)rest {
    NSString *encoded = rest;
    NSRange hash = [encoded rangeOfString:@"#"];
    if (hash.location != NSNotFound) encoded = [encoded substringToIndex:hash.location];
    if ([encoded rangeOfString:@"@"].location != NSNotFound) return [self parseStandardURI:rest protocol:VLProtocolVMess];
    NSString *text = VLDecodeBase64Text(VLUnescape(encoded));
    NSDictionary *object = text ? VLDictionary(OGCoreJSONObjectWithData([text dataUsingEncoding:NSUTF8StringEncoding], NULL)) : nil;
    NSString *host = VLText([object objectForKey:@"add"]);
    NSString *portText = VLText([object objectForKey:@"port"]);
    NSString *uuid = VLText([object objectForKey:@"id"]);
    if (!host.length || !portText.length || !VLValidUUID(uuid)) return NO;
    NSString *parsedHost = nil;
    uint16_t port = 0;
    if (!VLParseHostPort([NSString stringWithFormat:@"%@:%@", VLURIHost(host), portText], 0, &parsedHost, &port)) return NO;
    NSString *network = [VLText([object objectForKey:@"net"]) lowercaseString];
    if (!network.length) network = @"tcp";
    NSString *type = VLText([object objectForKey:@"type"]) ?: @"";
    NSString *path = VLText([object objectForKey:@"path"]) ?: @"";
    NSString *hostHeader = VLText([object objectForKey:@"host"]) ?: @"";
    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    [q setObject:network forKey:@"type"];
    [q setObject:[VLText([object objectForKey:@"tls"]) lowercaseString] ?: @"" forKey:@"security"];
    if ([network isEqualToString:@"grpc"]) {
        if (path.length) [q setObject:path forKey:@"servicename"];
        if (hostHeader.length) [q setObject:hostHeader forKey:@"authority"];
        if ([type isEqualToString:@"multi"]) [q setObject:@"multi" forKey:@"mode"];
    } else {
        if (path.length) [q setObject:path forKey:@"path"];
        if (hostHeader.length) [q setObject:hostHeader forKey:@"host"];
        if ([network isEqualToString:@"tcp"] || [network isEqualToString:@"raw"]) {
            if (type.length) [q setObject:type forKey:@"headertype"];
        } else if ([network isEqualToString:@"xhttp"] || [network isEqualToString:@"splithttp"]) {
            if (type.length) [q setObject:type forKey:@"mode"];
            id extra = [object objectForKey:@"extra"];
            NSData *extraData = [extra isKindOfClass:[NSDictionary class]] ? OGCoreJSONDataWithObject(extra, NULL) : nil;
            NSString *extraText = extraData ? [[[NSString alloc] initWithData:extraData encoding:NSUTF8StringEncoding] autorelease] : VLString(extra);
            if (extraText.length) [q setObject:extraText forKey:@"extra"];
        }
    }
    NSDictionary *names = [NSDictionary dictionaryWithObjectsAndKeys:@"sni", @"sni", @"alpn", @"alpn", @"fp", @"fp", @"pbk", @"pbk", @"sid", @"sid", @"allowinsecure", @"allowInsecure", @"insecure", @"insecure", nil];
    for (NSString *key in names) {
        NSString *value = VLText([object objectForKey:key]);
        if (value.length) [q setObject:value forKey:[names objectForKey:key]];
    }
    self.protocol = VLProtocolVMess;
    self.host = parsedHost;
    self.port = port;
    self.name = VLText([object objectForKey:@"ps"]);
    [self applyQuery:q defaultSecurity:@"none"];
    self.uuid = uuid;
    self.method = [VLText([object objectForKey:@"scy"]) lowercaseString] ?: @"auto";
    self.alterID = [VLText([object objectForKey:@"aid"]) integerValue];
    self.encryption = @"none";
    return YES;
}

- (BOOL)parseShadowsocksURI:(NSString *)rest {
    NSString *fragment = nil, *userInfo = nil;
    NSDictionary *q = nil;
    NSString *hostPort = VLSplitURI(rest, &fragment, &q, &userInfo);
    NSString *credentials = nil;
    if (userInfo) {
        credentials = VLUnescape(userInfo);
        if ([credentials rangeOfString:@":"].location == NSNotFound || !credentials.length) credentials = VLDecodeBase64Text(credentials);
    } else {
        NSString *decoded = VLDecodeBase64Text(VLUnescape(hostPort));
        NSRange at = decoded ? [decoded rangeOfString:@"@" options:NSBackwardsSearch] : NSMakeRange(NSNotFound, 0);
        if (at.location == NSNotFound) return NO;
        credentials = [decoded substringToIndex:at.location];
        hostPort = [decoded substringFromIndex:at.location + 1];
    }
    if (!credentials) return NO;
    NSRange colon = [credentials rangeOfString:@":"];
    if (colon.location == NSNotFound || !colon.location) return NO;
    NSString *host = nil;
    uint16_t port = 0;
    if (!VLParseHostPort(hostPort, 0, &host, &port)) return NO;
    self.protocol = VLProtocolShadowsocks;
    self.name = fragment;
    self.host = host;
    self.port = port;
    NSMutableDictionary *query = [NSMutableDictionary dictionaryWithDictionary:q ?: [NSDictionary dictionary]];
    NSString *plugin = [query objectForKey:@"plugin"];
    [query removeObjectForKey:@"plugin"];
    NSString *shadow = plugin.length ? VLPluginShadowTLS(plugin) : nil;
    if (shadow) {
        [query setObject:shadow forKey:@"shadow-tls"];
        plugin = nil;
    }
    NSArray *pluginParts = [plugin componentsSeparatedByString:@";"];
    NSString *pluginName = pluginParts.count ? [[pluginParts objectAtIndex:0] lowercaseString] : nil;
    if ([pluginName isEqualToString:@"v2ray-plugin"] || [pluginName isEqualToString:@"xray-plugin"]) {
        NSMutableDictionary *options = [NSMutableDictionary dictionary];
        for (NSUInteger i = 1; i < pluginParts.count; i++) {
            NSString *part = [pluginParts objectAtIndex:i];
            NSRange equals = [part rangeOfString:@"="];
            if (equals.location == NSNotFound) [options setObject:@"1" forKey:[part lowercaseString]];
            else [options setObject:[part substringFromIndex:equals.location + 1] forKey:[[part substringToIndex:equals.location] lowercaseString]];
        }
        NSString *mode = [options objectForKey:@"mode"] ?: @"websocket";
        if ([mode isEqualToString:@"websocket"]) {
            [query setObject:@"ws" forKey:@"type"];
            if ([options objectForKey:@"tls"]) [query setObject:@"tls" forKey:@"security"];
            if ([[options objectForKey:@"host"] length]) {
                [query setObject:[options objectForKey:@"host"] forKey:@"host"];
                if (![[query objectForKey:@"sni"] length]) [query setObject:[options objectForKey:@"host"] forKey:@"sni"];
            }
            if ([[options objectForKey:@"path"] length]) [query setObject:[options objectForKey:@"path"] forKey:@"path"];
            plugin = nil;
        }
    }
    [self applyQuery:query defaultSecurity:@"none"];
    self.method = [[credentials substringToIndex:colon.location] lowercaseString];
    self.password = [credentials substringFromIndex:colon.location + 1];
    self.plugin = plugin ?: @"";
    return YES;
}

- (BOOL)parseHysteriaURI:(NSString *)rest {
    NSString *fragment = nil, *userInfo = nil;
    NSDictionary *q = nil;
    NSString *hostPort = VLSplitURI(rest, &fragment, &q, &userInfo);
    if ([hostPort hasSuffix:@"/"]) hostPort = [hostPort substringToIndex:hostPort.length - 1];
    NSRange colon = [hostPort rangeOfString:@":" options:NSBackwardsSearch];
    NSRange bracket = [hostPort rangeOfString:@"]" options:NSBackwardsSearch];
    if (colon.location != NSNotFound && (bracket.location == NSNotFound || colon.location > bracket.location)) {
        NSString *ports = [hostPort substringFromIndex:colon.location + 1];
        NSUInteger digits = 0;
        while (digits < ports.length && [ports characterAtIndex:digits] >= '0' && [ports characterAtIndex:digits] <= '9') digits++;
        if (digits < ports.length) self.hopPorts = ports;
        hostPort = [NSString stringWithFormat:@"%@:%@", [hostPort substringToIndex:colon.location], [ports substringToIndex:digits]];
    }
    NSString *host = nil;
    uint16_t port = 0;
    if (!VLParseHostPort(hostPort, 443, &host, &port)) return NO;
    self.protocol = VLProtocolHysteria2;
    self.name = fragment;
    self.host = host;
    self.port = port;
    [self applyQuery:q defaultSecurity:@"tls"];
    self.password = userInfo.length ? VLUnescape(userInfo) : ([q objectForKey:@"auth"] ?: @"");
    self.method = [[q objectForKey:@"obfs"] lowercaseString] ?: @"";
    self.obfsPassword = [q objectForKey:@"obfs-password"] ?: @"";
    self.obfsPacketMinimum = [[q objectForKey:@"obfs-min-packet-size"] integerValue];
    self.obfsPacketMaximum = [[q objectForKey:@"obfs-max-packet-size"] integerValue];
    self.pinnedCertificate = [[[q objectForKey:@"pinsha256"] stringByReplacingOccurrencesOfString:@":" withString:@""] lowercaseString] ?: @"";
    if ([[q objectForKey:@"mport"] length]) self.hopPorts = [q objectForKey:@"mport"];
    for (NSString *key in [NSArray arrayWithObjects:@"hopinterval", @"hop-interval", @"hop_interval", @"mporthopint", nil]) {
        self.hopInterval = [VLHopSeconds([q objectForKey:key]) integerValue];
        if (self.hopInterval) break;
    }
    self.uploadRate = VLQueryRate(q, @"up");
    self.downloadRate = VLQueryRate(q, @"down");
    return YES;
}

- (BOOL)parseAnyTLSURI:(NSString *)rest {
    NSString *fragment = nil, *userInfo = nil;
    NSDictionary *q = nil;
    NSString *hostPort = VLSplitURI(rest, &fragment, &q, &userInfo);
    NSString *host = nil;
    uint16_t port = 0;
    if (!VLParseHostPort(hostPort, 443, &host, &port)) return NO;
    self.protocol = VLProtocolAnyTLS;
    self.name = fragment;
    self.host = host;
    self.port = port;
    [self applyQuery:q defaultSecurity:@"tls"];
    self.password = userInfo.length ? VLUnescape(userInfo) : ([q objectForKey:@"password"] ?: @"");
    return YES;
}

- (BOOL)parseTUICURI:(NSString *)rest {
    NSString *fragment = nil, *userInfo = nil;
    NSDictionary *q = nil;
    NSString *hostPort = VLSplitURI(rest, &fragment, &q, &userInfo);
    NSString *host = nil;
    uint16_t port = 0;
    if (!userInfo.length || !VLParseHostPort(hostPort, 443, &host, &port)) return NO;
    if ([userInfo rangeOfString:@":"].location == NSNotFound) userInfo = VLUnescape(userInfo);
    NSRange colon = [userInfo rangeOfString:@":"];
    NSString *uuid = colon.location == NSNotFound ? userInfo : VLUnescape([userInfo substringToIndex:colon.location]);
    NSString *password = colon.location == NSNotFound ? [q objectForKey:@"password"] : VLUnescape([userInfo substringFromIndex:colon.location + 1]);
    if (!VLValidUUID(uuid)) return NO;
    self.protocol = VLProtocolTUIC;
    self.name = fragment;
    self.host = host;
    self.port = port;
    [self applyQuery:q defaultSecurity:@"tls"];
    self.security = VLSecurityTLS;
    self.transport = VLTransportTCP;
    self.uuid = uuid;
    self.password = password ?: @"";
    self.udpRelayMode = [([q objectForKey:@"udp_relay_mode"] ?: [q objectForKey:@"udp-relay-mode"]) lowercaseString] ?: @"";
    self.hidesServerName = VLTruthy([q objectForKey:@"disable_sni"] ?: [q objectForKey:@"disable-sni"]);
    if (VLTruthy([q objectForKey:@"allow_insecure"] ?: [q objectForKey:@"skip-cert-verify"])) self.allowInsecure = YES;
    self.pinnedCertificate = [[[q objectForKey:@"pinsha256"] stringByReplacingOccurrencesOfString:@":" withString:@""] lowercaseString] ?: @"";
    return YES;
}

- (BOOL)parseWireGuardURI:(NSString *)rest {
    NSString *fragment = nil, *userInfo = nil;
    NSDictionary *q = nil;
    NSString *hostPort = VLSplitURI(rest, &fragment, &q, &userInfo);
    NSString *host = nil;
    uint16_t port = 0;
    NSString *privateKey = userInfo.length ? VLUnescape(userInfo) : [q objectForKey:@"privatekey"];
    if (!privateKey.length || !VLParseHostPort(hostPort, 0, &host, &port)) return NO;
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    for (NSString *key in VLWireGuardKeys()) if ([[q objectForKey:key] length]) [settings setObject:[q objectForKey:key] forKey:key];
    if (![settings objectForKey:@"publickey"] && [[q objectForKey:@"peerpublickey"] length]) [settings setObject:[q objectForKey:@"peerpublickey"] forKey:@"publickey"];
    self.protocol = VLProtocolWireGuard;
    self.name = fragment;
    self.host = host;
    self.port = port;
    [self applyQuery:nil defaultSecurity:@"none"];
    self.password = privateKey;
    self.wireGuard = settings;
    return YES;
}

- (BOOL)parseProxyURI:(NSString *)rest protocol:(VLProtocol)protocol secure:(BOOL)secure {
    NSString *fragment = nil, *userInfo = nil;
    NSDictionary *q = nil;
    NSString *hostPort = VLSplitURI(rest, &fragment, &q, &userInfo);
    NSString *host = nil;
    uint16_t port = 0;
    if (protocol == VLProtocolHTTP && [hostPort rangeOfString:@"/"].location != NSNotFound && ![hostPort hasSuffix:@"/"]) return NO;
    if (!VLParseHostPort(hostPort, protocol == VLProtocolSOCKS ? 1080 : 0, &host, &port)) return NO;
    NSString *username = @"", *password = @"";
    if (userInfo.length) {
        NSString *credentials = VLUnescape(userInfo);
        NSRange colon = [credentials rangeOfString:@":"];
        if (colon.location == NSNotFound) {
            NSString *decoded = VLDecodeBase64Text(credentials);
            if (decoded && [decoded rangeOfString:@":"].location != NSNotFound) {
                credentials = decoded;
                colon = [credentials rangeOfString:@":"];
            }
        }
        username = colon.location == NSNotFound ? credentials : [credentials substringToIndex:colon.location];
        password = colon.location == NSNotFound ? @"" : [credentials substringFromIndex:colon.location + 1];
    }
    self.protocol = protocol;
    self.name = fragment;
    self.host = host;
    self.port = port;
    [self applyQuery:q defaultSecurity:secure ? @"tls" : @"none"];
    self.username = username;
    self.password = password;
    return YES;
}

static void VLNoteSkipped(NSMutableDictionary *skipped, NSString *kind) {
    if (!skipped || !kind.length) return;
    NSString *key = [kind lowercaseString];
    [skipped setObject:[NSNumber numberWithInteger:[[skipped objectForKey:key] integerValue] + 1] forKey:key];
}

static NSString *VLSkippedSummary(NSDictionary *skipped) {
    NSInteger total = 0;
    for (NSNumber *count in [skipped allValues]) total += [count integerValue];
    if (!total) return nil;
    NSArray *kinds = [[skipped allKeys] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSInteger left = [[skipped objectForKey:a] integerValue], right = [[skipped objectForKey:b] integerValue];
        return left != right ? (left > right ? NSOrderedAscending : NSOrderedDescending) : [a compare:b];
    }];
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *kind in kinds) {
        if (parts.count == 4) break;
        [parts addObject:[NSString stringWithFormat:@"%@ %ld", kind, (long)[[skipped objectForKey:kind] integerValue]]];
    }
    return [NSString stringWithFormat:@"пропущено %ld: %@", (long)total, [parts componentsJoinedByString:@", "]];
}

static NSString *VLLinkScheme(NSString *line) {
    NSRange separator = [line rangeOfString:@"://"];
    if (separator.location == NSNotFound || !separator.location || separator.location > 16) return nil;
    NSString *scheme = [line substringToIndex:separator.location];
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+-."];
    return [scheme rangeOfCharacterFromSet:[allowed invertedSet]].location == NSNotFound ? scheme : nil;
}

static NSString *VLOutboundKind(NSDictionary *outbound) {
    NSString *kind = [VLString([outbound objectForKey:@"protocol"]) ?: VLString([outbound objectForKey:@"type"]) lowercaseString];
    NSArray *carried = [NSArray arrayWithObjects:@"vless", @"vmess", @"trojan", @"shadowsocks", @"socks", @"http", @"hysteria", @"hysteria2", @"tuic", @"anytls", @"shadowtls", nil];
    NSArray *local = [NSArray arrayWithObjects:@"direct", @"block", @"dns", @"selector", @"urltest", @"freedom", @"blackhole", @"loopback", nil];
    return kind.length && ![carried containsObject:kind] && ![local containsObject:kind] ? kind : nil;
}

static NSArray *VLLinesFromText(NSString *text, NSMutableDictionary *skipped);

+ (NSArray *)linesFromText:(NSString *)text {
    return VLLinesFromText(text, nil);
}

+ (NSArray *)linesFromText:(NSString *)text skipped:(NSString **)skipped {
    NSMutableDictionary *counts = [NSMutableDictionary dictionary];
    NSArray *lines = VLLinesFromText(text, counts);
    if (skipped) *skipped = VLSkippedSummary(counts);
    return lines;
}

static void VLAddTextLine(NSString *t, NSMutableArray *out, NSMutableDictionary *skipped) {
    if ([[t lowercaseString] hasPrefix:@"vpn://"]) VLAddAmneziaLines(t, out);
    else if ([VLESSHapp isLink:t]) {
        NSString *opened = nil;
        if ([VLESSHapp resolveLink:t text:&opened] != VLHappContentConfigurations) return;
        for (NSString *line in VLLinesFromText(opened, skipped)) if (![out containsObject:line]) [out addObject:line];
    }
    else if ([VLESSIncy isLink:t]) {
        NSString *source = [VLESSIncy sourceOfLink:t name:NULL];
        NSString *lowered = [source lowercaseString];
        if (!source.length || [lowered hasPrefix:@"https://"] || [lowered hasPrefix:@"http://"]) return;
        for (NSString *line in VLLinesFromText(source, skipped)) if (![out containsObject:line]) [out addObject:line];
    }
    else if ([VLESSConfig configFromURI:t]) [out addObject:t];
    else VLNoteSkipped(skipped, VLLinkScheme(t));
}

static NSArray *VLLinesFromText(NSString *text, NSMutableDictionary *skipped) {
    if (![text isKindOfClass:[NSString class]] || text.length > 4 * 1024 * 1024) return [NSArray array];
    NSString *body = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([body hasPrefix:@"\uFEFF"]) body = [body substringFromIndex:1];
    if ([body rangeOfString:@"[Interface]" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        NSMutableArray *wireGuardLines = [NSMutableArray array];
        VLAddWireGuardText(body, nil, wireGuardLines);
        return wireGuardLines;
    }
    if ([body rangeOfString:@"://"].location == NSNotFound && body.length > 16) {
        NSData *decoded = VLDecodeBase64(body);
        NSString *inner = decoded ? [[[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding] autorelease] : nil;
        inner = [inner stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (inner.length) body = inner;
    }
    NSMutableArray *out = [NSMutableArray array];
    if (VLLooksLikeSurge(body)) {
        VLAddSurgeText(body, out);
        return out;
    }
    if ([body hasPrefix:@"["] || [body hasPrefix:@"{"]) {
        id json = OGCoreJSONObjectWithData([body dataUsingEncoding:NSUTF8StringEncoding], NULL);
        if ([VLDictionary(json) objectForKey:@"containers"]) VLAddAmneziaDocument(json, out);
        else VLAddJSONLines(json, out);
        if (![VLString([VLDictionary(json) objectForKey:@"remarks"]) length])
            for (id outbound in VLArray([VLDictionary(json) objectForKey:@"outbounds"])) VLNoteSkipped(skipped, VLOutboundKind(VLDictionary(outbound)));
        return out;
    }
    if ([body hasPrefix:@"proxies:"] || [body rangeOfString:@"\nproxies:"].location != NSNotFound) {
        NSArray *carried = [NSArray arrayWithObjects:@"vless", @"vmess", @"trojan", @"ss", @"hysteria2", @"hy2", @"tuic", @"anytls", @"socks5", @"http", nil];
        for (id proxy in VLArray([VLDictionary(OGCoreYAMLObjectWithString(body)) objectForKey:@"proxies"])) {
            if (!VLDictionary(proxy)) continue;
            NSString *type = [VLText([proxy objectForKey:@"type"]) lowercaseString];
            if (type.length && ![carried containsObject:type]) VLNoteSkipped(skipped, type);
            else if ([type isEqualToString:@"tuic"] && !VLText([proxy objectForKey:@"uuid"]).length) VLNoteSkipped(skipped, @"tuic v4");
            else VLAddClashProxy(proxy, out);
        }
        return out;
    }
    NSMutableSet *known = [NSMutableSet setWithArray:out];
    NSUInteger counted = out.count;
    for (NSString *raw in [body componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length && ![t hasPrefix:@"#"] && ![known containsObject:t]) VLAddTextLine(t, out, skipped);
        for (; counted < out.count; counted++) [known addObject:[out objectAtIndex:counted]];
        [pool drain];
    }
    return out;
}

+ (NSString *)line:(NSString *)line named:(NSString *)name {
    NSRange fragment = [line rangeOfString:@"#"];
    NSString *base = fragment.location == NSNotFound ? line : [line substringToIndex:fragment.location];
    return name.length ? [NSString stringWithFormat:@"%@#%@", base, VLEscape(name)] : base;
}

+ (NSString *)identityOfLine:(NSString *)line {
    NSString *text = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSRange fragment = [text rangeOfString:@"#"];
    return fragment.location == NSNotFound ? text : [text substringToIndex:fragment.location];
}

- (BOOL)usesDatagramCarrier {
    return self.protocol == VLProtocolHysteria2 || self.protocol == VLProtocolTUIC || self.protocol == VLProtocolWireGuard;
}

- (BOOL)usesShadowTLS {
    return self.shadowTLSVersion != 0;
}

- (NSString *)shadowTLSUnsupportedReason {
    if (![self usesShadowTLS]) return nil;
    if (self.shadowTLSVersion < 0) return @"Некорректные параметры ShadowTLS";
    if (self.shadowTLSVersion == 1) return @"ShadowTLS версии 1 не поддерживается: она не проверяет сервер, нужна версия 3";
    if (self.shadowTLSVersion != VLShadowTLSVersionSigned) return [NSString stringWithFormat:@"ShadowTLS версии %ld не поддерживается, нужна версия 3", (long)self.shadowTLSVersion];
    if ([self usesDatagramCarrier]) return @"ShadowTLS работает только с протоколами поверх TCP";
    if (!self.shadowTLSPassword.length) return @"Не указан пароль ShadowTLS";
    if ([self.shadowTLSPassword lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 511) return @"Слишком длинный пароль ShadowTLS";
    if (!self.shadowTLSHost.length || [self.shadowTLSHost lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 253 ||
        [self.shadowTLSHost rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location != NSNotFound ||
        [self.shadowTLSHost rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location != NSNotFound) return @"Некорректное имя сайта ShadowTLS";
    if ([self.extra objectForKey:@"downloadSettings"]) return @"ShadowTLS не работает с downloadSettings";
    return nil;
}

- (BOOL)isSupported {
    return [self unsupportedReason] == nil;
}

- (NSString *)unsupportedReason {
    if (self.protocol == VLProtocolVLESS && !VLEncryptionIsPlain([self.encryption UTF8String]) && !VLEncryptionValidate([self.encryption UTF8String]))
        return @"Некорректная строка VLESS Encryption: ожидается mlkem768x25519plus с режимом, 0rtt или 1rtt и ключами";
    if ([self usesDatagramCarrier] && [VLESSChain relayLineForConfig:self]) return @"Hysteria2, TUIC и WireGuard работают по UDP и не могут идти через первый сервер";
    NSString *shadowReason = [self shadowTLSUnsupportedReason];
    if (shadowReason) return shadowReason;
    if (self.protocol != VLProtocolVLESS && self.flow.length) return @"Vision (flow) работает только с VLESS";
    if (self.protocol == VLProtocolTrojan && !self.password.length) return @"Не указан пароль Trojan";
    if (self.protocol == VLProtocolVMess && self.alterID != 0) return @"VMess с alterId больше 0 (старый протокол MD5) не поддерживается";
    if (self.protocol == VLProtocolVMess && self.method.length && ![[NSArray arrayWithObjects:@"auto", @"aes-128-gcm", @"chacha20-poly1305", @"chacha20-ietf-poly1305", @"none", @"zero", nil] containsObject:self.method])
        return @"Неизвестный режим шифрования VMess";
    if (self.protocol == VLProtocolShadowsocks) {
        OGShadowsocksMethod method;
        if (!OGShadowsocksMethodFromName([self.method UTF8String], &method)) return @"Неизвестный метод шифрования Shadowsocks";
        if (self.plugin.length) return @"Плагин Shadowsocks не поддерживается (работают v2ray-plugin в режиме websocket и shadow-tls версии 3)";
        if (!self.password.length) return @"Не указан пароль Shadowsocks";
    }
    OGProxyCodecOptions codecOptions;
    if ((self.protocol == VLProtocolTrojan || self.protocol == VLProtocolVMess || self.protocol == VLProtocolShadowsocks) &&
        ![self fillCodecOptions:&codecOptions]) return @"Слишком длинный пароль или некорректный ключ";
    if (self.protocol == VLProtocolSOCKS || self.protocol == VLProtocolHTTP) {
        if (self.transport != VLTransportTCP) return @"Этот протокол работает только поверх TCP";
        if (self.security == VLSecurityReality || (self.protocol != VLProtocolHTTP && self.security == VLSecurityTLS)) return @"Этот протокол не поддерживает TLS или Reality";
    }
    if (self.protocol == VLProtocolHysteria2) {
        uint8_t pin[32];
        BOOL gecko = [self.method isEqualToString:@"gecko"];
        if (self.method.length && !gecko && ![self.method isEqualToString:@"salamander"]) return @"Неизвестная обфускация Hysteria2";
        if (gecko && !self.obfsPassword.length) return @"Для gecko нужен obfs-password";
        if (gecko && (self.obfsPacketMinimum < 0 || self.obfsPacketMaximum < 0 || (self.obfsPacketMaximum ?: 1200) > 2048 ||
            (self.obfsPacketMinimum ?: 512) > (self.obfsPacketMaximum ?: 1200))) return @"Некорректный размер пакетов gecko";
        if ([self.method isEqualToString:@"salamander"] && !self.obfsPassword.length) return @"Для salamander нужен obfs-password";
        if ([self.obfsPassword lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 255 ||
            [self.password lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 511) return @"Слишком длинный пароль Hysteria2";
        if (self.pinnedCertificate.length && (self.pinnedCertificate.length != 64 ||
            !VLDecodeHexBytes([self.pinnedCertificate UTF8String], 64, pin, sizeof(pin)))) return @"Некорректный pinSHA256";
        if (self.security != VLSecurityTLS || self.transport != VLTransportTCP) return @"Hysteria2 работает только поверх QUIC";
        if (![self hopPortRanges]) return @"Некорректный диапазон портов Hysteria2";
    }
    if (self.protocol == VLProtocolAnyTLS) {
        if (!self.password.length) return @"Не указан пароль AnyTLS";
        if (self.security != VLSecurityTLS && self.security != VLSecurityReality) return @"AnyTLS работает только поверх TLS или Reality";
        if (self.transport != VLTransportTCP) return @"AnyTLS работает только с прямым TCP";
    }
    if (self.protocol == VLProtocolTUIC) {
        uint8_t pin[32];
        if (self.udpRelayMode.length && ![self.udpRelayMode isEqualToString:@"native"] && ![self.udpRelayMode isEqualToString:@"quic"])
            return @"Неизвестный режим UDP у TUIC (ожидается native или quic)";
        if ([self.password lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 511) return @"Слишком длинный пароль TUIC";
        if (self.pinnedCertificate.length && (self.pinnedCertificate.length != 64 ||
            !VLDecodeHexBytes([self.pinnedCertificate UTF8String], 64, pin, sizeof(pin)))) return @"Некорректный pinSHA256";
    }
    if (self.protocol == VLProtocolWireGuard) {
        NSData *privateKey = VLDecodeBase64(self.password);
        NSData *publicKey = VLDecodeBase64([self.wireGuard objectForKey:@"publickey"]);
        NSString *presharedKey = [self.wireGuard objectForKey:@"presharedkey"];
        if (privateKey.length != 32) return @"Некорректный приватный ключ WireGuard";
        if (publicKey.length != 32) return @"Некорректный публичный ключ сервера WireGuard";
        if (presharedKey.length && VLDecodeBase64(presharedKey).length != 32) return @"Некорректный PresharedKey WireGuard";
        if (!self.wireGuardConfig.ipv4Address.length) return @"В конфигурации WireGuard нет IPv4-адреса интерфейса";
    }
    if (self.protocol == VLProtocolSOCKS && ([self.username lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 255 ||
        [self.password lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 255)) return @"Слишком длинные логин или пароль SOCKS";
    if (![self.headerType isEqualToString:@"none"]) return @"Не поддерживается маскировка заголовков TCP";
    if (self.flow.length && ![self usesVision]) return @"Неизвестный flow VLESS";
    if (self.packetEncoding.length && ![self.packetEncoding isEqualToString:@"none"] && ![self.packetEncoding isEqualToString:@"xudp"] &&
        ![self.packetEncoding isEqualToString:@"packetaddr"]) return @"Неизвестный способ передачи UDP (packetEncoding)";
    if (self.flow.length && self.security == VLSecurityNone) return @"Vision требует TLS или Reality";
    if (!self.sni.length || [self.sni lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 253 ||
        [self.sni rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location != NSNotFound ||
        [self.sni rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location != NSNotFound) return @"Некорректное имя сервера TLS";
    if (self.alpn.count > 8) return @"Слишком много протоколов ALPN";
    NSUInteger alpnSize = 0;
    for (NSString *proto in self.alpn) {
        NSUInteger size = [proto lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (!size || size > 255 || alpnSize + size + 1 > 256) return @"Некорректный список ALPN";
        alpnSize += size + 1;
    }
    if (self.security == VLSecurityUnknown) return @"Неизвестный режим защиты VLESS";
    if (self.transport == VLTransportUnknown) return @"Неизвестный транспорт VLESS";
    if (self.transport != VLTransportTCP) {
        if (self.flow.length) return @"Vision работает только с прямым TCP";
        if ((self.transport == VLTransportWS || self.transport == VLTransportHTTPUpgrade) && self.security == VLSecurityReality)
            return @"WebSocket и HTTPUpgrade не работают с Reality";
        NSCharacterSet *forbidden = [NSCharacterSet characterSetWithCharactersInString:@" \r\n"];
        if ([self.path rangeOfCharacterFromSet:forbidden].location != NSNotFound ||
            [self.serviceName rangeOfCharacterFromSet:forbidden].location != NSNotFound ||
            [self.authority rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@" \r\n/"]].location != NSNotFound ||
            [self.hostHeader rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@" \r\n/"]].location != NSNotFound) return @"Некорректный путь, serviceName или Host";
    }
    if (self.transport == VLTransportXHTTP) {
        NSArray *modes = [NSArray arrayWithObjects:@"", @"auto", @"packet-up", @"stream-up", @"stream-one", nil];
        if (![modes containsObject:self.mode]) return @"Неизвестный режим XHTTP";
        if (self.extraInvalid) return @"Некорректный параметр extra у XHTTP";
        if (self.alpn.count == 1 && [[self.alpn objectAtIndex:0] isEqualToString:@"h3"]) return @"XHTTP поверх HTTP/3 пока не поддерживается";
        VLTransportOptions options;
        if (![self fillTransportOptions:&options]) return @"Некорректные настройки XHTTP";
        if ([self.extra objectForKey:@"downloadSettings"]) {
            VLESSConfig *download = [self downloadConfig];
            if (!download) return @"Некорректные downloadSettings у XHTTP";
            if ([self resolvedXHTTPMode] == VLXHTTPModeStreamOne) return @"XHTTP stream-one не работает с downloadSettings";
            if (download.transport != VLTransportXHTTP) return @"downloadSettings должны использовать XHTTP";
            if (download.security == VLSecurityUnknown) return @"Неизвестная защита в downloadSettings";
            if (download.extraInvalid || ![download fillTransportOptions:&options]) return @"Некорректные настройки XHTTP в downloadSettings";
            if (download.security == VLSecurityReality) {
                NSData *key = VLDecodeBase64(download.publicKey);
                uint8_t zero[32] = {0}, shortID[8];
                if (key.length != 32 || memcmp(key.bytes, zero, 32) == 0 ||
                    !VLDecodeHexBytes([download.shortID UTF8String], [download.shortID lengthOfBytesUsingEncoding:NSUTF8StringEncoding], shortID, sizeof(shortID)))
                    return @"Некорректные ключи Reality в downloadSettings";
            }
        }
    }
    if (self.security == VLSecurityReality) {

        NSData *key = VLDecodeBase64(self.publicKey);
        uint8_t zero[32] = {0}, shortID[8];
        if (key.length != 32 || memcmp(key.bytes, zero, 32) == 0) return @"Некорректный pbk Reality (ожидается ключ X25519)";
        if (!VLDecodeHexBytes([self.shortID UTF8String], [self.shortID lengthOfBytesUsingEncoding:NSUTF8StringEncoding], shortID, sizeof(shortID))) return @"Некорректный sid Reality";
    }

    return nil;
}

- (NSArray *)hopPortRanges {
    if (!self.hopPorts.length) return [NSArray array];
    NSMutableArray *ranges = [NSMutableArray array];
    NSCharacterSet *digits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    for (NSString *part in [self.hopPorts componentsSeparatedByString:@","]) {
        NSString *item = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSArray *bounds = [item componentsSeparatedByString:@"-"];
        if (bounds.count < 1 || bounds.count > 2) return nil;
        for (NSString *bound in bounds) if (!bound.length || bound.length > 5 || [bound rangeOfCharacterFromSet:digits].location != NSNotFound) return nil;
        NSInteger low = [[bounds objectAtIndex:0] integerValue], high = [[bounds lastObject] integerValue];
        if (low < 1 || high > 65535 || low > high) return nil;
        [ranges addObject:[NSArray arrayWithObjects:[NSNumber numberWithInteger:low], [NSNumber numberWithInteger:high], nil]];
    }
    return ranges.count <= 16 ? ranges : nil;
}

- (BOOL)usesAmnezia {
    for (NSString *key in [NSArray arrayWithObjects:@"jc", @"s1", @"s2", @"s3", @"s4", @"h1", @"i1", nil]) if ([self.wireGuard objectForKey:key]) return YES;
    return NO;
}

- (NSString *)summary {
    if (self.protocol == VLProtocolShadowsocks)
        return [NSString stringWithFormat:@"Shadowsocks, %@:%u, %@", self.host, self.port, self.method];
    if (self.protocol == VLProtocolSOCKS)
        return [NSString stringWithFormat:@"SOCKS5, %@:%u", self.host, self.port];
    if (self.protocol == VLProtocolHysteria2)
        return [NSString stringWithFormat:@"Hysteria2, %@:%u%@", self.host, self.port, self.method.length ? [@", " stringByAppendingString:self.method] : @""];
    if (self.protocol == VLProtocolAnyTLS)
        return [NSString stringWithFormat:@"AnyTLS, %@:%u%@", self.host, self.port, self.security == VLSecurityReality ? @", reality" : @""];
    if (self.protocol == VLProtocolTUIC)
        return [NSString stringWithFormat:@"TUIC, %@:%u", self.host, self.port];
    if (self.protocol == VLProtocolWireGuard)
        return [NSString stringWithFormat:@"%@, %@:%u", [self usesAmnezia] ? @"AmneziaWG" : @"WireGuard", self.host, self.port];
    if (self.protocol == VLProtocolHTTP)
        return [NSString stringWithFormat:@"%@, %@:%u", self.security == VLSecurityTLS ? @"HTTPS" : @"HTTP", self.host, self.port];
    NSString *prefix = self.protocol == VLProtocolTrojan ? @"Trojan, " : self.protocol == VLProtocolVMess ? @"VMess, " : @"";
    NSString *sec = self.security == VLSecurityReality ? @"reality"
                  : self.security == VLSecurityTLS ? @"tls" : @"без шифра";
    NSString *tr = self.transport == VLTransportWS ? @"ws"
                 : self.transport == VLTransportXHTTP ? @"xhttp"
                 : self.transport == VLTransportGRPC ? @"grpc"
                 : self.transport == VLTransportHTTPUpgrade ? @"httpupgrade" : @"tcp";
    return [NSString stringWithFormat:@"%@%@:%u, %@/%@%@", prefix, self.host,
            self.port, sec, tr, self.flow.length ? [@", " stringByAppendingString:self.flow] : @""];
}

- (NSString *)transportTag {
    return self.transport == VLTransportWS ? @"WS"
         : self.transport == VLTransportXHTTP ? @"XHTTP"
         : self.transport == VLTransportGRPC ? @"gRPC"
         : self.transport == VLTransportHTTPUpgrade ? @"HTTPUpgrade" : @"TCP";
}

- (NSString *)tags {
    NSMutableArray *tags = [NSMutableArray array];
    switch (self.protocol) {
        case VLProtocolShadowsocks:
            [tags addObject:@"Shadowsocks"];
            if (self.transport != VLTransportTCP) [tags addObject:[self transportTag]];
            if (self.security == VLSecurityReality) [tags addObject:@"Reality"];
            else if (self.security == VLSecurityTLS) [tags addObject:@"TLS"];
            if (self.method.length) [tags addObject:self.method];
            if (self.plugin.length) [tags addObject:[[self.plugin componentsSeparatedByString:@";"] objectAtIndex:0]];
            break;
        case VLProtocolSOCKS:
            [tags addObject:@"SOCKS5"];
            break;
        case VLProtocolHTTP:
            [tags addObject:self.security == VLSecurityTLS ? @"HTTPS" : @"HTTP"];
            break;
        case VLProtocolWireGuard:
            [tags addObject:[self usesAmnezia] ? @"AmneziaWG" : @"WireGuard"];
            [tags addObject:@"UDP"];
            break;
        case VLProtocolHysteria2:
            [tags addObject:@"Hysteria2"];
            [tags addObject:@"QUIC"];
            if (self.method.length) [tags addObject:[self.method isEqualToString:@"gecko"] ? @"Gecko" : @"Salamander"];
            if (self.hopPorts.length) [tags addObject:@"Hopping"];
            break;
        case VLProtocolAnyTLS:
            [tags addObject:@"AnyTLS"];
            [tags addObject:self.security == VLSecurityReality ? @"Reality" : @"TLS"];
            break;
        case VLProtocolTUIC:
            [tags addObject:@"TUIC"];
            [tags addObject:@"QUIC"];
            break;
        default:
            [tags addObject:self.protocol == VLProtocolTrojan ? @"Trojan" : self.protocol == VLProtocolVMess ? @"VMess" : @"VLESS"];
            [tags addObject:[self transportTag]];
            if (self.security == VLSecurityReality) [tags addObject:@"Reality"];
            else if (self.security == VLSecurityTLS) [tags addObject:@"TLS"];
            if (self.flow.length && [self.flow rangeOfString:@"vision"].location != NSNotFound) [tags addObject:@"Vision"];
            if (self.protocol == VLProtocolVLESS && !VLEncryptionIsPlain([self.encryption UTF8String])) [tags addObject:@"ML-KEM"];
            break;
    }
    if ([self usesShadowTLS]) [tags addObject:@"ShadowTLS"];
    return [tags componentsJoinedByString:@" · "];
}

- (NSString *)connectionIdentity {
    NSData *extraData = self.extra.count ? OGCoreJSONDataWithObject(self.extra, NULL) : nil;
    NSString *extraText = extraData ? [[[NSString alloc] initWithData:extraData encoding:NSUTF8StringEncoding] autorelease] : nil;
    return [NSString stringWithFormat:@"%d|%@|%u|%d|%d|%@|%@|%@|%@|%@|%d|%@|%@|%@|%@|%@|%@|%@",
            (int)self.protocol, self.host, self.port, (int)self.security, (int)self.transport, self.sni ?: @"", self.fingerprint ?: @"",
            [self.alpn componentsJoinedByString:@","] ?: @"", self.publicKey ?: @"", self.shortID ?: @"", (int)self.allowInsecure,
            self.path ?: @"", self.hostHeader ?: @"", self.serviceName ?: @"", self.authority ?: @"", self.mode ?: @"",
            self.grpcUserAgent ?: @"", extraText ?: @""];
}

- (NSString *)carrierIdentity {
    NSString *shadow = [self usesShadowTLS] ? [NSString stringWithFormat:@"|shadow-tls|%ld|%@|%@|%@|%u", (long)self.shadowTLSVersion, self.shadowTLSHost,
                                              self.shadowTLSPassword, self.shadowTLSAddress, self.shadowTLSPort] : @"";
    return [NSString stringWithFormat:@"%@%@%@", [self connectionIdentity], shadow, [VLESSChain routeForConfig:self]];
}

- (BOOL)usesHTTPTransport {
    return self.transport == VLTransportGRPC || self.transport == VLTransportXHTTP;
}

- (VLESSConfig *)downloadConfig {
    if (self.transport != VLTransportXHTTP) return nil;
    NSDictionary *settings = VLDictionary([self.extra objectForKey:@"downloadSettings"]);
    if (!settings) return nil;
    NSMutableDictionary *query = VLStreamQuery(settings);
    if (!query) return nil;
    if (![settings objectForKey:@"network"]) [query setObject:@"xhttp" forKey:@"type"];
    if (![query objectForKey:@"path"]) [query setObject:self.path forKey:@"path"];
    if (![query objectForKey:@"extra"]) {
        NSMutableDictionary *extra = [NSMutableDictionary dictionaryWithDictionary:self.extra];
        [extra removeObjectForKey:@"downloadSettings"];
        NSData *extraData = extra.count ? OGCoreJSONDataWithObject(extra, NULL) : nil;
        NSString *extraText = extraData ? [[[NSString alloc] initWithData:extraData encoding:NSUTF8StringEncoding] autorelease] : nil;
        if (extraText.length) [query setObject:extraText forKey:@"extra"];
    }
    VLESSConfig *config = [[[VLESSConfig alloc] init] autorelease];
    NSString *address = VLText([settings objectForKey:@"address"]);
    NSString *port = VLText([settings objectForKey:@"port"]);
    config.protocol = self.protocol;
    config.identityLine = self.identityLine;
    config.name = self.name;
    config.uuid = self.uuid;
    config.password = self.password;
    config.method = self.method;
    config.host = address.length ? address : self.host;
    config.port = port.length ? (uint16_t)[port integerValue] : self.port;
    if (port.length && ([port integerValue] <= 0 || [port integerValue] > 65535)) return nil;
    [config applyQuery:query defaultSecurity:@"none"];
    config.mode = self.mode;
    return config;
}

- (VLXHTTPMode)resolvedXHTTPMode {
    if ([self.mode isEqualToString:@"stream-one"]) return VLXHTTPModeStreamOne;
    if ([self.mode isEqualToString:@"stream-up"]) return VLXHTTPModeStreamUp;
    if ([self.mode isEqualToString:@"packet-up"]) return VLXHTTPModePacketUp;
    if (self.security == VLSecurityReality) return [self.extra objectForKey:@"downloadSettings"] ? VLXHTTPModeStreamUp : VLXHTTPModeStreamOne;
    return VLXHTTPModePacketUp;
}

static BOOL VLCopyText(char *out, size_t capacity, NSString *text) {
    const char *bytes = [text UTF8String];
    size_t length = bytes ? strlen(bytes) : 0;
    if (length >= capacity) return NO;
    memcpy(out, bytes ? bytes : "", length + 1);
    return YES;
}

static BOOL VLReadRange(id value, VLRange *range) {
    if (!value) return YES;
    if ([value isKindOfClass:[NSNumber class]]) {
        range->from = range->to = [value intValue];
        return YES;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        id from = [value objectForKey:@"from"], to = [value objectForKey:@"to"];
        if (![from isKindOfClass:[NSNumber class]] || ![to isKindOfClass:[NSNumber class]]) return NO;
        range->from = [from intValue];
        range->to = [to intValue];
    } else if ([value isKindOfClass:[NSString class]]) {
        NSArray *parts = [value componentsSeparatedByString:@"-"];
        if (parts.count == 1) range->from = range->to = [[parts objectAtIndex:0] intValue];
        else if (parts.count == 2) {
            range->from = [[parts objectAtIndex:0] intValue];
            range->to = [[parts objectAtIndex:1] intValue];
        } else return NO;
    } else return NO;
    if (range->from > range->to) {
        int32_t swap = range->from;
        range->from = range->to;
        range->to = swap;
    }
    return YES;
}

static BOOL VLReadPlacement(id value, VLPlacement *placement, BOOL allowBody) {
    if (!value) return YES;
    if (![value isKindOfClass:[NSString class]]) return NO;
    NSString *text = [value lowercaseString];
    if ([text isEqualToString:@"path"]) *placement = VLPlacementPath;
    else if ([text isEqualToString:@"query"]) *placement = VLPlacementQuery;
    else if ([text isEqualToString:@"header"]) *placement = VLPlacementHeader;
    else if ([text isEqualToString:@"cookie"]) *placement = VLPlacementCookie;
    else if ([text isEqualToString:@"queryinheader"]) *placement = VLPlacementQueryInHeader;
    else if (allowBody && ([text isEqualToString:@"body"] || [text isEqualToString:@"auto"])) *placement = VLPlacementBody;
    else return NO;
    return YES;
}

- (BOOL)fillTransportOptions:(VLTransportOptions *)options {
    VLTransportDefaultOptions(options, self.transport == VLTransportGRPC ? VLTransportKindGRPC : VLTransportKindXHTTP);
    options->secure = self.security != VLSecurityNone;
    if (self.transport == VLTransportGRPC) {
        NSString *authority = self.authority.length ? self.authority : self.sni;
        NSString *agent = self.grpcUserAgent;
        if (!agent.length || [[agent lowercaseString] isEqualToString:@"chrome"] || [[agent lowercaseString] isEqualToString:@"firefox"] || [[agent lowercaseString] isEqualToString:@"edge"])
            agent = [NSString stringWithUTF8String:VLTransportUserAgent([[agent lowercaseString] UTF8String])];
        else if ([[agent lowercaseString] isEqualToString:@"golang"])
            agent = @"grpc-go/1.79.1";
        if (self.grpcIdleTimeout > 0) options->keepAlive = (int)MIN(MAX(self.grpcIdleTimeout, (NSInteger)10), (NSInteger)86400);
        if (self.grpcHealthCheckTimeout > 0) options->pingTimeout = (int)MIN(self.grpcHealthCheckTimeout, (NSInteger)3600);
        if (self.grpcInitialWindowSize > 0) options->streamWindow = (uint32_t)MIN(MAX(self.grpcInitialWindowSize, (NSInteger)65535), (NSInteger)0x7fffffff);
        options->mux.keepAlive = options->keepAlive;
        options->mux.pingTimeout = options->pingTimeout;
        options->mux.idlePing = self.grpcPermitWithoutStream;
        options->mux.streamWindow = options->streamWindow;
        return VLCopyText(options->authority, sizeof(options->authority), authority) &&
            VLCopyText(options->userAgent, sizeof(options->userAgent), agent) &&
            VLTransportGRPCPath([self.serviceName UTF8String], [self.mode isEqualToString:@"multi"], options->grpcPath, sizeof(options->grpcPath));
    }
    NSString *host = self.hostHeader.length ? self.hostHeader : self.sni;
    NSRange question = [self.path rangeOfString:@"?"];
    NSString *path = question.location == NSNotFound ? self.path : [self.path substringToIndex:question.location];
    NSString *query = question.location == NSNotFound ? @"" : [self.path substringFromIndex:question.location + 1];
    if (!VLCopyText(options->authority, sizeof(options->authority), host) ||
        !VLCopyText(options->path, sizeof(options->path), path.length ? path : @"/") ||
        !VLCopyText(options->query, sizeof(options->query), query)) return NO;
    options->mode = [self resolvedXHTTPMode];
    NSDictionary *extra = self.extra;
    if (!extra) return YES;
    if (!VLReadRange([extra objectForKey:@"xPaddingBytes"], &options->padding) || options->padding.from <= 0) return NO;
    options->paddingObfs = [[extra objectForKey:@"xPaddingObfsMode"] respondsToSelector:@selector(boolValue)] && [[extra objectForKey:@"xPaddingObfsMode"] boolValue];
    if ([[extra objectForKey:@"xPaddingKey"] isKindOfClass:[NSString class]] && [[extra objectForKey:@"xPaddingKey"] length] &&
        !VLCopyText(options->paddingKey, sizeof(options->paddingKey), [extra objectForKey:@"xPaddingKey"])) return NO;
    if ([[extra objectForKey:@"xPaddingHeader"] isKindOfClass:[NSString class]] && [[extra objectForKey:@"xPaddingHeader"] length] &&
        !VLCopyText(options->paddingHeader, sizeof(options->paddingHeader), [extra objectForKey:@"xPaddingHeader"])) return NO;
    if (!VLReadPlacement([extra objectForKey:@"xPaddingPlacement"], &options->paddingPlacement, NO)) return NO;
    id method = [extra objectForKey:@"xPaddingMethod"];
    if (method && ![method isEqual:@"repeat-x"] && ![method isEqual:@"tokenish"]) return NO;
    options->paddingTokenish = [method isEqual:@"tokenish"];
    options->noGRPCHeader = [[extra objectForKey:@"noGRPCHeader"] respondsToSelector:@selector(boolValue)] && [[extra objectForKey:@"noGRPCHeader"] boolValue];
    if (!VLReadRange([extra objectForKey:@"scMaxEachPostBytes"], &options->maxEachPost) || options->maxEachPost.to <= 0) return NO;
    id uplinkMethod = [extra objectForKey:@"uplinkHTTPMethod"];
    if (uplinkMethod && (![uplinkMethod isKindOfClass:[NSString class]] || !VLCopyText(options->uplinkMethod, sizeof(options->uplinkMethod), [uplinkMethod uppercaseString]))) return NO;
    if (!strcmp(options->uplinkMethod, "GET") && options->mode != VLXHTTPModePacketUp) return NO;
    if (!VLReadPlacement([extra objectForKey:@"sessionIDPlacement"], &options->sessionPlacement, NO) ||
        !VLReadPlacement([extra objectForKey:@"seqPlacement"], &options->seqPlacement, NO) ||
        !VLReadPlacement([extra objectForKey:@"uplinkDataPlacement"], &options->dataPlacement, YES)) return NO;
    if (options->sessionPlacement == VLPlacementQueryInHeader || options->seqPlacement == VLPlacementQueryInHeader) return NO;
    if ((options->dataPlacement == VLPlacementHeader || options->dataPlacement == VLPlacementCookie) && options->mode != VLXHTTPModePacketUp) return NO;
    strcpy(options->sessionKey, options->sessionPlacement == VLPlacementHeader ? "X-Session" : "x_session");
    strcpy(options->seqKey, options->seqPlacement == VLPlacementHeader ? "X-Seq" : "x_seq");
    strcpy(options->dataKey, options->dataPlacement == VLPlacementCookie ? "x_data" : "X-Data");
    if ([[extra objectForKey:@"sessionIDKey"] isKindOfClass:[NSString class]] && [[extra objectForKey:@"sessionIDKey"] length] &&
        !VLCopyText(options->sessionKey, sizeof(options->sessionKey), [extra objectForKey:@"sessionIDKey"])) return NO;
    if ([[extra objectForKey:@"seqKey"] isKindOfClass:[NSString class]] && [[extra objectForKey:@"seqKey"] length] &&
        !VLCopyText(options->seqKey, sizeof(options->seqKey), [extra objectForKey:@"seqKey"])) return NO;
    if ([[extra objectForKey:@"uplinkDataKey"] isKindOfClass:[NSString class]] && [[extra objectForKey:@"uplinkDataKey"] length] &&
        !VLCopyText(options->dataKey, sizeof(options->dataKey), [extra objectForKey:@"uplinkDataKey"])) return NO;
    options->dataChunk.from = options->dataPlacement == VLPlacementCookie ? 2048 : 3000;
    options->dataChunk.to = options->dataPlacement == VLPlacementCookie ? 3072 : 4000;
    if (!VLReadRange([extra objectForKey:@"uplinkChunkSize"], &options->dataChunk)) return NO;
    VLRange postsInterval = { 0, 0 };
    if (!VLReadRange([extra objectForKey:@"scMinPostsIntervalMs"], &postsInterval) || postsInterval.from < 0 || postsInterval.to > 60000) return NO;
    if (postsInterval.to > 0) options->minPostsInterval = postsInterval;
    NSDictionary *xmux = VLDictionary([extra objectForKey:@"xmux"]);
    id keepAlive = [xmux objectForKey:@"hKeepAlivePeriod"];
    if (keepAlive && ![keepAlive respondsToSelector:@selector(integerValue)]) return NO;
    if ([keepAlive integerValue] > 0) options->keepAlive = (int)MIN([keepAlive integerValue], (NSInteger)86400);
    else if ([keepAlive integerValue] < 0) options->keepAlive = 0;
    VLRange concurrency = {0, 0}, connections = {0, 0}, reuseTimes = {0, 0}, requestTimes = {0, 0}, reusableSeconds = {0, 0};
    if (!VLReadRange([xmux objectForKey:@"maxConcurrency"], &concurrency) || !VLReadRange([xmux objectForKey:@"maxConnections"], &connections) ||
        !VLReadRange([xmux objectForKey:@"cMaxReuseTimes"], &reuseTimes) || !VLReadRange([xmux objectForKey:@"hMaxRequestTimes"], &requestTimes) ||
        !VLReadRange([xmux objectForKey:@"hMaxReusableSecs"], &reusableSeconds)) return NO;
    if (concurrency.from < 0 || connections.from < 0 || reuseTimes.from < 0 || requestTimes.from < 0 || reusableSeconds.from < 0 ||
        (connections.to > 0 && concurrency.to > 0)) return NO;
    if (concurrency.to || connections.to || reuseTimes.to || requestTimes.to || reusableSeconds.to || [keepAlive integerValue]) {
        options->mux.concurrency = (VLMuxSpan){concurrency.from, concurrency.to};
        options->mux.connections = (VLMuxSpan){connections.from, connections.to};
        options->mux.reuseTimes = (VLMuxSpan){reuseTimes.from, reuseTimes.to};
        options->mux.requestTimes = (VLMuxSpan){requestTimes.from, requestTimes.to};
        options->mux.reusableSeconds = (VLMuxSpan){reusableSeconds.from, reusableSeconds.to};
    }
    options->mux.keepAlive = options->keepAlive;
    options->mux.pingTimeout = options->pingTimeout;
    id table = [extra objectForKey:@"sessionIDTable"];
    if (table) {
        NSDictionary *predefined = [NSDictionary dictionaryWithObjectsAndKeys:
            @"ABCDEFGHIJKLMNOPQRSTUVWXYZ", @"ALPHABET",
            @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz", @"Alphabet",
            @"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ", @"BASE36",
            @"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz", @"Base62",
            @"0123456789ABCDEF", @"HEX",
            @"abcdefghijklmnopqrstuvwxyz", @"alphabet",
            @"0123456789abcdefghijklmnopqrstuvwxyz", @"base36",
            @"0123456789abcdef", @"hex",
            @"0123456789", @"number", nil];
        if (![table isKindOfClass:[NSString class]]) return NO;
        NSString *characters = [predefined objectForKey:table] ?: table;
        if (!VLCopyText(options->sessionTable, sizeof(options->sessionTable), characters) ||
            !VLReadRange([extra objectForKey:@"sessionIDLength"], &options->sessionLength) || options->sessionLength.from <= 0) return NO;
    }
    NSDictionary *headers = VLDictionary([extra objectForKey:@"headers"]);
    for (NSString *name in headers) {
        NSString *value = VLString([headers objectForKey:name]);
        if (![name isKindOfClass:[NSString class]] || !value || [[name lowercaseString] isEqualToString:@"host"]) return NO;
        if (options->headerCount == VLTransportHeaderLimit ||
            [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@" :\r\n"]].location != NSNotFound ||
            [value rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\r\n"]].location != NSNotFound ||
            !VLCopyText(options->headerNames[options->headerCount], sizeof(options->headerNames[0]), name) ||
            !VLCopyText(options->headerValues[options->headerCount], sizeof(options->headerValues[0]), value)) return NO;
        options->headerCount++;
    }
    return YES;
}

- (BOOL)fillCodecOptions:(OGProxyCodecOptions *)options {
    memset(options, 0, sizeof(*options));
    const char *password = [self.password UTF8String] ?: "";
    if (strlen(password) >= sizeof(options->password)) return NO;
    memcpy(options->password, password, strlen(password) + 1);
    if (self.protocol == VLProtocolTrojan) {
        options->protocol = OGProxyProtocolTrojan;
        return YES;
    }
    if (self.protocol == VLProtocolShadowsocks) {
        options->protocol = OGProxyProtocolShadowsocks;
        return OGShadowsocksMethodFromName([self.method UTF8String] ?: "", &options->method) && OGShadowsocksValidateOptions(options);
    }
    if (self.protocol == VLProtocolVMess) {
        options->protocol = OGProxyProtocolVMess;
        NSString *method = self.method.length ? self.method : @"auto";
        if ([method isEqualToString:@"chacha20-poly1305"] || [method isEqualToString:@"chacha20-ietf-poly1305"]) options->vmessSecurity = OGVMessSecurityChaCha20Poly1305;
        else if ([method isEqualToString:@"aes-128-gcm"] || [method isEqualToString:@"auto"]) options->vmessSecurity = OGVMessSecurityAES128GCM;
        else if ([method isEqualToString:@"none"]) options->vmessSecurity = OGVMessSecurityNone;
        else if ([method isEqualToString:@"zero"]) options->vmessSecurity = OGVMessSecurityZero;
        else return NO;
        return VLParseUUID([self.uuid UTF8String], options->uuid) == VLESSOk;
    }
    return NO;
}

- (BOOL)supportsDatagrams {
    if (self.protocol == VLProtocolShadowsocks && self.udpOverTCP) return YES;
    if ((self.protocol == VLProtocolShadowsocks || self.protocol == VLProtocolSOCKS) &&
        ([VLESSChain relayLineForConfig:self] || ([self usesShadowTLS] && (self.protocol == VLProtocolSOCKS || !self.shadowTLSPort)))) return NO;
    if (self.protocol == VLProtocolShadowsocks) return self.transport == VLTransportTCP && self.security == VLSecurityNone;
    if (self.protocol == VLProtocolVMess && [self.method isEqualToString:@"zero"]) return NO;
    return self.protocol != VLProtocolHTTP;
}

- (BOOL)usesVision {
    return self.protocol == VLProtocolVLESS &&
        ([self.flow isEqualToString:@"xtls-rprx-vision"] || [self.flow isEqualToString:@"xtls-rprx-vision-udp443"]);
}

- (BOOL)carriesConeDatagramsToPort:(uint16_t)port {
    if (self.protocol != VLProtocolVLESS || [self.packetEncoding isEqualToString:@"none"] || [self.packetEncoding isEqualToString:@"packetaddr"])
        return NO;
    return [self usesVision] || [self.packetEncoding isEqualToString:@"xudp"] || (port != 53 && port != 443);
}

- (AWGConfig *)wireGuardConfig {
    if (self.protocol != VLProtocolWireGuard) return nil;
    NSDictionary *settings = self.wireGuard;
    NSMutableString *text = [NSMutableString string];
    NSString *reserved = [settings objectForKey:@"reserved"];
    NSArray *reservedParts = [reserved componentsSeparatedByString:@","];
    if (reservedParts.count == 3) {
        uint8_t bytes[3];
        for (NSUInteger i = 0; i < 3; i++) bytes[i] = (uint8_t)[[reservedParts objectAtIndex:i] intValue];
        reserved = [AWGCrypto base64Encode:[NSData dataWithBytes:bytes length:3]];
    }
    if (reserved.length) [text appendFormat:@"# ClientID = %@\n", reserved];
    [text appendFormat:@"[Interface]\nPrivateKey = %@\n", self.password ?: @""];
    NSArray *interfaceKeys = [NSArray arrayWithObjects:@"address", @"dns", @"mtu", @"jc", @"jmin", @"jmax", @"s1", @"s2", @"s3", @"s4",
                              @"h1", @"h2", @"h3", @"h4", @"i1", @"i2", @"i3", @"i4", @"i5", nil];
    for (NSString *key in interfaceKeys) if ([settings objectForKey:key]) [text appendFormat:@"%@ = %@\n", key, [settings objectForKey:key]];
    [text appendFormat:@"[Peer]\nPublicKey = %@\n", [settings objectForKey:@"publickey"] ?: @""];
    if ([settings objectForKey:@"presharedkey"]) [text appendFormat:@"PresharedKey = %@\n", [settings objectForKey:@"presharedkey"]];
    [text appendFormat:@"Endpoint = %@:%u\n", [self.host rangeOfString:@":"].location != NSNotFound ? [NSString stringWithFormat:@"[%@]", self.host] : self.host, self.port];
    AWGConfig *config = [AWGConfig configFromWireguardString:text];
    if (![settings objectForKey:@"address"]) config.ipv4Address = nil;
    if (![settings objectForKey:@"address"]) config.ipv6Address = nil;
    config.label = self.name;
    return config;
}

- (void)dealloc
{
    [_name release]; [_host release]; [_uuid release]; [_sni release];
    [_flow release]; [_packetEncoding release]; [_path release]; [_hostHeader release]; [_publicKey release];
    [_shortID release]; [_fingerprint release]; [_xrayVersion release]; [_alpn release];
    [_encryption release]; [_headerType release];
    [_serviceName release]; [_authority release]; [_mode release]; [_extra release];
    [_username release]; [_password release]; [_method release]; [_plugin release]; [_wireGuard release];
    [_grpcUserAgent release];
    [_udpRelayMode release];
    [_obfsPassword release]; [_pinnedCertificate release]; [_hopPorts release]; [_earlyDataHeader release];
    [_identityLine release]; [_shadowTLSHost release]; [_shadowTLSPassword release]; [_shadowTLSAddress release];
    [super dealloc];
}

@end
