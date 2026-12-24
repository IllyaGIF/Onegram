#import "OGCurrentEdgeEffectView.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>

static const CGFloat OGCurrentEdgeFadeCenter = 0.4926f;
static const CGFloat OGCurrentEdgeFadeSteepness = 8.521f;
static const NSUInteger OGCurrentEdgeFadeStopCount = 16;

static CGFloat OGCurrentEdgeLogistic(CGFloat location)
{
    return 1.0f / (1.0f + (CGFloat)exp((location - OGCurrentEdgeFadeCenter) * OGCurrentEdgeFadeSteepness));
}

CGFloat OGCurrentEdgeFadeAlpha(CGFloat location)
{
    CGFloat clamped = MAX(0.0f, MIN(1.0f, location));
    CGFloat start = OGCurrentEdgeLogistic(0.0f);
    CGFloat end = OGCurrentEdgeLogistic(1.0f);
    return (OGCurrentEdgeLogistic(clamped) - end) / (start - end);
}

@interface OGCurrentEdgeEffectView ()
{
    CALayer *_colorLayer;
    CAGradientLayer *_maskLayer;
    CGSize _appliedSize;
    CGFloat _appliedEdgeSize;
    OGCurrentEdge _appliedEdge;
}

@end

@implementation OGCurrentEdgeEffectView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        _contentAlpha = 0.75f;
        _edgeSize = 64.0f;
        _color = [UIColor whiteColor];

        _colorLayer = [[CALayer alloc] init];
        [self.layer addSublayer:_colorLayer];

        _maskLayer = [[CAGradientLayer alloc] init];
        _colorLayer.mask = _maskLayer;
        [self applyColor];
    }
    return self;
}

- (void)applyColor
{
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _colorLayer.backgroundColor = _color.CGColor;
    _colorLayer.opacity = (float)_contentAlpha;
    [CATransaction commit];
}

- (void)setColor:(UIColor *)color
{
    _color = color != nil ? color : [UIColor clearColor];
    [self applyColor];
}

- (void)setContentAlpha:(CGFloat)contentAlpha
{
    _contentAlpha = contentAlpha;
    [self applyColor];
}

- (void)setEdgeSize:(CGFloat)edgeSize
{
    _edgeSize = edgeSize;
    [self setNeedsLayout];
}

- (void)setEdge:(OGCurrentEdge)edge
{
    _edge = edge;
    [self setNeedsLayout];
}

- (void)updateMaskForSize:(CGSize)size
{
    CGFloat height = MAX(1.0f, size.height);
    CGFloat fadeHeight = MIN(MAX(0.0f, _edgeSize), height);
    CGFloat solidFraction = (height - fadeHeight) / height;
    NSMutableArray *colors = [[NSMutableArray alloc] init];
    NSMutableArray *locations = [[NSMutableArray alloc] init];
    [colors addObject:(id)[UIColor blackColor].CGColor];
    [locations addObject:[NSNumber numberWithFloat:0.0f]];
    for (NSUInteger index = 0; index < OGCurrentEdgeFadeStopCount; index++)
    {
        CGFloat fraction = (CGFloat)index / (CGFloat)(OGCurrentEdgeFadeStopCount - 1);
        [colors addObject:(id)[UIColor colorWithWhite:0.0f alpha:OGCurrentEdgeFadeAlpha(fraction)].CGColor];
        [locations addObject:[NSNumber numberWithFloat:(float)(solidFraction + (1.0f - solidFraction) * fraction)]];
    }
    _maskLayer.colors = colors;
    _maskLayer.locations = locations;
    if (_edge == OGCurrentEdgeTop)
    {
        _maskLayer.startPoint = CGPointMake(0.5f, 0.0f);
        _maskLayer.endPoint = CGPointMake(0.5f, 1.0f);
    }
    else
    {
        _maskLayer.startPoint = CGPointMake(0.5f, 1.0f);
        _maskLayer.endPoint = CGPointMake(0.5f, 0.0f);
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _colorLayer.frame = self.bounds;
    _maskLayer.frame = _colorLayer.bounds;
    if (!CGSizeEqualToSize(size, _appliedSize) || _appliedEdgeSize != _edgeSize || _appliedEdge != _edge)
    {
        _appliedSize = size;
        _appliedEdgeSize = _edgeSize;
        _appliedEdge = _edge;
        [self updateMaskForSize:size];
    }
    [CATransaction commit];
}

@end
