#import "TGCollectionMenuController.h"

@class TGConversation;

@interface TGPeerBoostsController : TGCollectionMenuController

- (instancetype)initWithConversation:(TGConversation *)conversation;

@end
