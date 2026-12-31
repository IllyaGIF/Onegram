#import "TGUnreadReactionsTracker.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGDatabase.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"

NSString *const TGMessageReactionsDidUpdateNotification = @"TGMessageReactionsDidUpdateNotification";

static const int32_t TGUnreadReactionsPageSize = 100;
static const NSTimeInterval TGUnreadReactionsRefreshDelay = 1.0;

@interface TGUnreadReactionsTracker ()
{
    int64_t _peerId;
    int32_t _topicId;
    NSMutableArray *_messageIds;
    SMetaDisposable *_refreshDisposable;
    SDisposableSet *_readDisposables;
    id _updateObserver;
    bool _refreshScheduled;
}

@end

@implementation TGUnreadReactionsTracker

- (instancetype)initWithPeerId:(int64_t)peerId topicId:(int32_t)topicId
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _topicId = topicId;
        _messageIds = [[NSMutableArray alloc] init];
        _refreshDisposable = [[SMetaDisposable alloc] init];
        _readDisposables = [[SDisposableSet alloc] init];
        
        __weak TGUnreadReactionsTracker *weakSelf = self;
        _updateObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGMessageReactionsDidUpdateNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *notification)
        {
            __strong TGUnreadReactionsTracker *strongSelf = weakSelf;
            if (strongSelf != nil && [notification.userInfo[@"peerIds"] containsObject:@(strongSelf->_peerId)])
                [strongSelf scheduleRefresh];
        }];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:_updateObserver];
    [_refreshDisposable dispose];
    [_readDisposables dispose];
}

- (int32_t)earliestMessageId
{
    return _messageIds.count == 0 ? 0 : [_messageIds[0] intValue];
}

- (void)setUnreadCount:(int32_t)unreadCount
{
    if (_unreadCount == unreadCount)
        return;
    _unreadCount = unreadCount;
    if (_unreadCountChanged != nil)
        _unreadCountChanged(unreadCount);
}

- (NSMutableDictionary *)peerParameters
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:_peerId];
    if (inputPeer == nil)
        return nil;
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    parameters[@"peer"] = inputPeer;
    if (_topicId != 0)
        parameters[@"top_msg_id"] = @(_topicId);
    return parameters;
}

- (void)scheduleRefresh
{
    if (_refreshScheduled)
        return;
    _refreshScheduled = true;
    __weak TGUnreadReactionsTracker *weakSelf = self;
    TGDispatchAfter(TGUnreadReactionsRefreshDelay, dispatch_get_main_queue(), ^
    {
        __strong TGUnreadReactionsTracker *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_refreshScheduled = false;
        [strongSelf refresh];
    });
}

- (void)refresh
{
    NSMutableDictionary *parameters = [self peerParameters];
    if (parameters == nil)
        return;
    [parameters addEntriesFromDictionary:@{@"offset_id": @1, @"add_offset": @(-TGUnreadReactionsPageSize), @"limit": @(TGUnreadReactionsPageSize), @"max_id": @0, @"min_id": @0}];
    __weak TGUnreadReactionsTracker *weakSelf = self;
    [_refreshDisposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"messages.getUnreadReactions" parameters:parameters] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGUnreadReactionsTracker *strongSelf = weakSelf;
        if (strongSelf == nil || ![result isKindOfClass:[TGTLDynamicObject class]])
            return;
        NSMutableArray *messageIds = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *message in [result arrayField:@"messages"])
        {
            if ([message isKindOfClass:[TGTLDynamicObject class]] && [message int32Field:@"id"] > 0)
                [messageIds addObject:@([message int32Field:@"id"])];
        }
        [messageIds sortUsingSelector:@selector(compare:)];
        strongSelf->_messageIds = messageIds;
        [strongSelf setUnreadCount:messageIds.count == 0 ? 0 : MAX([result int32Field:@"count"], (int32_t)messageIds.count)];
        if (strongSelf->_messageIdsLoaded != nil)
            strongSelf->_messageIdsLoaded();
    } error:nil completed:nil]];
}

- (void)markVisibleMessageIds:(NSArray *)messageIds
{
    if (_messageIds.count == 0)
        return;
    NSMutableArray *seenMessageIds = [[NSMutableArray alloc] init];
    for (NSNumber *messageId in messageIds)
    {
        if ([_messageIds containsObject:messageId])
            [seenMessageIds addObject:messageId];
    }
    if (seenMessageIds.count == 0)
        return;
    
    [_messageIds removeObjectsInArray:seenMessageIds];
    [self setUnreadCount:MAX(0, _unreadCount - (int32_t)seenMessageIds.count)];
    
    bool needsNextPage = _messageIds.count == 0 && _unreadCount > 0;
    __weak TGUnreadReactionsTracker *weakSelf = self;
    [_readDisposables add:[[[self readContentsOfMessageIds:seenMessageIds] deliverOn:[SQueue mainQueue]] startWithNext:nil error:nil completed:^
    {
        __strong TGUnreadReactionsTracker *strongSelf = weakSelf;
        if (needsNextPage)
            [strongSelf refresh];
    }]];
}

- (SSignal *)readContentsOfMessageIds:(NSArray *)messageIds
{
    if (!TGPeerIdIsChannel(_peerId))
        return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.readMessageContents" parameters:@{@"id": messageIds}] onNext:^(TGTLDynamicObject *result)
        {
            [TGUnreadReactionsTracker applyAffectedHistory:result];
        }];
    
    int64_t accessHash = [TGDatabaseInstance() loadConversationWithId:_peerId].accessHash;
    TGTLDynamicObject *inputChannel = [TGTLDynamicObject objectWithConstructor:@"inputChannel" fields:@{@"channel_id": @(TGChannelIdFromPeerId(_peerId)), @"access_hash": @(accessHash)}];
    return [TGTLDynamicRpc requestSignalWithMethod:@"channels.readMessageContents" parameters:@{@"channel": inputChannel, @"id": messageIds}];
}

+ (void)applyAffectedHistory:(TGTLDynamicObject *)result
{
    if ([result isKindOfClass:[TGTLDynamicObject class]])
        [[TGTelegramNetworking instance] updatePts:[result int32Field:@"pts"] ptsCount:[result int32Field:@"pts_count"] seq:0];
}

- (SSignal *)readAll
{
    [_messageIds removeAllObjects];
    [self setUnreadCount:0];
    NSDictionary *parameters = [self peerParameters];
    return parameters == nil ? [SSignal fail:nil] : [TGUnreadReactionsTracker readReactionsWithParameters:parameters isChannel:TGPeerIdIsChannel(_peerId)];
}

+ (SSignal *)readReactionsWithParameters:(NSDictionary *)parameters isChannel:(bool)isChannel
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.readReactions" parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal complete];
        if (!isChannel)
            [self applyAffectedHistory:result];
        return [result int32Field:@"offset"] > 0 ? [self readReactionsWithParameters:parameters isChannel:isChannel] : [SSignal complete];
    }];
}

@end
