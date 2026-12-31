#import "TGMessageRangeLoader.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGDatabase.h"
#import "TGMessage+Telegraph.h"
#import "TGPeerSettingsSignals.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGUserDataRequestBuilder.h"
#import "TL/TLMetaScheme.h"

const NSUInteger TGServerMessageBatchSize = 100;

static const int64_t TGMessageRangeAttachedPositionShift = 1LL << 32;
static const int TGMessageRangeLocalPageSize = 200;

NSArray *TGServerMessageBatches(NSArray *items)
{
    NSMutableArray *batches = [[NSMutableArray alloc] init];
    for (NSUInteger offset = 0; offset < items.count; offset += TGServerMessageBatchSize)
        [batches addObject:[items subarrayWithRange:NSMakeRange(offset, MIN(TGServerMessageBatchSize, items.count - offset))]];
    return batches;
}

@implementation TGMessageRangeLoader

- (instancetype)initWithPeerId:(int64_t)peerId
{
    self = [super init];
    if (self != nil)
        _peerId = peerId;
    return self;
}

- (bool)isAttachedMessageId:(int32_t)messageId
{
    return _attachedPeerId != 0 && messageId >= _attachedMessageIdOffset;
}

- (bool)containsMessageId:(int32_t)messageId
{
    if (messageId <= 0)
        return false;
    return TGPeerIdIsSecretChat(_peerId) || messageId < TGMessageLocalMidBaseline;
}

- (int64_t)positionForMessageId:(int32_t)messageId
{
    if ([self isAttachedMessageId:messageId])
        return (int64_t)messageId - _attachedMessageIdOffset - TGMessageRangeAttachedPositionShift;
    return messageId;
}

- (SSignal *)messagesFromPosition:(int64_t)minPosition toPosition:(int64_t)maxPosition
{
    if (TGPeerIdIsSecretChat(_peerId))
        return [self localMessagesFromMessageId:(int32_t)minPosition toMessageId:(int32_t)maxPosition];
    
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    if (maxPosition > 0)
        [signals addObject:[self serverMessagesInPeerId:_peerId fromMessageId:(int32_t)MAX(1, minPosition) toMessageId:(int32_t)maxPosition]];
    if (minPosition < 0)
    {
        int32_t minMessageId = (int32_t)(minPosition + TGMessageRangeAttachedPositionShift);
        int32_t maxMessageId = maxPosition < 0 ? (int32_t)(maxPosition + TGMessageRangeAttachedPositionShift) : TGMessageLocalMidBaseline - 1;
        int32_t messageIdOffset = _attachedMessageIdOffset;
        [signals addObject:[[self serverMessagesInPeerId:_attachedPeerId fromMessageId:minMessageId toMessageId:maxMessageId] map:^id(NSArray *messages)
        {
            for (TGMessage *message in messages)
                message.mid += messageIdOffset;
            return messages;
        }]];
    }
    return [[SSignal combineSignals:signals] map:^id(NSArray *messageLists)
    {
        NSMutableArray *messages = [[NSMutableArray alloc] init];
        for (NSArray *list in messageLists)
            [messages addObjectsFromArray:list];
        return messages;
    }];
}

- (SSignal *)localMessagesFromMessageId:(int32_t)minMessageId toMessageId:(int32_t)maxMessageId
{
    int64_t peerId = _peerId;
    return [TGDatabaseInstance() modify:^id
    {
        TGMessage *newestMessage = [TGDatabaseInstance() loadMessageWithMid:maxMessageId peerId:peerId];
        __block int maxDate = newestMessage == nil ? INT32_MAX : (int)newestMessage.date;
        __block bool reachedEnd = false;
        NSMutableDictionary *messagesById = [[NSMutableDictionary alloc] init];
        while (!reachedEnd)
        {
            NSUInteger previousCount = messagesById.count;
            [TGDatabaseInstance() loadMessagesFromConversation:peerId maxMid:INT32_MAX maxDate:maxDate maxLocalMid:INT32_MAX atMessageId:0 limit:TGMessageRangeLocalPageSize extraUnread:false completion:^(NSArray *messages, __unused bool historyExistsBelow)
            {
                for (TGMessage *message in messages)
                {
                    messagesById[@(message.mid)] = message;
                    maxDate = MIN(maxDate, (int)message.date);
                    if (message.mid == minMessageId)
                        reachedEnd = true;
                }
            }];
            if (messagesById.count == previousCount)
                reachedEnd = true;
        }
        NSMutableArray *result = [[NSMutableArray alloc] init];
        for (TGMessage *message in messagesById.allValues)
        {
            if (message.mid >= minMessageId && message.mid <= maxMessageId)
                [result addObject:message];
        }
        return result;
    }];
}

- (SSignal *)serverMessagesInPeerId:(int64_t)peerId fromMessageId:(int32_t)minMessageId toMessageId:(int32_t)maxMessageId
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    
    NSString *method = @"messages.getHistory";
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:@{
        @"peer": inputPeer,
        @"offset_date": @0,
        @"add_offset": @0,
        @"limit": @(TGServerMessageBatchSize),
        @"max_id": @0,
        @"min_id": @(minMessageId - 1),
        @"hash": @0
    }];
    if (peerId == _peerId && _threadPeerId != 0)
    {
        id threadPeer = [TGStoriesSignals inputPeerForPeerId:_threadPeerId];
        if (threadPeer == nil)
            return [SSignal fail:nil];
        method = @"messages.getSavedHistory";
        parameters[@"parent_peer"] = inputPeer;
        parameters[@"peer"] = threadPeer;
    }
    else if (peerId == _peerId && _topicId != 0)
    {
        method = @"messages.getReplies";
        parameters[@"msg_id"] = @(_topicId);
    }
    return [TGMessageRangeLoader messagesWithMethod:method parameters:parameters fromMessageId:minMessageId beforeMessageId:maxMessageId + 1 loadedMessages:@[]];
}

+ (SSignal *)messagesWithMethod:(NSString *)method parameters:(NSDictionary *)parameters fromMessageId:(int32_t)minMessageId beforeMessageId:(int32_t)offsetMessageId loadedMessages:(NSArray *)loadedMessages
{
    NSMutableDictionary *pageParameters = [parameters mutableCopy];
    pageParameters[@"offset_id"] = @(offsetMessageId);
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:pageParameters dynamicTypes:[NSSet set]] mapToSignal:^SSignal *(TLmessages_Messages *result)
    {
        if (![result isKindOfClass:[TLmessages_Messages class]])
            return [SSignal fail:nil];
        
        [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
        [TGPeerSettingsSignals applyChats:result.chats];
        
        int32_t oldestMessageId = offsetMessageId;
        NSMutableArray *messages = [loadedMessages mutableCopy];
        for (TLMessage *messageDesc in result.messages)
        {
            int32_t messageId = messageDesc.n_id;
            if (messageId <= 0 || messageId >= offsetMessageId)
                continue;
            oldestMessageId = MIN(oldestMessageId, messageId);
            TGMessage *message = [[TGMessage alloc] initWithTelegraphMessageDesc:messageDesc];
            if (message.mid >= minMessageId)
                [messages addObject:message];
        }
        if (oldestMessageId == offsetMessageId || oldestMessageId <= minMessageId)
            return [SSignal single:messages];
        return [self messagesWithMethod:method parameters:parameters fromMessageId:minMessageId beforeMessageId:oldestMessageId loadedMessages:messages];
    }];
}

@end
