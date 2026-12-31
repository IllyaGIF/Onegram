#import "TGBusinessDayDraft.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGBusinessInfo.h"

static const NSInteger TGBusinessDefaultOpeningMinute = 9 * 60;
static const NSInteger TGBusinessDefaultIntervalLength = 9 * 60;
static const NSInteger TGBusinessLatestMinute = 2 * 24 * 60;

@implementation TGBusinessIntervalDraft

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

- (id)copyWithZone:(NSZone *)__unused zone
{
    return [[TGBusinessIntervalDraft alloc] initWithStartMinute:_startMinute endMinute:_endMinute];
}

- (NSString *)titleForMinute:(NSInteger)minute
{
    NSInteger dayMinute = minute % TGBusinessMinutesPerDay;
    return [TGDateUtils stringForShortTimeWithHours:(int)(dayMinute / 60) minutes:(int)(dayMinute % 60)];
}

- (NSString *)startTitle
{
    return [self titleForMinute:_startMinute];
}

- (NSString *)endTitle
{
    return [self titleForMinute:_endMinute];
}

@end

@implementation TGBusinessDayDraft

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _intervals = @[];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    TGBusinessDayDraft *draft = [[TGBusinessDayDraft alloc] init];
    draft.isOpen = _isOpen;
    draft.intervals = [[NSArray alloc] initWithArray:_intervals copyItems:true];
    return draft;
}

- (NSArray *)effectiveIntervals
{
    if (!_isOpen)
        return @[];
    if (_intervals.count == 0)
        return @[[[TGBusinessIntervalDraft alloc] initWithStartMinute:0 endMinute:TGBusinessMinutesPerDay]];
    return _intervals;
}

- (NSString *)summary
{
    if (!_isOpen)
        return TGLocalized(@"BusinessHoursSetup.DayClosed");
    if (_intervals.count == 0)
        return TGLocalized(@"BusinessHoursSetup.DayOpen24h");
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    for (TGBusinessIntervalDraft *interval in _intervals)
        [parts addObject:[[NSString alloc] initWithFormat:@"%@ - %@", [interval startTitle], [interval endTitle]]];
    return [parts componentsJoinedByString:@", "];
}

- (void)sortIntervals
{
    _intervals = [_intervals sortedArrayUsingComparator:^NSComparisonResult(TGBusinessIntervalDraft *lhs, TGBusinessIntervalDraft *rhs)
    {
        return [@(lhs.startMinute) compare:@(rhs.startMinute)];
    }];
}

- (NSInteger)nextOpeningMinute
{
    if (_intervals.count == 0)
        return TGBusinessDefaultOpeningMinute;
    return ((TGBusinessIntervalDraft *)[_intervals lastObject]).endMinute + 1;
}

- (bool)canAppendInterval
{
    return [self nextOpeningMinute] < TGBusinessLatestMinute - 1;
}

- (void)appendInterval
{
    if (![self canAppendInterval])
        return;
    NSInteger startMinute = [self nextOpeningMinute];
    NSInteger endMinute = MIN(startMinute + TGBusinessDefaultIntervalLength, TGBusinessLatestMinute);
    _intervals = [_intervals arrayByAddingObject:[[TGBusinessIntervalDraft alloc] initWithStartMinute:startMinute endMinute:endMinute]];
}

- (NSIndexSet *)overlappingIntervalIndexes
{
    NSMutableIndexSet *indexes = [[NSMutableIndexSet alloc] init];
    for (NSUInteger first = 0; first < _intervals.count; first++)
    {
        TGBusinessIntervalDraft *firstInterval = _intervals[first];
        for (NSUInteger second = first + 1; second < _intervals.count; second++)
        {
            TGBusinessIntervalDraft *secondInterval = _intervals[second];
            if (firstInterval.startMinute < secondInterval.endMinute && secondInterval.startMinute < firstInterval.endMinute)
            {
                [indexes addIndex:first];
                [indexes addIndex:second];
            }
        }
    }
    return indexes;
}

+ (NSArray *)weekdayTitles
{
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    NSString *languageCode = effectiveLocalization().languageCode;
    formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:languageCode.length == 0 ? @"en" : languageCode];
    NSArray *symbols = [formatter standaloneWeekdaySymbols];
    NSMutableArray *titles = [[NSMutableArray alloc] init];
    for (NSUInteger day = 0; day < 7; day++)
    {
        NSString *symbol = symbols.count == 7 ? symbols[(day + 1) % 7] : @"";
        if (symbol.length != 0)
            symbol = [[[symbol substringToIndex:1] uppercaseString] stringByAppendingString:[symbol substringFromIndex:1]];
        [titles addObject:symbol];
    }
    return titles;
}

+ (NSArray *)alwaysOpenWeek
{
    NSMutableArray *week = [[NSMutableArray alloc] init];
    for (NSUInteger day = 0; day < 7; day++)
    {
        TGBusinessDayDraft *draft = [[TGBusinessDayDraft alloc] init];
        draft.isOpen = true;
        [week addObject:draft];
    }
    return week;
}

+ (NSArray *)weekWithWorkHours:(TGBusinessWorkHours *)workHours
{
    NSMutableArray *week = [[NSMutableArray alloc] init];
    for (TGBusinessDaySchedule *schedule in [workHours weekScheduleWithOffsetMinutes:0])
    {
        TGBusinessDayDraft *draft = [[TGBusinessDayDraft alloc] init];
        draft.isOpen = schedule.state != TGBusinessDayStateClosed;
        if (schedule.state == TGBusinessDayStateIntervals)
        {
            NSMutableArray *intervals = [[NSMutableArray alloc] init];
            for (TGBusinessDayInterval *interval in schedule.intervals)
                [intervals addObject:[[TGBusinessIntervalDraft alloc] initWithStartMinute:interval.startMinute endMinute:interval.endMinute]];
            draft.intervals = intervals;
        }
        [week addObject:draft];
    }
    return week;
}

+ (NSIndexSet *)overlappingDaysInWeek:(NSArray *)week
{
    NSMutableData *occupyingDays = [[NSMutableData alloc] initWithLength:(NSUInteger)TGBusinessMinutesPerWeek];
    uint8_t *minutes = occupyingDays.mutableBytes;
    NSMutableIndexSet *overlappingDays = [[NSMutableIndexSet alloc] init];
    for (NSUInteger day = 0; day < week.count; day++)
    {
        for (TGBusinessIntervalDraft *interval in [(TGBusinessDayDraft *)week[day] effectiveIntervals])
        {
            for (NSInteger minute = interval.startMinute; minute < interval.endMinute; minute++)
            {
                NSInteger weekMinute = ((NSInteger)day * TGBusinessMinutesPerDay + minute) % TGBusinessMinutesPerWeek;
                if (minutes[weekMinute] != 0)
                {
                    [overlappingDays addIndex:day];
                    [overlappingDays addIndex:minutes[weekMinute] - 1];
                }
                minutes[weekMinute] = (uint8_t)(day + 1);
            }
        }
    }
    return overlappingDays;
}

+ (TGBusinessWorkHours *)workHoursWithWeek:(NSArray *)week timezoneId:(NSString *)timezoneId
{
    NSMutableArray *weeklyOpenMinutes = [[NSMutableArray alloc] init];
    for (NSUInteger day = 0; day < week.count; day++)
    {
        for (TGBusinessIntervalDraft *interval in [(TGBusinessDayDraft *)week[day] effectiveIntervals])
        {
            NSInteger startMinute = (NSInteger)day * TGBusinessMinutesPerDay + interval.startMinute;
            NSInteger endMinute = (NSInteger)day * TGBusinessMinutesPerDay + interval.endMinute;
            if (weeklyOpenMinutes.count != 0 && [[weeklyOpenMinutes lastObject] integerValue] >= startMinute)
                [weeklyOpenMinutes removeLastObject];
            else
                [weeklyOpenMinutes addObject:@(startMinute)];
            [weeklyOpenMinutes addObject:@(endMinute)];
        }
    }
    return [[TGBusinessWorkHours alloc] initWithTimezoneId:timezoneId weeklyOpenMinutes:weeklyOpenMinutes];
}

@end
