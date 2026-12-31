#import "TGPinnedMessagesManager.h"

#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGDatabase.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"
#import "TGUndoBarView.h"

@interface TGPinnedMessagesManager ()
{
    int64_t _peerId;
    int32_t _topicId;
    int64_t _threadPeerId;
    
    bool _hiddenMessageIdLoaded;
    int32_t _hiddenMessageId;
    int32_t _previousHiddenMessageId;
    
    bool _unpinningAll;
    int32_t _unpinningGeneration;
    bool _unpinningScheduled;
}

@end

@implementation TGPinnedMessagesManager

- (instancetype)initWithPeerId:(int64_t)peerId topicId:(int32_t)topicId threadPeerId:(int64_t)threadPeerId
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _topicId = topicId;
        _threadPeerId = threadPeerId;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(commitScheduledUnpinning) name:UIApplicationWillResignActiveNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSString *)hiddenMessageIdKey
{
    return [[NSString alloc] initWithFormat:@"hiddenPinnedMessage_%lld_%d_%lld", _peerId, _topicId, _threadPeerId];
}

- (int32_t)hiddenMessageId
{
    if (!_hiddenMessageIdLoaded)
    {
        _hiddenMessageIdLoaded = true;
        NSData *data = [TGDatabaseInstance() customProperty:[self hiddenMessageIdKey]];
        if (data.length == sizeof(_hiddenMessageId))
            [data getBytes:&_hiddenMessageId length:sizeof(_hiddenMessageId)];
    }
    return _hiddenMessageId;
}

- (void)setHiddenMessageId:(int32_t)hiddenMessageId
{
    _hiddenMessageIdLoaded = true;
    _hiddenMessageId = hiddenMessageId;
    [TGDatabaseInstance() setCustomProperty:[self hiddenMessageIdKey] value:[NSData dataWithBytes:&hiddenMessageId length:sizeof(hiddenMessageId)]];
}

- (bool)hidesPanelWithMessage:(TGMessage *)message
{
    return _unpinningAll || (message.mid != 0 && message.mid <= [self hiddenMessageId]);
}

- (void)notifyVisibilityChanged
{
    if (_visibilityChanged != nil)
        _visibilityChanged();
}

- (void)hidePanelWithMessage:(TGMessage *)message
{
    if (message.mid == 0)
        return;
    _previousHiddenMessageId = [self hiddenMessageId];
    [self setHiddenMessageId:message.mid];
    [self notifyVisibilityChanged];
}

- (void)undoHidingPanel
{
    [self setHiddenMessageId:_previousHiddenMessageId];
    [self notifyVisibilityChanged];
}

- (void)scheduleUnpinningAll
{
    if (_unpinningAll)
        return;
    _unpinningAll = true;
    _unpinningScheduled = true;
    _unpinningGeneration++;
    int32_t generation = _unpinningGeneration;
    [self notifyVisibilityChanged];
    TGDispatchAfter(TGUndoBarDuration, dispatch_get_main_queue(), ^
    {
        if (generation == _unpinningGeneration)
            [self commitScheduledUnpinning];
    });
}

- (void)undoUnpinningAll
{
    if (!_unpinningScheduled)
        return;
    _unpinningScheduled = false;
    _unpinningAll = false;
    [self notifyVisibilityChanged];
}

- (void)commitScheduledUnpinning
{
    if (!_unpinningScheduled)
        return;
    _unpinningScheduled = false;
    [[[self unpinAllSignal] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        _unpinningAll = false;
        [self notifyVisibilityChanged];
    } completed:^
    {
        _unpinningAll = false;
        if (_allMessagesUnpinned != nil)
            _allMessagesUnpinned();
    }];
}

- (SSignal *)unpinAllSignal
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:_peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    parameters[@"peer"] = inputPeer;
    if (_topicId != 0)
        parameters[@"top_msg_id"] = @(_topicId);
    id threadPeer = _threadPeerId != 0 ? [TGStoriesSignals inputPeerForPeerId:_threadPeerId] : nil;
    if (threadPeer != nil)
        parameters[@"saved_peer_id"] = threadPeer;
    return [self unpinAllSignalWithParameters:parameters];
}

- (SSignal *)unpinAllSignalWithParameters:(NSDictionary *)parameters
{
    int64_t peerId = _peerId;
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.unpinAllMessages" parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal complete];
        int32_t pts = [result int32Field:@"pts"];
        if (TGPeerIdIsChannel(peerId))
        {
            [TGDatabaseInstance() dispatchOnDatabaseThread:^
            {
                [TGDatabaseInstance() addMessagesToChannelAndDispatch:peerId messages:nil deletedMessages:nil holes:nil pts:pts skipFeedUpdate:true];
            } synchronous:false];
            [TGDatabaseInstance() updateChannelPinnedMessageId:peerId pinnedMessageId:0 hidden:nil];
        }
        else
            [[TGTelegramNetworking instance] updatePts:pts ptsCount:[result int32Field:@"pts_count"] seq:0];
        return [result int32Field:@"offset"] > 0 ? [self unpinAllSignalWithParameters:parameters] : [SSignal complete];
    }];
}

@end
