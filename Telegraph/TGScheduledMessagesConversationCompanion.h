#import "TGGenericModernConversationCompanion.h"

@interface TGScheduledMessagesConversationCompanion : TGGenericModernConversationCompanion

+ (void)presentForPeerId:(int64_t)peerId;

- (instancetype)initWithPeerId:(int64_t)peerId;

- (void)presentActionsForMessageId:(int32_t)messageId;

@end
