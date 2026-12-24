#import "TGCollectionMenuController.h"

@class TGChatInviteLink;

@interface TGInviteLinkDetailsController : TGCollectionMenuController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(TGChatInviteLink *)link changed:(void (^)(void))changed;

@end
