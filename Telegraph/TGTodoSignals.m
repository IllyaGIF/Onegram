#import "TGTodoSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDateUtils.h"

#import "TGAppConfiguration.h"
#import "TGDatabase.h"
#import "TGPeerSettingsSignals.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGTodoMediaAttachment.h"

@implementation TGTodoSignals

+ (int32_t)limitForKey:(NSString *)key defaultValue:(int32_t)defaultValue
{
    id value = [TGAppConfiguration currentConfiguration][key];
    int32_t limit = [value respondsToSelector:@selector(intValue)] ? [value intValue] : 0;
    return limit > 0 ? limit : defaultValue;
}

+ (int32_t)maximumItemCount
{
    return [self limitForKey:@"todo_items_max" defaultValue:30];
}

+ (int32_t)maximumTitleLength
{
    return [self limitForKey:@"todo_title_length_max" defaultValue:32];
}

+ (int32_t)maximumItemLength
{
    return [self limitForKey:@"todo_item_length_max" defaultValue:64];
}

+ (bool)canMarkItemsOfTodo:(TGTodoMediaAttachment *)todo authorPeerId:(int64_t)authorPeerId
{
    return todo.othersCanComplete || authorPeerId == TGTelegraphInstance.clientUserId;
}

+ (bool)messageIsForwarded:(TGMessage *)message
{
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
            return true;
    }
    return false;
}

+ (bool)canAppendItemsToMessage:(TGMessage *)message
{
    TGTodoMediaAttachment *todo = [TGTodoMediaAttachment attachmentInMessage:message];
    if (todo == nil || message.mid <= 0 || message.mid >= TGMessageLocalMidBaseline || [self messageIsForwarded:message])
        return false;
    if ((int32_t)todo.items.count >= [self maximumItemCount])
        return false;
    return todo.othersCanAppend || message.fromUid == TGTelegraphInstance.clientUserId;
}

+ (NSString *)shortNameForPeerId:(int64_t)peerId
{
    if (TGPeerIdIsUser(peerId))
        return [TGDatabaseInstance() loadUser:peerId].displayFirstName;
    return [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle;
}

+ (NSString *)fullNameForPeerId:(int64_t)peerId
{
    if (TGPeerIdIsUser(peerId))
        return [TGDatabaseInstance() loadUser:peerId].displayName;
    return [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle;
}

+ (NSString *)completionTextForDate:(int32_t)date
{
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSUInteger units = NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit;
    NSTimeInterval now = [[TGTelegramNetworking instance] approximateRemoteTime];
    NSDateComponents *completionDay = [calendar components:units fromDate:[NSDate dateWithTimeIntervalSince1970:date]];
    NSDateComponents *today = [calendar components:units fromDate:[NSDate dateWithTimeIntervalSince1970:now]];
    NSDateComponents *yesterday = [calendar components:units fromDate:[NSDate dateWithTimeIntervalSince1970:now - 24.0 * 60.0 * 60.0]];
    NSString *time = [TGDateUtils stringForShortTime:date];
    if ([completionDay isEqual:today])
        return [[NSString alloc] initWithFormat:TGLocalized(@"Chat.TodoItemCompletionTimestamp.TodayAt"), time];
    if ([completionDay isEqual:yesterday])
        return [[NSString alloc] initWithFormat:TGLocalized(@"Chat.TodoItemCompletionTimestamp.YesterdayAt"), time];
    return [[NSString alloc] initWithFormat:TGLocalized(@"Chat.TodoItemCompletionTimestamp.Date"), [TGDateUtils stringForPreciseDate:date]];
}

+ (SSignal *)signalByMappingErrors:(SSignal *)signal
{
    return [signal catch:^SSignal *(id error)
    {
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        return [SSignal fail:errorType.length != 0 ? errorType : error];
    }];
}

+ (SSignal *)updatesSignalWithMethod:(NSString *)method parameters:(NSDictionary *)parameters
{
    return [[self signalByMappingErrors:[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters dynamicTypes:[NSSet set]]] mapToSignal:^SSignal *(id updates)
    {
        if ([updates isKindOfClass:[TLUpdates class]])
            [TGPeerSettingsSignals applyUpdates:updates];
        return [SSignal complete];
    }];
}

+ (void)updateTodoInMessage:(TGMessage *)message block:(TGTodoMediaAttachment *(^)(TGTodoMediaAttachment *todo))block
{
    int64_t peerId = message.cid;
    int32_t messageId = message.mid;
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        TGMessage *storedMessage = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
        TGTodoMediaAttachment *todo = [TGTodoMediaAttachment attachmentInMessage:storedMessage];
        if (todo == nil)
            return;
        TGTodoMediaAttachment *updatedTodo = block(todo);
        NSMutableArray *attachments = [[NSMutableArray alloc] initWithCapacity:storedMessage.mediaAttachments.count];
        for (id attachment in storedMessage.mediaAttachments)
            [attachments addObject:attachment == todo ? updatedTodo : attachment];
        TGMessage *updatedMessage = [storedMessage copy];
        updatedMessage.mediaAttachments = attachments;
        TGDatabaseUpdateMessageWithMessage *update = [[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:peerId messageId:messageId message:updatedMessage dispatchEdited:true];
        [TGDatabaseInstance() transactionUpdateMessages:@[update] updateConversationDatas:nil];
    } synchronous:false];
}

+ (SSignal *)toggleItemId:(int32_t)itemId completed:(bool)completed inMessage:(TGMessage *)message
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:message.cid];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    NSArray *completedIds = completed ? @[@(itemId)] : @[];
    NSArray *incompletedIds = completed ? @[] : @[@(itemId)];
    int64_t ownPeerId = TGTelegraphInstance.clientUserId;
    int32_t date = (int32_t)[[TGTelegramNetworking instance] approximateRemoteTime];
    TGTodoCompletion *previousCompletion = [[TGTodoMediaAttachment attachmentInMessage:message] completionForItemId:itemId];
    [self updateTodoInMessage:message block:^TGTodoMediaAttachment *(TGTodoMediaAttachment *todo)
    {
        return [todo attachmentByCompletingItemIds:completedIds incompletedIds:incompletedIds peerId:ownPeerId date:date];
    }];
    NSDictionary *parameters = @{@"peer": inputPeer, @"msg_id": @(message.mid), @"completed": completedIds, @"incompleted": incompletedIds};
    return [[self updatesSignalWithMethod:@"messages.toggleTodoCompleted" parameters:parameters] onError:^(__unused id error)
    {
        [self updateTodoInMessage:message block:^TGTodoMediaAttachment *(TGTodoMediaAttachment *todo)
        {
            if (previousCompletion == nil)
                return [todo attachmentByCompletingItemIds:@[] incompletedIds:@[@(itemId)] peerId:ownPeerId date:date];
            return [todo attachmentByCompletingItemIds:@[@(itemId)] incompletedIds:@[] peerId:previousCompletion.peerId date:previousCompletion.date];
        }];
    }];
}

+ (SSignal *)appendItems:(NSArray *)items toMessage:(TGMessage *)message
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:message.cid];
    if (inputPeer == nil || items.count == 0)
        return [SSignal fail:nil];
    NSMutableArray *itemObjects = [[NSMutableArray alloc] initWithCapacity:items.count];
    for (TGTodoItem *item in items)
        [itemObjects addObject:[item telegraphObject]];
    return [self updatesSignalWithMethod:@"messages.appendTodoList" parameters:@{@"peer": inputPeer, @"msg_id": @(message.mid), @"list": itemObjects}];
}

+ (SSignal *)replaceTodo:(TGTodoMediaAttachment *)todo inMessage:(TGMessage *)message
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:message.cid];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [self updatesSignalWithMethod:@"messages.editMessage" parameters:@{@"peer": inputPeer, @"id": @(message.mid), @"media": [todo telegraphInputMedia]}];
}

@end
