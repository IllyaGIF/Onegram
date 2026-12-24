#import "TGCollectionMenuController.h"

@class TGConversation;

@interface TGMessageStatsController : TGCollectionMenuController

- (instancetype)initWithConversation:(TGConversation *)conversation messageId:(int32_t)messageId datacenterId:(int32_t)datacenterId;

@end
