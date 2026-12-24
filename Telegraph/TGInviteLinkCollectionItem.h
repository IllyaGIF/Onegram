#import "TGCollectionItem.h"

@class TGChatInviteLink;

typedef enum {
    TGInviteLinkCollectionItemStateActive = 0,
    TGInviteLinkCollectionItemStateExpiring = 1,
    TGInviteLinkCollectionItemStateExpired = 2,
    TGInviteLinkCollectionItemStateRevoked = 3
} TGInviteLinkCollectionItemState;

@interface TGInviteLinkCollectionItem : TGCollectionItem

@property (nonatomic, strong) TGChatInviteLink *link;
@property (nonatomic, copy) void (^selected)(TGChatInviteLink *link);

- (instancetype)initWithLink:(TGChatInviteLink *)link selected:(void (^)(TGChatInviteLink *link))selected;

+ (TGInviteLinkCollectionItemState)stateForLink:(TGChatInviteLink *)link time:(int32_t)time;
+ (NSString *)statusForLink:(TGChatInviteLink *)link time:(int32_t)time;
+ (UIImage *)iconWithColor:(UIColor *)color diameter:(CGFloat)diameter;
+ (UIColor *)colorForState:(TGInviteLinkCollectionItemState)state;

@end
