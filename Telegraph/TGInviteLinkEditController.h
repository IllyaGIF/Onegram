#import "TGCollectionMenuController.h"

@class TGChatInviteLink;

@interface TGInviteLinkEditController : TGCollectionMenuController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(TGChatInviteLink *)link completion:(void (^)(TGChatInviteLink *link))completion;

@end
