#import "TGFormattedDate.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGOnegramTranslatorMarkup.h"

NSString *const TGFormattedDateLinkPrefix = @"tg-date://";

typedef enum {
    TGFormattedDateFlagRelative = 1 << 0,
    TGFormattedDateFlagShortTime = 1 << 1,
    TGFormattedDateFlagLongTime = 1 << 2,
    TGFormattedDateFlagShortDate = 1 << 3,
    TGFormattedDateFlagLongDate = 1 << 4,
    TGFormattedDateFlagDayOfWeek = 1 << 5
} TGFormattedDateFlags;

@implementation TGFormattedDate

+ (NSString *)relativeStringForDate:(int32_t)date
{
    int32_t elapsed = (int32_t)[[NSDate date] timeIntervalSince1970] - date;
    bool past = elapsed > 0;
    int32_t interval = ABS(elapsed);
    NSString *key = nil;
    int32_t count = 0;
    if (interval < 60)
    {
        key = past ? @"FormattedDate.SecondsAgo_" : @"FormattedDate.InSeconds_";
        count = interval;
    }
    else if (interval <= 60 * 60)
    {
        key = past ? @"FormattedDate.MinutesAgo_" : @"FormattedDate.InMinutes_";
        count = (int32_t)lround(interval / 60.0);
    }
    else if (interval <= 24 * 60 * 60)
    {
        key = past ? @"FormattedDate.HoursAgo_" : @"FormattedDate.InHours_";
        count = (int32_t)lround(interval / (60.0 * 60.0));
    }
    else
    {
        key = past ? @"FormattedDate.DaysAgo_" : @"FormattedDate.InDays_";
        count = (int32_t)lround(interval / (24.0 * 60.0 * 60.0));
    }
    return [effectiveLocalization() getPluralized:key count:count];
}

+ (NSDateComponents *)componentsForDate:(int32_t)date
{
    return [[NSCalendar currentCalendar] components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit | NSWeekdayCalendarUnit | NSSecondCalendarUnit fromDate:[NSDate dateWithTimeIntervalSince1970:date]];
}

+ (NSString *)longDateString:(NSDateComponents *)components
{
    NSString *key = [[NSString alloc] initWithFormat:@"FormattedDate.LongDate_m%d", (int)components.month];
    return [[NSString alloc] initWithFormat:TGLocalized(key), [[NSString alloc] initWithFormat:@"%d", (int)components.day], [[NSString alloc] initWithFormat:@"%d", (int)components.year]];
}

+ (NSString *)longTimeStringForDate:(int32_t)date
{
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateStyle = NSDateFormatterNoStyle;
    formatter.timeStyle = NSDateFormatterMediumStyle;
    return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:date]];
}

+ (NSString *)dayOfWeekString:(NSDateComponents *)components shortStyle:(bool)shortStyle
{
    static NSString *const dayNames[] = {@"Sunday", @"Monday", @"Tuesday", @"Wednesday", @"Thursday", @"Friday", @"Saturday"};
    NSInteger index = components.weekday - 1;
    if (index < 0 || index > 6)
        return nil;
    return TGLocalized([(shortStyle ? @"Weekday.Short" : @"Weekday.") stringByAppendingString:dayNames[index]]);
}

+ (NSString *)stringForDate:(int32_t)date formatFlags:(int32_t)formatFlags
{
    if (formatFlags == 0)
        return nil;
    if (formatFlags & TGFormattedDateFlagRelative)
        return [self relativeStringForDate:date];
    
    NSDateComponents *components = [self componentsForDate:date];
    NSString *dateString = @"";
    if (formatFlags & TGFormattedDateFlagDayOfWeek)
        dateString = [self dayOfWeekString:components shortStyle:(formatFlags & TGFormattedDateFlagShortDate) != 0] ?: @"";
    NSString *calendarString = nil;
    if (formatFlags & TGFormattedDateFlagLongDate)
        calendarString = [self longDateString:components];
    else if (formatFlags & TGFormattedDateFlagShortDate)
        calendarString = [TGDateUtils stringForFullDate:date];
    if (calendarString.length != 0)
        dateString = dateString.length == 0 ? calendarString : [[NSString alloc] initWithFormat:@"%@ %@", dateString, calendarString];
    
    NSString *timeString = nil;
    if (formatFlags & TGFormattedDateFlagLongTime)
        timeString = [self longTimeStringForDate:date];
    else if (formatFlags & TGFormattedDateFlagShortTime)
        timeString = [TGDateUtils stringForShortTime:date];
    if (timeString.length == 0)
        return dateString;
    return dateString.length == 0 ? timeString : [[NSString alloc] initWithFormat:TGLocalized(@"Time.AtPreciseDate"), dateString, timeString];
}

+ (NSString *)fullStringForDate:(int32_t)date
{
    return [self stringForDate:date formatFlags:TGFormattedDateFlagShortTime | TGFormattedDateFlagLongDate];
}

+ (NSRange)range:(NSRange)range afterReplacingRange:(NSRange)replacedRange withLength:(NSUInteger)length
{
    NSUInteger end = NSMaxRange(range);
    NSUInteger replacedEnd = NSMaxRange(replacedRange);
    NSUInteger updatedLocation = range.location;
    if (range.location >= replacedEnd)
        updatedLocation = range.location - replacedRange.length + length;
    else if (range.location > replacedRange.location)
        updatedLocation = replacedRange.location;
    NSUInteger updatedEnd = end;
    if (end >= replacedEnd)
        updatedEnd = end - replacedRange.length + length;
    else if (end > replacedRange.location)
        updatedEnd = replacedRange.location + length;
    return NSMakeRange(updatedLocation, updatedEnd - updatedLocation);
}

+ (NSArray *)entitiesByRenderingDatesInText:(NSString **)text entities:(NSArray *)entities
{
    NSMutableArray *renderedDates = nil;
    for (id entity in entities)
    {
        if ([entity isKindOfClass:[TGMessageEntityFormattedDate class]] && ((TGMessageEntityFormattedDate *)entity).formatFlags != 0)
        {
            if (renderedDates == nil)
                renderedDates = [[NSMutableArray alloc] init];
            [renderedDates addObject:entity];
        }
    }
    if (renderedDates == nil)
        return nil;
    [renderedDates sortUsingComparator:^NSComparisonResult(TGMessageEntity *first, TGMessageEntity *second)
    {
        return first.range.location > second.range.location ? NSOrderedAscending : NSOrderedDescending;
    }];
    
    NSString *updatedText = *text;
    NSMutableArray *updatedEntities = [[NSMutableArray alloc] initWithArray:entities];
    NSUInteger processedLocation = updatedText.length;
    for (TGMessageEntityFormattedDate *dateEntity in renderedDates)
    {
        NSRange range = dateEntity.range;
        NSString *rendered = [self stringForDate:dateEntity.date formatFlags:dateEntity.formatFlags];
        if (range.length == 0 || NSMaxRange(range) > processedLocation || rendered.length == 0)
            continue;
        processedLocation = range.location;
        updatedText = [updatedText stringByReplacingCharactersInRange:range withString:rendered];
        for (NSUInteger index = 0; index < updatedEntities.count; index++)
        {
            TGMessageEntity *entity = updatedEntities[index];
            NSRange updatedRange = [self range:entity.range afterReplacingRange:range withLength:rendered.length];
            if (!NSEqualRanges(updatedRange, entity.range))
                updatedEntities[index] = [TGOnegramTranslatorMarkup entity:entity withRange:updatedRange];
        }
    }
    *text = updatedText;
    return updatedEntities;
}

@end
