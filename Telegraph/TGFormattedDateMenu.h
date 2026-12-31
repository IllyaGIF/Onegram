#import <UIKit/UIKit.h>

@interface TGFormattedDateMenu : NSObject

+ (void)presentForDate:(int32_t)date messageId:(int32_t)messageId peerId:(int64_t)peerId inController:(UIViewController *)controller;

@end
