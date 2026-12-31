#import "../submodules/LegacyComponents/LegacyComponents/TGModernConversationAssociatedInputPanel.h"

@class TGMessage;
@class TGPresentation;

@interface TGModenConcersationReplyAssociatedPanel : TGModernConversationAssociatedInputPanel

@property (nonatomic, strong) NSString *customTitle;
@property (nonatomic, strong, readonly) TGMessage *message;
@property (nonatomic) UIEdgeInsets lineInsets;
@property (nonatomic) bool largeDismissButton;
@property (nonatomic) bool singleLineMode;
@property (nonatomic, copy) NSString *singleLinePrefix;
@property (nonatomic) NSUInteger lineSegmentCount;
@property (nonatomic) bool centersContentVertically;
@property (nonatomic, readonly) NSString *contentText;

@property (nonatomic, copy) void (^pressed)();
@property (nonatomic, copy) void (^dismiss)();

- (void)scheduleOptionsHint;

- (instancetype)initWithMessage:(TGMessage *)message;

- (void)updateMessage:(TGMessage *)message;

- (void)setTitleFont:(UIFont *)titleFont;

@end
