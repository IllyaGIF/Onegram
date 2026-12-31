#import "VLESSSubscriptions.h"
#import "VLESSConfig.h"
#import "VLESSCertificateTrust.h"
#import "OGOnegramCore.h"
#import "OGCoreHTTPSFetch.h"
#import "VLESSEncoding.h"
#import "VLESSHapp.h"
#import "VLESSIncy.h"
#include <sys/sysctl.h>
#import <Security/Security.h>
#import "OGCoreSupport.h"

NSString * const VLESSSubscriptionsDidChangeNotification = @"VLESSSubscriptionsDidChangeNotification";
NSString * const VLESSSubscriptionsInfoDidChangeNotification = @"VLESSSubscriptionsInfoDidChangeNotification";

static NSString * const kVLKeychainService = @"Onegram.VLESS";
static NSString * const kVLLegacyKeychainService = @"Onegram.DantePower";
static NSString * const kVLKeychainAccount = @"configuration";
static NSString * const kVLLegacySubsKey = @"power_subscriptions";
static NSString * const kVLLegacyManualKey = @"power_configs";
static const NSTimeInterval kVLRefreshEvery = 3600;          
static const NSTimeInterval kVLRetryAfterFailure = 10 * 60;
static const NSTimeInterval kVLRefreshCheckInterval = 60;
static const NSInteger kVLSubscriptionFormat = 3;

static BOOL VLStringLines(id lines) {
    if (![lines isKindOfClass:[NSArray class]]) return NO;
    for (id line in lines) if (![line isKindOfClass:[NSString class]] || ![VLESSConfig configFromURI:line]) return NO;
    return YES;
}

static BOOL VLValidPremium(id premium) {
    if (![premium isKindOfClass:[NSDictionary class]]) return NO;
    id line = [premium objectForKey:@"line"];
    if (![[premium objectForKey:@"key"] isKindOfClass:[NSString class]] || ![line isKindOfClass:[NSString class]] || ![VLESSConfig configFromURI:line] ||
        ![[premium objectForKey:@"country"] isKindOfClass:[NSString class]] || ![[premium objectForKey:@"countryName"] isKindOfClass:[NSString class]]) return NO;
    id expire = [premium objectForKey:@"expire"];
    if (expire && ![expire isKindOfClass:[NSNumber class]]) return NO;
    id countries = [premium objectForKey:@"countries"];
    if (![countries isKindOfClass:[NSArray class]]) return NO;
    for (id country in countries) {
        if (![country isKindOfClass:[NSDictionary class]] || ![[country objectForKey:@"code"] isKindOfClass:[NSString class]] ||
            ![[country objectForKey:@"name"] isKindOfClass:[NSString class]]) return NO;
        id flag = [country objectForKey:@"flag"];
        if (flag && ![flag isKindOfClass:[NSString class]]) return NO;
    }
    return YES;
}

static BOOL VLValidState(id value) {
    if (![value isKindOfClass:[NSDictionary class]] || !VLStringLines([value objectForKey:@"manual"])) return NO;
    id deviceID = [value objectForKey:@"deviceID"];
    if (deviceID && (![deviceID isKindOfClass:[NSString class]] || ![deviceID length])) return NO;
    id installation = [value objectForKey:@"premiumInstallation"];
    if (installation && (![installation isKindOfClass:[NSString class]] || ![installation length])) return NO;
    id premium = [value objectForKey:@"premium"];
    if (premium && !VLValidPremium(premium)) return NO;
    id selected = [value objectForKey:@"selected"];
    if (selected && ![selected isKindOfClass:[NSString class]]) return NO;
    id subscriptions = [value objectForKey:@"subscriptions"];
    if (![subscriptions isKindOfClass:[NSArray class]]) return NO;
    for (id sub in subscriptions) {
        if (![sub isKindOfClass:[NSDictionary class]] || ![[sub objectForKey:@"url"] isKindOfClass:[NSString class]] ||
            !VLStringLines([sub objectForKey:@"lines"])) return NO;
        for (NSString *key in [NSArray arrayWithObjects:@"fetchedAt", @"triedAt", @"upload", @"download", @"total", @"expire", @"updateInterval", @"format", nil]) {
            id number = [sub objectForKey:key];
            if (number && ![number isKindOfClass:[NSNumber class]]) return NO;
        }
        for (NSString *key in [NSArray arrayWithObjects:@"lastError", @"title", @"announce", @"supportURL", @"siteURL", @"skipped", nil]) {
            id text = [sub objectForKey:key];
            if (text && ![text isKindOfClass:[NSString class]]) return NO;
        }
    }
    return YES;
}

static BOOL VLEquivalentValues(id first, id second) {
    if (first == second) return YES;
    if ([first isKindOfClass:[NSNumber class]] && [second isKindOfClass:[NSNumber class]])
        return [(NSNumber *)first compare:second] == NSOrderedSame;
    if ([first isKindOfClass:[NSArray class]] && [second isKindOfClass:[NSArray class]]) {
        if ([first count] != [second count]) return NO;
        for (NSUInteger i = 0; i < [first count]; i++)
            if (!VLEquivalentValues([first objectAtIndex:i], [second objectAtIndex:i])) return NO;
        return YES;
    }
    if ([first isKindOfClass:[NSDictionary class]] && [second isKindOfClass:[NSDictionary class]]) {
        if ([first count] != [second count]) return NO;
        for (id key in first) if (!VLEquivalentValues([first objectForKey:key], [second objectForKey:key])) return NO;
        return YES;
    }
    return [first isEqual:second];
}

static NSString *VLLineWithoutExtra(NSString *line) {
    NSRange start = [line rangeOfString:@"?extra="];
    if (start.location == NSNotFound) start = [line rangeOfString:@"&extra="];
    if (start.location == NSNotFound) return nil;
    NSUInteger from = NSMaxRange(start);
    NSRange end = [line rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"&#"]
                                        options:0 range:NSMakeRange(from, line.length - from)];
    NSUInteger to = end.location == NSNotFound ? line.length : end.location;
    return [line stringByReplacingCharactersInRange:NSMakeRange(from, to - from) withString:@""];
}

static NSString *VLEquivalentLine(NSString *line, NSArray *lines) {
    NSString *base = VLLineWithoutExtra(line);
    if (!base) return nil;
    VLESSConfig *config = [VLESSConfig configFromURI:line];
    NSDictionary *extra = config.extra;
    if (!extra) return nil;
    for (NSString *candidate in lines) {
        if (![VLLineWithoutExtra(candidate) isEqualToString:base]) continue;
        VLESSConfig *candidateConfig = [VLESSConfig configFromURI:candidate];
        if (VLEquivalentValues(extra, candidateConfig.extra)) return candidate;
    }
    return nil;
}

static NSArray *VLReadableLines(id lines) {
    if (![lines isKindOfClass:[NSArray class]]) return [NSArray array];
    NSMutableArray *readable = [NSMutableArray arrayWithCapacity:[lines count]];
    for (id line in lines) if ([VLESSConfig configFromURI:line]) [readable addObject:line];
    return readable;
}

static NSDictionary *VLReadableState(id value) {
    if (VLValidState(value)) return value;
    if (![value isKindOfClass:[NSDictionary class]]) return nil;
    NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:value];
    [state setObject:VLReadableLines([value objectForKey:@"manual"]) forKey:@"manual"];
    id stored = [value objectForKey:@"subscriptions"];
    if ([stored isKindOfClass:[NSArray class]]) {
        NSMutableArray *subscriptions = [NSMutableArray arrayWithCapacity:[stored count]];
        for (id item in stored) {
            if (![item isKindOfClass:[NSDictionary class]]) return nil;
            NSMutableDictionary *subscription = [NSMutableDictionary dictionaryWithDictionary:item];
            [subscription setObject:VLReadableLines([item objectForKey:@"lines"]) forKey:@"lines"];
            [subscriptions addObject:subscription];
        }
        [state setObject:subscriptions forKey:@"subscriptions"];
    }
    return VLValidState(state) ? state : nil;
}

typedef struct {
    NSMutableData *body;
    NSMutableDictionary *headers;
} VLSubscriptionFetch;

static void VLSubscriptionReceiveHeader(void *context, const char *name, const char *value) {
    VLSubscriptionFetch *fetch = context;
    NSString *key = [[NSString stringWithUTF8String:name] lowercaseString];
    NSString *text = [NSString stringWithUTF8String:value];
    if (key && text) [fetch->headers setObject:text forKey:key];
}

static int VLSubscriptionReceiveBody(void *context, const uint8_t *bytes, size_t length, int64_t expectedLength) {
    VLSubscriptionFetch *fetch = context;
    [fetch->body appendBytes:bytes length:length];
    return 0;
}

static NSString *VLSubscriptionFailure(OGCoreFetchStatus status) {
    switch (status) {
        case OGCoreFetchStatusResolve: return @"Не удалось найти сервер подписки";
        case OGCoreFetchStatusConnect: return @"Не удалось подключиться к серверу подписки";
        case OGCoreFetchStatusTLS: return @"Не удалось установить защищённое соединение с сервером подписки";
        case OGCoreFetchStatusCertificate: return @"Сертификат сервера подписки не прошёл проверку";
        case OGCoreFetchStatusTimeout: return @"Истекло время загрузки подписки";
        case OGCoreFetchStatusTooLarge: return @"Подписка превышает 4 МБ";
        default: return @"Не удалось загрузить подписку";
    }
}

static NSString *VLSubscriptionSystemVersion(void) {
    NSDictionary *system = [NSDictionary dictionaryWithContentsOfFile:@"/System/Library/CoreServices/SystemVersion.plist"];
    NSString *version = [system objectForKey:@"ProductVersion"];
    return [version isKindOfClass:[NSString class]] && version.length ? version : @"0";
}

static NSString *VLSubscriptionDeviceModel(void) {
    char model[64];
    size_t length = sizeof(model);
    if (sysctlbyname("hw.machine", model, &length, NULL, 0) != 0 || !length) return @"iPhone";
    model[sizeof(model) - 1] = 0;
    return [NSString stringWithUTF8String:model] ?: @"iPhone";
}

static NSURL *VLSubscriptionAddress(NSString *text, BOOL *happ, NSString **name) {
    NSString *address = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    *happ = NO;
    if (name) *name = nil;
    if ([VLESSIncy isLink:address] && !(address = [VLESSIncy sourceOfLink:address name:name])) return nil;
    *happ = [VLESSHapp isLink:address];
    if (*happ && [VLESSHapp resolveLink:address text:&address] != VLHappContentSubscription) return nil;
    NSURL *url = [NSURL URLWithString:address];
    if (!url.host.length || ![url.scheme.lowercaseString isEqualToString:@"https"] || url.user.length || url.password.length) return nil;
    return url;
}

static NSData *VLSubscriptionDownload(NSURL *url, NSString *agent, NSString *deviceID, uint16_t socksPort,
                                      NSInteger *statusCode, NSDictionary **headers, BOOL *unreachable, NSString **error) {
    NSURL *current = url;
    *unreachable = NO;
    for (NSUInteger hop = 0; hop <= 5; hop++) {
        NSNumber *portNumber = current.port;
        NSInteger port = portNumber ? [portNumber integerValue] : 443;
        if (![current.scheme.lowercaseString isEqualToString:@"https"] || !current.host.length ||
            current.user.length || current.password.length || port < 1 || port > 65535) {
            *error = hop ? @"Недопустимое перенаправление подписки" : @"Нужна ссылка подписки https:// без имени пользователя и пароля";
            return nil;
        }
        NSString *path = [(NSString *)CFURLCopyPath((CFURLRef)current) autorelease];
        NSString *query = [(NSString *)CFURLCopyQueryString((CFURLRef)current, NULL) autorelease];
        NSString *resource = path.length ? path : @"/";
        if (query.length) resource = [resource stringByAppendingFormat:@"?%@", query];
        NSArray *lines = [NSArray arrayWithObjects:
            [NSString stringWithFormat:@"User-Agent: %@", agent],
            [NSString stringWithFormat:@"x-hwid: %@", deviceID],
            @"x-device-os: iOS",
            [NSString stringWithFormat:@"x-ver-os: %@", VLSubscriptionSystemVersion()],
            [NSString stringWithFormat:@"x-device-model: %@", VLSubscriptionDeviceModel()],
            @"Accept: text/plain, application/json;q=0.9, */*;q=0.1", nil];
        const char *fields[7];
        for (NSUInteger i = 0; i < lines.count; i++) fields[i] = [[lines objectAtIndex:i] UTF8String];
        fields[lines.count] = NULL;
        VLSubscriptionFetch fetch;
        fetch.body = [NSMutableData data];
        fetch.headers = [NSMutableDictionary dictionary];
        OGCoreFetchRequest request;
        memset(&request, 0, sizeof(request));
        request.host = [current.host UTF8String];
        request.port = (uint16_t)port;
        request.path = [resource UTF8String];
        request.headers = fields;
        request.idleTimeoutSeconds = 20;
        request.maximumBodyLength = 4 * 1024 * 1024;
        request.receiveBody = VLSubscriptionReceiveBody;
        request.receiveHeader = VLSubscriptionReceiveHeader;
        request.context = &fetch;
        request.socksPort = socksPort;
        OGCoreFetchHead head;
        OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
        if (status != OGCoreFetchStatusOK) {
            *unreachable = status == OGCoreFetchStatusResolve || status == OGCoreFetchStatusConnect ||
                status == OGCoreFetchStatusTLS || status == OGCoreFetchStatusIO ||
                status == OGCoreFetchStatusTimeout || status == OGCoreFetchStatusProtocol;
            *error = VLSubscriptionFailure(status);
            return nil;
        }
        if ((head.statusCode == 301 || head.statusCode == 302 || head.statusCode == 303 ||
             head.statusCode == 307 || head.statusCode == 308) && head.location[0]) {
            NSString *location = [NSString stringWithUTF8String:head.location];
            current = location ? [[NSURL URLWithString:location relativeToURL:current] absoluteURL] : nil;
            if (!current) {
                *error = @"Недопустимое перенаправление подписки";
                return nil;
            }
            continue;
        }
        *statusCode = head.statusCode;
        *headers = fetch.headers;
        return fetch.body;
    }
    *error = @"Недопустимое перенаправление подписки";
    return nil;
}

static BOOL VLIntervalPassed(NSTimeInterval since, NSTimeInterval interval, NSTimeInterval now) {
    return now < since || now - since >= interval;
}

@implementation VLESSSubscriptions {
    dispatch_queue_t _queue;       
    volatile BOOL _refreshing;
    NSTimeInterval _lastAttempt;
    NSDictionary *_state;
    NSError *_storageError;
}

+ (VLESSSubscriptions *)shared {
    static VLESSSubscriptions *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[VLESSSubscriptions alloc] init]; });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queue = dispatch_queue_create("org.onegram.vless.subscriptions", NULL);
        [self loadState];
    }
    return self;
}

- (void)loadState {
    [_storageError release];
    _storageError = nil;
    CFTypeRef result = NULL;
    OSStatus status = OGCoreMoveKeychainItem(kVLLegacyKeychainService, kVLKeychainService, kVLKeychainAccount);
    if (status == errSecSuccess) {
        NSMutableDictionary *query = [self keychainQuery];
        [query setObject:(id)kCFBooleanTrue forKey:(id)kSecReturnData];
        status = SecItemCopyMatching((CFDictionaryRef)query, &result);
    }
    if (status == errSecSuccess) {
        NSDictionary *state = VLReadableState([NSPropertyListSerialization propertyListFromData:(NSData *)result mutabilityOption:NSPropertyListImmutable format:NULL errorDescription:NULL]);
        if (state) _state = [state copy];
        else _storageError = [[NSError errorWithDomain:@"Onegram.VLESS" code:2 userInfo:[NSDictionary dictionaryWithObject:@"Не удалось прочитать сохранённые настройки VLESS" forKey:NSLocalizedDescriptionKey]] retain];
        CFRelease(result);
    } else if (status == errSecItemNotFound) {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSDictionary *state = [NSDictionary dictionaryWithObjectsAndKeys:
            [defaults objectForKey:kVLLegacyManualKey] ?: [NSArray array], @"manual",
            [defaults objectForKey:kVLLegacySubsKey] ?: [NSArray array], @"subscriptions", nil];
        if ([self saveState:VLReadableState(state) error:NULL]) {
            [defaults removeObjectForKey:kVLLegacyManualKey];
            [defaults removeObjectForKey:kVLLegacySubsKey];
            [defaults synchronize];
        }
    } else _storageError = [[NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil] retain];
}

- (NSDictionary *)currentState {
    if (!_state && [_storageError.domain isEqualToString:NSOSStatusErrorDomain]) [self loadState];
    return _state;
}

- (BOOL)stateAvailable:(NSString **)error {
    if ([self currentState]) return YES;
    if (error) *error = _storageError.localizedDescription ?: @"Настройки VLESS недоступны";
    return NO;
}

- (void)dealloc {
    dispatch_release(_queue);
    [_state release];
    [_storageError release];
    [super dealloc];
}

- (NSMutableDictionary *)keychainQuery {
    return [NSMutableDictionary dictionaryWithObjectsAndKeys:
        (id)kSecClassGenericPassword, (id)kSecClass,
        kVLKeychainService, (id)kSecAttrService,
        kVLKeychainAccount, (id)kSecAttrAccount, nil];
}

- (NSError *)storageError {
    @synchronized (self) {
        [self currentState];
        return [[_storageError retain] autorelease];
    }
}

- (void)postChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:VLESSSubscriptionsDidChangeNotification object:self];
}

- (void)postInfoChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:VLESSSubscriptionsInfoDidChangeNotification object:self];
}

- (NSArray *)configurationLinesInState:(NSDictionary *)state {
    NSMutableArray *lines = [NSMutableArray arrayWithArray:[state objectForKey:@"manual"] ?: [NSArray array]];
    NSString *premium = [[state objectForKey:@"premium"] objectForKey:@"line"];
    if (premium) [lines addObject:premium];
    for (NSDictionary *subscription in [state objectForKey:@"subscriptions"]) [lines addObjectsFromArray:[subscription objectForKey:@"lines"]];
    return lines;
}

- (BOOL)saveState:(NSDictionary *)state error:(NSString **)error {
    if (!VLValidState(state)) {
        if (!_state && !_storageError) _storageError = [[NSError errorWithDomain:@"Onegram.VLESS" code:2 userInfo:
            [NSDictionary dictionaryWithObject:@"Повреждены настройки VLESS" forKey:NSLocalizedDescriptionKey]] retain];
        if (error) *error = @"Повреждены настройки VLESS";
        return NO;
    }
    if (!_state && _storageError) { if (error) *error = _storageError.localizedDescription; return NO; }
    NSString *selected = [state objectForKey:@"selected"];
    NSArray *configurationLines = selected ? [self configurationLinesInState:state] : nil;
    if (selected && ![configurationLines containsObject:selected]) {
        NSMutableDictionary *normalized = [NSMutableDictionary dictionaryWithDictionary:state];
        NSString *equivalent = VLEquivalentLine(selected, configurationLines);
        if (equivalent) [normalized setObject:equivalent forKey:@"selected"];
        else [normalized removeObjectForKey:@"selected"];
        state = normalized;
    }
    BOOL infoChanged = ![[state objectForKey:@"subscriptions"] isEqual:[_state objectForKey:@"subscriptions"]] ||
        !([[state objectForKey:@"premium"] isEqual:[_state objectForKey:@"premium"]] || (![state objectForKey:@"premium"] && ![_state objectForKey:@"premium"]));
    BOOL changed = ![[self configurationLinesInState:state] isEqual:[self configurationLinesInState:_state]] ||
        !([[_state objectForKey:@"selected"] isEqual:[state objectForKey:@"selected"]] || (![_state objectForKey:@"selected"] && ![state objectForKey:@"selected"]));
    NSString *description = nil;
    NSData *data = [NSPropertyListSerialization dataFromPropertyList:state format:NSPropertyListBinaryFormat_v1_0 errorDescription:&description];
    OSStatus status = errSecParam;
    if (data) {
        NSMutableDictionary *query = [self keychainQuery];
        NSDictionary *attributes = [NSDictionary dictionaryWithObject:data forKey:(id)kSecValueData];
        status = SecItemUpdate((CFDictionaryRef)query, (CFDictionaryRef)attributes);
        if (status == errSecItemNotFound) {
            [query addEntriesFromDictionary:attributes];
            status = SecItemAdd((CFDictionaryRef)query, NULL);
        }
    }
    [_storageError release];
    _storageError = nil;
    if (status == errSecSuccess) {
        [_state release];
        _state = [state copy];
        if (changed) [self performSelectorOnMainThread:@selector(postChange) withObject:nil waitUntilDone:NO];
        else if (infoChanged) [self performSelectorOnMainThread:@selector(postInfoChange) withObject:nil waitUntilDone:NO];
    } else {
        _storageError = [[NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:
            description ? [NSDictionary dictionaryWithObject:description forKey:NSLocalizedDescriptionKey] : nil] retain];
        if (error) *error = _storageError.localizedDescription;
    }
    [description release];
    return status == errSecSuccess;
}

- (NSDictionary *)transferableState {
    @synchronized (self) {
        return [[[self currentState] retain] autorelease];
    }
}

- (BOOL)mergeTransferredState:(NSDictionary *)transferred error:(NSString **)error {
    @synchronized (self) {
        if (![self stateAvailable:error]) return NO;
        if (!VLValidState(transferred)) { if (error) *error = @"Повреждены настройки VLESS"; return NO; }
        NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:transferred];
        for (NSString *key in [NSArray arrayWithObjects:@"deviceID", @"premiumInstallation", @"premium", nil]) {
            id existing = [_state objectForKey:key];
            if (existing) [state setObject:existing forKey:key];
        }
        NSMutableArray *manual = [NSMutableArray arrayWithArray:[_state objectForKey:@"manual"]];
        for (NSString *line in [transferred objectForKey:@"manual"]) if (![manual containsObject:line]) [manual addObject:line];
        [state setObject:manual forKey:@"manual"];
        NSMutableArray *subscriptions = [NSMutableArray arrayWithArray:[_state objectForKey:@"subscriptions"]];
        for (NSDictionary *subscription in [transferred objectForKey:@"subscriptions"])
            if (![[subscriptions valueForKey:@"url"] containsObject:[subscription objectForKey:@"url"]]) [subscriptions addObject:subscription];
        [state setObject:subscriptions forKey:@"subscriptions"];
        if (![state objectForKey:@"selected"] && [_state objectForKey:@"selected"]) [state setObject:[_state objectForKey:@"selected"] forKey:@"selected"];
        return [self saveState:state error:error];
    }
}

- (NSString *)subscriptionDeviceID:(NSString **)error {
    @synchronized (self) {
        NSString *identifier = [[self currentState] objectForKey:@"deviceID"];
        if (identifier.length) return [[identifier retain] autorelease];
        if (!_state || _storageError) {
            if (error) *error = _storageError.localizedDescription ?: @"Настройки VLESS недоступны";
            return nil;
        }
        CFUUIDRef uuid = CFUUIDCreate(NULL);
        if (!uuid) { if (error) *error = @"Не удалось создать идентификатор подписки"; return nil; }
        NSString *generated = [(NSString *)CFUUIDCreateString(NULL, uuid) autorelease];
        CFRelease(uuid);
        if (!generated.length) { if (error) *error = @"Не удалось создать идентификатор подписки"; return nil; }
        NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:_state];
        [state setObject:generated forKey:@"deviceID"];
        return [self saveState:state error:error] ? generated : nil;
    }
}

- (NSString *)premiumInstallation:(NSString **)error {
    @synchronized (self) {
        NSString *identifier = [[self currentState] objectForKey:@"premiumInstallation"];
        if (identifier.length) return [[identifier retain] autorelease];
        if (!_state || _storageError) {
            if (error) *error = _storageError.localizedDescription ?: @"Настройки VLESS недоступны";
            return nil;
        }
        CFUUIDRef uuid = CFUUIDCreate(NULL);
        if (!uuid) { if (error) *error = @"Не удалось создать идентификатор устройства"; return nil; }
        NSString *generated = [[(NSString *)CFUUIDCreateString(NULL, uuid) autorelease] lowercaseString];
        CFRelease(uuid);
        if (!generated.length) { if (error) *error = @"Не удалось создать идентификатор устройства"; return nil; }
        NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:_state];
        [state setObject:generated forKey:@"premiumInstallation"];
        return [self saveState:state error:error] ? generated : nil;
    }
}

- (NSDictionary *)premium {
    @synchronized (self) { return [[[[self currentState] objectForKey:@"premium"] retain] autorelease]; }
}

- (BOOL)storePremium:(NSDictionary *)premium error:(NSString **)error {
    @synchronized (self) {
        NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:[self currentState] ?: [NSDictionary dictionary]];
        NSString *previous = [[state objectForKey:@"premium"] objectForKey:@"line"];
        NSString *line = [premium objectForKey:@"line"];
        if (premium) [state setObject:premium forKey:@"premium"];
        else [state removeObjectForKey:@"premium"];
        if (previous && [[state objectForKey:@"selected"] isEqualToString:previous]) {
            if (line) [state setObject:line forKey:@"selected"];
            else [state removeObjectForKey:@"selected"];
        }
        return [self saveState:state error:error];
    }
}

- (NSArray *)stored { return [[self currentState] objectForKey:@"subscriptions"] ?: [NSArray array]; }

- (BOOL)store:(NSArray *)subs error:(NSString **)error {
    NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:[self currentState] ?: [NSDictionary dictionary]];
    [state setObject:subs forKey:@"subscriptions"];
    return [self saveState:state error:error];
}

- (NSString *)selectedLine {
    @synchronized (self) { return [[[[self currentState] objectForKey:@"selected"] retain] autorelease]; }
}

- (BOOL)selectLine:(NSString *)line error:(NSString **)error {
    @synchronized (self) {
        if (line && ![[self allLines] containsObject:line]) { if (error) *error = @"Сервер отсутствует в списке"; return NO; }
        NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:[self currentState] ?: [NSDictionary dictionary]];
        if (line) [state setObject:line forKey:@"selected"];
        else [state removeObjectForKey:@"selected"];
        return [self saveState:state error:error];
    }
}

- (NSArray *)manualLines {
    @synchronized (self) { return [[[[self currentState] objectForKey:@"manual"] retain] autorelease] ?: [NSArray array]; }
}

- (BOOL)addText:(NSString *)text skipped:(NSString **)skipped error:(NSString **)error {
    NSString *omitted = nil;
    NSArray *lines = [VLESSConfig linesFromText:text skipped:&omitted];
    if (skipped) *skipped = omitted;
    if (!lines.count) {
        if (error) *error = omitted ? [NSString stringWithFormat:@"Не найдено поддерживаемых ссылок на серверы (%@)", omitted] : @"Не найдено поддерживаемых ссылок на серверы";
        return NO;
    }
    @synchronized (self) {
        if (![self stateAvailable:error]) return NO;
        NSMutableArray *manual = [NSMutableArray arrayWithArray:[self manualLines]];
        for (NSString *line in lines) if (![manual containsObject:line]) [manual addObject:line];
        NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:[self currentState] ?: [NSDictionary dictionary]];
        [state setObject:manual forKey:@"manual"];
        return [self saveState:state error:error];
    }
}

- (BOOL)removeManualLine:(NSString *)line error:(NSString **)error {
    @synchronized (self) {
        if (![self stateAvailable:error]) return NO;
        NSMutableArray *manual = [NSMutableArray arrayWithArray:[self manualLines]];
        [manual removeObject:line];
        NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:[self currentState] ?: [NSDictionary dictionary]];
        [state setObject:manual forKey:@"manual"];
        if (![self saveState:state error:error]) return NO;
        [[VLESSCertificateTrust shared] forgetConfig:[VLESSConfig configFromURI:line]];
        return YES;
    }
}

- (NSArray *)allLines {
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSArray *manual = [self manualLines];
    for (NSString *l in manual) if (![seen containsObject:l]) { [seen addObject:l]; [out addObject:l]; }
    NSString *premium = [[self premium] objectForKey:@"line"];
    if (premium && ![seen containsObject:premium]) { [seen addObject:premium]; [out addObject:premium]; }
    @synchronized (self) {
        for (NSDictionary *sub in [self stored]) {
            for (NSString *l in [sub objectForKey:@"lines"]) {
                if (![seen containsObject:l]) { [seen addObject:l]; [out addObject:l]; }
            }
        }
    }
    return out;
}

- (NSArray *)subscriptions {
    NSMutableArray *out = [NSMutableArray array];
    @synchronized (self) {
        for (NSDictionary *sub in [self stored]) {
            NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:sub];
            [d setObject:@([[sub objectForKey:@"lines"] count]) forKey:@"count"];
            [out addObject:d];
        }
    }
    return out;
}

- (BOOL)removeAtIndex:(NSUInteger)index error:(NSString **)error {
    @synchronized (self) {
        if (![self stateAvailable:error]) return NO;
        NSMutableArray *subs = [NSMutableArray arrayWithArray:[self stored]];
        if (index >= subs.count) return NO;
        [subs removeObjectAtIndex:index];
        return [self store:subs error:error];
    }
}

static NSArray *VLSubscriptionInfoKeys(void) {
    return [NSArray arrayWithObjects:@"title", @"upload", @"download", @"total", @"expire", @"announce", @"supportURL", @"siteURL", @"updateInterval", @"format", @"skipped", nil];
}

static NSString *VLSubscriptionHeaderText(NSString *value) {
    value = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([value hasPrefix:@"base64:"]) {
        NSData *encoded = [[value substringFromIndex:7] dataUsingEncoding:NSASCIIStringEncoding];
        NSMutableData *decoded = [NSMutableData dataWithLength:encoded.length];
        size_t length = 0;
        if (!encoded || !VLDecodeBase64Bytes(encoded.bytes, encoded.length, decoded.mutableBytes, decoded.length, &length)) return nil;
        [decoded setLength:length];
        value = [[[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding] autorelease];
    }
    return value.length && value.length <= 2048 ? value : nil;
}

static NSDictionary *VLSubscriptionInfo(NSDictionary *headers) {
    NSMutableDictionary *info = [NSMutableDictionary dictionaryWithObject:[NSNumber numberWithInteger:kVLSubscriptionFormat] forKey:@"format"];
    NSString *title = VLSubscriptionHeaderText([headers objectForKey:@"profile-title"]);
    NSString *announce = VLSubscriptionHeaderText([headers objectForKey:@"announce"]);
    NSString *support = VLSubscriptionHeaderText([headers objectForKey:@"support-url"]);
    NSString *site = VLSubscriptionHeaderText([headers objectForKey:@"profile-web-page-url"]);
    if (title) [info setObject:title forKey:@"title"];
    if (announce) [info setObject:announce forKey:@"announce"];
    if ([support hasPrefix:@"http"] || [support hasPrefix:@"tg:"]) [info setObject:support forKey:@"supportURL"];
    if ([site hasPrefix:@"http"]) [info setObject:site forKey:@"siteURL"];
    NSInteger hours = [[headers objectForKey:@"profile-update-interval"] integerValue];
    if (hours > 0) [info setObject:[NSNumber numberWithDouble:MIN(hours * 3600.0, 24 * 3600.0)] forKey:@"updateInterval"];
    for (NSString *pair in [[headers objectForKey:@"subscription-userinfo"] componentsSeparatedByString:@";"]) {
        NSArray *parts = [pair componentsSeparatedByString:@"="];
        if (parts.count != 2) continue;
        NSString *key = [[[parts objectAtIndex:0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
        NSString *text = [[parts objectAtIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (!text.length || [text rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location != NSNotFound) continue;
        long long value = [text longLongValue];
        if ([key isEqualToString:@"upload"] || [key isEqualToString:@"download"] || [key isEqualToString:@"total"] || [key isEqualToString:@"expire"])
            [info setObject:[NSNumber numberWithLongLong:value] forKey:key];
    }
    return info;
}

static NSArray *VLFetchLines(NSString *urlText, NSString *deviceID, NSDictionary **info, NSString **error) {
    BOOL happ = NO;
    NSString *name = nil;
    NSURL *url = VLSubscriptionAddress(urlText, &happ, &name);
    if (!url) {
        if (error) *error = happ ? @"Ссылка Happ не расшифровалась или не ведёт на подписку https://"
                         : [VLESSIncy isLink:urlText] ? @"Ссылка INCY не расшифровалась или не ведёт на подписку https://"
                         : @"Нужна ссылка подписки https:// без имени пользователя и пароля";
        return nil;
    }
    uint16_t proxyPort = [OGOnegramCore sharedCore].streamProxyPort;
    NSArray *agents = happ ? [NSArray arrayWithObjects:[VLESSHapp userAgent], @"Onegram/1.0", @"v2rayN/7.0 (Onegram VLESS)", nil]
                           : [NSArray arrayWithObjects:@"Onegram/1.0", @"v2rayN/7.0 (Onegram VLESS)", nil];
    NSString *failure = nil;
    for (NSString *agent in agents) {
        NSInteger status = 0;
        NSDictionary *headers = nil;
        NSString *fetchError = nil;
        BOOL unreachable = NO;
        NSData *body = nil;
        if (proxyPort) {
            body = VLSubscriptionDownload(url, agent, deviceID, proxyPort, &status, &headers, &unreachable, &fetchError);
            if (!body && unreachable) OGCoreLog(@"[vless] subscription through Onegram Core failed: %@", fetchError);
        }
        if (!proxyPort || (!body && unreachable))
            body = VLSubscriptionDownload(url, agent, deviceID, 0, &status, &headers, &unreachable, &fetchError);
        if (!body) { failure = fetchError; break; }
        if ([[headers objectForKey:@"x-hwid-max-devices-reached"] boolValue] || [[headers objectForKey:@"x-hwid-limit"] boolValue]) {
            failure = @"Провайдер отклонил подписку: требуется HWID или достигнут лимит устройств";
            break;
        }
        if ([[headers objectForKey:@"x-hwid-not-supported"] boolValue]) {
            failure = @"Подписка требует привязки устройства по HWID";
            break;
        }
        if (status < 200 || status >= 300) {
            failure = [NSString stringWithFormat:@"Сервер подписки вернул HTTP %ld", (long)status];
            break;
        }
        if (!body.length) {
            failure = status == 204 ? @"Сервер вернул HTTP 204 без списка серверов. Проверьте срок действия подписки и настройки доступа у провайдера" : @"Сервер вернул пустую подписку";
            continue;
        }
        NSString *text = [[[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding] autorelease];
        if (!text) { failure = @"Подписка не является текстом UTF-8"; break; }
        NSString *skipped = nil;
        NSArray *lines = [VLESSConfig linesFromText:text skipped:&skipped];
        if (lines.count) {
            NSMutableDictionary *fields = [NSMutableDictionary dictionaryWithDictionary:[VLESSHapp profileFieldsInText:text]];
            [fields addEntriesFromDictionary:headers];
            NSMutableDictionary *details = [NSMutableDictionary dictionaryWithDictionary:VLSubscriptionInfo(fields)];
            if (name.length && ![details objectForKey:@"title"]) [details setObject:name forKey:@"title"];
            if (skipped) [details setObject:skipped forKey:@"skipped"];
            if (info) *info = details;
            return lines;
        }
        failure = @"В ответе нет конфигураций VLESS: ожидается список ссылок, Base64 или Xray JSON";
    }
    if (error) *error = failure ?: @"Не удалось загрузить подписку";
    return nil;
}

+ (BOOL)isSubscriptionLink:(NSString *)text {
    BOOL happ = NO;
    NSString *address = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([address rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location != NSNotFound) return NO;
    return VLSubscriptionAddress(address, &happ, NULL) != nil && (happ || [VLESSConfig linesFromText:address].count == 0);
}

static NSUInteger VLIndexOfSubscription(NSArray *subscriptions, NSString *url) {
    for (NSUInteger i = 0; i < subscriptions.count; i++)
        if ([[[subscriptions objectAtIndex:i] objectForKey:@"url"] isEqualToString:url]) return i;
    return NSNotFound;
}

- (NSString *)addURL:(NSString *)url error:(NSString **)error {
    url = [url stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *err = nil;
    NSString *deviceID = [self subscriptionDeviceID:&err];
    NSDictionary *info = nil;
    NSArray *lines = deviceID ? VLFetchLines(url, deviceID, &info, &err) : nil;
    if (!lines) { if (error) *error = err; return nil; }
    NSUInteger total;
    @synchronized (self) {
        NSMutableArray *subs = [NSMutableArray arrayWithArray:[self stored]];
        NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:info ?: [NSDictionary dictionary]];
        [entry setObject:url forKey:@"url"];
        [entry setObject:lines forKey:@"lines"];
        [entry setObject:@([NSDate timeIntervalSinceReferenceDate]) forKey:@"fetchedAt"];
        NSUInteger existing = VLIndexOfSubscription(subs, url);
        if (existing != NSNotFound) [subs replaceObjectAtIndex:existing withObject:entry];
        else [subs addObject:entry];
        NSMutableArray *manual = [NSMutableArray arrayWithArray:[self manualLines]];
        [manual removeObjectsInArray:lines];
        NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:[self currentState] ?: [NSDictionary dictionary]];
        [state setObject:manual forKey:@"manual"];
        [state setObject:subs forKey:@"subscriptions"];
        if (![self saveState:state error:error]) return nil;
        total = subs.count;
    }
    OGCoreLog(@"[vless] subscription added, %lu servers", (unsigned long)lines.count);
    return [NSString stringWithFormat:@"серверов %lu, подписок %lu", (unsigned long)lines.count, (unsigned long)total];
}

- (NSString *)refreshURL:(NSString *)url added:(NSUInteger *)addedOut removed:(NSUInteger *)removedOut failed:(BOOL *)failedOut {
    @synchronized (self) {
        if (VLIndexOfSubscription([self stored], url) == NSNotFound) return nil;
    }
    NSString *err = nil;
    NSString *deviceID = [self subscriptionDeviceID:&err];
    NSDictionary *info = nil;
    NSArray *lines = deviceID ? VLFetchLines(url, deviceID, &info, &err) : nil;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    @synchronized (self) {
        NSMutableArray *subs = [NSMutableArray arrayWithArray:[self stored]];
        NSUInteger at = VLIndexOfSubscription(subs, url);
        if (at == NSNotFound) return nil;
        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:[subs objectAtIndex:at]];
        [d setObject:@(now) forKey:@"triedAt"];
        if (!lines) {
            if (failedOut) *failedOut = YES;
            [d setObject:err ?: @"ошибка" forKey:@"lastError"];
            [subs replaceObjectAtIndex:at withObject:d];
            if (![self store:subs error:&err]) return err;
            return [NSString stringWithFormat:@"%@ — не обновилась (%@), оставлен прежний список", url, err];
        }
        NSArray *old = [d objectForKey:@"lines"] ?: @[];
        NSUInteger added = 0, removed = 0;
        for (NSString *l in lines) if (![old containsObject:l]) added++;
        for (NSString *l in old) if (![lines containsObject:l]) removed++;
        [d setObject:lines forKey:@"lines"];
        [d setObject:@(now) forKey:@"fetchedAt"];
        [d removeObjectsForKeys:VLSubscriptionInfoKeys()];
        if (info) [d addEntriesFromDictionary:info];
        [d removeObjectForKey:@"lastError"];
        [subs replaceObjectAtIndex:at withObject:d];
        if (![self store:subs error:&err]) return err;
        if (addedOut) *addedOut += added;
        if (removedOut) *removedOut += removed;
        return [NSString stringWithFormat:@"%@ — %lu серверов (+%lu −%lu)", url,
                (unsigned long)lines.count, (unsigned long)added, (unsigned long)removed];
    }
}

- (NSString *)refreshAllOnQueue {
    NSArray *urls;
    @synchronized (self) { urls = [[self stored] valueForKey:@"url"]; }
    NSUInteger count = urls.count;
    if (!count) return @"Подписок нет";
    NSMutableArray *report = [NSMutableArray array];
    NSUInteger added = 0, removed = 0, failed = 0;
    for (NSString *url in urls) {
        BOOL subscriptionFailed = NO;
        NSString *r = [self refreshURL:url added:&added removed:&removed failed:&subscriptionFailed];
        if (r) [report addObject:r];
        if (subscriptionFailed) failed++;
    }
    NSUInteger total = [self allLines].count;
    OGCoreLog(@"[vless] %lu/%lu subscriptions synced, %lu servers (+%lu -%lu)", (unsigned long)(count - failed),
         (unsigned long)count, (unsigned long)total, (unsigned long)added, (unsigned long)removed);
    DLog(@"[vless] подписки обновлены: %@", [report componentsJoinedByString:@"; "]);
    NSString *summary = failed == count
        ? @"Подписки не обновились"
        : [NSString stringWithFormat:@"Серверов %lu (+%lu −%lu)", (unsigned long)total,
           (unsigned long)added, (unsigned long)removed];
    return [[@[summary] arrayByAddingObjectsFromArray:report] componentsJoinedByString:@"\n"];
}

- (void)refreshIfStale {
    @synchronized (self) {
        if (_refreshing) return;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (!VLIntervalPassed(_lastAttempt, kVLRefreshCheckInterval, now)) return;
        BOOL due = NO;
        for (NSDictionary *sub in [self stored]) {
            double fetched = [[sub objectForKey:@"fetchedAt"] doubleValue];
            double tried = [[sub objectForKey:@"triedAt"] doubleValue];
            BOOL failed = [sub objectForKey:@"lastError"] != nil;
            double every = [[sub objectForKey:@"updateInterval"] doubleValue];
            BOOL current = [[sub objectForKey:@"format"] integerValue] >= kVLSubscriptionFormat;
            if (!current || (VLIntervalPassed(fetched, every > 0 ? every : kVLRefreshEvery, now) && (!failed || VLIntervalPassed(tried, kVLRetryAfterFailure, now)))) {
                due = YES;
                break;
            }
        }
        if (!due) return;
        _refreshing = YES;
        _lastAttempt = now;
    }
    dispatch_async(_queue, ^{
        @autoreleasepool {
            [self refreshAllOnQueue];
            @synchronized (self) { self->_refreshing = NO; }
        }
    });
}

@end
