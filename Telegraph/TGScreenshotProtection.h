#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>

@interface TGScreenshotProtection : NSObject

+ (bool)isActiveInPeerId:(int64_t)peerId;
+ (void)setProtected:(bool)isProtected layer:(CALayer *)layer;
+ (void)invalidateLoginCodesInTexts:(NSArray *)texts;
+ (void)pauseViewOncePlayback;

@end
