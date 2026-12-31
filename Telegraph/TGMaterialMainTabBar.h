#import <UIKit/UIKit.h>

#import "TGMainTabBarView.h"

@interface TGMaterialMainTabBar : UIView <TGMainTabBarView>

- (instancetype)initWithPresentation:(TGPresentation *)presentation;

+ (CGFloat)barHeight;

@end
