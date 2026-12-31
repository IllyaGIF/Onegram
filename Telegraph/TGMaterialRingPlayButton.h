#import <UIKit/UIKit.h>

@interface TGMaterialRingPlayButton : UIControl

- (instancetype)initWithRadius:(CGFloat)radius strokeWidth:(CGFloat)strokeWidth iconSize:(CGFloat)iconSize amplitude:(CGFloat)amplitude waves:(NSInteger)waves;

- (void)setRingColor:(UIColor *)ringColor trackColor:(UIColor *)trackColor iconColor:(UIColor *)iconColor highlightColor:(UIColor *)highlightColor;
- (void)setRingVisible:(bool)ringVisible;
- (void)setPlaying:(bool)playing animated:(bool)animated;
- (void)setPosition:(NSTimeInterval)position duration:(NSTimeInterval)duration rate:(CGFloat)rate timestamp:(CFTimeInterval)timestamp;

@end
