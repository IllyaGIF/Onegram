#import "OGCoreTransfer.h"
#import "OGOnegramCore.h"
#import "OGTorSettings.h"
#import "OGTorBridges.h"
#import "VLESSCertificateTrust.h"
#import "VLESSSubscriptions.h"
#import "monocypher.h"

#import <Security/Security.h>

NSString * const OGCoreTransferOnegramScheme = @"onegram";
NSString * const OGCoreTransferCoreScheme = @"onegram-core";
NSString * const OGCoreTransferCoreIdentifier = @"dev.IllyaGIF.OnegramCore";
NSString * const OGCoreTransferPasteboardName = @"dev.IllyaGIF.OnegramCore.transfer";
NSString * const OGCoreTransferPasteboardType = @"dev.IllyaGIF.OnegramCore.settings";

NSString * const OGCoreReportPasteboardName = @"dev.IllyaGIF.OnegramCore.report";
NSString * const OGCoreReportPasteboardType = @"public.utf8-plain-text";

static NSString * const OGTransferReportHost = @"core-report";
static NSString * const OGTransferRequestHost = @"core-transfer";
static NSString * const OGTransferResponseHost = @"transfer";
static NSString * const OGTransferKeychainService = @"OnegramCore.Transfer";
static NSString * const OGTransferKeychainAccount = @"request";
static NSString * const OGTransferErrorDomain = @"OnegramCore.Transfer";
static const NSTimeInterval OGTransferRequestLifetime = 600;
static const NSUInteger OGTransferSizeLimit = 8 * 1024 * 1024;

enum {
    OGTransferKeyLength = 32,
    OGTransferNonceLength = 24,
    OGTransferTagLength = 16,
    OGTransferHeaderLength = OGTransferKeyLength + OGTransferNonceLength + OGTransferTagLength
};

typedef NS_ENUM(NSInteger, OGTransferFailure) {
    OGTransferFailureRandom = 1,
    OGTransferFailureExpired,
    OGTransferFailureDamaged
};

static NSError *OGTransferError(OGTransferFailure failure)
{
    NSString *text = @"Настройки повреждены или пришли не из Onegram";
    if (failure == OGTransferFailureRandom) text = @"Не удалось создать ключ для переноса";
    else if (failure == OGTransferFailureExpired) text = @"Запрос на перенос устарел. Начните перенос заново.";
    return [NSError errorWithDomain:OGTransferErrorDomain code:failure userInfo:[NSDictionary dictionaryWithObject:text forKey:NSLocalizedDescriptionKey]];
}

static BOOL OGTransferFail(NSError **error, NSError *failure)
{
    if (error && !*error) *error = failure;
    return NO;
}

static NSError *OGTransferTextError(NSString *text)
{
    return [NSError errorWithDomain:OGTransferErrorDomain code:OGTransferFailureDamaged userInfo:text ? [NSDictionary dictionaryWithObject:text forKey:NSLocalizedDescriptionKey] : nil];
}

static NSString *OGTransferHex(NSData *data)
{
    const uint8_t *bytes = data.bytes;
    static const char digits[] = "0123456789abcdef";
    NSMutableData *text = [NSMutableData dataWithLength:data.length * 2];
    char *output = text.mutableBytes;
    for (NSUInteger index = 0; index < data.length; index++) {
        output[index * 2] = digits[bytes[index] >> 4];
        output[index * 2 + 1] = digits[bytes[index] & 15];
    }
    return [[[NSString alloc] initWithData:text encoding:NSASCIIStringEncoding] autorelease];
}

static int OGTransferHexDigit(char character)
{
    if (character >= '0' && character <= '9') return character - '0';
    if (character >= 'a' && character <= 'f') return character - 'a' + 10;
    return -1;
}

static NSData *OGTransferDataFromHex(NSString *text)
{
    NSData *characters = [text dataUsingEncoding:NSASCIIStringEncoding];
    if (!characters.length || characters.length % 2 || characters.length / 2 > OGTransferSizeLimit) return nil;
    const char *input = characters.bytes;
    NSMutableData *data = [NSMutableData dataWithLength:characters.length / 2];
    uint8_t *output = data.mutableBytes;
    for (NSUInteger index = 0; index < data.length; index++) {
        int high = OGTransferHexDigit(input[index * 2]), low = OGTransferHexDigit(input[index * 2 + 1]);
        if (high < 0 || low < 0) return nil;
        output[index] = (uint8_t)(high << 4 | low);
    }
    return data;
}

static NSMutableDictionary *OGTransferKeychainQuery(void)
{
    return [NSMutableDictionary dictionaryWithObjectsAndKeys:
        (id)kSecClassGenericPassword, (id)kSecClass,
        OGTransferKeychainService, (id)kSecAttrService,
        OGTransferKeychainAccount, (id)kSecAttrAccount, nil];
}

static BOOL OGTransferSharedKey(uint8_t key[OGTransferKeyLength], const uint8_t *secret, const uint8_t *peer, const uint8_t *requester, const uint8_t *sender)
{
    uint8_t material[OGTransferKeyLength * 3];
    static const uint8_t zero[OGTransferKeyLength];
    crypto_x25519(material, secret, peer);
    BOOL valid = crypto_verify32(material, zero) != 0;
    memcpy(material + OGTransferKeyLength, requester, OGTransferKeyLength);
    memcpy(material + OGTransferKeyLength * 2, sender, OGTransferKeyLength);
    crypto_blake2b(key, OGTransferKeyLength, material, sizeof(material));
    crypto_wipe(material, sizeof(material));
    return valid;
}

static void OGTransferSetText(NSMutableDictionary *settings, NSString *key, NSString *text)
{
    if (text.length) [settings setObject:text forKey:key];
}

static id OGTransferValue(NSDictionary *settings, NSString *key, Class expected)
{
    id value = [settings objectForKey:key];
    return [value isKindOfClass:expected] ? value : nil;
}

@implementation OGCoreTransfer

+ (NSURL *)beginRequest:(NSError **)error
{
    uint8_t secret[OGTransferKeyLength], key[OGTransferKeyLength];
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof(secret), secret) != 0) {
        OGTransferFail(error, OGTransferError(OGTransferFailureRandom));
        return nil;
    }
    crypto_x25519_public_key(key, secret);
    NSDictionary *request = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSData dataWithBytes:secret length:sizeof(secret)], @"secret", [NSDate date], @"date", nil];
    crypto_wipe(secret, sizeof(secret));
    NSData *data = [NSPropertyListSerialization dataFromPropertyList:request format:NSPropertyListBinaryFormat_v1_0 errorDescription:NULL];
    NSMutableDictionary *query = OGTransferKeychainQuery();
    SecItemDelete((CFDictionaryRef)query);
    [query setObject:data forKey:(id)kSecValueData];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    [query setObject:(id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly forKey:(id)kSecAttrAccessible];
#endif
    OSStatus status = SecItemAdd((CFDictionaryRef)query, NULL);
    if (status != errSecSuccess) {
        OGTransferFail(error, [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil]);
        return nil;
    }
    return [NSURL URLWithString:[NSString stringWithFormat:@"%@://%@?key=%@", OGCoreTransferOnegramScheme, OGTransferRequestHost, OGTransferHex([NSData dataWithBytes:key length:sizeof(key)])]];
}

+ (NSData *)keyFromRequest:(NSURL *)url
{
    if (![[url.scheme lowercaseString] isEqualToString:OGCoreTransferOnegramScheme] || ![url.host isEqualToString:OGTransferRequestHost] || ![url.query hasPrefix:@"key="]) return nil;
    NSData *key = OGTransferDataFromHex([url.query substringFromIndex:4]);
    return key.length == OGTransferKeyLength ? key : nil;
}

+ (NSURL *)reportRequest
{
    return [NSURL URLWithString:[NSString stringWithFormat:@"%@://%@", OGCoreTransferOnegramScheme, OGTransferReportHost]];
}

+ (BOOL)isReportRequest:(NSURL *)url
{
    return [[url.scheme lowercaseString] isEqualToString:OGCoreTransferOnegramScheme] && [url.host isEqualToString:OGTransferReportHost];
}

+ (NSDictionary *)settings
{
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    OGOnegramCoreMode mode = [OGOnegramCore sharedCore].preferredMode;
    [settings setObject:[NSNumber numberWithInteger:mode] forKey:@"mode"];
    NSDictionary *servers = [[VLESSSubscriptions shared] transferableState];
    if (servers) [settings setObject:servers forKey:@"vless"];
    [settings setObject:[[VLESSCertificateTrust shared] trustedCertificates] forKey:@"certificates"];
    [settings setObject:[OGOnegramCore warpIdentities] forKey:@"warp"];
#ifndef ONEGRAM_ARMV6
    NSMutableDictionary *tor = [NSMutableDictionary dictionary];
    [tor setObject:[NSNumber numberWithInteger:[OGTorSettings bridgeMode]] forKey:@"bridgeMode"];
    [tor setObject:[NSNumber numberWithBool:[OGTorSettings concealsTor]] forKey:@"conceal"];
    [tor setObject:[NSNumber numberWithBool:[OGTorSettings strictNodes]] forKey:@"strictNodes"];
    [tor setObject:[NSNumber numberWithBool:[OGTorSettings isolatesDestinations]] forKey:@"isolate"];
    OGTransferSetText(tor, @"exitCountry", [OGTorSettings exitCountry]);
    OGTransferSetText(tor, @"entryNodes", [OGTorSettings entryNodes]);
    OGTransferSetText(tor, @"excludedNodes", [OGTorSettings excludedNodes]);
    OGTransferSetText(tor, @"options", [OGTorSettings advancedOptions]);
    OGTransferSetText(tor, @"bridges", [OGTorBridges storedText]);
    [settings setObject:tor forKey:@"tor"];
#endif
    return settings;
}

+ (NSData *)sealedSettingsForKey:(NSData *)key error:(NSError **)error
{
    if (key.length != OGTransferKeyLength) {
        OGTransferFail(error, OGTransferError(OGTransferFailureDamaged));
        return nil;
    }
    NSData *plain = [NSPropertyListSerialization dataFromPropertyList:[self settings] format:NSPropertyListBinaryFormat_v1_0 errorDescription:NULL];
    if (!plain.length || plain.length > OGTransferSizeLimit - OGTransferHeaderLength) {
        OGTransferFail(error, OGTransferError(OGTransferFailureDamaged));
        return nil;
    }
    uint8_t secret[OGTransferKeyLength], shared[OGTransferKeyLength];
    NSMutableData *sealed = [NSMutableData dataWithLength:OGTransferHeaderLength + plain.length];
    uint8_t *sender = sealed.mutableBytes, *nonce = sender + OGTransferKeyLength, *tag = nonce + OGTransferNonceLength, *text = tag + OGTransferTagLength;
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof(secret), secret) != 0 || SecRandomCopyBytes(kSecRandomDefault, OGTransferNonceLength, nonce) != 0) {
        OGTransferFail(error, OGTransferError(OGTransferFailureRandom));
        return nil;
    }
    crypto_x25519_public_key(sender, secret);
    BOOL valid = OGTransferSharedKey(shared, secret, key.bytes, key.bytes, sender);
    if (valid) crypto_aead_lock(text, tag, shared, nonce, NULL, 0, plain.bytes, plain.length);
    crypto_wipe(secret, sizeof(secret));
    crypto_wipe(shared, sizeof(shared));
    if (!valid) {
        OGTransferFail(error, OGTransferError(OGTransferFailureDamaged));
        return nil;
    }
    return sealed;
}

+ (NSURL *)responseWithSealedSettings:(NSData *)sealed
{
    NSString *query = sealed ? [@"?data=" stringByAppendingString:OGTransferHex(sealed)] : @"";
    return [NSURL URLWithString:[NSString stringWithFormat:@"%@://%@%@", OGCoreTransferCoreScheme, OGTransferResponseHost, query]];
}

+ (BOOL)isResponse:(NSURL *)url
{
    return [[url.scheme lowercaseString] isEqualToString:OGCoreTransferCoreScheme] && [url.host isEqualToString:OGTransferResponseHost];
}

+ (NSData *)sealedSettingsFromResponse:(NSURL *)url
{
    return [self isResponse:url] && [url.query hasPrefix:@"data="] ? OGTransferDataFromHex([url.query substringFromIndex:5]) : nil;
}

+ (NSData *)takeRequestSecret
{
    NSMutableDictionary *query = OGTransferKeychainQuery();
    [query setObject:(id)kCFBooleanTrue forKey:(id)kSecReturnData];
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((CFDictionaryRef)query, &result) != errSecSuccess) return nil;
    NSDictionary *request = [NSPropertyListSerialization propertyListFromData:(NSData *)result mutabilityOption:NSPropertyListImmutable format:NULL errorDescription:NULL];
    CFRelease(result);
    SecItemDelete((CFDictionaryRef)OGTransferKeychainQuery());
    if (![request isKindOfClass:[NSDictionary class]]) return nil;
    NSDate *date = OGTransferValue(request, @"date", [NSDate class]);
    NSData *secret = OGTransferValue(request, @"secret", [NSData class]);
    NSTimeInterval age = date ? -[date timeIntervalSinceNow] : -1;
    return secret.length == OGTransferKeyLength && age >= 0 && age <= OGTransferRequestLifetime ? secret : nil;
}

+ (NSDictionary *)openSealedSettings:(NSData *)sealed error:(NSError **)error
{
    NSData *secret = [self takeRequestSecret];
    if (!secret) {
        OGTransferFail(error, OGTransferError(OGTransferFailureExpired));
        return nil;
    }
    NSDictionary *settings = nil;
    if (sealed.length > OGTransferHeaderLength && sealed.length <= OGTransferSizeLimit) {
        const uint8_t *sender = sealed.bytes, *nonce = sender + OGTransferKeyLength, *tag = nonce + OGTransferNonceLength, *text = tag + OGTransferTagLength;
        uint8_t requester[OGTransferKeyLength], shared[OGTransferKeyLength];
        crypto_x25519_public_key(requester, secret.bytes);
        NSMutableData *plain = [NSMutableData dataWithLength:sealed.length - OGTransferHeaderLength];
        BOOL opened = OGTransferSharedKey(shared, secret.bytes, sender, requester, sender) &&
            crypto_aead_unlock(plain.mutableBytes, tag, shared, nonce, NULL, 0, text, plain.length) == 0;
        crypto_wipe(shared, sizeof(shared));
        id value = opened ? [NSPropertyListSerialization propertyListFromData:plain mutabilityOption:NSPropertyListImmutable format:NULL errorDescription:NULL] : nil;
        if ([value isKindOfClass:[NSDictionary class]]) settings = value;
    }
    if (!settings) OGTransferFail(error, OGTransferError(OGTransferFailureDamaged));
    return settings;
}

#ifndef ONEGRAM_ARMV6
+ (BOOL)applyTorSettings:(NSDictionary *)tor error:(NSError **)error
{
    BOOL applied = YES;
    NSUInteger line = 0;
    NSString *bridges = OGTransferValue(tor, @"bridges", [NSString class]);
    if (bridges.length && ![OGTorBridges saveText:bridges invalidLine:&line])
        applied = OGTransferFail(error, OGTransferTextError(@"Не удалось сохранить мосты Tor"));
    [OGTorSettings setBridgeMode:[OGTransferValue(tor, @"bridgeMode", [NSNumber class]) integerValue]];
    [OGTorSettings setConcealsTor:[OGTransferValue(tor, @"conceal", [NSNumber class]) boolValue]];
    [OGTorSettings setStrictNodes:[OGTransferValue(tor, @"strictNodes", [NSNumber class]) boolValue]];
    [OGTorSettings setIsolatesDestinations:[OGTransferValue(tor, @"isolate", [NSNumber class]) boolValue]];
    [OGTorSettings setExitCountry:OGTransferValue(tor, @"exitCountry", [NSString class])];
    if (![OGTorSettings setEntryNodes:OGTransferValue(tor, @"entryNodes", [NSString class])] ||
        ![OGTorSettings setExcludedNodes:OGTransferValue(tor, @"excludedNodes", [NSString class])] ||
        ![OGTorSettings setAdvancedOptions:OGTransferValue(tor, @"options", [NSString class]) ?: @"" invalidLine:&line])
        applied = OGTransferFail(error, OGTransferTextError(@"Не удалось сохранить параметры Tor"));
    return applied;
}
#endif

+ (BOOL)applySettings:(NSDictionary *)settings error:(NSError **)error
{
    BOOL applied = YES;
    if (error) *error = nil;
    NSDictionary *servers = OGTransferValue(settings, @"vless", [NSDictionary class]);
    NSString *serversError = nil;
    if (servers && ![[VLESSSubscriptions shared] mergeTransferredState:servers error:&serversError])
        applied = OGTransferFail(error, OGTransferTextError(serversError));
    [[VLESSCertificateTrust shared] addTrustedCertificates:OGTransferValue(settings, @"certificates", [NSDictionary class])];
    NSDictionary *warp = OGTransferValue(settings, @"warp", [NSDictionary class]);
    NSError *warpError = nil;
    if (warp && ![OGOnegramCore restoreWarpIdentities:warp error:&warpError])
        applied = OGTransferFail(error, warpError);
#ifndef ONEGRAM_ARMV6
    NSDictionary *tor = OGTransferValue(settings, @"tor", [NSDictionary class]);
    if (tor && ![self applyTorSettings:tor error:error]) applied = NO;
#endif
    OGOnegramCoreMode mode = [OGTransferValue(settings, @"mode", [NSNumber class]) integerValue];
    [[OGOnegramCore sharedCore] setPreferredMode:mode];
    [[NSUserDefaults standardUserDefaults] synchronize];
    return applied;
}

@end
