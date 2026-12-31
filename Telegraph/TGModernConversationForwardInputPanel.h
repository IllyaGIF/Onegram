#import "../submodules/LegacyComponents/LegacyComponents/TGModernConversationAssociatedInputPanel.h"

@class TGForwardOptions;

@interface TGModernConversationForwardInputPanel : TGModernConversationAssociatedInputPanel

@property (nonatomic, strong, readonly) NSArray *messages;
@property (nonatomic, strong, readonly) NSSet *completeGroups;
@property (nonatomic, strong) TGForwardOptions *options;

@property (nonatomic, copy) void (^dismiss)();
@property (nonatomic, copy) void (^pressed)();

- (instancetype)initWithMessages:(NSArray *)messages completeGroups:(NSSet *)completeGroups;
- (void)setMessages:(NSArray *)messages completeGroups:(NSSet *)completeGroups;

@end
