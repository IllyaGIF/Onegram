#import <UIKit/UIKit.h>

@interface TGPhotoPaintEyedropperView : UIView

@property (nonatomic, copy) void (^completed)(UIColor *color);
@property (nonatomic, readonly) CGSize initialSize;

- (instancetype)initWithFrame:(CGRect)frame image:(UIImage *)image imageFrame:(CGRect)imageFrame;
- (void)dismiss;

@end
