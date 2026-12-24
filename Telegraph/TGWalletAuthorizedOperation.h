#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGWalletOperationError;

@interface TGWalletAuthorizedOperation : NSObject

- (instancetype)initWithController:(UIViewController *)controller password:(NSString *)password operation:(SSignal *(^)(NSString *password))operation;

- (void)startWithNext:(void (^)(id value, NSString *password, UIViewController *passwordController))next failed:(void (^)(TGWalletOperationError *error))failed;
- (void)dispose;

+ (bool)getAlertTitle:(NSString **)title text:(NSString **)text forError:(TGWalletOperationError *)error;
+ (void)presentAlertForError:(TGWalletOperationError *)error defaultTitle:(NSString *)defaultTitle defaultText:(NSString *)defaultText;

@end
