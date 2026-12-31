#import "TGReminderMenu.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../OnegramRuntime/OGRemoteClock.h"
#import "TGCustomActionSheet.h"
#import "TGScheduleMessagePickerView.h"
#import "TGScheduledMessages.h"

static const NSInteger TGReminderEveningHour = 20;
static const NSInteger TGReminderMorningHour = 9;
static const NSTimeInterval TGReminderHour = 60.0 * 60.0;
static const NSTimeInterval TGReminderMinimumDelay = 5.0 * 60.0;

@implementation TGReminderMenu

+ (NSDate *)dateWithHour:(NSInteger)hour daysFromToday:(NSInteger)days
{
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDateComponents *components = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:[NSDate date]];
    components.day += days;
    components.hour = hour;
    return [calendar dateFromComponents:components];
}

+ (NSArray *)suggestedDates
{
    NSMutableArray *dates = [[NSMutableArray alloc] init];
    NSDate *inOneHour = [NSDate dateWithTimeIntervalSinceNow:TGReminderHour];
    [dates addObject:inOneHour];
    [dates addObject:[NSDate dateWithTimeIntervalSinceNow:3.0 * TGReminderHour]];
    NSDate *evening = [self dateWithHour:TGReminderEveningHour daysFromToday:0];
    if ([evening timeIntervalSinceNow] > TGReminderMinimumDelay)
        [dates addObject:evening];
    [dates addObject:[self dateWithHour:TGReminderMorningHour daysFromToday:1]];
    [dates sortUsingSelector:@selector(compare:)];
    return dates;
}

+ (void)presentForMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId inView:(UIView *)view
{
    if (messageIds.count == 0 || view == nil)
        return;
    NSTimeInterval clockOffset = OGRemoteClockTime() - [[NSDate date] timeIntervalSince1970];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSDate *date in [self suggestedDates])
    {
        int32_t remoteDate = (int32_t)([date timeIntervalSince1970] + clockOffset);
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[TGScheduleMessagePickerView actionTitleForDate:remoteDate reminder:true] action:[NSString stringWithFormat:@"%d", remoteDate]]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GlobalAutodeleteSettings.SetCustomTime") action:@"custom"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    __weak UIView *weakView = view;
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"Conversation.SetReminder.Title") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"cancel"])
            return;
        if ([action isEqualToString:@"custom"])
        {
            __strong UIView *strongView = weakView;
            if (strongView == nil)
                return;
            [TGScheduleMessagePickerView presentInView:strongView reminder:true allowsWhenOnline:false currentDate:0 completion:^(int32_t date)
            {
                [TGScheduledMessages presentReminderRequestForMessageIds:messageIds fromPeerId:peerId date:date];
            }];
        }
        else
            [TGScheduledMessages presentReminderRequestForMessageIds:messageIds fromPeerId:peerId date:[action intValue]];
    } target:self] showInView:view];
}

@end
