#import "TGBusinessTimezones.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGDatabase.h"

static NSString *const TGBusinessTimezonesStorageKey = @"businessTimezonesList";
static const NSTimeInterval TGBusinessTimezonesFreshInterval = 24.0 * 60.0 * 60.0;

static NSDictionary *TGBusinessTimezonesOffsets = nil;
static NSDictionary *TGBusinessTimezonesNames = nil;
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

+ (NSArray *)sortedTimezoneIds
{
    NSArray *timezoneIds = nil;
    @synchronized (self)
    {
        timezoneIds = [TGBusinessTimezonesOffsets allKeys];
    }
    if (timezoneIds.count == 0)
        timezoneIds = [NSTimeZone knownTimeZoneNames];
    NSMutableDictionary *offsets = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *titles = [[NSMutableDictionary alloc] init];
    for (NSString *timezoneId in timezoneIds)
    {
        offsets[timezoneId] = @([self utcOffsetForTimezoneId:timezoneId]);
        titles[timezoneId] = [self titleForTimezoneId:timezoneId];
    }
    return [timezoneIds sortedArrayUsingComparator:^NSComparisonResult(NSString *lhs, NSString *rhs)
    {
        NSComparisonResult result = [(NSNumber *)offsets[lhs] compare:offsets[rhs]];
        return result != NSOrderedSame ? result : [(NSString *)titles[lhs] localizedCaseInsensitiveCompare:titles[rhs]];
    }];
}

+ (NSString *)titleForTimezoneId:(NSString *)timezoneId
{
    NSString *name = nil;
    @synchronized (self)
    {
        if (timezoneId.length != 0)
            name = TGBusinessTimezonesNames[timezoneId];
    }
    if (name.length != 0)
        return name;
    NSString *city = [[timezoneId componentsSeparatedByString:@"/"] lastObject];
    return [city stringByReplacingOccurrencesOfString:@"_" withString:@" "] ?: @"";
}

+ (NSString *)offsetTitleForTimezoneId:(NSString *)timezoneId
{
    NSInteger offsetMinutes = [self utcOffsetForTimezoneId:timezoneId] / 60;
    if (offsetMinutes == 0)
        return @"UTC";
    NSInteger magnitude = ABS(offsetMinutes);
    NSString *sign = offsetMinutes < 0 ? @"-" : @"+";
    if (magnitude % 60 == 0)
        return [[NSString alloc] initWithFormat:@"UTC%@%d", sign, (int)(magnitude / 60)];
    return [[NSString alloc] initWithFormat:@"UTC%@%d:%02d", sign, (int)(magnitude / 60), (int)(magnitude % 60)];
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
            if ([stored[@"names"] isKindOfClass:[NSDictionary class]])
                TGBusinessTimezonesNames = stored[@"names"];
            TGBusinessTimezonesHash = [stored[@"hash"] intValue];
            TGBusinessTimezonesDate = [stored[@"date"] doubleValue];
            restored = true;
        }
        hash = TGBusinessTimezonesOffsets == nil || TGBusinessTimezonesNames == nil ? 0 : TGBusinessTimezonesHash;
    }
    if (restored)
        [self updatesPipe].sink(@true);
    return hash;
}

+ (void)applyResult:(id)result
{
    NSDictionary *offsets = nil;
    NSDictionary *names = nil;
    int32_t hash = 0;
    bool notModified = false;
    if ([result isKindOfClass:[TGTLDynamicObject class]])
    {
        TGTLDynamicObject *list = result;
        if ([list isConstructor:@"help.timezonesList"])
        {
            NSMutableDictionary *parsedOffsets = [[NSMutableDictionary alloc] init];
            NSMutableDictionary *parsedNames = [[NSMutableDictionary alloc] init];
            for (id item in [list arrayField:@"timezones"])
            {
                if (![item isKindOfClass:[TGTLDynamicObject class]])
                    continue;
                NSString *timezoneId = [(TGTLDynamicObject *)item stringField:@"id"];
                if (timezoneId.length == 0)
                    continue;
                parsedOffsets[timezoneId] = @([(TGTLDynamicObject *)item int32Field:@"utc_offset"]);
                NSString *name = [(TGTLDynamicObject *)item stringField:@"name"];
                if (name.length != 0)
                    parsedNames[timezoneId] = name;
            }
            offsets = parsedOffsets;
            names = parsedNames;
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
            TGBusinessTimezonesNames = names;
            TGBusinessTimezonesHash = hash;
        }
        if (offsets != nil || (notModified && TGBusinessTimezonesOffsets != nil))
        {
            TGBusinessTimezonesConfirmed = true;
            TGBusinessTimezonesDate = [[NSDate date] timeIntervalSince1970];
            storedValue = [NSKeyedArchiver archivedDataWithRootObject:@{@"offsets": TGBusinessTimezonesOffsets, @"names": TGBusinessTimezonesNames ?: @{}, @"hash": @(TGBusinessTimezonesHash), @"date": @(TGBusinessTimezonesDate)}];
        }
    }
    if (storedValue == nil)
        return;
    [TGDatabaseInstance() setCustomProperty:TGBusinessTimezonesStorageKey value:storedValue];
    [self updatesPipe].sink(@true);
}

@end
