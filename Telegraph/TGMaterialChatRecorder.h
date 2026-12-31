#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGGenericModernConversationCompanion;

@interface TGMaterialChatRecorder : NSObject

@property (nonatomic, copy) void (^activityChanged)(bool active);
@property (nonatomic, copy) void (^levelChanged)(CGFloat level);
@property (nonatomic, copy) void (^interrupted)(void);
@property (nonatomic, copy) void (^tooShort)(void);

- (instancetype)initWithCompanion:(TGGenericModernConversationCompanion *)companion;

- (bool)isActive;
- (void)start;
- (void)cancel;
- (void)finishWithReplyToMessageId:(int32_t)replyToMessageId confirms:(bool)confirms completion:(void (^)(void))completion;

@end
