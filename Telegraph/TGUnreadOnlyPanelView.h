#import <UIKit/UIKit.h>

extern const CGFloat TGUnreadOnlyPanelHeight;

@interface TGUnreadOnlyPanelView : UIControl

- (void)setTitleColor:(UIColor *)titleColor subtitleColor:(UIColor *)subtitleColor backgroundColor:(UIColor *)backgroundColor separatorColor:(UIColor *)separatorColor;
- (void)updateLocalization;

@end
