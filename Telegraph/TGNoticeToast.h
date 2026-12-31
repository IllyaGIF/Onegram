#import <UIKit/UIKit.h>

@interface TGNoticeToast : NSObject

+ (void)presentText:(NSString *)text controller:(UIViewController *)controller;
+ (void)presentTitle:(NSString *)title text:(NSString *)text icon:(UIImage *)icon controller:(UIViewController *)controller;

@end
