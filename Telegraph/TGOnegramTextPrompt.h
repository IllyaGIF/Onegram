#import <UIKit/UIKit.h>

@interface TGOnegramTextPrompt : NSObject

+ (bool)available;
+ (void)presentWithTitle:(NSString *)title placeholder:(NSString *)placeholder text:(NSString *)text completion:(void (^)(NSString *value))completion;
+ (void)presentLoginWithTitle:(NSString *)title login:(NSString *)login completion:(void (^)(NSString *login, NSString *password))completion;

@end
