#import <Foundation/Foundation.h>

@class TGMessage;

@interface TGPinnedMessagesManager : NSObject

@property (nonatomic, copy) void (^visibilityChanged)(void);
@property (nonatomic, copy) void (^allMessagesUnpinned)(void);

- (instancetype)initWithPeerId:(int64_t)peerId topicId:(int32_t)topicId threadPeerId:(int64_t)threadPeerId;

- (bool)hidesPanelWithMessage:(TGMessage *)message;
- (void)hidePanelWithMessage:(TGMessage *)message;
- (void)undoHidingPanel;

- (void)scheduleUnpinningAll;
- (void)undoUnpinningAll;

@end
