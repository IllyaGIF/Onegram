#import <UIKit/UIKit.h>

@interface OGMaterialSwitch : UIControl

@property (nonatomic, getter=isOn) BOOL on;

- (void)setOn:(BOOL)on animated:(BOOL)animated;
- (void)setOnTrackColor:(UIColor *)onTrackColor onThumbColor:(UIColor *)onThumbColor offTrackColor:(UIColor *)offTrackColor outlineColor:(UIColor *)outlineColor;
- (bool)setSwitchOnColor:(UIColor *)onColor offColor:(UIColor *)offColor;

@end
