#import <UIKit/UIKit.h>

@interface OGMaterialRippleView : UIView

@property (nonatomic, strong) UIColor *rippleColor;
@property (nonatomic) BOOL unbounded;

+ (OGMaterialRippleView *)attachToControl:(UIControl *)control;
+ (OGMaterialRippleView *)rippleViewInControl:(UIControl *)control;

- (void)trackControl:(UIControl *)control;
- (void)beginAtPoint:(CGPoint)point;
- (void)end;

@end

FOUNDATION_EXPORT UIColor *OGMaterialRippleColor(BOOL dark);
