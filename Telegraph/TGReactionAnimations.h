#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

extern const CGFloat TGReactionSpringDamping;
extern const CGFloat TGReactionPanelSpringDamping;

#ifdef __cplusplus
extern "C" {
#endif

id TGReactionInterpolatedValue(id from, id to, CGFloat progress);
void TGReactionAnimateSpring(CALayer *layer, NSString *keyPath, id from, id to, CGFloat damping, NSTimeInterval duration, NSTimeInterval delay);
void TGReactionAnimateCurve(CALayer *layer, NSString *keyPath, id from, id to, NSTimeInterval duration, NSTimeInterval delay, CAMediaTimingFunction *timing);
void TGReactionAnimateParabola(CALayer *layer, CGPoint from, CGPoint to, CGFloat elevation, NSTimeInterval duration);
CAMediaTimingFunction *TGReactionSpringTiming(void);
UIViewAnimationOptions TGReactionSpringAnimationOptions(void);

#ifdef __cplusplus
}
#endif
