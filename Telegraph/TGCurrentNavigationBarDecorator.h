#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/TGNavigationBar.h"

@class OGCurrentGlassView;
@class TGPresentationPallete;

@interface TGCurrentNavigationBarDecorator : NSObject <TGNavigationBarDecorator>

@property (nonatomic, readonly) CGFloat leadingLimit;
@property (nonatomic, readonly) CGFloat trailingLimit;
@property (nonatomic, strong, readonly) UIColor *titleColor;

- (CGFloat)sideInset;
- (UIFont *)titleFont;
- (CGFloat)edgeOpacityForNavigationBar:(TGNavigationBar *)navigationBar;
- (CGFloat)edgeExtensionForNavigationBar:(TGNavigationBar *)navigationBar;
- (CGFloat)edgeFadeLengthForNavigationBar:(TGNavigationBar *)navigationBar;
- (TGPresentationPallete *)palleteForNavigationBar:(TGNavigationBar *)navigationBar;
- (UIColor *)edgeColorForPallete:(TGPresentationPallete *)pallete;
- (UIColor *)buttonColorForPallete:(TGPresentationPallete *)pallete;
- (UIColor *)titleColorForPallete:(TGPresentationPallete *)pallete navigationPallete:(TGNavigationBarPallete *)navigationPallete;
- (UIImage *)backArrowImageWithColor:(UIColor *)color;
- (void)applyTitleStyleToNavigationBar:(TGNavigationBar *)navigationBar;
- (void)adjustGlassView:(OGCurrentGlassView *)glassView forControl:(UIControl *)control;
- (bool)isOwnView:(UIView *)view;
- (UIView *)backgroundContainer;
- (void)updateEdgeColor:(UIColor *)edgeColor;

@end
