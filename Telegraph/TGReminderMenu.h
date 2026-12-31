#import <UIKit/UIKit.h>

@interface TGReminderMenu : NSObject

+ (void)presentForMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId inView:(UIView *)view;

@end
