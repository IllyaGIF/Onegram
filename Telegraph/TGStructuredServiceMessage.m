#import "TGStructuredServiceMessage.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGChannelDirectMessagesSignals.h"
#import "TGDatabase.h"
#import "TGStarGift.h"
#import "TGStarsAmount.h"
#import "TGTLDynamic.h"
#import "TGTodoMediaAttachment.h"

static const NSUInteger TGStructuredServiceTitleLimit = 20;

static NSDictionary *TGStructuredServiceActionTypes(void)
{
    static NSDictionary *types = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        types = @{
            @"messageActionTodoCompletions": @(TGMessageActionTodoCompletions),
            @"messageActionTodoAppendTasks": @(TGMessageActionTodoTasksAppended),
            @"messageActionGiveawayLaunch": @(TGMessageActionGiveawayLaunched),
            @"messageActionGiveawayResults": @(TGMessageActionGiveawayFinished),
            @"messageActionSetChatTheme": @(TGMessageActionChatThemeChanged),
            @"messageActionSetChatWallPaper": @(TGMessageActionChatWallpaperChanged),
            @"messageActionSuggestedPostApproval": @(TGMessageActionSuggestedPostApproval),
            @"messageActionSuggestedPostSuccess": @(TGMessageActionSuggestedPostSuccess),
            @"messageActionSuggestedPostRefund": @(TGMessageActionSuggestedPostRefund)
        };
    });
    return types;
}

static NSString *TGStructuredServiceBold(NSString *text)
{
    if (text.length == 0)
        return @"";
    NSString *safeText = [text stringByReplacingOccurrencesOfString:@"**" withString:@"*\u200b*"];
    return [[NSString alloc] initWithFormat:@"**%@**", safeText];
}

static NSString *TGStructuredServiceShortTitle(NSString *title)
{
    if (title.length <= TGStructuredServiceTitleLimit)
        return title;
    NSRange lastCharacter = [title rangeOfComposedCharacterSequenceAtIndex:TGStructuredServiceTitleLimit - 1];
    return [[title substringToIndex:NSMaxRange(lastCharacter)] stringByAppendingString:@"\u2026"];
}

@implementation TGStructuredServiceMessage

+ (bool)handlesConstructor:(NSString *)constructor
{
    return constructor != nil && TGStructuredServiceActionTypes()[constructor] != nil;
}

+ (void)fillAttachment:(TGActionMediaAttachment *)attachment withAction:(TGTLDynamicObject *)action
{
    TGMessageAction type = (TGMessageAction)[TGStructuredServiceActionTypes()[action.constructor] intValue];
    NSMutableDictionary *data = [[NSMutableDictionary alloc] init];
    switch (type)
    {
        case TGMessageActionTodoCompletions:
            data[@"completed"] = [action arrayField:@"completed"] ?: @[];
            data[@"incompleted"] = [action arrayField:@"incompleted"] ?: @[];
            break;
        case TGMessageActionTodoTasksAppended:
        {
            NSMutableArray *titles = [[NSMutableArray alloc] init];
            for (TGTLDynamicObject *item in [action arrayField:@"list"])
                [titles addObject:[[item objectField:@"title"] stringField:@"text"] ?: @""];
            data[@"titles"] = titles;
            break;
        }
        case TGMessageActionGiveawayLaunched:
            data[@"stars"] = @([action int64Field:@"stars"]);
            break;
        case TGMessageActionGiveawayFinished:
            data[@"stars"] = @([action flag:@"stars"]);
            data[@"winners"] = @([action int32Field:@"winners_count"]);
            data[@"unclaimed"] = @([action int32Field:@"unclaimed_count"]);
            break;
        case TGMessageActionChatThemeChanged:
        {
            TGTLDynamicObject *theme = [action objectField:@"theme"];
            data[@"emoticon"] = [theme stringField:@"emoticon"] ?: @"";
            if ([theme isConstructor:@"chatThemeUniqueGift"])
            {
                TGStarGift *gift = [TGStarGift starGiftWithObject:[theme objectField:@"gift"]];
                data[@"giftTitle"] = [[NSString alloc] initWithFormat:@"%@ #%d", gift.title ?: @"", gift.number];
                data[@"giftSlug"] = gift.slug ?: @"";
            }
            break;
        }
        case TGMessageActionChatWallpaperChanged:
        {
            data[@"same"] = @([action flag:@"same"]);
            data[@"forBoth"] = @([action flag:@"for_both"]);
            NSData *wallpaper = [[action objectField:@"wallpaper"] serializedData];
            if (wallpaper != nil)
                data[@"wallpaper"] = wallpaper;
            break;
        }
        case TGMessageActionSuggestedPostApproval:
        {
            data[@"rejected"] = @([action flag:@"rejected"]);
            data[@"balanceTooLow"] = @([action flag:@"balance_too_low"]);
            data[@"comment"] = [action stringField:@"reject_comment"] ?: @"";
            data[@"date"] = @([action int32Field:@"schedule_date"]);
            TGStarsAmount *amount = [[TGStarsAmount alloc] initWithTelegraphObject:[action objectField:@"price"]];
            if (amount != nil)
                data[@"amount"] = amount;
            break;
        }
        case TGMessageActionSuggestedPostSuccess:
        {
            TGStarsAmount *amount = [[TGStarsAmount alloc] initWithTelegraphObject:[action objectField:@"price"]];
            if (amount != nil)
                data[@"amount"] = amount;
            break;
        }
        case TGMessageActionSuggestedPostRefund:
            data[@"payerInitiated"] = @([action flag:@"payer_initiated"]);
            break;
        default:
            return;
    }
    attachment.actionType = type;
    attachment.actionData = data;
}

+ (TGTodoMediaAttachment *)repliedTodoInAttachments:(NSArray *)attachments
{
    for (id attachment in attachments)
    {
        if ([attachment isKindOfClass:[TGReplyMessageMediaAttachment class]])
            return [TGTodoMediaAttachment attachmentInMessage:((TGReplyMessageMediaAttachment *)attachment).replyMessage];
    }
    return nil;
}

+ (NSString *)textForTodoCompletions:(TGActionMediaAttachment *)action attachments:(NSArray *)attachments outgoing:(bool)outgoing authorName:(NSString *)authorName
{
    NSArray *completed = action.actionData[@"completed"];
    NSArray *incompleted = action.actionData[@"incompleted"];
    TGTodoMediaAttachment *todo = [self repliedTodoInAttachments:attachments];
    bool marksCompletion = completed.count != 0 || incompleted.count == 0;
    NSArray *itemIds = marksCompletion ? completed : incompleted;
    NSString *title = itemIds.count == 0 ? @"" : TGStructuredServiceShortTitle([todo itemWithId:[itemIds[0] intValue]].text);
    
    if (itemIds.count > 1 || (itemIds.count == 1 && title == nil))
    {
        NSString *tasks = TGStructuredServiceBold([effectiveLocalization() getPluralized:marksCompletion ? @"Notification.TodoTasksDone" : @"Notification.TodoTasksUndone" count:(int32_t)itemIds.count]);
        if (outgoing)
            return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.TodoMultipleYou"), tasks];
        return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.TodoMultiple"), TGStructuredServiceBold(authorName), tasks];
    }
    if (outgoing)
        return [[NSString alloc] initWithFormat:TGLocalized(marksCompletion ? @"Notification.TodoCompletedYou" : @"Notification.TodoIncompletedYou"), TGStructuredServiceBold(title)];
    return [[NSString alloc] initWithFormat:TGLocalized(marksCompletion ? @"Notification.TodoCompleted" : @"Notification.TodoIncompleted"), TGStructuredServiceBold(authorName), TGStructuredServiceBold(title)];
}

+ (NSString *)textForAppendedTasks:(TGActionMediaAttachment *)action attachments:(NSArray *)attachments outgoing:(bool)outgoing authorName:(NSString *)authorName
{
    NSArray *titles = action.actionData[@"titles"];
    NSString *listTitle = TGStructuredServiceBold(TGStructuredServiceShortTitle([self repliedTodoInAttachments:attachments].title ?: @"DELETED"));
    if (titles.count == 1)
    {
        NSString *taskTitle = TGStructuredServiceBold(TGStructuredServiceShortTitle(titles[0]));
        if (outgoing)
            return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.TodoAddedTaskYou"), taskTitle, listTitle];
        return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.TodoAddedTask"), TGStructuredServiceBold(authorName), taskTitle, listTitle];
    }
    NSString *tasks = TGStructuredServiceBold([effectiveLocalization() getPluralized:@"Notification.TodoAddedTasks" count:(int32_t)titles.count]);
    if (outgoing)
        return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.TodoAddedMultipleTasksYou"), tasks, listTitle];
    return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.TodoAddedMultipleTasks"), TGStructuredServiceBold(authorName), tasks, listTitle];
}

+ (bool)peerIsGroup:(int64_t)peerId
{
    return TGPeerIdIsChannel(peerId) && [TGDatabaseInstance() loadConversationWithId:peerId].isChannelGroup;
}

+ (NSString *)textForLaunchedGiveaway:(TGActionMediaAttachment *)action peerId:(int64_t)peerId authorName:(NSString *)authorName
{
    bool isGroup = [self peerIsGroup:peerId];
    int64_t stars = [action.actionData[@"stars"] longLongValue];
    if (stars > 0)
    {
        NSString *starsText = [effectiveLocalization() getPluralized:@"Notification.StarsGiveawayStarted.Stars" count:(int32_t)MIN(stars, (int64_t)INT32_MAX)];
        return [[NSString alloc] initWithFormat:TGLocalized(isGroup ? @"Notification.StarsGiveawayStartedGroup" : @"Notification.StarsGiveawayStarted"), TGStructuredServiceBold(authorName), starsText];
    }
    return [[NSString alloc] initWithFormat:TGLocalized(isGroup ? @"Notification.GiveawayStartedGroup" : @"Notification.GiveawayStarted"), TGStructuredServiceBold(authorName)];
}

+ (NSString *)textForFinishedGiveaway:(TGActionMediaAttachment *)action peerId:(int64_t)peerId
{
    bool isGroup = [self peerIsGroup:peerId];
    int32_t winners = [action.actionData[@"winners"] intValue];
    int32_t unclaimed = [action.actionData[@"unclaimed"] intValue];
    if (winners == 0)
    {
        if ([action.actionData[@"stars"] boolValue])
            return TGLocalized(isGroup ? @"Notification.StarsGiveawayResultsNoWinners.Group" : @"Notification.StarsGiveawayResultsNoWinners");
        return [effectiveLocalization() getPluralized:isGroup ? @"Notification.GiveawayResultsNoWinners.Group" : @"Notification.GiveawayResultsNoWinners" count:unclaimed];
    }
    if (unclaimed > 0)
    {
        NSString *winnersText = [effectiveLocalization() getPluralized:@"Notification.GiveawayResultsMixedWinners" count:winners];
        NSString *unclaimedText = [effectiveLocalization() getPluralized:isGroup ? @"Notification.GiveawayResultsMixedUnclaimed.Group" : @"Notification.GiveawayResultsMixedUnclaimed" count:unclaimed];
        return [[NSString alloc] initWithFormat:@"%@\n%@", winnersText, unclaimedText];
    }
    return [effectiveLocalization() getPluralized:@"Notification.GiveawayResults" count:winners];
}

+ (NSString *)textForChatTheme:(TGActionMediaAttachment *)action peerId:(int64_t)peerId outgoing:(bool)outgoing authorName:(NSString *)authorName
{
    NSString *emoticon = action.actionData[@"emoticon"];
    NSString *giftTitle = action.actionData[@"giftTitle"];
    bool authorIsChannel = TGPeerIdIsChannel(peerId);
    if (emoticon.length == 0 && giftTitle.length == 0)
    {
        if (authorIsChannel)
            return TGLocalized(@"Notification.ChannelDisabledTheme");
        if (outgoing)
            return TGLocalized(@"Notification.YouDisabledTheme");
        return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.DisabledTheme"), TGStructuredServiceBold(authorName)];
    }
    if (authorIsChannel)
        return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.ChannelChangedTheme"), emoticon];
    if (giftTitle.length != 0)
    {
        if (outgoing)
            return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.YouChangedThemeGift"), giftTitle];
        return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.ChangedThemeGift"), TGStructuredServiceBold(authorName), TGStructuredServiceBold(giftTitle)];
    }
    if (outgoing)
        return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.YouChangedTheme"), emoticon];
    return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.ChangedTheme"), TGStructuredServiceBold(authorName), emoticon];
}

+ (NSString *)textForChatWallpaper:(TGActionMediaAttachment *)action peerId:(int64_t)peerId outgoing:(bool)outgoing authorName:(NSString *)authorName
{
    if ([action.actionData[@"same"] boolValue])
    {
        if (outgoing)
            return [TGLocalized(@"Notification.YouChangedToSameWallpaper") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.ChangedToSameWallpaper"), TGStructuredServiceBold(authorName)];
    }
    bool isGroup = [self peerIsGroup:peerId];
    if (outgoing)
    {
        if ([action.actionData[@"forBoth"] boolValue] && TGPeerIdIsUser(peerId))
            return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.YouChangedWallpaperBoth"), TGStructuredServiceBold([TGDatabaseInstance() loadUser:peerId].displayFirstName)];
        return TGLocalized(isGroup ? @"Notification.YouChangedGroupWallpaper" : @"Notification.YouChangedWallpaper");
    }
    if (!TGPeerIdIsUser(peerId))
        return TGLocalized(isGroup ? @"Notification.GroupChangedWallpaper" : @"Notification.ChannelChangedWallpaper");
    return [[NSString alloc] initWithFormat:TGLocalized(@"Notification.ChangedWallpaper"), TGStructuredServiceBold(authorName)];
}

+ (NSString *)markdownForAction:(TGActionMediaAttachment *)action attachments:(NSArray *)attachments peerId:(int64_t)peerId outgoing:(bool)outgoing authorName:(NSString *)authorName
{
    switch (action.actionType)
    {
        case TGMessageActionTodoCompletions:
            return [self textForTodoCompletions:action attachments:attachments outgoing:outgoing authorName:authorName];
        case TGMessageActionTodoTasksAppended:
            return [self textForAppendedTasks:action attachments:attachments outgoing:outgoing authorName:authorName];
        case TGMessageActionGiveawayLaunched:
            return [self textForLaunchedGiveaway:action peerId:peerId authorName:authorName];
        case TGMessageActionGiveawayFinished:
            return [self textForFinishedGiveaway:action peerId:peerId];
        case TGMessageActionChatThemeChanged:
            return [self textForChatTheme:action peerId:peerId outgoing:outgoing authorName:authorName];
        case TGMessageActionChatWallpaperChanged:
            return [self textForChatWallpaper:action peerId:peerId outgoing:outgoing authorName:authorName];
        case TGMessageActionSuggestedPostApproval:
        {
            bool rejected = [action.actionData[@"rejected"] boolValue];
            if (outgoing)
                return TGLocalized(rejected ? @"Chat.PostApproval.Status.AdminRejected" : @"Chat.PostApproval.Status.AdminApproved");
            return TGLocalized(rejected ? @"Chat.PostApproval.Status.UserRejected" : @"Chat.PostApproval.Status.UserApproved");
        }
        case TGMessageActionSuggestedPostSuccess:
        {
            NSString *channelName = [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle ?: @"";
            return [[NSString alloc] initWithFormat:TGLocalized(@"Chat.PostApproval.DetailStatus.PostedPaid"), channelName, [(TGStarsAmount *)action.actionData[@"amount"] localizedText] ?: @""];
        }
        case TGMessageActionSuggestedPostRefund:
        {
            if (![action.actionData[@"payerInitiated"] boolValue])
                return TGLocalized(@"Chat.PostApproval.DetailStatus.FailedDeleted");
            bool isAdmin = [TGChannelDirectMessagesSignals canManageDirectMessagesInMonoforum:[TGDatabaseInstance() loadConversationWithId:peerId]];
            return TGLocalized(isAdmin ? @"Chat.PostApproval.DetailStatus.AdminFailedRefunded" : @"Chat.PostApproval.DetailStatus.UserFailedRefunded");
        }
        default:
            return @"";
    }
}

+ (NSString *)textByRemovingBoldMarkers:(NSString *)markdown ranges:(NSArray **)ranges
{
    NSMutableArray *boldRanges = [[NSMutableArray alloc] init];
    NSMutableString *text = [[NSMutableString alloc] init];
    NSArray *components = [markdown componentsSeparatedByString:@"**"];
    for (NSUInteger index = 0; index < components.count; index++)
    {
        NSString *component = components[index];
        bool isBold = index % 2 == 1 && index + 1 < components.count;
        if (isBold && component.length != 0)
            [boldRanges addObject:[NSValue valueWithRange:NSMakeRange(text.length, component.length)]];
        [text appendString:component];
    }
    if (ranges != NULL)
        *ranges = boldRanges;
    return text;
}

+ (NSString *)textForAction:(TGActionMediaAttachment *)action attachments:(NSArray *)attachments peerId:(int64_t)peerId outgoing:(bool)outgoing authorName:(NSString *)authorName boldRanges:(NSArray **)boldRanges
{
    return [self textByRemovingBoldMarkers:[self markdownForAction:action attachments:attachments peerId:peerId outgoing:outgoing authorName:authorName ?: @""] ranges:boldRanges];
}

+ (NSString *)plainTextForAction:(TGActionMediaAttachment *)action attachments:(NSArray *)attachments peerId:(int64_t)peerId outgoing:(bool)outgoing authorName:(NSString *)authorName
{
    NSString *text = [self textForAction:action attachments:attachments peerId:peerId outgoing:outgoing authorName:authorName boldRanges:NULL];
    return [text stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

@end
