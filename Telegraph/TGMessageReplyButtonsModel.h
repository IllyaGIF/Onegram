#import "TGModernViewModel.h"

#import "TGModernViewContext.h"

@class TGBotReplyMarkup;
@class TGBotReplyMarkupButton;

@class TGModernViewContext;

@interface TGMessageReplyButtonsModel : TGModernViewModel

@property (nonatomic, copy) void (^buttonActivated)(TGBotReplyMarkupButton *, NSInteger);
@property (nonatomic) NSUInteger buttonIndexInProgress;
@property (nonatomic) int64_t pressedStatePeerId;
@property (nonatomic) int32_t pressedStateMessageId;

- (instancetype)initWithContext:(TGModernViewContext *)context;

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition;
- (CGFloat)minimumWidth;

- (void)setReplyMarkup:(TGBotReplyMarkup *)replyMarkup hasReceipt:(bool)hasReceipt;

@end
