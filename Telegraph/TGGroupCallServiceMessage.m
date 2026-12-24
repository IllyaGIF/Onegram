#import "TGGroupCallServiceMessage.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@implementation TGGroupCallServiceMessage

+ (bool)isGroupCallAction:(TGActionMediaAttachment *)action
{
    return action.actionType == TGMessageActionGroupCall || action.actionType == TGMessageActionInviteToGroupCall || action.actionType == TGMessageActionGroupCallScheduled;
}

+ (NSString *)scheduledTextWithDate:(int32_t)scheduleDate authorName:(NSString *)authorName isBroadcastChannel:(bool)isBroadcastChannel
{
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:scheduleDate];
    NSDate *now = [NSDate date];
    NSUInteger units = NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit;
    NSDateComponents *dateComponents = [calendar components:units fromDate:date];
    NSDateComponents *todayComponents = [calendar components:units fromDate:now];
    NSDateComponents *tomorrowComponents = [calendar components:units fromDate:[now dateByAddingTimeInterval:24.0 * 60.0 * 60.0]];

    NSString *suffix = nil;
    NSString *dateString = nil;
    if ([dateComponents isEqual:todayComponents])
    {
        suffix = @"Today";
        dateString = [TGDateUtils stringForShortTime:scheduleDate];
    }
    else if ([dateComponents isEqual:tomorrowComponents])
    {
        suffix = @"Tomorrow";
        dateString = [TGDateUtils stringForShortTime:scheduleDate];
    }
    else
    {
        suffix = @"";
        dateString = [TGDateUtils stringForPreciseDate:scheduleDate];
    }

    if (isBroadcastChannel || authorName.length == 0)
        return [[NSString alloc] initWithFormat:TGLocalized([NSString stringWithFormat:@"Notification.VoiceChatScheduled%@Channel", suffix]), dateString];
    return [[NSString alloc] initWithFormat:TGLocalized([NSString stringWithFormat:@"Notification.VoiceChatScheduled%@", suffix]), authorName, dateString];
}

+ (NSString *)textForAction:(TGActionMediaAttachment *)action authorName:(NSString *)authorName isBroadcastChannel:(bool)isBroadcastChannel invitedNames:(NSArray *)invitedNames invitedSelf:(bool)invitedSelf
{
    NSString *author = authorName ?: @"";
    switch (action.actionType)
    {
        case TGMessageActionGroupCall:
        {
            NSNumber *duration = action.actionData[@"duration"];
            if (duration != nil)
            {
                NSString *durationString = [TGStringUtils stringForCallDurationSeconds:(NSUInteger)MAX(0, [duration intValue])];
                if (isBroadcastChannel || author.length == 0)
                    return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.VoiceChatEnded"), durationString];
                return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.VoiceChatEndedGroup"), author, durationString];
            }
            if (isBroadcastChannel || author.length == 0)
                return TGLocalized(@"Notification.VoiceChatStartedChannel");
            return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.VoiceChatStarted"), author];
        }
        case TGMessageActionInviteToGroupCall:
        {
            if (invitedSelf)
                return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.VoiceChatInvitationForYou"), author];
            return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.VoiceChatInvitation"), author, [invitedNames componentsJoinedByString:@", "]];
        }
        case TGMessageActionGroupCallScheduled:
            return [self scheduledTextWithDate:[action.actionData[@"scheduleDate"] intValue] authorName:author isBroadcastChannel:isBroadcastChannel];
        default:
            return @"";
    }
}

@end
