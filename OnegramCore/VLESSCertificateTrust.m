#import "VLESSCertificateTrust.h"
#import "VLESSConfig.h"

static NSString * const kVLCertificateTrustKey = @"OnegramVLESSCertificateTrust";
static NSString * const kVLTrustedKey = @"trusted";
static NSString * const kVLChangedKey = @"changed";

@implementation VLESSCertificateTrust {
    NSMutableDictionary *_trusted;
    NSMutableDictionary *_changed;
}

+ (VLESSCertificateTrust *)shared {
    static VLESSCertificateTrust *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[VLESSCertificateTrust alloc] init]; });
    return s;
}

+ (BOOL)appliesToConfig:(VLESSConfig *)config {
    if (!config.allowInsecure || config.pinnedCertificate.length || !config.host.length) return NO;
    return config.protocol == VLProtocolHysteria2 || config.protocol == VLProtocolTUIC || (config.security == VLSecurityTLS && config.protocol != VLProtocolWireGuard);
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSDictionary *stored = [[NSUserDefaults standardUserDefaults] objectForKey:kVLCertificateTrustKey];
        NSDictionary *trusted = [stored isKindOfClass:[NSDictionary class]] ? [stored objectForKey:kVLTrustedKey] : nil;
        NSDictionary *changed = [stored isKindOfClass:[NSDictionary class]] ? [stored objectForKey:kVLChangedKey] : nil;
        _trusted = [[NSMutableDictionary alloc] initWithDictionary:[trusted isKindOfClass:[NSDictionary class]] ? trusted : [NSDictionary dictionary]];
        _changed = [[NSMutableDictionary alloc] initWithDictionary:[changed isKindOfClass:[NSDictionary class]] ? changed : [NSDictionary dictionary]];
    }
    return self;
}

- (void)dealloc {
    [_trusted release];
    [_changed release];
    [super dealloc];
}

- (NSString *)keyForConfig:(VLESSConfig *)config {
    if (![VLESSCertificateTrust appliesToConfig:config]) return nil;
    NSString *name = config.sni.length ? config.sni : config.host;
    return [NSString stringWithFormat:@"%@|%u|%@", [config.host lowercaseString], (unsigned)config.port, [name lowercaseString]];
}

- (void)save {
    NSDictionary *stored = [NSDictionary dictionaryWithObjectsAndKeys:[[_trusted copy] autorelease], kVLTrustedKey, [[_changed copy] autorelease], kVLChangedKey, nil];
    [[NSUserDefaults standardUserDefaults] setObject:stored forKey:kVLCertificateTrustKey];
}

- (NSString *)rememberedCertificateForConfig:(VLESSConfig *)config {
    NSString *key = [self keyForConfig:config];
    if (!key) return nil;
    @synchronized (self) {
        return [[[_trusted objectForKey:key] retain] autorelease];
    }
}

- (BOOL)acceptCertificate:(NSString *)certificate forConfig:(VLESSConfig *)config verified:(BOOL)verified {
    NSString *key = [self keyForConfig:config];
    if (!key) return YES;
    if (certificate.length != 64) return NO;
    @synchronized (self) {
        NSString *remembered = [_trusted objectForKey:key];
        if ([remembered isEqualToString:certificate] && ![_changed objectForKey:key]) return YES;
        if (remembered && ![remembered isEqualToString:certificate] && !verified) {
            if (![[_changed objectForKey:key] isEqualToString:certificate]) {
                [_changed setObject:certificate forKey:key];
                [self save];
            }
            return NO;
        }
        [_trusted setObject:certificate forKey:key];
        [_changed removeObjectForKey:key];
        [self save];
        return YES;
    }
}

- (void)recordChangedCertificate:(NSString *)certificate forConfig:(VLESSConfig *)config {
    NSString *key = [self keyForConfig:config];
    if (!key || certificate.length != 64) return;
    @synchronized (self) {
        if ([[_changed objectForKey:key] isEqualToString:certificate]) return;
        [_changed setObject:certificate forKey:key];
        [self save];
    }
}

- (BOOL)hasChangedCertificateForConfig:(VLESSConfig *)config {
    NSString *key = [self keyForConfig:config];
    if (!key) return NO;
    @synchronized (self) {
        return [_changed objectForKey:key] != nil;
    }
}

- (void)trustChangedCertificateForConfig:(VLESSConfig *)config {
    NSString *key = [self keyForConfig:config];
    if (!key) return;
    @synchronized (self) {
        NSString *certificate = [_changed objectForKey:key];
        if (!certificate) return;
        [_trusted setObject:certificate forKey:key];
        [_changed removeObjectForKey:key];
        [self save];
    }
}

- (NSDictionary *)trustedCertificates {
    @synchronized (self) {
        return [[_trusted copy] autorelease];
    }
}

- (void)addTrustedCertificates:(NSDictionary *)certificates {
    @synchronized (self) {
        for (id key in certificates) {
            id certificate = [certificates objectForKey:key];
            if (![key isKindOfClass:[NSString class]] || ![certificate isKindOfClass:[NSString class]] || [certificate length] != 64) continue;
            if (![_trusted objectForKey:key]) [_trusted setObject:certificate forKey:key];
        }
        [self save];
    }
}

- (void)forgetConfig:(VLESSConfig *)config {
    NSString *key = [self keyForConfig:config];
    if (!key) return;
    @synchronized (self) {
        if (![_trusted objectForKey:key] && ![_changed objectForKey:key]) return;
        [_trusted removeObjectForKey:key];
        [_changed removeObjectForKey:key];
        [self save];
    }
}

@end
