#import <UIKit/UIKit.h>

@interface TGPaidMessagesFreeLinkMenu : NSObject

- (instancetype)initWithParentController:(UIViewController *)parentController sourceRect:(CGRect (^)(void))sourceRect;
- (void)present;

@end
