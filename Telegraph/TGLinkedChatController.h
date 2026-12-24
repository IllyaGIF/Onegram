#import "TGCollectionMenuController.h"

@class TGConversation;

@interface TGLinkedChatController : TGCollectionMenuController

- (instancetype)initWithConversation:(TGConversation *)conversation;

@end
