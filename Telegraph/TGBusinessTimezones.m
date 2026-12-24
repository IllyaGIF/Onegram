#import "TGBusinessTimezones.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGDatabase.h"

static NSString *const TGBusinessTimezonesStorageKey = @"businessTimezonesList";
static const NSTimeInterval TGBusinessTimezonesFreshInterval = 24.0 * 60.0 * 60.0;

static NSDictionary *TGBusinessTimezonesOffsets = nil;
static int32_t TGBusinessTimezonesHash = 0;
static NSTimeInterval TGBusinessTimezonesDate = 0.0;
static bool TGBusinessTimezonesRefreshing = false;
static bool TGBusinessTimezonesConfirmed = false;

@implementation TGBusinessTimezones

+ (SPipe *)updatesPipe
{
    static SPipe *pipe = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        pipe = [[SPipe alloc] init];
    });
    return pipe;
}

+ (SSignal *)updates
{
    return [self updatesPipe].signalProducer();
}

+ (NSInteger)localUtcOffset
{
    return [[NSTimeZone defaultTimeZone] secondsFromGMT];
}

+ (NSInteger)utcOffsetForTimezoneId:(NSString *)timezoneId
{
    NSNumber *listedOffset = nil;
    bool listIsFresh = false;
    @synchronized (self)
    {
        if (timezoneId.length != 0)
            listedOffset = TGBusinessTimezonesOffsets[timezoneId];
        listIsFresh = TGBusinessTimezonesConfirmed || fabs([[NSDate date] timeIntervalSince1970] - TGBusinessTimezonesDate) < TGBusinessTimezonesFreshInterval;
    }
    if (listedOffset != nil && listIsFresh)
        return [listedOffset integerValue];
    NSTimeZone *timeZone = timezoneId.length == 0 ? nil : [NSTimeZone timeZoneWithName:timezoneId];
    if (timeZone != nil)
        return [timeZone secondsFromGMT];
    if (listedOffset != nil)
        return [listedOffset integerValue];
    return [self localUtcOffset];
}

+ (void)refreshIfNeeded
{
    @synchronized (self)
    {
        if (TGBusinessTimezonesRefreshing || TGBusinessTimezonesConfirmed)
            return;
        TGBusinessTimezonesRefreshing = true;
    }
    [TGDatabaseInstance() customProperty:TGBusinessTimezonesStorageKey completion:^(NSData *value)
    {
        int32_t hash = [self restoreStoredList:value];
        [[TGTLDynamicRpc requestSignalWithMethod:@"help.getTimezonesList" parameters:@{@"hash": @(hash)}] startWithNext:^(id result)
        {
            [self applyResult:result];
        } error:^(__unused id error)
        {
            @synchronized (self)
            {
                TGBusinessTimezonesRefreshing = false;
            }
        } completed:nil];
    }];
}

+ (int32_t)restoreStoredList:(NSData *)value
{
    NSDictionary *stored = nil;
    if (value.length != 0)
    {
        @try
        {
            id object = [NSKeyedUnarchiver unarchiveObjectWithData:value];
            if ([object isKindOfClass:[NSDictionary class]])
                stored = object;
        }
        @catch (__unused NSException *exception)
        {
        }
    }
    bool restored = false;
    int32_t hash = 0;
    @synchronized (self)
    {
        if (TGBusinessTimezonesOffsets == nil && [stored[@"offsets"] isKindOfClass:[NSDictionary class]])
        {
            TGBusinessTimezonesOffsets = stored[@"offsets"];
            TGBusinessTimezonesHash = [stored[@"hash"] intValue];
            TGBusinessTimezonesDate = [stored[@"date"] doubleValue];
            restored = true;
        }
        hash = TGBusinessTimezonesOffsets == nil ? 0 : TGBusinessTimezonesHash;
    }
    if (restored)
        [self updatesPipe].sink(@true);
    return hash;
}

+ (void)applyResult:(id)result
{
    NSDictionary *offsets = nil;
    int32_t hash = 0;
    bool notModified = false;
    if ([result isKindOfClass:[TGTLDynamicObject class]])
    {
        TGTLDynamicObject *list = result;
        if ([list isConstructor:@"help.timezonesList"])
        {
            NSMutableDictionary *parsedOffsets = [[NSMutableDictionary alloc] init];
            for (id item in [list arrayField:@"timezones"])
            {
                if (![item isKindOfClass:[TGTLDynamicObject class]])
                    continue;
                NSString *timezoneId = [(TGTLDynamicObject *)item stringField:@"id"];
                if (timezoneId.length != 0)
                    parsedOffsets[timezoneId] = @([(TGTLDynamicObject *)item int32Field:@"utc_offset"]);
            }
            offsets = parsedOffsets;
            hash = [list int32Field:@"hash"];
        }
        else if ([list isConstructor:@"help.timezonesListNotModified"])
            notModified = true;
    }

    NSData *storedValue = nil;
    @synchronized (self)
    {
        TGBusinessTimezonesRefreshing = false;
        if (offsets != nil)
        {
            TGBusinessTimezonesOffsets = offsets;
            TGBusinessTimezonesHash = hash;
        }
        if (offsets != nil || (notModified && TGBusinessTimezonesOffsets != nil))
        {
            TGBusinessTimezonesConfirmed = true;
            TGBusinessTimezonesDate = [[NSDate date] timeIntervalSince1970];
            storedValue = [NSKeyedArchiver archivedDataWithRootObject:@{@"offsets": TGBusinessTimezonesOffsets, @"hash": @(TGBusinessTimezonesHash), @"date": @(TGBusinessTimezonesDate)}];
        }
    }
    if (storedValue == nil)
        return;
    [TGDatabaseInstance() setCustomProperty:TGBusinessTimezonesStorageKey value:storedValue];
    [self updatesPipe].sink(@true);
}

@end
