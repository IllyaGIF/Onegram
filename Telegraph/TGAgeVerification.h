#import <UIKit/UIKit.h>

@class TGUser;

@interface TGAgeVerification : NSObject

+ (bool)isRequired;
+ (void)verifyFromController:(UIViewController *)controller completion:(void (^)(void))completion;
+ (bool)finishWithAge:(int32_t)age fromBot:(TGUser *)bot;

@end
