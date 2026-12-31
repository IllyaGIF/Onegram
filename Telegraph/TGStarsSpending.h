#import <UIKit/UIKit.h>

@interface TGStarsSpending : NSObject

+ (void)confirmStars:(int64_t)stars title:(NSString *)title text:(NSString *)text action:(NSString *)action controller:(UIViewController *)controller completion:(void (^)(bool confirmed))completion;
+ (bool)presentTopUpForError:(NSString *)errorType requiredStars:(int64_t)requiredStars controller:(UIViewController *)controller;

@end
