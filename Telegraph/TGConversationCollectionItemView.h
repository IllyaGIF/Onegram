#import "TGCollectionItemView.h"

@class TGConversation;

@interface TGConversationCollectionItemView : TGCollectionItemView

- (void)setConversation:(TGConversation *)conversation;
- (void)setStatus:(NSString *)status;

@end
