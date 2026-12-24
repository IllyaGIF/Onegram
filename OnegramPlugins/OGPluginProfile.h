#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <UIKit/UIKit.h>

@interface OGPluginProfile : NSObject

+ (void)applyStyle:(NSDictionary *)style toController:(UIViewController *)controller;
+ (void)resetController:(UIViewController *)controller;
+ (void)resetDecorationForController:(UIViewController *)controller;
+ (void)applyAvatarFrameView:(UIView *)frame nameEmojiView:(UIView *)emoji nameColor:(UIColor *)color gradient:(NSArray *)gradient toController:(UIViewController *)controller;
+ (void)applyFields:(NSDictionary *)fields buttons:(NSArray *)buttons toController:(UIViewController *)controller;
+ (void)applyRows:(NSArray *)rows order:(NSArray *)order hiddenSections:(NSArray *)hidden toController:(UIViewController *)controller;
+ (void)refreshRowsForController:(UIViewController *)controller;
+ (void)prepareRowsForController:(UIViewController *)controller;
+ (BOOL)isSectionHidden:(NSString *)identifier forController:(UIViewController *)controller;
+ (UIView *)cardViewForPeer:(int64_t)peer;

@end

#endif
