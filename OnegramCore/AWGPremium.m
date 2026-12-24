#import "AWGPremium.h"
#import "AWGBundle.h"
#import "AWGCrypto.h"
#import "AWGPremiumGateway.h"
#import "OGCoreHTTPSFetch.h"
#import "OGCoreJSON.h"
#import "OGOnegramCore.h"
#import "VLESSConfig.h"
#import "VLESSSubscriptions.h"

#include <openssl/crypto.h>
#include <stdio.h>
#include <time.h>

static NSString * const AWGPremiumHost = @"gw.amnezia.org";
static NSString * const AWGPremiumConfigPath = @"/v1/config";
static NSString * const AWGPremiumRevokePath = @"/v1/revoke_config";
static NSString * const AWGPremiumKeyPlaceholder = @"$WIREGUARD_CLIENT_PRIVATE_KEY";
static NSString * const AWGPremiumClientName = @"Onegram";
static NSString * const AWGPremiumClientVersion = @"5.1.0.6";

enum {
    AWGPremiumAnswerLimit = 1024 * 1024
};

static NSString *AWGPremiumText(id value) {
    return [value isKindOfClass:[NSString class]] && [value length] ? value : nil;
}

static NSDictionary *AWGPremiumDictionary(id value) {
    return [value isKindOfClass:[NSDictionary class]] ? value : nil;
}

static BOOL AWGPremiumPlainCode(NSString *code) {
    NSMutableCharacterSet *forbidden = [[[NSCharacterSet whitespaceAndNewlineCharacterSet] mutableCopy] autorelease];
    [forbidden formUnionWithCharacterSet:[NSCharacterSet controlCharacterSet]];
    return code.length && code.length <= 64 && [code rangeOfCharacterFromSet:forbidden].location == NSNotFound;
}

static NSDictionary *AWGPremiumKeyFields(NSString *text) {
    NSDictionary *document = [AWGBundle documentFromText:text];
    NSDictionary *auth = AWGPremiumDictionary([document objectForKey:@"auth_data"]);
    NSDictionary *api = AWGPremiumDictionary([document objectForKey:@"api_config"]);
    id version = [document objectForKey:@"config_version"];
    if (!auth || !api || ![version isKindOfClass:[NSNumber class]] || [version doubleValue] != 2.0) return nil;
    NSString *key = AWGPremiumText([auth objectForKey:@"api_key"]);
    NSString *service = AWGPremiumText([api objectForKey:@"service_type"]);
    NSString *protocol = AWGPremiumText([api objectForKey:@"service_protocol"]);
    NSString *country = AWGPremiumText([api objectForKey:@"user_country_code"]);
    if (!key || !service || !protocol || !country) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:key, @"api_key", service, @"service_type", protocol, @"service_protocol",
            country, @"user_country_code", nil];
}

static NSString *AWGPremiumLanguage(void) {
    NSArray *languages = [NSLocale preferredLanguages];
    NSString *language = languages.count ? [[languages objectAtIndex:0] lowercaseString] : nil;
    return language.length >= 2 ? [language substringToIndex:2] : @"en";
}

static NSString *AWGPremiumFlag(NSString *code) {
    if (code.length != 2) return nil;
    NSString *upper = [code uppercaseString];
    unichar letters[4];
    for (NSUInteger i = 0; i < 2; i++) {
        unichar c = [upper characterAtIndex:i];
        if (c < 'A' || c > 'Z') return nil;
        letters[i * 2] = 0xD83C;
        letters[i * 2 + 1] = (unichar)(0xDDE6 + c - 'A');
    }
    return [NSString stringWithCharacters:letters length:4];
}

static NSNumber *AWGPremiumExpiry(NSString *text) {
    const char *bytes = [text UTF8String];
    int year, month, day, hour, minute, second, used = 0;
    if (!bytes || sscanf(bytes, "%4d-%2d-%2d%*1[ T]%2d:%2d:%2d%n", &year, &month, &day, &hour, &minute, &second, &used) != 6 ||
        year < 2000 || year > 2200 || month < 1 || month > 12 || day < 1 || day > 31 || hour > 23 || minute > 59 || second > 60)
        return nil;
    const char *rest = bytes + used;
    if (*rest == '.') {
        rest++;
        while (*rest >= '0' && *rest <= '9') rest++;
    }
    long offset = 0;
    if (*rest == '+' || *rest == '-') {
        int offsetHours = 0, offsetMinutes = 0;
        if (sscanf(rest + 1, "%2d:%2d", &offsetHours, &offsetMinutes) != 2 || offsetHours > 23 || offsetMinutes > 59) return nil;
        offset = (long)(offsetHours * 3600 + offsetMinutes * 60) * (*rest == '-' ? -1 : 1);
    } else if (*rest != 'Z' && *rest != 0) {
        return nil;
    }
    struct tm moment;
    memset(&moment, 0, sizeof(moment));
    moment.tm_year = year - 1900;
    moment.tm_mon = month - 1;
    moment.tm_mday = day;
    moment.tm_hour = hour;
    moment.tm_min = minute;
    moment.tm_sec = second;
    time_t seconds = timegm(&moment);
    return seconds == (time_t)-1 ? nil : [NSNumber numberWithLongLong:(long long)seconds - offset];
}

static NSString *AWGPremiumFailure(NSInteger status, NSDictionary *answer) {
    NSString *message = AWGPremiumText([answer objectForKey:@"message"]) ?: @"";
    NSString *lowered = [message lowercaseString];
    switch (status) {
        case 402:
            if ([answer objectForKey:@"captcha_id"] || [answer objectForKey:@"captcha_image"] ||
                [lowered rangeOfString:@"captcha"].location != NSNotFound || [lowered rangeOfString:@"rate limit"].location != NSNotFound)
                return @"Шлюз Amnezia просит пройти капчу, попробуйте позже";
            return @"Подписка Amnezia Premium не активна";
        case 404: return @"Шлюз Amnezia не знает этот ключ";
        case 408: return @"Шлюз Amnezia не ответил вовремя";
        case 409:
            if ([lowered rangeOfString:@"trial"].location != NSNotFound) return @"Пробный период этого ключа уже использован";
            return @"Достигнут лимит устройств подписки Amnezia Premium";
        case 422:
            if ([message isEqualToString:@"Failed to retrieve subscription information. Is it activated?"]) return @"Срок подписки Amnezia Premium истёк";
            return @"Шлюз Amnezia отклонил запрос (422)";
        case 429: return @"Слишком много запросов к шлюзу Amnezia, попробуйте позже";
        case 501: return @"Шлюз Amnezia требует более новую версию клиента";
        default: {
            NSString *clean = [[message componentsSeparatedByCharactersInSet:[NSCharacterSet controlCharacterSet]] componentsJoinedByString:@" "];
            if (clean.length > 96) clean = [clean substringToIndex:96];
            return clean.length ? [NSString stringWithFormat:@"Ошибка шлюза Amnezia %ld: %@", (long)status, clean]
                                : [NSString stringWithFormat:@"Ошибка шлюза Amnezia %ld", (long)status];
        }
    }
}

static NSInteger AWGPremiumStatus(NSDictionary *answer) {
    id status = [answer objectForKey:@"http_status"];
    NSInteger value = [status isKindOfClass:[NSNumber class]] ? [status integerValue] : 0;
    return value >= 300 ? value : 0;
}

static int AWGPremiumReceiveBody(void *context, const uint8_t *bytes, size_t length, int64_t expectedLength) {
    NSMutableData *body = context;
    if (body.length + length > AWGPremiumAnswerLimit) return 1;
    [body appendBytes:bytes length:length];
    return 0;
}

static NSDictionary *AWGPremiumContainer(NSDictionary *root) {
    NSArray *containers = [[root objectForKey:@"containers"] isKindOfClass:[NSArray class]] ? [root objectForKey:@"containers"] : nil;
    NSString *preferred = AWGPremiumText([root objectForKey:@"defaultContainer"]);
    for (NSUInteger pass = preferred ? 0 : 1; pass < 2; pass++) {
        for (id value in containers) {
            NSDictionary *container = AWGPremiumDictionary(value);
            if (pass == 0 && ![AWGPremiumText([container objectForKey:@"container"]) isEqualToString:preferred]) continue;
            for (NSString *kind in [NSArray arrayWithObjects:@"awg", @"wireguard", nil]) {
                NSDictionary *protocol = AWGPremiumDictionary([container objectForKey:kind]);
                if (protocol) return protocol;
            }
        }
    }
    return nil;
}

static NSString *AWGPremiumConfigText(NSDictionary *protocol) {
    id last = [protocol objectForKey:@"last_config"];
    NSDictionary *settings = AWGPremiumDictionary(last);
    if (!settings && AWGPremiumText(last))
        settings = AWGPremiumDictionary(OGCoreJSONObjectWithData([last dataUsingEncoding:NSUTF8StringEncoding], NULL));
    return AWGPremiumText([settings objectForKey:@"config"]);
}

static NSArray *AWGPremiumCountries(NSDictionary *root) {
    NSDictionary *api = AWGPremiumDictionary([root objectForKey:@"api_config"]);
    id listed = [api objectForKey:@"available_countries"];
    NSMutableArray *countries = [NSMutableArray array];
    if (![listed isKindOfClass:[NSArray class]]) return countries;
    for (id value in listed) {
        NSDictionary *entry = AWGPremiumDictionary(value);
        NSString *code = AWGPremiumText([entry objectForKey:@"server_country_code"]);
        NSString *name = AWGPremiumText([entry objectForKey:@"server_country_name"]);
        id protocols = [entry objectForKey:@"available_protocols"];
        if (!AWGPremiumPlainCode(code) || !name || (protocols && ![protocols isKindOfClass:[NSArray class]])) continue;
        if ([protocols count] && ![protocols containsObject:@"awg"]) continue;
        NSMutableDictionary *country = [NSMutableDictionary dictionaryWithObjectsAndKeys:code, @"code", name, @"name", nil];
        NSString *flag = AWGPremiumText([entry objectForKey:@"server_country_code_l10n"]);
        if (flag.length == 2) [country setObject:[flag lowercaseString] forKey:@"flag"];
        [countries addObject:country];
    }
    return countries;
}

@implementation AWGPremium

+ (AWGPremium *)shared {
    static AWGPremium *premium;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ premium = [[AWGPremium alloc] init]; });
    return premium;
}

+ (BOOL)isKeyText:(NSString *)text {
    return AWGPremiumKeyFields(text) != nil;
}

- (NSData *)postBody:(NSData *)body path:(NSString *)path socksPort:(uint16_t)socksPort statusCode:(int *)statusCode
         unreachable:(BOOL *)unreachable error:(NSString **)error {
    const char *headers[] = {"Content-Type: application/json", "Accept: application/json", NULL};
    NSMutableData *answer = [NSMutableData data];
    OGCoreFetchRequest request;
    memset(&request, 0, sizeof(request));
    request.host = [AWGPremiumHost UTF8String];
    request.port = 80;
    request.path = [path UTF8String];
    request.headers = headers;
    request.idleTimeoutSeconds = 20;
    request.maximumBodyLength = AWGPremiumAnswerLimit;
    request.receiveBody = AWGPremiumReceiveBody;
    request.context = answer;
    request.socksPort = socksPort;
    request.method = "POST";
    request.body = body.bytes;
    request.bodyLength = body.length;
    request.cleartext = 1;
    request.receivesEveryBody = 1;
    OGCoreFetchHead head;
    OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
    *unreachable = status == OGCoreFetchStatusResolve || status == OGCoreFetchStatusConnect || status == OGCoreFetchStatusIO ||
        status == OGCoreFetchStatusTimeout || status == OGCoreFetchStatusProtocol;
    if (status != OGCoreFetchStatusOK) {
        *error = status == OGCoreFetchStatusTimeout ? @"Шлюз Amnezia не ответил вовремя"
               : status == OGCoreFetchStatusTooLarge || status == OGCoreFetchStatusRejected ? @"Ответ шлюза Amnezia слишком большой"
               : @"Не удалось связаться со шлюзом Amnezia";
        return nil;
    }
    *statusCode = head.statusCode;
    return answer;
}

- (NSDictionary *)exchange:(NSDictionary *)payload path:(NSString *)path apiStatus:(NSInteger *)apiStatus error:(NSString **)error {
    *apiStatus = 0;
    NSData *json = OGCoreJSONDataWithObject(payload, NULL);
    AWGPremiumSession session;
    char *sealed = json.length ? AWGPremiumSeal(AWGPremiumGatewayKey, json.bytes, json.length, &session) : NULL;
    if (!sealed) {
        *error = @"Не удалось зашифровать запрос к шлюзу Amnezia";
        return nil;
    }
    NSData *body = [NSData dataWithBytesNoCopy:sealed length:strlen(sealed) freeWhenDone:YES];
    uint16_t proxyPort = [OGOnegramCore sharedCore].streamProxyPort;
    BOOL unreachable = NO;
    int statusCode = 0;
    NSString *failure = nil;
    NSData *answer = proxyPort ? [self postBody:body path:path socksPort:proxyPort statusCode:&statusCode unreachable:&unreachable error:&failure] : nil;
    if (!proxyPort || (!answer && unreachable))
        answer = [self postBody:body path:path socksPort:0 statusCode:&statusCode unreachable:&unreachable error:&failure];
    if (!answer) {
        AWGPremiumForget(&session);
        *error = failure;
        return nil;
    }
    size_t openedLength = 0;
    uint8_t *opened = AWGPremiumOpen(&session, answer.bytes, answer.length, &openedLength);
    AWGPremiumForget(&session);
    NSDictionary *document = nil;
    if (opened) {
        document = AWGPremiumDictionary(OGCoreJSONObjectWithData([NSData dataWithBytes:opened length:openedLength], NULL));
        OPENSSL_cleanse(opened, openedLength);
        free(opened);
    } else {
        NSDictionary *plain = AWGPremiumDictionary(OGCoreJSONObjectWithData(answer, NULL));
        *apiStatus = AWGPremiumStatus(plain);
        *error = *apiStatus ? [NSString stringWithFormat:@"Шлюз Amnezia отклонил запрос (%ld)", (long)*apiStatus]
               : statusCode != 200 ? [NSString stringWithFormat:@"Шлюз Amnezia ответил HTTP %d", statusCode]
               : @"Ответ шлюза Amnezia не расшифровался";
        return nil;
    }
    if (!document) {
        *error = @"Шлюз Amnezia прислал неверный ответ";
        return nil;
    }
    *apiStatus = AWGPremiumStatus(document);
    if (*apiStatus) {
        *error = AWGPremiumFailure(*apiStatus, document);
        return nil;
    }
    return document;
}

- (NSMutableDictionary *)requestForFields:(NSDictionary *)fields country:(NSString *)country installation:(NSString *)installation {
    NSMutableDictionary *request = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        [NSDictionary dictionaryWithObject:[fields objectForKey:@"api_key"] forKey:@"api_key"], @"auth_data",
        [fields objectForKey:@"user_country_code"], @"user_country_code",
        [fields objectForKey:@"service_type"], @"service_type",
        @"ios", @"os_version",
        AWGPremiumClientName, @"cli_name",
        AWGPremiumClientVersion, @"app_version",
        installation, @"installation_uuid", nil];
    if (country.length) [request setObject:country forKey:@"server_country_code"];
    return request;
}

- (NSDictionary *)profileForKey:(NSString *)keyText country:(NSString *)country installation:(NSString *)installation error:(NSString **)error {
    NSDictionary *fields = AWGPremiumKeyFields(keyText);
    if (!fields) {
        *error = @"Это не ключ Amnezia Premium";
        return nil;
    }
    NSData *privateKey = [AWGCrypto generatePrivateKey];
    NSData *publicKey = privateKey ? [AWGCrypto publicKeyFromPrivateKey:privateKey] : nil;
    if (!publicKey) {
        *error = @"Не удалось создать ключ WireGuard";
        return nil;
    }
    NSMutableDictionary *request = [self requestForFields:fields country:country installation:installation];
    [request setObject:[fields objectForKey:@"service_protocol"] forKey:@"service_protocol"];
    [request setObject:[AWGCrypto base64Encode:publicKey] forKey:@"public_key"];
    [request setObject:AWGPremiumLanguage() forKey:@"app_language"];
    [request setObject:@"github" forKey:@"distribution"];
    NSInteger apiStatus = 0;
    NSDictionary *answer = [self exchange:request path:AWGPremiumConfigPath apiStatus:&apiStatus error:error];
    if (!answer) return nil;
    NSDictionary *root = [AWGBundle documentFromText:AWGPremiumText([answer objectForKey:@"config"])];
    if (!root) {
        *error = @"Шлюз Amnezia не прислал конфигурацию";
        return nil;
    }
    NSString *template = AWGPremiumConfigText(AWGPremiumContainer(root) ?: [NSDictionary dictionary]);
    if (!template) {
        *error = @"В ответе шлюза Amnezia нет конфигурации AmneziaWG";
        return nil;
    }
    if ([template rangeOfString:AWGPremiumKeyPlaceholder].location == NSNotFound) {
        *error = @"В конфигурации Amnezia Premium нет места для ключа";
        return nil;
    }
    NSString *text = [template stringByReplacingOccurrencesOfString:AWGPremiumKeyPlaceholder withString:[AWGCrypto base64Encode:privateKey]];
    NSArray *lines = [text rangeOfString:@"$WIREGUARD"].location == NSNotFound ? [VLESSConfig linesFromText:text] : nil;
    VLESSConfig *config = lines.count == 1 ? [VLESSConfig configFromURI:[lines objectAtIndex:0]] : nil;
    if (!config) {
        *error = @"Конфигурация Amnezia Premium не поддерживается";
        return nil;
    }
    if (![config isSupported]) {
        *error = [config unsupportedReason];
        return nil;
    }
    NSArray *countries = AWGPremiumCountries(root);
    NSString *code = AWGPremiumText([root objectForKey:@"server_country_code"]);
    if (!AWGPremiumPlainCode(code)) code = nil;
    NSString *name = AWGPremiumText([root objectForKey:@"server_country_name"]) ?: code;
    NSString *flag = nil;
    for (NSDictionary *entry in countries) if ([[entry objectForKey:@"code"] isEqualToString:code]) flag = [entry objectForKey:@"flag"];
    NSString *emoji = AWGPremiumFlag(flag ?: code);
    NSString *title = name.length ? (emoji ? [NSString stringWithFormat:@"%@ %@", emoji, name] : name) : @"Amnezia Premium";
    NSMutableDictionary *profile = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        keyText, @"key",
        code ?: @"", @"country",
        name ?: @"", @"countryName",
        countries, @"countries",
        [VLESSConfig line:[lines objectAtIndex:0] named:title], @"line", nil];
    NSNumber *expire = AWGPremiumExpiry(AWGPremiumText([AWGPremiumDictionary([AWGPremiumDictionary([root objectForKey:@"api_config"]) objectForKey:@"public_key"]) objectForKey:@"expires_at"]));
    if (expire) [profile setObject:expire forKey:@"expire"];
    return profile;
}

- (NSString *)releaseKey:(NSString *)keyText country:(NSString *)country installation:(NSString *)installation {
    NSDictionary *fields = AWGPremiumKeyFields(keyText);
    if (!fields) return @"Сохранённый ключ не читается";
    NSInteger apiStatus = 0;
    NSString *failure = nil;
    if ([self exchange:[self requestForFields:fields country:country installation:installation] path:AWGPremiumRevokePath
             apiStatus:&apiStatus error:&failure] || apiStatus == 404) return nil;
    return failure ?: @"Шлюз Amnezia не ответил";
}

- (BOOL)storeProfileForKey:(NSString *)keyText country:(NSString *)country error:(NSString **)error {
    VLESSSubscriptions *store = [VLESSSubscriptions shared];
    NSString *installation = [store premiumInstallation:error];
    if (!installation) return NO;
    NSString *failure = nil;
    NSDictionary *profile = [self profileForKey:keyText country:country installation:installation error:&failure];
    if (!profile) {
        if (error) *error = failure;
        return NO;
    }
    return [store storePremium:profile error:error];
}

- (BOOL)activateKey:(NSString *)text error:(NSString **)error {
    NSString *keyText = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!AWGPremiumKeyFields(keyText)) {
        if (error) *error = @"Это не ключ Amnezia Premium";
        return NO;
    }
    @synchronized (self) {
        VLESSSubscriptions *store = [VLESSSubscriptions shared];
        NSDictionary *previous = [store premium];
        if (![self storeProfileForKey:keyText country:@"" error:error]) return NO;
        NSString *previousKey = [previous objectForKey:@"key"];
        if (previousKey && ![previousKey isEqualToString:keyText]) {
            NSString *failure = [self releaseKey:previousKey country:[previous objectForKey:@"country"] installation:[store premiumInstallation:NULL]];
            if (failure) OGCoreLog(@"[amnezia] previous premium key slot not released: %@", failure);
        }
        return YES;
    }
}

- (BOOL)selectCountry:(NSString *)code error:(NSString **)error {
    @synchronized (self) {
        NSDictionary *premium = [[VLESSSubscriptions shared] premium];
        if (!premium) {
            if (error) *error = @"Ключ Amnezia Premium не добавлен";
            return NO;
        }
        BOOL listed = NO;
        for (NSDictionary *country in [premium objectForKey:@"countries"]) if ([[country objectForKey:@"code"] isEqualToString:code]) listed = YES;
        if (!listed) {
            if (error) *error = @"Эта страна недоступна";
            return NO;
        }
        return [self storeProfileForKey:[premium objectForKey:@"key"] country:code error:error];
    }
}

- (BOOL)refresh:(NSString **)error {
    @synchronized (self) {
        NSDictionary *premium = [[VLESSSubscriptions shared] premium];
        if (!premium) {
            if (error) *error = @"Ключ Amnezia Premium не добавлен";
            return NO;
        }
        return [self storeProfileForKey:[premium objectForKey:@"key"] country:[premium objectForKey:@"country"] error:error];
    }
}

- (BOOL)forget:(NSString **)warning error:(NSString **)error {
    if (warning) *warning = nil;
    @synchronized (self) {
        VLESSSubscriptions *store = [VLESSSubscriptions shared];
        NSDictionary *premium = [store premium];
        if (!premium) return YES;
        NSString *installation = [store premiumInstallation:NULL];
        NSString *failure = installation ? [self releaseKey:[premium objectForKey:@"key"] country:[premium objectForKey:@"country"] installation:installation]
                                         : @"Нет идентификатора устройства";
        if (![store storePremium:nil error:error]) return NO;
        if (failure && warning) *warning = failure;
        return YES;
    }
}

@end
