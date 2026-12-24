#import "TGCollectionMenuController.h"

@class TGConversation;

@interface TGGroupPermissionsController : TGCollectionMenuController

- (instancetype)initWithConversation:(TGConversation *)conversation;

@end
