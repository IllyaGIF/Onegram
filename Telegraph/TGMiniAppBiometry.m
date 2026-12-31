#import "TGMiniAppBiometry.h"

#import <Security/Security.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCustomAlertView.h"

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
#import <LocalAuthentication/LocalAuthentication.h>
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 110000
typedef NS_ENUM(NSInteger, LABiometryType) {
    LABiometryTypeNone,
    LABiometryTypeTouchID,
    LABiometryTypeFaceID
};

@interface LAContext (TGMiniAppBiometry)
@property (nonatomic, readonly) LABiometryType biometryType;
@end
#endif
#endif

static NSString *const TGMiniAppBiometryDefaultsPrefix = @"TGMiniAppBiometry_";
static NSString *const TGMiniAppBiometryKeychainService = @"Onegram.MiniAppBiometry";
static NSString *const TGMiniAppBiometryDeviceId = @"deviceId";
static NSString *const TGMiniAppBiometryAccessRequested = @"accessRequested";
static NSString *const TGMiniAppBiometryAccessGranted = @"accessGranted";
static const size_t TGMiniAppBiometryDeviceIdLength = 32;

typedef enum {
    TGMiniAppBiometrySensorNone,
    TGMiniAppBiometrySensorFinger,
    TGMiniAppBiometrySensorFace
} TGMiniAppBiometrySensor;

@interface TGMiniAppBiometry ()
{
    int64_t _botId;
    int64_t _accountId;
    NSString *_deviceId;
}

@end

@implementation TGMiniAppBiometry

- (instancetype)initWithBotId:(int64_t)botId accountId:(int64_t)accountId values:(NSDictionary *)values
{
    self = [super init];
    if (self != nil)
    {
        _botId = botId;
        _accountId = accountId;
        _deviceId = values[TGMiniAppBiometryDeviceId];
        _accessRequested = [values[TGMiniAppBiometryAccessRequested] boolValue];
        _accessGranted = [values[TGMiniAppBiometryAccessGranted] boolValue];
    }
    return self;
}

+ (NSString *)defaultsKeyForAccountId:(int64_t)accountId
{
    return [TGMiniAppBiometryDefaultsPrefix stringByAppendingFormat:@"%lld", (long long)accountId];
}

+ (NSDictionary *)storedStatesForAccountId:(int64_t)accountId
{
    return [[NSUserDefaults standardUserDefaults] dictionaryForKey:[self defaultsKeyForAccountId:accountId]] ?: @{};
}

+ (NSString *)storageKeyForBotId:(int64_t)botId
{
    return [[NSString alloc] initWithFormat:@"%lld", (long long)botId];
}

+ (instancetype)existingStateForBotId:(int64_t)botId accountId:(int64_t)accountId
{
    NSDictionary *values = [self storedStatesForAccountId:accountId][[self storageKeyForBotId:botId]];
    return values == nil ? nil : [[self alloc] initWithBotId:botId accountId:accountId values:values];
}

+ (instancetype)stateForBotId:(int64_t)botId accountId:(int64_t)accountId
{
    TGMiniAppBiometry *state = [self existingStateForBotId:botId accountId:accountId];
    if (state == nil)
    {
        state = [[self alloc] initWithBotId:botId accountId:accountId values:@{TGMiniAppBiometryDeviceId: [self randomDeviceId]}];
        [state updateToken:nil];
        [state save];
    }
    return state;
}

+ (NSArray *)botIdsForAccountId:(int64_t)accountId
{
    NSMutableArray *botIds = [[NSMutableArray alloc] init];
    for (NSString *key in [self storedStatesForAccountId:accountId])
        [botIds addObject:@([key longLongValue])];
    return botIds;
}

+ (NSString *)randomDeviceId
{
    uint8_t bytes[TGMiniAppBiometryDeviceIdLength];
    arc4random_buf(bytes, sizeof(bytes));
    NSMutableString *deviceId = [[NSMutableString alloc] init];
    for (size_t i = 0; i < sizeof(bytes); i++)
        [deviceId appendFormat:@"%02x", bytes[i]];
    return deviceId;
}

- (void)save
{
    NSMutableDictionary *states = [[NSMutableDictionary alloc] initWithDictionary:[TGMiniAppBiometry storedStatesForAccountId:_accountId]];
    states[[TGMiniAppBiometry storageKeyForBotId:_botId]] = @{
        TGMiniAppBiometryDeviceId: _deviceId ?: @"",
        TGMiniAppBiometryAccessRequested: @(_accessRequested),
        TGMiniAppBiometryAccessGranted: @(_accessGranted)
    };
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:states forKey:[TGMiniAppBiometry defaultsKeyForAccountId:_accountId]];
    [defaults synchronize];
}

- (void)setAccessGranted:(bool)accessGranted
{
    _accessRequested = true;
    _accessGranted = accessGranted;
    [self save];
}

- (NSMutableDictionary *)tokenQuery
{
    NSMutableDictionary *query = [[NSMutableDictionary alloc] init];
    query[(__bridge id)kSecClass] = (__bridge id)kSecClassGenericPassword;
    query[(__bridge id)kSecAttrService] = TGMiniAppBiometryKeychainService;
    query[(__bridge id)kSecAttrAccount] = [[NSString alloc] initWithFormat:@"%lld_%lld", (long long)_accountId, (long long)_botId];
    return query;
}

- (NSString *)token
{
    NSMutableDictionary *query = [self tokenQuery];
    query[(__bridge id)kSecReturnData] = (__bridge id)kCFBooleanTrue;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &result) != errSecSuccess || result == NULL)
        return nil;
    return [[NSString alloc] initWithData:(__bridge_transfer NSData *)result encoding:NSUTF8StringEncoding];
}

- (bool)updateToken:(NSString *)token
{
    NSMutableDictionary *query = [self tokenQuery];
    SecItemDelete((__bridge CFDictionaryRef)query);
    if (token.length == 0)
        return true;
    query[(__bridge id)kSecValueData] = [token dataUsingEncoding:NSUTF8StringEncoding];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (&kSecAttrAccessible != NULL && &kSecAttrAccessibleWhenUnlockedThisDeviceOnly != NULL)
        query[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
#endif
    return SecItemAdd((__bridge CFDictionaryRef)query, NULL) == errSecSuccess;
}

+ (TGMiniAppBiometrySensor)sensor
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    if (iosMajorVersion() >= 8)
    {
        LAContext *context = [[LAContext alloc] init];
        if ([context canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:NULL])
        {
            bool usesFace = [context respondsToSelector:@selector(biometryType)] && context.biometryType == LABiometryTypeFaceID;
            return usesFace ? TGMiniAppBiometrySensorFace : TGMiniAppBiometrySensorFinger;
        }
    }
#endif
    return TGMiniAppBiometrySensorNone;
}

- (NSDictionary *)info
{
    TGMiniAppBiometrySensor sensor = [TGMiniAppBiometry sensor];
    if (sensor == TGMiniAppBiometrySensorNone)
        return @{@"available": @NO};
    return @{
        @"available": @YES,
        @"type": sensor == TGMiniAppBiometrySensorFace ? @"face" : @"finger",
        @"access_requested": _accessRequested ? @YES : @NO,
        @"access_granted": _accessGranted ? @YES : @NO,
        @"token_saved": [self token] != nil ? @YES : @NO,
        @"device_id": _deviceId ?: @""
    };
}

+ (NSString *)accessQuestionForBot:(TGUser *)bot
{
    NSString *format = [self sensor] == TGMiniAppBiometrySensorFinger ? TGLocalized(@"WebApp.AlertBiometryAccessTouchIDText") : TGLocalized(@"WebApp.AlertBiometryAccessText");
    return [[NSString alloc] initWithFormat:format, bot.displayName];
}

- (void)requestAccessForBot:(TGUser *)bot reason:(NSString *)reason completion:(void (^)(void))completion
{
    if (_accessRequested || [TGMiniAppBiometry sensor] == TGMiniAppBiometrySensorNone)
    {
        completion();
        return;
    }
    NSString *question = [TGMiniAppBiometry accessQuestionForBot:bot];
    [TGCustomAlertView presentAlertWithTitle:reason.length == 0 ? nil : question message:reason.length == 0 ? question : reason cancelButtonTitle:TGLocalized(@"Common.No") okButtonTitle:TGLocalized(@"Common.Yes") completionBlock:^(bool okButtonPressed)
    {
        [self setAccessGranted:okButtonPressed];
        completion();
    }];
}

- (void)authorizeBot:(TGUser *)bot completion:(void (^)(bool authorized, NSString *token))completion
{
    if (!_accessRequested || !_accessGranted || [TGMiniAppBiometry sensor] == TGMiniAppBiometrySensorNone)
    {
        completion(false, nil);
        return;
    }
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    LAContext *context = [[LAContext alloc] init];
    context.localizedFallbackTitle = @"";
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics localizedReason:bot.displayName.length == 0 ? TGLocalized(@"Settings.BotSettings.Biometry") : bot.displayName reply:^(BOOL success, __unused NSError *error)
    {
        TGDispatchOnMainThread(^
        {
            completion(success, success ? [self token] : nil);
        });
    }];
#endif
}

@end
