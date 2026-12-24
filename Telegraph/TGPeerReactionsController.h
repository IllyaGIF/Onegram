#import "TGCollectionMenuController.h"

@class TGConversation;

@interface TGPeerReactionsController : TGCollectionMenuController

- (instancetype)initWithConversation:(TGConversation *)conversation;

@end
