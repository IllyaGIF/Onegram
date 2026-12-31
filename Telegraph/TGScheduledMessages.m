#import "TGScheduledMessages.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGTelegramNetworking.h"
#import "TGTLDynamic.h"
#import "TGConversation+Telegraph.h"
#import "TGMessage+Telegraph.h"
#import "TGModernSendCommonMessageActor.h"
#import "TGUserDataRequestBuilder.h"
#import "TGPeerSettingsSignals.h"
#import "TL/TLMetaScheme.h"

NSString *const TGScheduledMessagesDidChangeNotification = @"TGScheduledMessagesDidChangeNotification";

static const NSTimeInterval TGScheduledMessagesRefreshInterval = 300.0;
static const int64_t TGScheduledMessagesServiceUserId = 777000;

static NSMutableDictionary *TGScheduledMessagesByPeer = nil;
static NSMutableSet *TGScheduledMessagesLoadingPeers = nil;
static NSMutableSet *TGScheduledMessagesRefreshingPeers = nil;
static NSMutableDictionary *TGScheduledMessagesRefreshTimes = nil;
static NSInteger TGScheduledMessagesGeneration = 0;

static dispatch_queue_t TGScheduledMessagesQueue(void)
{
    static dispatch_queue_t queue = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("org.onegram.scheduledmessages", NULL);
    });
    return queue;
}

static NSArray *TGScheduledMessagesSorted(NSArray *messages)
{
    return [messages sortedArrayUsingComparator:^NSComparisonResult(TGMessage *message1, TGMessage *message2)
    {
        if ((int32_t)message1.date != (int32_t)message2.date)
            return (int32_t)message1.date < (int32_t)message2.date ? NSOrderedAscending : NSOrderedDescending;
        if (message1.mid != message2.mid)
            return message1.mid < message2.mid ? NSOrderedAscending : NSOrderedDescending;
        return NSOrderedSame;
    }];
}

@implementation TGScheduledMessages

+ (void)initialize
{
    if (self == [TGScheduledMessages class])
    {
        TGScheduledMessagesByPeer = [[NSMutableDictionary alloc] init];
        TGScheduledMessagesLoadingPeers = [[NSMutableSet alloc] init];
        TGScheduledMessagesRefreshingPeers = [[NSMutableSet alloc] init];
        TGScheduledMessagesRefreshTimes = [[NSMutableDictionary alloc] init];
    }
}

+ (bool)supportsPeerId:(int64_t)peerId
{
    if (peerId == 0 || TGPeerIdIsSecretChat(peerId))
        return false;
    return TGPeerIdIsUser(peerId) || TGPeerIdIsGroup(peerId) || TGPeerIdIsChannel(peerId);
}

+ (bool)peerIsReminderTarget:(int64_t)peerId
{
    return peerId != 0 && peerId == TGTelegraphInstance.clientUserId;
}

+ (bool)peerSupportsSendingWhenOnline:(int64_t)peerId
{
    if (!TGPeerIdIsUser(peerId) || TGPeerIdIsSecretChat(peerId) || peerId == TGTelegraphInstance.clientUserId || peerId == TGScheduledMessagesServiceUserId)
        return false;
    TGUser *user = [TGDatabaseInstance() loadUser:peerId];
    if (user == nil || user.kind != TGUserKindGeneric || user.isDeleted)
        return false;
    return !user.presence.online && user.presence.lastSeen > 0;
}

+ (NSString *)pathForPeerId:(int64_t)peerId
{
    return [[[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"scheduledmessages"] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"%lld", peerId]];
}

+ (NSArray *)readMessagesAtPath:(NSString *)path
{
    NSData *data = [[NSData alloc] initWithContentsOfFile:path];
    if (data.length == 0)
        return @[];
    NSMutableArray *messages = [[NSMutableArray alloc] init];
    @try
    {
        PSKeyValueDecoder *decoder = [[PSKeyValueDecoder alloc] initWithData:data];
        for (id message in [decoder decodeArrayForCKey:"m"])
        {
            if ([message isKindOfClass:[TGMessage class]] && ((TGMessage *)message).mid != 0)
                [messages addObject:message];
        }
    }
    @catch (NSException *exception)
    {
        TGLog(@"SCHEDULED store read failed: %@", exception);
        [messages removeAllObjects];
    }
    return TGScheduledMessagesSorted(messages);
}

+ (void)writeMessages:(NSArray *)messages toPath:(NSString *)path
{
    if (messages.count == 0)
    {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        return;
    }
    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:true attributes:nil error:nil];
    PSKeyValueEncoder *encoder = [[PSKeyValueEncoder alloc] init];
    [encoder encodeArray:messages forCKey:"m"];
    [[encoder data] writeToFile:path atomically:true];
}

+ (void)notifyChangedPeerId:(int64_t)peerId
{
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGScheduledMessagesDidChangeNotification object:nil userInfo:@{@"peerId": @(peerId)}];
    });
}

+ (NSArray *)messagesForPeerId:(int64_t)peerId
{
    if (![self supportsPeerId:peerId])
        return @[];
    
    NSNumber *key = @(peerId);
    NSInteger generation = 0;
    @synchronized (self)
    {
        NSArray *messages = TGScheduledMessagesByPeer[key];
        if (messages != nil)
            return messages;
        if ([TGScheduledMessagesLoadingPeers containsObject:key])
            return @[];
        [TGScheduledMessagesLoadingPeers addObject:key];
        generation = TGScheduledMessagesGeneration;
    }
    
    NSString *path = [self pathForPeerId:peerId];
    dispatch_async(TGScheduledMessagesQueue(), ^
    {
        NSArray *messages = [self readMessagesAtPath:path];
        @synchronized (self)
        {
            if (generation != TGScheduledMessagesGeneration)
                return;
            [TGScheduledMessagesLoadingPeers removeObject:key];
            if (TGScheduledMessagesByPeer[key] != nil)
                return;
            TGScheduledMessagesByPeer[key] = messages;
        }
        [self notifyChangedPeerId:peerId];
    });
    return @[];
}

+ (NSUInteger)countForPeerId:(int64_t)peerId
{
    return [self messagesForPeerId:peerId].count;
}

+ (void)updatePeerId:(int64_t)peerId withBlock:(NSArray *(^)(NSArray *messages))block
{
    if (![self supportsPeerId:peerId])
        return;
    
    NSNumber *key = @(peerId);
    NSInteger generation = 0;
    @synchronized (self)
    {
        generation = TGScheduledMessagesGeneration;
    }
    NSString *path = [self pathForPeerId:peerId];
    dispatch_async(TGScheduledMessagesQueue(), ^
    {
        NSArray *current = nil;
        @synchronized (self)
        {
            if (generation != TGScheduledMessagesGeneration)
                return;
            current = TGScheduledMessagesByPeer[key];
        }
        if (current == nil)
            current = [self readMessagesAtPath:path];
        
        NSArray *updated = TGScheduledMessagesSorted(block(current));
        @synchronized (self)
        {
            if (generation != TGScheduledMessagesGeneration)
                return;
            TGScheduledMessagesByPeer[key] = updated;
        }
        [self writeMessages:updated toPath:path];
        [self notifyChangedPeerId:peerId];
    });
}

+ (TGMessage *)messageWithDesc:(TLMessage *)messageDesc
{
    TGMessage *message = [[TGMessage alloc] initWithTelegraphMessageDesc:messageDesc];
    if (message == nil || message.mid == 0 || message.cid == 0)
        return nil;
    message.deliveryState = TGMessageDeliveryStateDelivered;
    return message;
}

+ (void)applyNewScheduledMessage:(TLMessage *)messageDesc
{
    TGMessage *message = [self messageWithDesc:messageDesc];
    if (message == nil)
        return;
    
    int32_t messageId = message.mid;
    [self updatePeerId:message.cid withBlock:^NSArray *(NSArray *messages)
    {
        NSMutableArray *updated = [[NSMutableArray alloc] init];
        for (TGMessage *current in messages)
        {
            if (current.mid != messageId)
                [updated addObject:current];
        }
        [updated addObject:message];
        return updated;
    }];
}

+ (void)removeMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId
{
    if (messageIds.count == 0)
        return;
    NSSet *removedIds = [[NSSet alloc] initWithArray:messageIds];
    [self updatePeerId:peerId withBlock:^NSArray *(NSArray *messages)
    {
        NSMutableArray *updated = [[NSMutableArray alloc] init];
        for (TGMessage *current in messages)
        {
            if (![removedIds containsObject:@(current.mid)])
                [updated addObject:current];
        }
        return updated;
    }];
}

+ (void)applyDeletedMessageIds:(NSArray *)messageIds peer:(TLPeer *)peer
{
    [self removeMessageIds:messageIds peerId:TGPeerIdFromTelegraphPeer(peer)];
}

+ (void)finishRefreshForPeerId:(int64_t)peerId generation:(NSInteger)generation succeeded:(bool)succeeded
{
    @synchronized (self)
    {
        if (generation != TGScheduledMessagesGeneration)
            return;
        [TGScheduledMessagesRefreshingPeers removeObject:@(peerId)];
        if (succeeded)
            TGScheduledMessagesRefreshTimes[@(peerId)] = @(CFAbsoluteTimeGetCurrent());
    }
}

+ (void)refreshPeerId:(int64_t)peerId force:(bool)force
{
    if (![self supportsPeerId:peerId])
        return;
    
    NSNumber *key = @(peerId);
    NSInteger generation = 0;
    @synchronized (self)
    {
        if ([TGScheduledMessagesRefreshingPeers containsObject:key])
            return;
        NSNumber *refreshTime = TGScheduledMessagesRefreshTimes[key];
        if (!force && refreshTime != nil && CFAbsoluteTimeGetCurrent() - [refreshTime doubleValue] < TGScheduledMessagesRefreshInterval)
            return;
        [TGScheduledMessagesRefreshingPeers addObject:key];
        generation = TGScheduledMessagesGeneration;
    }
    
    dispatch_async(TGScheduledMessagesQueue(), ^
    {
        TLInputPeer *inputPeer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:0];
        [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getScheduledHistory" parameters:@{@"peer": inputPeer, @"hash": @0} dynamicTypes:[NSSet set]] startWithNext:^(id result)
        {
            if (![result isKindOfClass:[TLmessages_Messages class]])
            {
                [self finishRefreshForPeerId:peerId generation:generation succeeded:false];
                return;
            }
            
            TLmessages_Messages *history = result;
            [TGUserDataRequestBuilder executeUserDataUpdate:history.users];
            [TGPeerSettingsSignals applyChats:history.chats];
            
            NSMutableArray *messages = [[NSMutableArray alloc] init];
            for (TLMessage *messageDesc in history.messages)
            {
                TGMessage *message = [self messageWithDesc:messageDesc];
                if (message != nil && message.cid == peerId)
                    [messages addObject:message];
            }
            
            bool current = false;
            @synchronized (self)
            {
                current = generation == TGScheduledMessagesGeneration;
            }
            if (current)
            {
                [self updatePeerId:peerId withBlock:^NSArray *(__unused NSArray *storedMessages)
                {
                    return messages;
                }];
            }
            [self finishRefreshForPeerId:peerId generation:generation succeeded:true];
        } error:^(__unused id error)
        {
            [self finishRefreshForPeerId:peerId generation:generation succeeded:false];
        } completed:nil];
    });
}

+ (SSignal *)requestWithMethod:(NSString *)method peerId:(int64_t)peerId fields:(NSDictionary *)fields
{
    if (![self supportsPeerId:peerId])
        return [SSignal fail:nil];
    
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:fields];
    parameters[@"peer"] = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:0];
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters dynamicTypes:[NSSet set]] mapToSignal:^SSignal *(id updates)
    {
        if (![updates isKindOfClass:[TLUpdates class]])
            return [SSignal fail:nil];
        [[TGTelegramNetworking instance] addUpdates:updates];
        return [SSignal single:@true];
    }];
}

+ (SSignal *)sendNowMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId
{
    if (messageIds.count == 0)
        return [SSignal fail:nil];
    return [[self requestWithMethod:@"messages.sendScheduledMessages" peerId:peerId fields:@{@"id": messageIds}] onNext:^(__unused id next)
    {
        [self removeMessageIds:messageIds peerId:peerId];
    }];
}

+ (SSignal *)deleteMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId
{
    if (messageIds.count == 0)
        return [SSignal fail:nil];
    return [[self requestWithMethod:@"messages.deleteScheduledMessages" peerId:peerId fields:@{@"id": messageIds}] onNext:^(__unused id next)
    {
        [self removeMessageIds:messageIds peerId:peerId];
    }];
}

+ (SSignal *)rescheduleMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId date:(int32_t)date
{
    if (messageIds.count == 0 || date == 0)
        return [SSignal fail:nil];
    
    SSignal *signal = nil;
    for (NSNumber *messageId in messageIds)
    {
        SSignal *request = [self requestWithMethod:@"messages.editMessage" peerId:peerId fields:@{@"id": messageId, @"schedule_date": @(date)}];
        signal = signal == nil ? request : [signal then:request];
    }
    return [[signal takeLast] onNext:^(__unused id next)
    {
        [self refreshPeerId:peerId force:true];
    }];
}

+ (SSignal *)editMessage:(TGMessage *)message peerId:(int64_t)peerId text:(NSString *)text entities:(NSArray *)entities
{
    if (message == nil || message.mid == 0)
        return [SSignal fail:nil];
    
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
    fields[@"id"] = @(message.mid);
    fields[@"message"] = text ?: @"";
    fields[@"schedule_date"] = @((int32_t)message.date);
    NSArray *convertedEntities = [TGModernSendCommonMessageActor convertEntities:entities];
    if (convertedEntities.count != 0)
        fields[@"entities"] = convertedEntities;
    if (message.captionAboveMedia)
        fields[@"invert_media"] = @true;
    return [[self requestWithMethod:@"messages.editMessage" peerId:peerId fields:fields] onNext:^(__unused id next)
    {
        [self refreshPeerId:peerId force:true];
    }];
}

+ (SSignal *)remindAboutMessageIds:(NSArray *)messageIds fromPeerId:(int64_t)peerId date:(int32_t)date
{
    if (messageIds.count == 0 || date == 0 || ![self supportsPeerId:peerId])
        return [SSignal fail:nil];
    
    int64_t reminderPeerId = TGTelegraphInstance.clientUserId;
    NSArray *sortedMessageIds = [messageIds sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *randomIds = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < sortedMessageIds.count; index++)
        [randomIds addObject:@((int64_t)(((uint64_t)arc4random() << 32) | arc4random()))];
    NSDictionary *parameters = @{
        @"from_peer": [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:0],
        @"to_peer": [TGTelegraphInstance createInputPeerForConversation:reminderPeerId accessHash:0],
        @"id": sortedMessageIds,
        @"random_id": randomIds,
        @"schedule_date": @(date)
    };
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.forwardMessages" parameters:parameters dynamicTypes:[NSSet set]] mapToSignal:^SSignal *(id updates)
    {
        if (![updates isKindOfClass:[TLUpdates class]])
            return [SSignal fail:nil];
        [[TGTelegramNetworking instance] addUpdates:updates];
        [self refreshPeerId:reminderPeerId force:true];
        return [SSignal single:@true];
    }];
}

+ (void)presentReminderRequestForMessageIds:(NSArray *)messageIds fromPeerId:(int64_t)peerId date:(int32_t)date
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    [[[self remindAboutMessageIds:messageIds fromPeerId:peerId date:date] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        [progressWindow dismissWithSuccess];
    }];
}

+ (void)reloadForAccountSwitch
{
    NSArray *peerIds = nil;
    @synchronized (self)
    {
        TGScheduledMessagesGeneration++;
        peerIds = [TGScheduledMessagesByPeer allKeys];
        [TGScheduledMessagesByPeer removeAllObjects];
        [TGScheduledMessagesLoadingPeers removeAllObjects];
        [TGScheduledMessagesRefreshingPeers removeAllObjects];
        [TGScheduledMessagesRefreshTimes removeAllObjects];
    }
    for (NSNumber *peerId in peerIds)
        [self notifyChangedPeerId:[peerId longLongValue]];
}

@end
