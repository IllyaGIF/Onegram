#import <UIKit/UIKit.h>

@class TGViewController;

@interface TGInviteLinkActions : NSObject

+ (void)copyLink:(NSString *)link;
+ (void)shareLink:(NSString *)link fromController:(TGViewController *)controller sourceView:(UIView *)sourceView;

@end
