#import "TGCollectionMenuController.h"

@class TGConversation;

@interface TGPeerAutoDeleteController : TGCollectionMenuController

- (instancetype)initWithConversation:(TGConversation *)conversation;

+ (NSString *)stringForPeriod:(int32_t)period;

@end
