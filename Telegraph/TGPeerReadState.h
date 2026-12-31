#import <Foundation/Foundation.h>

@interface TGPeerReadState : NSObject

@property (nonatomic, readonly) int32_t maxReadMessageId;
@property (nonatomic, readonly) int32_t maxOutgoingReadMessageId;
@property (nonatomic, readonly) int32_t maxKnownMessageId;
@property (nonatomic, readonly) int32_t unreadCount;
@property (nonatomic, readonly) bool unreadMark;

- (instancetype)initWithMaxReadMessageId:(int32_t)maxReadMessageId maxOutgoingReadMessageId:(int32_t)maxOutgoingReadMessageId maxKnownMessageId:(int32_t)maxKnownMessageId unreadCount:(int32_t)unreadCount unreadMark:(bool)unreadMark;

@end

FOUNDATION_EXPORT const int32_t TGIncomingReadStateUnknownCount;

@interface TGIncomingReadState : NSObject

@property (nonatomic, readonly) int32_t maxReadMessageId;
@property (nonatomic, readonly) int32_t unreadCount;

- (instancetype)initWithMaxReadMessageId:(int32_t)maxReadMessageId unreadCount:(int32_t)unreadCount;
- (TGIncomingReadState *)stateByMergingState:(TGIncomingReadState *)state;
- (int32_t)unreadCountLimitedToServerCount:(int32_t)localUnreadCount;

@end
