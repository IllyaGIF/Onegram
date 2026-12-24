#import <UIKit/UIKit.h>

@interface TGQRCodeImage : NSObject

+ (UIImage *)imageWithString:(NSString *)string side:(CGFloat)side foregroundColor:(UIColor *)foregroundColor backgroundColor:(UIColor *)backgroundColor icon:(UIImage *)icon;
+ (UIImage *)applicationIcon;

@end
