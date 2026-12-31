#import "TGPeerReadState.h"

@implementation TGPeerReadState

- (instancetype)initWithMaxReadMessageId:(int32_t)maxReadMessageId maxOutgoingReadMessageId:(int32_t)maxOutgoingReadMessageId maxKnownMessageId:(int32_t)maxKnownMessageId unreadCount:(int32_t)unreadCount unreadMark:(bool)unreadMark {
    self = [super init];
    if (self != nil) {
        _maxReadMessageId = maxReadMessageId;
        _maxOutgoingReadMessageId = maxOutgoingReadMessageId;
        _maxKnownMessageId = maxKnownMessageId;
        _unreadCount = unreadCount;
        _unreadMark = unreadMark;
    }
    return self;
}

@end

const int32_t TGIncomingReadStateUnknownCount = -1;

@implementation TGIncomingReadState

- (instancetype)initWithMaxReadMessageId:(int32_t)maxReadMessageId unreadCount:(int32_t)unreadCount {
    self = [super init];
    if (self != nil) {
        _maxReadMessageId = maxReadMessageId;
        _unreadCount = unreadCount;
    }
    return self;
}

- (TGIncomingReadState *)stateByMergingState:(TGIncomingReadState *)state {
    if (state == nil || state.maxReadMessageId < _maxReadMessageId) {
        return self;
    }
    if (state.maxReadMessageId > _maxReadMessageId) {
        return state;
    }
    return [[TGIncomingReadState alloc] initWithMaxReadMessageId:_maxReadMessageId unreadCount:[state unreadCountLimitedToServerCount:_unreadCount]];
}

- (int32_t)unreadCountLimitedToServerCount:(int32_t)localUnreadCount {
    if (_unreadCount == TGIncomingReadStateUnknownCount) {
        return localUnreadCount;
    }
    if (localUnreadCount == TGIncomingReadStateUnknownCount) {
        return _unreadCount;
    }
    return MIN(localUnreadCount, _unreadCount);
}

@end
