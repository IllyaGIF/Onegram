#import "TGCollectionItem.h"

@class TGConversation;

@interface TGRevokeLinkConversationItem : TGCollectionItem

@property (nonatomic, strong, readonly) TGConversation *conversation;
@property (nonatomic, copy) void (^revoke)();

- (instancetype)initWithConversation:(TGConversation *)conversation;

@end
