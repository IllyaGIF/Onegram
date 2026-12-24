#import <UIKit/UIKit.h>

@interface TGScheduledMessagesAssets : NSObject

+ (UIImage *)inputPanelScheduledIconWithColor:(UIColor *)color;
+ (UIImage *)sendOptionsBadgeWithColor:(UIColor *)color glyphColor:(UIColor *)glyphColor scheduled:(bool)scheduled;

@end
