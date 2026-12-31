#import <Foundation/Foundation.h>

@class SSignal;

extern NSString *const TGMessageReactionsDidUpdateNotification;

@interface TGUnreadReactionsTracker : NSObject

@property (nonatomic, readonly) int32_t unreadCount;
@property (nonatomic, readonly) int32_t earliestMessageId;
@property (nonatomic, copy) void (^unreadCountChanged)(int32_t unreadCount);
@property (nonatomic, copy) void (^messageIdsLoaded)(void);

- (instancetype)initWithPeerId:(int64_t)peerId topicId:(int32_t)topicId;

- (void)refresh;
- (void)markVisibleMessageIds:(NSArray *)messageIds;
- (SSignal *)readAll;

@end
