#import <UIKit/UIKit.h>

typedef struct {
    CGFloat value;
    CGFloat target;
    CGFloat velocity;
    CGFloat stiffness;
    CGFloat damping;
    CGFloat epsilon;
} TGMaterialSpring;

FOUNDATION_EXPORT TGMaterialSpring TGMaterialSpringMake(CGFloat value, CGFloat stiffness, CGFloat dampingRatio, CGFloat epsilon);
FOUNDATION_EXPORT void TGMaterialSpringSnap(TGMaterialSpring *spring, CGFloat value);
FOUNDATION_EXPORT bool TGMaterialSpringSettled(const TGMaterialSpring *spring);
FOUNDATION_EXPORT bool TGMaterialSpringStep(TGMaterialSpring *spring, CGFloat dt);

FOUNDATION_EXPORT NSString *TGMaterialPlayerGlyphPlay(void);
FOUNDATION_EXPORT NSString *TGMaterialPlayerGlyphPause(void);
FOUNDATION_EXPORT NSString *TGMaterialPlayerGlyphNext(void);
FOUNDATION_EXPORT NSString *TGMaterialPlayerGlyphPrevious(void);
FOUNDATION_EXPORT NSString *TGMaterialPlayerGlyphClose(void);
FOUNDATION_EXPORT NSString *TGMaterialPlayerGlyphNote(void);

FOUNDATION_EXPORT CGPathRef TGMaterialPlayerGlyphPath(NSString *svgPath, CGFloat size);
