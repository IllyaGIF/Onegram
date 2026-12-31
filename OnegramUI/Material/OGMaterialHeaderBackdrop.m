#import "OGMaterialHeaderBackdrop.h"

#import "../Current/OGCurrentEdgeEffectView.h"

const CGFloat OGMaterialHeaderBackdropFadeHeight = 24.0f;

@interface OGMaterialHeaderBackdrop ()
{
    OGCurrentEdgeEffectView *_edgeView;
}

@end

@implementation OGMaterialHeaderBackdrop

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        _edgeView = [[OGCurrentEdgeEffectView alloc] initWithFrame:self.bounds];
        _edgeView.edge = OGCurrentEdgeTop;
        _edgeView.contentAlpha = 1.0f;
        _edgeView.edgeSize = OGMaterialHeaderBackdropFadeHeight;
        [self addSubview:_edgeView];
    }
    return self;
}

- (UIColor *)color
{
    return _edgeView.color;
}

- (void)setColor:(UIColor *)color
{
    _edgeView.color = color;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    CGFloat bottom = self.bounds.size.height - OGMaterialHeaderBackdropFadeHeight;
    return CGRectContainsPoint(CGRectMake(0.0f, bottom - _interactiveHeight, self.bounds.size.width, _interactiveHeight), point);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _edgeView.frame = self.bounds;
}

@end
