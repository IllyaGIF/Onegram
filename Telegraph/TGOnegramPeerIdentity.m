#import "TGOnegramPeerIdentity.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGOnegramSettings.h"
#import "TGTLDynamic.h"
#import "TGDatabase.h"

@implementation TGOnegramCopyValueCollectionItem

- (void)itemSelected:(id)__unused actionTarget
{
    if (self.username.length == 0)
        return;
    [UIPasteboard generalPasteboard].string = self.username;
    [[[TGProgressWindow alloc] init] dismissWithSuccess];
}

@end

NSString *TGOnegramDisplayPeerId(int64_t peerId)
{
    bool botAPIFormat = [TGOnegramSettings integerForKey:TGOnegramSettingGeneralBotAPIIds] == 1;
    if (TGPeerIdIsChannel(peerId))
        return [[NSString alloc] initWithFormat:botAPIFormat ? @"-100%lld" : @"%lld", TGChannelIdFromPeerId(peerId)];
    if (TGPeerIdIsGroup(peerId))
        return [[NSString alloc] initWithFormat:botAPIFormat ? @"-%lld" : @"%lld", TGGroupIdFromPeerId(peerId)];
    return [[NSString alloc] initWithFormat:@"%lld", peerId];
}

static NSMutableDictionary *TGOnegramChannelCreationDates(void)
{
    static NSMutableDictionary *dates = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        dates = [[NSMutableDictionary alloc] init];
    });
    return dates;
}

static TGTLDynamicObject *TGOnegramCreationInputPeer(int64_t peerId)
{
    if (TGPeerIdIsChannel(peerId))
    {
        int64_t accessHash = [TGDatabaseInstance() loadConversationWithId:peerId].accessHash;
        return [TGTLDynamicObject objectWithConstructor:@"inputPeerChannel" fields:@{@"channel_id": @(TGChannelIdFromPeerId(peerId)), @"access_hash": @(accessHash)}];
    }
    if (TGPeerIdIsGroup(peerId))
        return [TGTLDynamicObject objectWithConstructor:@"inputPeerChat" fields:@{@"chat_id": @(TGGroupIdFromPeerId(peerId))}];
    return nil;
}

static bool TGOnegramMessageIsCreation(TGTLDynamicObject *message)
{
    if (![message.constructor isEqualToString:@"messageService"])
        return false;
    TGTLDynamicObject *action = [message field:@"action"];
    if (![action isKindOfClass:[TGTLDynamicObject class]])
        return false;
    return [action.constructor isEqualToString:@"messageActionChannelCreate"] || [action.constructor isEqualToString:@"messageActionChatCreate"];
}

static void TGOnegramCreationFromMessages(NSArray *messages, int32_t *date, bool *exact)
{
    int32_t oldestId = 0;
    for (TGTLDynamicObject *message in messages)
    {
        if (![message isKindOfClass:[TGTLDynamicObject class]] || [message.constructor isEqualToString:@"messageEmpty"])
            continue;
        int32_t messageId = [message int32Field:@"id"];
        int32_t messageDate = [message int32Field:@"date"];
        if (messageId <= 0 || messageDate <= 0)
            continue;
        if (oldestId == 0 || messageId < oldestId)
        {
            oldestId = messageId;
            *date = messageDate;
            *exact = TGOnegramMessageIsCreation(message);
        }
    }
}

static SSignal *TGOnegramOldestHistorySignal(TGTLDynamicObject *inputPeer)
{
    NSDictionary *parameters = @{@"peer": inputPeer, @"offset_id": @1, @"offset_date": @0, @"add_offset": @(-5), @"limit": @5, @"max_id": @0, @"min_id": @0, @"hash": @0};
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getHistory" parameters:parameters] map:^id(TGTLDynamicObject *result)
    {
        int32_t date = 0;
        bool exact = false;
        if ([result isKindOfClass:[TGTLDynamicObject class]])
            TGOnegramCreationFromMessages([result arrayField:@"messages"], &date, &exact);
        return date > 0 ? @{@"date": @(date), @"exact": @(exact)} : @{@"date": @(-1)};
    }];
}

void TGOnegramRequestChannelCreationDate(int64_t peerId, void (^completion)(void))
{
    if ((!TGPeerIdIsChannel(peerId) && !TGPeerIdIsGroup(peerId)) || TGOnegramChannelCreationDates()[@(peerId)] != nil)
        return;
    TGTLDynamicObject *inputPeer = TGOnegramCreationInputPeer(peerId);
    if (inputPeer == nil)
        return;
    TGOnegramChannelCreationDates()[@(peerId)] = @{@"date": @0};
    SSignal *signal = nil;
    if (TGPeerIdIsChannel(peerId))
    {
        int64_t accessHash = [TGDatabaseInstance() loadConversationWithId:peerId].accessHash;
        TGTLDynamicObject *inputChannel = [TGTLDynamicObject objectWithConstructor:@"inputChannel" fields:@{@"channel_id": @(TGChannelIdFromPeerId(peerId)), @"access_hash": @(accessHash)}];
        TGTLDynamicObject *inputMessage = [TGTLDynamicObject objectWithConstructor:@"inputMessageID" fields:@{@"id": @1}];
        signal = [[TGTLDynamicRpc requestSignalWithMethod:@"channels.getMessages" parameters:@{@"channel": inputChannel, @"id": @[inputMessage]}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
        {
            int32_t date = 0;
            bool exact = false;
            if ([result isKindOfClass:[TGTLDynamicObject class]])
                TGOnegramCreationFromMessages([result arrayField:@"messages"], &date, &exact);
            if (date > 0)
                return [SSignal single:@{@"date": @(date), @"exact": @(exact)}];
            return TGOnegramOldestHistorySignal(inputPeer);
        }];
    }
    else
        signal = TGOnegramOldestHistorySignal(inputPeer);
    [[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *creation)
    {
        TGOnegramChannelCreationDates()[@(peerId)] = creation;
        if ([creation[@"date"] intValue] > 0 && completion)
            completion();
    } error:^(__unused id error)
    {
        [TGOnegramChannelCreationDates() removeObjectForKey:@(peerId)];
    } completed:nil];
}

NSArray *TGOnegramPeerIdentityItems(int64_t peerId, NSString *photoUrl)
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    TGOnegramCopyValueCollectionItem *idItem = [[TGOnegramCopyValueCollectionItem alloc] initWithLabel:@"ID" username:TGOnegramDisplayPeerId(peerId)];
    idItem.deselectAutomatically = true;
    [items addObject:idItem];
    int32_t datacenterId = TGOnegramDatacenterForPhotoUrl(photoUrl);
    if (datacenterId != 0)
    {
        TGOnegramCopyValueCollectionItem *dcItem = [[TGOnegramCopyValueCollectionItem alloc] initWithLabel:@"DC" username:[[NSString alloc] initWithFormat:@"%d", datacenterId]];
        dcItem.deselectAutomatically = true;
        [items addObject:dcItem];
    }
    NSDictionary *creation = (TGPeerIdIsChannel(peerId) || TGPeerIdIsGroup(peerId)) ? TGOnegramChannelCreationDates()[@(peerId)] : nil;
    int32_t creationDate = [creation[@"date"] intValue];
    if (creationDate > 0)
    {
        NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
        [formatter setDateStyle:NSDateFormatterLongStyle];
        [formatter setTimeStyle:NSDateFormatterNoStyle];
        NSString *dateText = [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:creationDate]];
        if (![creation[@"exact"] boolValue])
            dateText = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramProfile.CreatedNoLaterThan"), dateText];
        TGOnegramCopyValueCollectionItem *createdItem = [[TGOnegramCopyValueCollectionItem alloc] initWithLabel:TGLocalized(@"OnegramProfile.Created") username:dateText];
        createdItem.deselectAutomatically = true;
        [items addObject:createdItem];
    }
    ((TGOnegramCopyValueCollectionItem *)items.lastObject).lastInList = true;
    return items;
}
