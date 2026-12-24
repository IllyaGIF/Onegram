#import "TGCollectionMenuController.h"

@interface TGOnegramCoreController : TGCollectionMenuController

- (instancetype)initModal:(bool)modal;

#ifndef ONEGRAM_ARMV6
+ (UIViewController *)torBridgesControllerWithDismissed:(void (^)(void))dismissed;
#endif
+ (void)presentFromViewController:(UIViewController *)viewController;
+ (NSString *)statusText;
+ (NSString *)errorText:(NSError *)error;
+ (UIImage *)lockImageEnabled:(bool)enabled highlighted:(bool)highlighted;
+ (UIButton *)lockButtonWithTarget:(id)target action:(SEL)action;
+ (void)updateLockButton:(UIButton *)button;
+ (void)updateLockButton:(UIButton *)button navigationTintColor:(UIColor *)tintColor;

@end
