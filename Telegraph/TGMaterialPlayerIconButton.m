#import "TGMaterialPlayerIconButton.h"

#import <QuartzCore/QuartzCore.h>

#import "TGMaterialPlayerGlyphs.h"

static const CGFloat TGMaterialPlayerIconButtonHighlightRadius = 20.0f;

@interface TGMaterialPlayerIconButton ()
{
    CAShapeLayer *_highlightLayer;
    CAShapeLayer *_iconLayer;
    bool _stroke;
}

@end

@implementation TGMaterialPlayerIconButton

- (instancetype)initWithGlyph:(NSString *)glyph size:(CGFloat)size stroke:(bool)stroke
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _stroke = stroke;

        _highlightLayer = [CAShapeLayer layer];
        _highlightLayer.opacity = 0.0f;
        [self.layer addSublayer:_highlightLayer];

        _iconLayer = [CAShapeLayer layer];
        _iconLayer.path = TGMaterialPlayerGlyphPath(glyph, size);
        _iconLayer.bounds = CGRectMake(0.0f, 0.0f, size, size);
        if (stroke)
        {
            _iconLayer.fillColor = [UIColor clearColor].CGColor;
            _iconLayer.lineWidth = 2.0f * size / 24.0f;
            _iconLayer.lineCap = kCALineCapRound;
            _iconLayer.lineJoin = kCALineJoinRound;
        }
        [self.layer addSublayer:_iconLayer];
    }
    return self;
}

- (void)setIconColor:(UIColor *)iconColor highlightColor:(UIColor *)highlightColor
{
    if (_stroke)
        _iconLayer.strokeColor = iconColor.CGColor;
    else
        _iconLayer.fillColor = iconColor.CGColor;
    _highlightLayer.fillColor = highlightColor.CGColor;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    [CATransaction begin];
    [CATransaction setAnimationDuration:highlighted ? 0.08 : 0.2];
    _highlightLayer.opacity = highlighted ? 1.0f : 0.0f;
    [CATransaction commit];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGPoint center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _highlightLayer.frame = bounds;
    CGMutablePathRef highlight = CGPathCreateMutable();
    CGPathAddEllipseInRect(highlight, NULL, CGRectMake(center.x - TGMaterialPlayerIconButtonHighlightRadius, center.y - TGMaterialPlayerIconButtonHighlightRadius, TGMaterialPlayerIconButtonHighlightRadius * 2.0f, TGMaterialPlayerIconButtonHighlightRadius * 2.0f));
    _highlightLayer.path = highlight;
    CGPathRelease(highlight);
    _iconLayer.position = center;
    [CATransaction commit];
}

@end
