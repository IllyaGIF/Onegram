#import "TGOnegramOwnMessages.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGStoriesSignals.h"

static const int32_t TGOnegramOwnMessagesPageSize = 100;
static const NSUInteger TGOnegramOwnMessagesChunkSize = 1000;

@implementation TGOnegramOwnMessages

+ (bool)canDeleteOwnMessagesInPeerId:(int64_t)peerId
{
    if (TGPeerIdIsSecretChat(peerId))
        return [TGDatabaseInstance() loadConversationWithId:peerId] != nil;
    if (TGPeerIdIsUser(peerId))
        return peerId != 0;
    if (TGPeerIdIsChannel(peerId))
    {
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        return conversation != nil && conversation.isChannelGroup && !conversation.kickedFromChat && !conversation.leftChat;
    }
    return TGPeerIdIsGroup(peerId);
}

+ (SSignal *)pageInPeer:(id)inputPeer offsetId:(int32_t)offsetId
{
    NSDictionary *parameters = @{
        @"peer": inputPeer,
        @"q": @"",
        @"from_id": [TGTLDynamicObject objectWithConstructor:@"inputPeerSelf" fields:nil],
        @"filter": [TGTLDynamicObject objectWithConstructor:@"inputMessagesFilterEmpty" fields:nil],
        @"min_date": @0,
        @"max_date": @0,
        @"offset_id": @(offsetId),
        @"add_offset": @0,
        @"limit": @(TGOnegramOwnMessagesPageSize),
        @"max_id": @0,
        @"min_id": @0,
        @"hash": @0LL
    };
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.search" parameters:parameters] map:^id(TGTLDynamicObject *result)
    {
        NSMutableArray *ids = [[NSMutableArray alloc] init];
        if ([result isKindOfClass:[TGTLDynamicObject class]])
        {
            for (TGTLDynamicObject *message in [result arrayField:@"messages"])
            {
                if (![message isKindOfClass:[TGTLDynamicObject class]] || [message isConstructor:@"messageEmpty"] || [message isConstructor:@"messageService"])
                    continue;
                int32_t messageId = [message int32Field:@"id"];
                if (messageId > 0)
                    [ids addObject:@(messageId)];
            }
        }
        return ids;
    }];
}

+ (SSignal *)localOwnMessageIdsInPeerId:(int64_t)peerId
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        __block bool cancelled = false;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
        {
            NSMutableArray *collected = [[NSMutableArray alloc] init];
            for (NSNumber *nMid in [TGDatabaseInstance() messageIdsInConversation:peerId])
            {
                if (cancelled)
                    return;
                TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:[nMid intValue] peerId:peerId];
                if (message != nil && message.outgoing && message.actionInfo == nil)
                    [collected addObject:nMid];
                if (collected.count >= TGOnegramOwnMessagesChunkSize)
                {
                    [subscriber putNext:[collected copy]];
                    [collected removeAllObjects];
                }
            }
            if (collected.count != 0)
                [subscriber putNext:collected];
            [subscriber putCompletion];
        });
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            cancelled = true;
        }];
    }];
}

+ (SSignal *)ownMessageIdsInPeerId:(int64_t)peerId
{
    if (![self canDeleteOwnMessagesInPeerId:peerId])
        return [SSignal fail:nil];
    if (TGPeerIdIsSecretChat(peerId))
        return [self localOwnMessageIdsInPeerId:peerId];
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
        NSMutableArray *collected = [[NSMutableArray alloc] init];
        __block void (^loadPage)(int32_t) = nil;
        void (^flush)(void) = ^
        {
            if (collected.count == 0)
                return;
            NSArray *chunk = [collected copy];
            [collected removeAllObjects];
            [subscriber putNext:chunk];
        };
        void (^finish)(void) = ^
        {
            loadPage = nil;
            flush();
            [subscriber putCompletion];
        };
        loadPage = ^(int32_t offsetId)
        {
            [disposable setDisposable:[[self pageInPeer:inputPeer offsetId:offsetId] startWithNext:^(NSArray *ids)
            {
                int32_t minId = INT32_MAX;
                for (NSNumber *nId in ids)
                {
                    if ([nId intValue] < minId)
                        minId = [nId intValue];
                }
                [collected addObjectsFromArray:ids];
                if (collected.count >= TGOnegramOwnMessagesChunkSize)
                    flush();
                if (ids.count == 0 || minId <= 1 || (offsetId != 0 && minId >= offsetId))
                    finish();
                else if (loadPage != nil)
                    loadPage(minId);
            } error:^(id error)
            {
                loadPage = nil;
                [subscriber putError:error];
            } completed:nil]];
        };
        loadPage(0);
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            loadPage = nil;
            [disposable dispose];
        }];
    }];
}

@end
