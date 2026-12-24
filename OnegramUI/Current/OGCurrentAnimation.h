#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

typedef enum {
    OGCurrentCurveLinear = 0,
    OGCurrentCurveEaseInOut = 1,
    OGCurrentCurveSpring = 2
} OGCurrentCurve;

FOUNDATION_EXPORT CAMediaTimingFunction *OGCurrentSpringTimingFunction(void);
FOUNDATION_EXPORT CGFloat OGCurrentCurveProgress(OGCurrentCurve curve, NSTimeInterval duration, CGFloat fraction);
FOUNDATION_EXPORT CAAnimation *OGCurrentMakeAnimation(NSString *keyPath, id fromValue, id toValue, NSTimeInterval duration, OGCurrentCurve curve, BOOL additive);
FOUNDATION_EXPORT void OGCurrentAnimateLayer(CALayer *layer, NSString *keyPath, id fromValue, id toValue, NSTimeInterval duration, OGCurrentCurve curve, BOOL additive, void (^completion)(BOOL finished));
FOUNDATION_EXPORT void OGCurrentTransitionLayerValue(CALayer *layer, NSString *keyPath, id toValue, NSTimeInterval duration, OGCurrentCurve curve, void (^completion)(BOOL finished));
