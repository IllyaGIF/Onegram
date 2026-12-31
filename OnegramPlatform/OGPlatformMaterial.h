#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

FOUNDATION_EXPORT CGFloat OGPlatformSpringProgress(CGFloat time, CGFloat dampingRatio, CGFloat stiffness);
FOUNDATION_EXPORT NSTimeInterval OGPlatformSpringDuration(CGFloat dampingRatio, CGFloat stiffness);
FOUNDATION_EXPORT void OGPlatformAnimateLayerWithSpring(CALayer *layer, NSString *keyPath, CGFloat fromValue, CGFloat toValue, CGFloat dampingRatio, CGFloat stiffness);

FOUNDATION_EXPORT void OGPlatformDrawMaterialSlider(CGContextRef context, CGRect trackRect, CGFloat handleX, BOOL pressed, NSInteger stopCount, UIColor *activeColor, UIColor *inactiveColor);
FOUNDATION_EXPORT void OGPlatformDrawMaterialProgressRing(CGContextRef context, CGPoint center, CGFloat radius, CGFloat lineWidth, CGFloat progress, UIColor *color);

FOUNDATION_EXPORT CGPathRef OGPlatformCreateScallopedPath(CGRect rect);
FOUNDATION_EXPORT void OGPlatformApplyScallopedMask(CALayer *layer);
FOUNDATION_EXPORT void OGPlatformSetScallopedMaskRotating(CALayer *layer, BOOL rotating);

FOUNDATION_EXPORT BOOL OGPlatformMaterialLoadingSupported(void);
FOUNDATION_EXPORT void OGPlatformConfigureMaterialLoadingLayer(CAShapeLayer *layer, CGSize size, UIColor *color);
FOUNDATION_EXPORT void OGPlatformSetMaterialLoadingAnimated(CAShapeLayer *layer, CGSize size, BOOL animated);
