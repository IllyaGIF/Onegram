#import "TGAppConfiguration.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGTelegraph.h"

static const NSTimeInterval TGAppConfigurationRefreshInterval = 60.0 * 60.0;

static int64_t TGAppConfigurationUserId = 0;
static int32_t TGAppConfigurationHash = 0;
static NSDictionary *TGAppConfigurationValue = nil;
static SVariable *TGAppConfigurationVariable = nil;
static bool TGAppConfigurationRequesting = false;
static CFAbsoluteTime TGAppConfigurationLastRefresh = 0.0;

static NSString *TGAppConfigurationStorageKey(int64_t userId)
{
    return [[NSString alloc] initWithFormat:@"TGAppConfiguration.%lld", userId];
}

static id TGAppConfigurationJSONValue(id value)
{
    if (![value isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    TGTLDynamicObject *object = value;
    if ([object isConstructor:@"jsonBool"])
    {
        id flag = [object field:@"value"];
        return [flag isKindOfClass:[NSNumber class]] ? @([flag boolValue]) : nil;
    }
    if ([object isConstructor:@"jsonNumber"])
    {
        double number = [object doubleField:@"value"];
        return isfinite(number) ? @(number) : nil;
    }
    if ([object isConstructor:@"jsonString"])
        return [object stringField:@"value"];
    if ([object isConstructor:@"jsonArray"])
    {
        NSMutableArray *array = [[NSMutableArray alloc] init];
        for (id item in [object arrayField:@"value"])
        {
            id converted = TGAppConfigurationJSONValue(item);
            if (converted != nil)
                [array addObject:converted];
        }
        return array;
    }
    if ([object isConstructor:@"jsonObject"])
    {
        NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] init];
        for (id entry in [object arrayField:@"value"])
        {
            if (![entry isKindOfClass:[TGTLDynamicObject class]])
                continue;
            NSString *key = [(TGTLDynamicObject *)entry stringField:@"key"];
            id converted = TGAppConfigurationJSONValue([(TGTLDynamicObject *)entry objectField:@"value"]);
            if (key.length != 0 && converted != nil)
                dictionary[key] = converted;
        }
        return dictionary;
    }
    return nil;
}

static void TGAppConfigurationLoadForCurrentUser(void)
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (TGAppConfigurationVariable == nil)
        TGAppConfigurationVariable = [[SVariable alloc] init];
    if (userId == TGAppConfigurationUserId && TGAppConfigurationValue != nil)
        return;
    TGAppConfigurationUserId = userId;
    TGAppConfigurationHash = 0;
    TGAppConfigurationValue = @{};
    TGAppConfigurationLastRefresh = 0.0;
    if (userId != 0)
    {
        NSDictionary *stored = [[NSUserDefaults standardUserDefaults] objectForKey:TGAppConfigurationStorageKey(userId)];
        if ([stored isKindOfClass:[NSDictionary class]] && [stored[@"config"] isKindOfClass:[NSDictionary class]] && [stored[@"hash"] isKindOfClass:[NSNumber class]])
        {
            TGAppConfigurationValue = stored[@"config"];
            TGAppConfigurationHash = [stored[@"hash"] intValue];
        }
    }
    [TGAppConfigurationVariable set:[SSignal single:TGAppConfigurationValue]];
}

@implementation TGAppConfiguration

+ (NSDictionary *)currentConfiguration
{
    @synchronized ([TGAppConfiguration class])
    {
        TGAppConfigurationLoadForCurrentUser();
        return TGAppConfigurationValue;
    }
}

+ (SSignal *)configuration
{
    SVariable *variable = nil;
    @synchronized ([TGAppConfiguration class])
    {
        TGAppConfigurationLoadForCurrentUser();
        variable = TGAppConfigurationVariable;
    }
    [self refreshIfNeeded:false];
    return variable.signal;
}

+ (void)refresh
{
    [self refreshIfNeeded:true];
}

+ (void)refreshIfNeeded:(bool)force
{
    int64_t userId = 0;
    int32_t hash = 0;
    @synchronized ([TGAppConfiguration class])
    {
        TGAppConfigurationLoadForCurrentUser();
        userId = TGAppConfigurationUserId;
        if (userId == 0 || TGAppConfigurationRequesting)
            return;
        if (!force && CFAbsoluteTimeGetCurrent() - TGAppConfigurationLastRefresh < TGAppConfigurationRefreshInterval)
            return;
        TGAppConfigurationRequesting = true;
        hash = TGAppConfigurationHash;
    }

    [[TGTLDynamicRpc requestSignalWithMethod:@"help.getAppConfig" parameters:@{@"hash": @(hash)}] startWithNext:^(TGTLDynamicObject *result)
    {
        @synchronized ([TGAppConfiguration class])
        {
            if (userId != TGAppConfigurationUserId)
                return;
            TGAppConfigurationLastRefresh = CFAbsoluteTimeGetCurrent();
            if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"help.appConfig"])
                return;
            NSDictionary *configuration = TGAppConfigurationJSONValue([result objectField:@"config"]);
            if (![configuration isKindOfClass:[NSDictionary class]])
                return;
            TGAppConfigurationHash = [result int32Field:@"hash"];
            TGAppConfigurationValue = configuration;
            [[NSUserDefaults standardUserDefaults] setObject:@{@"hash": @(TGAppConfigurationHash), @"config": configuration} forKey:TGAppConfigurationStorageKey(userId)];
            [TGAppConfigurationVariable set:[SSignal single:configuration]];
        }
    } error:^(id error)
    {
        TGLog(@"[TGAppConfiguration] help.getAppConfig failed: %@", error);
        @synchronized ([TGAppConfiguration class])
        {
            TGAppConfigurationRequesting = false;
        }
    } completed:^
    {
        @synchronized ([TGAppConfiguration class])
        {
            TGAppConfigurationRequesting = false;
        }
    }];
}

@end

bool TGAppConfigurationBool(NSDictionary *configuration, NSString *key, bool defaultValue)
{
    id value = configuration[key];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : defaultValue;
}

double TGAppConfigurationDouble(NSDictionary *configuration, NSString *key, double defaultValue)
{
    id value = configuration[key];
    if (![value isKindOfClass:[NSNumber class]])
        return defaultValue;
    double number = [value doubleValue];
    return isfinite(number) ? number : defaultValue;
}

NSString *TGAppConfigurationString(NSDictionary *configuration, NSString *key)
{
    id value = configuration[key];
    return [value isKindOfClass:[NSString class]] ? value : nil;
}
