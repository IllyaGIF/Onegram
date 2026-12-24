#import <UIKit/UIKit.h>

@interface TGWalletBalanceButton : UIControl

@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic, strong) UIColor *iconColor;
@property (nonatomic, strong) UIColor *iconHighlightColor;
@property (nonatomic, strong) UIColor *pillColor;

- (void)setBalance:(int64_t)balance;
- (CGSize)sizeForMaxWidth:(CGFloat)maxWidth;

@end
