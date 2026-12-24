#import "TGBusinessInfo.h"

#import "TGTLDynamic.h"
#import "TL/TLMetaScheme.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGMediaOriginInfo+Telegraph.h"

const NSInteger TGBusinessMinutesPerDay = 24 * 60;
const NSInteger TGBusinessMinutesPerWeek = 7 * 24 * 60;

static const NSInteger TGBusinessOvernightLimit = 12 * 60;

static bool TGBusinessObjectsEqual(id lhs, id rhs)
{
    return lhs == rhs || [lhs isEqual:rhs];
}

@interface TGBusinessDayInterval ()

- (instancetype)initWithStartMinute:(NSInteger)startMinute endMinute:(NSInteger)endMinute;

@end

@implementation TGBusinessDayInterval

- (instancetype)initWithStartMinute:(NSInteger)startMinute endMinute:(NSInteger)endMinute
{
    self = [super init];
    if (self != nil)
    {
        _startMinute = startMinute;
        _endMinute = endMinute;
    }
    return self;
}

@end

@interface TGBusinessDaySchedule ()

- (instancetype)initWithIntervals:(NSArray *)intervals;

@end

@implementation TGBusinessDaySchedule

- (instancetype)initWithIntervals:(NSArray *)intervals
{
    self = [super init];
    if (self != nil)
    {
        _intervals = intervals;
        TGBusinessDayInterval *firstInterval = intervals.count == 0 ? nil : intervals[0];
        if (firstInterval == nil)
            _state = TGBusinessDayStateClosed;
        else if (intervals.count == 1 && firstInterval.startMinute == 0 && firstInterval.endMinute >= TGBusinessMinutesPerDay)
            _state = TGBusinessDayStateOpen;
        else
            _state = TGBusinessDayStateIntervals;
    }
    return self;
}

@end

static NSInteger TGBusinessCompareIntervals(id lhs, id rhs, __unused void *context)
{
    NSInteger lhsStart = ((TGBusinessDayInterval *)lhs).startMinute;
    NSInteger rhsStart = ((TGBusinessDayInterval *)rhs).startMinute;
    if (lhsStart < rhsStart)
        return NSOrderedAscending;
    if (lhsStart > rhsStart)
        return NSOrderedDescending;
    return NSOrderedSame;
}

static void TGBusinessAppendOpenRun(NSArray *days, NSInteger start, NSInteger length)
{
    start = ((start % TGBusinessMinutesPerWeek) + TGBusinessMinutesPerWeek) % TGBusinessMinutesPerWeek;
    while (length > 0)
    {
        NSInteger day = start / TGBusinessMinutesPerDay;
        NSInteger dayStart = day * TGBusinessMinutesPerDay;
        NSInteger dayEnd = dayStart + TGBusinessMinutesPerDay;
        NSInteger end = start + length;
        NSInteger pieceEnd = end;
        if (end > dayEnd && (start == dayStart || end > dayEnd + TGBusinessOvernightLimit))
            pieceEnd = dayEnd;
        [days[day] addObject:[[TGBusinessDayInterval alloc] initWithStartMinute:start - dayStart endMinute:pieceEnd - dayStart]];
        length = end - pieceEnd;
        start = pieceEnd % TGBusinessMinutesPerWeek;
    }
}

@interface TGBusinessWorkHours ()
{
    NSData *_weekMinutes;
    NSInteger _openMinutesCount;
}

@end

@implementation TGBusinessWorkHours

- (instancetype)initWithTimezoneId:(NSString *)timezoneId weeklyOpenMinutes:(NSArray *)weeklyOpenMinutes
{
    self = [super init];
    if (self != nil)
    {
        _timezoneId = timezoneId == nil ? @"" : timezoneId;
        _weeklyOpenMinutes = weeklyOpenMinutes == nil ? @[] : weeklyOpenMinutes;

        NSMutableData *weekMinutes = [[NSMutableData alloc] initWithLength:(NSUInteger)TGBusinessMinutesPerWeek];
        uint8_t *bytes = weekMinutes.mutableBytes;
        for (NSUInteger i = 0; i + 1 < _weeklyOpenMinutes.count; i += 2)
        {
            NSInteger start = [_weeklyOpenMinutes[i] integerValue];
            NSInteger end = [_weeklyOpenMinutes[i + 1] integerValue];
            if (end <= start)
                continue;
            NSInteger length = MIN(end - start, TGBusinessMinutesPerWeek);
            NSInteger index = ((start % TGBusinessMinutesPerWeek) + TGBusinessMinutesPerWeek) % TGBusinessMinutesPerWeek;
            for (NSInteger k = 0; k < length; k++)
            {
                bytes[index] = 1;
                index++;
                if (index == TGBusinessMinutesPerWeek)
                    index = 0;
            }
        }
        for (NSInteger day = 0; day < 7; day++)
        {
            NSInteger lastMinute = (day + 1) * TGBusinessMinutesPerDay - 1;
            if (bytes[lastMinute - 1])
                bytes[lastMinute] = 1;
        }
        NSInteger openMinutesCount = 0;
        for (NSInteger i = 0; i < TGBusinessMinutesPerWeek; i++)
        {
            if (bytes[i])
                openMinutesCount++;
        }
        _weekMinutes = weekMinutes;
        _openMinutesCount = openMinutesCount;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    return [self initWithTimezoneId:[coder decodeStringForCKey:"tz"] weeklyOpenMinutes:[coder decodeInt32ArrayForCKey:"wo"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [coder encodeString:_timezoneId forCKey:"tz"];
    [coder encodeInt32Array:_weeklyOpenMinutes forCKey:"wo"];
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return YES;
    if (![object isKindOfClass:[TGBusinessWorkHours class]])
        return NO;
    TGBusinessWorkHours *other = object;
    return [_timezoneId isEqualToString:other->_timezoneId] && [_weeklyOpenMinutes isEqualToArray:other->_weeklyOpenMinutes];
}

- (NSUInteger)hash
{
    return _timezoneId.hash ^ _weeklyOpenMinutes.count;
}

- (bool)isAlwaysOpen
{
    return _openMinutesCount == TGBusinessMinutesPerWeek;
}

- (bool)isOpenAtWeekMinute:(NSInteger)weekMinute
{
    NSInteger index = ((weekMinute % TGBusinessMinutesPerWeek) + TGBusinessMinutesPerWeek) % TGBusinessMinutesPerWeek;
    return ((const uint8_t *)_weekMinutes.bytes)[index] != 0;
}

- (NSInteger)minutesUntilOpenFromWeekMinute:(NSInteger)weekMinute
{
    if (_openMinutesCount == 0)
        return -1;
    const uint8_t *bytes = _weekMinutes.bytes;
    NSInteger index = ((weekMinute % TGBusinessMinutesPerWeek) + TGBusinessMinutesPerWeek) % TGBusinessMinutesPerWeek;
    for (NSInteger k = 0; k < TGBusinessMinutesPerWeek; k++)
    {
        if (bytes[index])
            return k;
        index++;
        if (index == TGBusinessMinutesPerWeek)
            index = 0;
    }
    return -1;
}

- (NSArray *)weekScheduleWithOffsetMinutes:(NSInteger)offsetMinutes
{
    NSMutableArray *days = [[NSMutableArray alloc] initWithCapacity:7];
    for (NSInteger day = 0; day < 7; day++)
        [days addObject:[[NSMutableArray alloc] init]];

    if (_openMinutesCount == TGBusinessMinutesPerWeek)
    {
        for (NSInteger day = 0; day < 7; day++)
            [days[day] addObject:[[TGBusinessDayInterval alloc] initWithStartMinute:0 endMinute:TGBusinessMinutesPerDay]];
    }
    else if (_openMinutesCount != 0)
    {
        const uint8_t *bytes = _weekMinutes.bytes;
        NSInteger origin = 0;
        while (bytes[origin])
            origin++;
        NSInteger runStart = -1;
        for (NSInteger k = 1; k <= TGBusinessMinutesPerWeek; k++)
        {
            if (bytes[(origin + k) % TGBusinessMinutesPerWeek])
            {
                if (runStart < 0)
                    runStart = k;
            }
            else if (runStart >= 0)
            {
                TGBusinessAppendOpenRun(days, origin + runStart + offsetMinutes, k - runStart);
                runStart = -1;
            }
        }
    }

    NSMutableArray *schedule = [[NSMutableArray alloc] initWithCapacity:7];
    for (NSMutableArray *intervals in days)
    {
        [intervals sortUsingFunction:TGBusinessCompareIntervals context:NULL];
        [schedule addObject:[[TGBusinessDaySchedule alloc] initWithIntervals:intervals]];
    }
    return schedule;
}

+ (NSInteger)weekMinuteForTimestamp:(NSTimeInterval)timestamp utcOffset:(NSInteger)utcOffset
{
    long long minutes = (long long)floor((timestamp + utcOffset) / 60.0);
    long long weekMinute = (minutes + 3 * TGBusinessMinutesPerDay) % TGBusinessMinutesPerWeek;
    if (weekMinute < 0)
        weekMinute += TGBusinessMinutesPerWeek;
    return (NSInteger)weekMinute;
}

@end

@implementation TGBusinessLocation

- (instancetype)initWithAddress:(NSString *)address hasCoordinate:(bool)hasCoordinate latitude:(double)latitude longitude:(double)longitude
{
    self = [super init];
    if (self != nil)
    {
        _address = address == nil ? @"" : address;
        _hasCoordinate = hasCoordinate;
        _latitude = hasCoordinate ? latitude : 0.0;
        _longitude = hasCoordinate ? longitude : 0.0;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    return [self initWithAddress:[coder decodeStringForCKey:"a"] hasCoordinate:[coder decodeInt32ForCKey:"g"] != 0 latitude:[coder decodeDoubleForCKey:"la"] longitude:[coder decodeDoubleForCKey:"lo"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [coder encodeString:_address forCKey:"a"];
    [coder encodeInt32:_hasCoordinate ? 1 : 0 forCKey:"g"];
    [coder encodeDouble:_latitude forCKey:"la"];
    [coder encodeDouble:_longitude forCKey:"lo"];
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return YES;
    if (![object isKindOfClass:[TGBusinessLocation class]])
        return NO;
    TGBusinessLocation *other = object;
    return [_address isEqualToString:other->_address] && _hasCoordinate == other->_hasCoordinate && fabs(_latitude - other->_latitude) < DBL_EPSILON && fabs(_longitude - other->_longitude) < DBL_EPSILON;
}

- (NSUInteger)hash
{
    return _address.hash;
}

@end

@implementation TGBusinessIntro

- (instancetype)initWithTitle:(NSString *)title text:(NSString *)text sticker:(TGDocumentMediaAttachment *)sticker
{
    self = [super init];
    if (self != nil)
    {
        _title = title == nil ? @"" : title;
        _text = text == nil ? @"" : text;
        _sticker = sticker;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    TGDocumentMediaAttachment *sticker = nil;
    NSData *stickerData = [coder decodeDataCorCKey:"s"];
    if (stickerData.length != 0)
    {
        @try
        {
            id object = [NSKeyedUnarchiver unarchiveObjectWithData:stickerData];
            if ([object isKindOfClass:[TGDocumentMediaAttachment class]])
                sticker = object;
        }
        @catch (__unused NSException *exception)
        {
        }
    }
    return [self initWithTitle:[coder decodeStringForCKey:"t"] text:[coder decodeStringForCKey:"d"] sticker:sticker];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [coder encodeString:_title forCKey:"t"];
    [coder encodeString:_text forCKey:"d"];
    if (_sticker != nil)
        [coder encodeData:[NSKeyedArchiver archivedDataWithRootObject:_sticker] forCKey:"s"];
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return YES;
    if (![object isKindOfClass:[TGBusinessIntro class]])
        return NO;
    TGBusinessIntro *other = object;
    return [_title isEqualToString:other->_title] && [_text isEqualToString:other->_text] && _sticker.documentId == other->_sticker.documentId;
}

- (NSUInteger)hash
{
    return _title.hash ^ _text.hash;
}

@end

@implementation TGBusinessInfo

- (instancetype)initWithWorkHours:(TGBusinessWorkHours *)workHours location:(TGBusinessLocation *)location intro:(TGBusinessIntro *)intro
{
    self = [super init];
    if (self != nil)
    {
        _workHours = workHours;
        _location = location;
        _intro = intro;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    return [self initWithWorkHours:[coder decodeObjectForCKey:"h"] location:[coder decodeObjectForCKey:"l"] intro:[coder decodeObjectForCKey:"i"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    if (_workHours != nil)
        [coder encodeObject:_workHours forCKey:"h"];
    if (_location != nil)
        [coder encodeObject:_location forCKey:"l"];
    if (_intro != nil)
        [coder encodeObject:_intro forCKey:"i"];
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return YES;
    if (![object isKindOfClass:[TGBusinessInfo class]])
        return NO;
    TGBusinessInfo *other = object;
    return TGBusinessObjectsEqual(_workHours, other->_workHours) && TGBusinessObjectsEqual(_location, other->_location) && TGBusinessObjectsEqual(_intro, other->_intro);
}

- (NSUInteger)hash
{
    return _workHours.hash ^ _location.hash ^ _intro.hash;
}

+ (TGBusinessInfo *)businessInfoWithWorkHoursDesc:(id)workHoursDesc locationDesc:(id)locationDesc introDesc:(id)introDesc
{
    TGBusinessWorkHours *workHours = nil;
    if ([workHoursDesc isKindOfClass:[TGTLDynamicObject class]] && [(TGTLDynamicObject *)workHoursDesc isConstructor:@"businessWorkHours"])
    {
        NSMutableArray *weeklyOpenMinutes = [[NSMutableArray alloc] init];
        for (id item in [(TGTLDynamicObject *)workHoursDesc arrayField:@"weekly_open"])
        {
            if (![item isKindOfClass:[TGTLDynamicObject class]] || ![(TGTLDynamicObject *)item isConstructor:@"businessWeeklyOpen"])
                continue;
            [weeklyOpenMinutes addObject:@([(TGTLDynamicObject *)item int32Field:@"start_minute"])];
            [weeklyOpenMinutes addObject:@([(TGTLDynamicObject *)item int32Field:@"end_minute"])];
        }
        workHours = [[TGBusinessWorkHours alloc] initWithTimezoneId:[(TGTLDynamicObject *)workHoursDesc stringField:@"timezone_id"] weeklyOpenMinutes:weeklyOpenMinutes];
    }

    TGBusinessLocation *location = nil;
    if ([locationDesc isKindOfClass:[TGTLDynamicObject class]] && [(TGTLDynamicObject *)locationDesc isConstructor:@"businessLocation"])
    {
        TGTLDynamicObject *geoPoint = [(TGTLDynamicObject *)locationDesc objectField:@"geo_point"];
        bool hasCoordinate = [geoPoint isConstructor:@"geoPoint"];
        NSString *address = [(TGTLDynamicObject *)locationDesc stringField:@"address"];
        if (address.length != 0 || hasCoordinate)
            location = [[TGBusinessLocation alloc] initWithAddress:address hasCoordinate:hasCoordinate latitude:[geoPoint doubleField:@"lat"] longitude:[geoPoint doubleField:@"long"]];
    }

    TGBusinessIntro *intro = nil;
    if ([introDesc isKindOfClass:[TGTLDynamicObject class]] && [(TGTLDynamicObject *)introDesc isConstructor:@"businessIntro"])
    {
        TGDocumentMediaAttachment *sticker = nil;
        id stickerDesc = [(TGTLDynamicObject *)introDesc field:@"sticker"];
        if ([stickerDesc isKindOfClass:[TLDocument class]])
        {
            sticker = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:stickerDesc];
            if (sticker.documentId == 0)
                sticker = nil;
            else
                sticker.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:stickerDesc];
        }
        intro = [[TGBusinessIntro alloc] initWithTitle:[(TGTLDynamicObject *)introDesc stringField:@"title"] text:[(TGTLDynamicObject *)introDesc stringField:@"description"] sticker:sticker];
    }

    if (workHours == nil && location == nil && intro == nil)
        return nil;
    return [[TGBusinessInfo alloc] initWithWorkHours:workHours location:location intro:intro];
}

@end
