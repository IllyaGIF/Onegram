#import <UIKit/UIKit.h>

@interface TGMaterialPlayerCoverView : UIView

- (instancetype)initWithNoteSize:(CGFloat)noteSize cornerRadius:(CGFloat)cornerRadius;

- (void)setPlaceholderColor:(UIColor *)placeholderColor noteColor:(UIColor *)noteColor;
- (void)setImage:(UIImage *)image;

@end
