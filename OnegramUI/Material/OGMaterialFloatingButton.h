#import <UIKit/UIKit.h>

FOUNDATION_EXPORT const CGFloat OGMaterialFloatingButtonSide;
FOUNDATION_EXPORT const CGFloat OGMaterialFloatingButtonMargin;

@interface OGMaterialFloatingButton : UIButton

@property (nonatomic, readonly) BOOL collapsed;

- (void)setContainerColor:(UIColor *)containerColor contentColor:(UIColor *)contentColor;
- (void)setCollapsed:(BOOL)collapsed animated:(BOOL)animated;

@end
