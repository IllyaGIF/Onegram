#import <UIKit/UIKit.h>

typedef enum {
    OGCurrentEdgeTop = 0,
    OGCurrentEdgeBottom = 1
} OGCurrentEdge;

FOUNDATION_EXPORT CGFloat OGCurrentEdgeFadeAlpha(CGFloat location);

@interface OGCurrentEdgeEffectView : UIView

@property (nonatomic, retain) UIColor *color;
@property (nonatomic) CGFloat contentAlpha;
@property (nonatomic) CGFloat edgeSize;
@property (nonatomic) OGCurrentEdge edge;

@end
