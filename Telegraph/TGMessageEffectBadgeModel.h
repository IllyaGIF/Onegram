#import "TGModernButtonViewModel.h"

@class TGMessage;
@class TGModernViewContext;

@interface TGMessageEffectBadgeModel : TGModernButtonViewModel

@property (nonatomic, readonly) int64_t effectId;
@property (nonatomic, readonly) CGFloat contentWidth;

+ (instancetype)badgeForMessage:(TGMessage *)message context:(TGModernViewContext *)context incoming:(bool)incoming overlay:(bool)overlay;
+ (CGFloat)horizontalPadding;

- (void)updateMessage:(TGMessage *)message;
- (void)playForDelivery;
- (void)layoutOverMediaFrame:(CGRect)mediaFrame aboveTimestamp:(bool)aboveTimestamp;

@end
