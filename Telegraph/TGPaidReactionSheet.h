#import <UIKit/UIKit.h>

@interface TGPaidReactionSheet : NSObject

+ (void)presentForMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash inView:(UIView *)view;

@end
