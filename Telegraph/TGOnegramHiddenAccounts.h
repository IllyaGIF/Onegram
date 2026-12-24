#import <UIKit/UIKit.h>

@class TGAccountRecord;

extern NSString *const TGOnegramHiddenAccountsDidChangeNotification;

@interface TGOnegramHiddenAccounts : NSObject

+ (bool)isHiddenAccount:(TGAccountRecord *)account;
+ (bool)shouldDisplayAccount:(TGAccountRecord *)account;
+ (bool)hasHiddenAccounts;
+ (bool)revealed;
+ (void)setHidden:(bool)hidden account:(TGAccountRecord *)account;
+ (void)revealFromController:(UIViewController *)controller;
+ (UIViewController *)topPresenter;

@end
