#import <UIKit/UIKit.h>

@class TGConversation;
@class TGGenericModernConversationCompanion;

@interface TGMaterialChatAttachments : NSObject

- (instancetype)initWithPeerId:(int64_t)peerId hostController:(UIViewController *)hostController;

@property (nonatomic, copy) void (^didSend)(void);

- (TGGenericModernConversationCompanion *)companion;
- (bool)canSendMedia;
- (void)updateConversation:(TGConversation *)conversation;
- (void)presentMenuFromRect:(CGRect)rect inView:(UIView *)view replyToMessageId:(int32_t)replyToMessageId;

@end
