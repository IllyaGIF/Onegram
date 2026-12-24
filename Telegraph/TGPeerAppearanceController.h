#import "TGCollectionMenuController.h"

@class TGConversation;

@interface TGPeerAppearanceController : TGCollectionMenuController

- (instancetype)initWithConversation:(TGConversation *)conversation;

@end
