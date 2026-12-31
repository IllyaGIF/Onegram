#import "TGConversationScrollButton.h"

@interface TGConversationScrollButtonContainer : UIView

@property (nonatomic, strong) TGPresentation *presentation;

@property (nonatomic) bool displayDownButton;
@property (nonatomic) int32_t unreadMessageCount;
@property (nonatomic) int32_t unseenMentionCount;
@property (nonatomic) int32_t unseenReactionCount;

@property (nonatomic, copy) void (^onDown)();
@property (nonatomic, copy) void (^onMentions)();
@property (nonatomic, copy) void (^onMentionsMenu)();
@property (nonatomic, copy) void (^onReactions)();
@property (nonatomic, copy) void (^onReactionsMenu)();
@property (nonatomic, copy) void (^onDownMenu)();

@property (nonatomic, strong, readonly) TGConversationScrollButton *downButton;
@property (nonatomic, strong, readonly) TGConversationScrollButton *mentionsButton;
@property (nonatomic, strong, readonly) TGConversationScrollButton *reactionsButton;

@end
