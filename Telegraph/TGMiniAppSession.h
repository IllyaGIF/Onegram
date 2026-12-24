#import <UIKit/UIKit.h>

@class TGMiniAppCoordinator;
@class TGMiniAppLaunch;
@class TGMiniAppTheme;
@class TGUser;

@interface TGMiniAppSession : NSObject

@property (nonatomic, weak, readonly) UIViewController *browser;
@property (nonatomic, weak) TGMiniAppCoordinator *coordinator;
@property (nonatomic) int64_t queryId;

- (instancetype)initWithLaunch:(TGMiniAppLaunch *)launch accountId:(int64_t)accountId theme:(TGMiniAppTheme *)theme coordinator:(TGMiniAppCoordinator *)coordinator;

- (void)attachToBrowser:(UIViewController *)browser;
- (void)followPresentation;

+ (TGMiniAppSession *)sessionOfBrowser:(UIViewController *)browser;
+ (void)resultSentForQueryId:(int64_t)queryId;

+ (void)confirmWriteAccessForBot:(TGUser *)bot completion:(void (^)(bool allowed))completion;
+ (void)confirmClosingInController:(UIViewController *)controller completion:(void (^)(void))completion;

@end
