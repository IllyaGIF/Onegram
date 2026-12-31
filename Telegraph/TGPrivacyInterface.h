#import <UIKit/UIKit.h>

@interface TGPrivacyInterface : NSObject

+ (UIImage *)lockIconWithColor:(UIColor *)color;
+ (NSString *)plainText:(NSString *)text;

+ (void)presentPremiumRequiredWithText:(NSString *)text;
+ (void)openPremiumInformation;
+ (void)presentSaveError;
+ (void)presentNotice:(NSString *)text;

+ (void)confirmWithTitle:(NSString *)title text:(NSString *)text action:(NSString *)action destructive:(bool)destructive completion:(void (^)(void))completion;

@end
