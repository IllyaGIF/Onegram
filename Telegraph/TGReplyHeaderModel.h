#import "TGModernViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/PSCoding.h"

@class TGUser;
@class TGModernColorViewModel;
@class TGModernTextViewModel;
@class TGPresentation;

@interface TGReplyHeaderContentProperty : NSObject <PSCoding>

@property (nonatomic) bool quote;
@property (nonatomic, strong) NSArray *quoteEntities;
@property (nonatomic, strong) NSString *sourceTitle;
@property (nonatomic) bool sourceIsChannel;

@end

@interface TGReplyHeaderModel : TGModernViewModel
{
    TGModernColorViewModel *_lineModel;
    TGModernTextViewModel *_nameModel;
    TGModernTextViewModel *_textModel;
    bool _incoming;
    bool _system;
    CGFloat _leftInset;
}

- (instancetype)initWithPeer:(id)peer incoming:(bool)incoming text:(NSString *)text truncateTextInTheMiddle:(bool)truncateTextInTheMiddle textColor:(UIColor *)textColor leftInset:(CGFloat)leftInset system:(bool)system presentation:(TGPresentation *)presentation;

- (void)setQuoteEntities:(NSArray *)entities;
- (void)setSourceChatTitle:(NSString *)title channel:(bool)channel;

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition;

+ (CGFloat)thumbnailCornerRadius;

- (void)layoutForContainerSize:(CGSize)containerSize updateContent:(bool *)updateContent;

@end
