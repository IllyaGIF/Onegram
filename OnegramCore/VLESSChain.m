#import "VLESSChain.h"
#import "VLESSConfig.h"

NSString *const VLESSChainKey = @"VLESSChain.relays";

@implementation VLESSChain

+ (NSString *)keyForLine:(NSString *)line {
    return [line isKindOfClass:[NSString class]] ? [VLESSConfig identityOfLine:line] : nil;
}

+ (NSString *)relayLineForKey:(NSString *)key {
    if (!key.length) return nil;
    NSDictionary *relays = [[NSUserDefaults standardUserDefaults] dictionaryForKey:VLESSChainKey];
    NSString *relay = [relays objectForKey:key];
    return [relay isKindOfClass:[NSString class]] && relay.length ? relay : nil;
}

+ (NSString *)relayLineForLine:(NSString *)line {
    return [self relayLineForKey:[self keyForLine:line]];
}

+ (NSString *)relayLineForConfig:(VLESSConfig *)config {
    return [self relayLineForKey:config.identityLine];
}

+ (void)setRelayLine:(NSString *)relay forLine:(NSString *)line {
    NSString *key = [self keyForLine:line];
    if (!key.length) return;
    NSString *stored = [relay isKindOfClass:[NSString class]] ? [relay stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : nil;
    @synchronized (self) {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSMutableDictionary *relays = [NSMutableDictionary dictionaryWithDictionary:[defaults dictionaryForKey:VLESSChainKey] ?: [NSDictionary dictionary]];
        if (stored.length) [relays setObject:stored forKey:key];
        else [relays removeObjectForKey:key];
        if (relays.count) [defaults setObject:relays forKey:VLESSChainKey];
        else [defaults removeObjectForKey:VLESSChainKey];
        [defaults synchronize];
    }
}

+ (NSString *)reasonLine:(NSString *)line cannotUseRelay:(NSString *)relay {
    VLESSConfig *config = [VLESSConfig configFromURI:line], *first = [VLESSConfig configFromURI:relay];
    if (!config || !first) return @"Ссылка не распознана";
    if ([config usesDatagramCarrier]) return @"Hysteria2, TUIC и WireGuard работают по UDP и не могут идти через первый сервер";
    if (first.protocol == VLProtocolWireGuard) return @"WireGuard не может быть первым сервером";
    NSString *reason = [first unsupportedReason];
    if (reason) return [NSString stringWithFormat:@"Первый сервер не поддерживается: %@", reason];
    NSMutableSet *seen = [NSMutableSet setWithObject:config.identityLine];
    NSUInteger depth = 0;
    for (VLESSConfig *hop = first; hop; depth++) {
        if ([seen containsObject:hop.identityLine]) return @"Серверы в цепочке замыкаются друг на друга";
        if (depth == VLESSChainDepthLimit) return @"В цепочке не больше трёх промежуточных серверов";
        [seen addObject:hop.identityLine];
        NSString *next = [self relayLineForConfig:hop];
        if (!next) break;
        hop = [VLESSConfig configFromURI:next];
    }
    return nil;
}

+ (NSString *)routeForConfig:(VLESSConfig *)config {
    NSMutableString *route = [NSMutableString string];
    NSString *relay = [self relayLineForConfig:config];
    for (NSUInteger depth = 0; relay && depth <= VLESSChainDepthLimit; depth++) {
        NSString *key = [self keyForLine:relay];
        [route appendFormat:@"|через|%@", key];
        relay = [self relayLineForKey:key];
    }
    return route;
}

@end
