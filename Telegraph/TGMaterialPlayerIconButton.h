#import <UIKit/UIKit.h>

@interface TGMaterialPlayerIconButton : UIControl

- (instancetype)initWithGlyph:(NSString *)glyph size:(CGFloat)size stroke:(bool)stroke;

- (void)setIconColor:(UIColor *)iconColor highlightColor:(UIColor *)highlightColor;

@end
