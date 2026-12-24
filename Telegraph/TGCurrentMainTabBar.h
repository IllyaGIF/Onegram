#import <UIKit/UIKit.h>

#import "TGMainTabBarView.h"

@interface TGCurrentMainTabBar : UIView <TGMainTabBarView>

- (instancetype)initWithPresentation:(TGPresentation *)presentation;

+ (CGFloat)contentInsetForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset;

@end
