#import "OGCurrentGlassView.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>

#import "../../OnegramPlatform/OGPlatformGraphics.h"
#import "../../OnegramPlatform/OGPlatformUIKit.h"
#import "../../OnegramPlatform/OGPlatformVersion.h"

typedef struct {
    float m11, m12, m13, m14, m15;
    float m21, m22, m23, m24, m25;
    float m31, m32, m33, m34, m35;
    float m41, m42, m43, m44, m45;
} OGCurrentColorMatrix;

static const CGFloat OGCurrentGlassShadowInset = 32.0f;
static const CGFloat OGCurrentGlassRimWidth = 0.8f;
static const CGFloat OGCurrentGlassRimCornerReduction = 1.33f;
static const CGFloat OGCurrentGlassBackdropSaturation = 3.0f;
static const CGFloat OGCurrentGlassBackdropOffset = 0.05f;
static const CGFloat OGCurrentGlassLumaRed = 0.16475f;
static const CGFloat OGCurrentGlassLumaGreen = 0.5544f;
static const CGFloat OGCurrentGlassLumaBlue = 0.05585f;

BOOL OGCurrentGlassLiveAvailable(void)
{
    static BOOL available = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        Class filterClass = NSClassFromString(@"CAFilter");
        available = OGPlatformSystemVersionAtLeast(7.0f) && NSClassFromString(@"CABackdropLayer") != Nil && filterClass != Nil && [filterClass respondsToSelector:NSSelectorFromString(@"filterWithType:")];
    });
    return available;
}

static id OGCurrentGlassFilter(NSString *type)
{
    id filterClass = NSClassFromString(@"CAFilter");
    SEL makeFilter = NSSelectorFromString(@"filterWithType:");
    NSMethodSignature *signature = [filterClass methodSignatureForSelector:makeFilter];
    if (signature == nil)
        return nil;

    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    invocation.selector = makeFilter;
    [invocation setArgument:&type atIndex:2];
    [invocation invokeWithTarget:filterClass];
    __unsafe_unretained id filter = nil;
    [invocation getReturnValue:&filter];
    return filter;
}

static OGCurrentColorMatrix OGCurrentGlassSaturationMatrix(void)
{
    CGFloat inverse = 1.0f - OGCurrentGlassBackdropSaturation;
    CGFloat red = OGCurrentGlassLumaRed * inverse;
    CGFloat green = OGCurrentGlassLumaGreen * inverse;
    CGFloat blue = OGCurrentGlassLumaBlue * inverse;
    OGCurrentColorMatrix matrix = {
        (float)(red + OGCurrentGlassBackdropSaturation), (float)green, (float)blue, 0.0f, (float)OGCurrentGlassBackdropOffset,
        (float)red, (float)(green + OGCurrentGlassBackdropSaturation), (float)blue, 0.0f, (float)OGCurrentGlassBackdropOffset,
        (float)red, (float)green, (float)(blue + OGCurrentGlassBackdropSaturation), 0.0f, (float)OGCurrentGlassBackdropOffset,
        0.0f, 0.0f, 0.0f, 1.0f, 0.0f
    };
    return matrix;
}

static void OGCurrentGlassColorComponents(UIColor *color, CGFloat components[4])
{
    CGColorRef cgColor = color.CGColor;
    const CGFloat *source = CGColorGetComponents(cgColor);
    if (CGColorGetNumberOfComponents(cgColor) == 2)
    {
        components[0] = source[0];
        components[1] = source[0];
        components[2] = source[0];
        components[3] = source[1];
    }
    else
    {
        components[0] = source[0];
        components[1] = source[1];
        components[2] = source[2];
        components[3] = source[3];
    }
}

static void OGCurrentGlassSaturationAndBrightness(CGFloat components[4], CGFloat *saturation, CGFloat *brightness)
{
    CGFloat maximum = MAX(components[0], MAX(components[1], components[2]));
    CGFloat minimum = MIN(components[0], MIN(components[1], components[2]));
    *brightness = maximum;
    *saturation = maximum > 0.0f ? (maximum - minimum) / maximum : 0.0f;
}

static void OGCurrentGlassAddCapsule(CGContextRef context, CGRect rect)
{
    CGContextAddEllipseInRect(context, rect);
}

static void OGCurrentGlassDrawOuterShadow(CGContextRef context, CGRect shapeRect, CGFloat blur, CGFloat alpha, CGSize offset)
{
    CGContextBeginTransparencyLayer(context, NULL);
    CGContextSaveGState(context);
    CGContextSetShadowWithColor(context, offset, blur, [UIColor colorWithWhite:0.0f alpha:alpha].CGColor);
    CGContextSetFillColorWithColor(context, [UIColor blackColor].CGColor);
    OGCurrentGlassAddCapsule(context, CGRectInset(shapeRect, 0.25f, 0.25f));
    CGContextFillPath(context);
    CGContextRestoreGState(context);
    CGContextSetBlendMode(context, kCGBlendModeCopy);
    CGContextSetFillColorWithColor(context, [UIColor clearColor].CGColor);
    OGCurrentGlassAddCapsule(context, shapeRect);
    CGContextFillPath(context);
    CGContextSetBlendMode(context, kCGBlendModeNormal);
    CGContextEndTransparencyLayer(context);
}

static void OGCurrentGlassAddRimPath(CGContextRef context, CGRect rect, CGFloat lineWidth)
{
    CGFloat radius = rect.size.height * 0.5f;
    CGFloat smallerRadius = MAX(0.0f, radius - lineWidth * OGCurrentGlassRimCornerReduction);
    CGContextMoveToPoint(context, CGRectGetMinX(rect), CGRectGetMinY(rect) + radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(rect), CGRectGetMinY(rect), CGRectGetMinX(rect) + radius, CGRectGetMinY(rect), radius);
    CGContextAddLineToPoint(context, CGRectGetMaxX(rect) - smallerRadius, CGRectGetMinY(rect));
    CGContextAddArcToPoint(context, CGRectGetMaxX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMinY(rect) + smallerRadius, smallerRadius);
    CGContextAddLineToPoint(context, CGRectGetMaxX(rect), CGRectGetMaxY(rect) - radius);
    CGContextAddArcToPoint(context, CGRectGetMaxX(rect), CGRectGetMaxY(rect), CGRectGetMaxX(rect) - radius, CGRectGetMaxY(rect), radius);
    CGContextAddLineToPoint(context, CGRectGetMinX(rect) + smallerRadius, CGRectGetMaxY(rect));
    CGContextAddArcToPoint(context, CGRectGetMinX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMaxY(rect) - smallerRadius, smallerRadius);
    CGContextClosePath(context);
}

static NSCache *OGCurrentGlassImageCache(void)
{
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 48;
    });
    return cache;
}

static UIImage *OGCurrentGlassForegroundImage(CGFloat radius, UIColor *fillColor, CGFloat borderFactor, BOOL dark)
{
    CGFloat components[4];
    OGCurrentGlassColorComponents(fillColor, components);
    CGFloat scale = OGPlatformScreenScale();
    NSString *key = [NSString stringWithFormat:@"foreground:%.2f:%.3f:%.3f:%.3f:%.3f:%.1f:%d:%.1f", radius, components[0], components[1], components[2], components[3], borderFactor, dark ? 1 : 0, scale];
    UIImage *cached = [OGCurrentGlassImageCache() objectForKey:key];
    if (cached != nil)
        return cached;

    CGFloat side = radius * 2.0f + OGCurrentGlassShadowInset * 2.0f;
    CGRect shapeRect = CGRectMake(OGCurrentGlassShadowInset, OGCurrentGlassShadowInset, radius * 2.0f, radius * 2.0f);
    CGFloat saturation = 0.0f;
    CGFloat brightness = 0.0f;
    OGCurrentGlassSaturationAndBrightness(components, &saturation, &brightness);
    CGFloat alpha = components[3];

    UIImage *image = OGPlatformRenderImage(CGSizeMake(side, side), scale, NO, ^(CGContextRef context)
    {
        OGCurrentGlassDrawOuterShadow(context, shapeRect, 30.0f, 0.045f, CGSizeZero);
        OGCurrentGlassDrawOuterShadow(context, shapeRect, 20.0f, 0.01f, CGSizeZero);

        CGContextSetFillColorWithColor(context, fillColor.CGColor);
        OGCurrentGlassAddCapsule(context, shapeRect);
        CGContextFillPath(context);

        CGFloat lineWidth = OGCurrentGlassRimWidth * borderFactor;
        CGFloat baseAlpha = dark ? 0.3f : 0.6f;
        CGBlendMode blendMode = kCGBlendModeNormal;
        CGFloat strokeAlpha;
        if (saturation == 0.0f && fabs(alpha - 0.7f) < 0.1f && !dark)
            strokeAlpha = baseAlpha;
        else if (saturation <= 0.3f && !dark)
            strokeAlpha = 0.7f * baseAlpha;
        else if (brightness >= 0.2f)
        {
            CGFloat maximumAlpha = dark ? 0.7f : 0.8f;
            blendMode = kCGBlendModeOverlay;
            strokeAlpha = MAX(0.5f, MIN(1.0f, maximumAlpha * saturation)) * baseAlpha;
        }
        else
            strokeAlpha = 0.5f * baseAlpha;

        CGContextSaveGState(context);
        OGCurrentGlassAddCapsule(context, shapeRect);
        CGContextClip(context);
        CGContextSetBlendMode(context, blendMode);
        CGContextSetStrokeColorWithColor(context, [UIColor colorWithWhite:1.0f alpha:strokeAlpha].CGColor);
        CGContextSetLineWidth(context, lineWidth);
        OGCurrentGlassAddRimPath(context, CGRectInset(shapeRect, lineWidth * 0.5f, lineWidth * 0.5f), lineWidth);
        CGContextStrokePath(context);
        CGContextRestoreGState(context);
    });
    if (image != nil)
        [OGCurrentGlassImageCache() setObject:image forKey:key];
    return image;
}

static UIImage *OGCurrentGlassShadowImage(CGFloat radius)
{
    CGFloat scale = OGPlatformScreenScale();
    NSString *key = [NSString stringWithFormat:@"shadow:%.2f:%.1f", radius, scale];
    UIImage *cached = [OGCurrentGlassImageCache() objectForKey:key];
    if (cached != nil)
        return cached;

    CGFloat side = radius * 2.0f + OGCurrentGlassShadowInset * 2.0f;
    CGRect shapeRect = CGRectMake(OGCurrentGlassShadowInset, OGCurrentGlassShadowInset, radius * 2.0f, radius * 2.0f);
    UIImage *image = OGPlatformRenderImage(CGSizeMake(side, side), scale, NO, ^(CGContextRef context)
    {
        OGCurrentGlassDrawOuterShadow(context, CGRectInset(shapeRect, 0.25f, 0.25f), 40.0f, 0.04f, CGSizeMake(0.0f, 1.0f));
    });
    if (image != nil)
        [OGCurrentGlassImageCache() setObject:image forKey:key];
    return image;
}

static void OGCurrentGlassApplyStretchableImage(CALayer *layer, UIImage *image, CGFloat radius)
{
    layer.contents = (__bridge id)image.CGImage;
    OGPlatformSetLayerContentsScale(layer, image.scale);
    CGFloat side = image.size.width;
    if (side <= 0.0f)
        return;
    CGFloat capInset = OGCurrentGlassShadowInset + radius;
    CGFloat pixel = 1.0f / MAX(1.0f, image.scale);
    layer.contentsCenter = CGRectMake(capInset / side, capInset / side, pixel / side, pixel / side);
}

@interface OGCurrentGlassView ()
{
    CALayer *_shadowLayer;
    CALayer *_backdropContainerLayer;
    CALayer *_backdropLayer;
    CALayer *_foregroundLayer;
    NSString *_appliedAppearance;
}

@end

static void OGCurrentGlassSetLayerFrame(CALayer *layer, CGRect frame, CABasicAnimation *template)
{
    if (layer == nil)
        return;
    CALayer *source = template != nil && layer.presentationLayer != nil ? (CALayer *)layer.presentationLayer : layer;
    CGRect fromBounds = source.bounds;
    CGPoint fromPosition = source.position;
    layer.frame = frame;
    if (template == nil)
        return;
    if (!CGRectEqualToRect(fromBounds, layer.bounds))
    {
        CABasicAnimation *animation = [template copy];
        animation.keyPath = @"bounds";
        animation.fromValue = [NSValue valueWithCGRect:fromBounds];
        animation.toValue = [NSValue valueWithCGRect:layer.bounds];
        animation.additive = NO;
        [layer addAnimation:animation forKey:@"bounds"];
    }
    if (!CGPointEqualToPoint(fromPosition, layer.position))
    {
        CABasicAnimation *animation = [template copy];
        animation.keyPath = @"position";
        animation.fromValue = [NSValue valueWithCGPoint:fromPosition];
        animation.toValue = [NSValue valueWithCGPoint:layer.position];
        animation.additive = NO;
        [layer addAnimation:animation forKey:@"position"];
    }
}

@implementation OGCurrentGlassView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.clipsToBounds = NO;
        _level = OGCurrentGlassLiveAvailable() ? OGCurrentGlassLevelLive : OGCurrentGlassLevelStatic;
        _cornerRadius = -1.0f;

        _shadowLayer = [[CALayer alloc] init];
        [self.layer addSublayer:_shadowLayer];

        _backdropContainerLayer = [[CALayer alloc] init];
        _backdropContainerLayer.masksToBounds = YES;
        [self.layer addSublayer:_backdropContainerLayer];

        _foregroundLayer = [[CALayer alloc] init];
        [self.layer addSublayer:_foregroundLayer];

        _contentView = [[UIView alloc] initWithFrame:self.bounds];
        _contentView.backgroundColor = [UIColor clearColor];
        _contentView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_contentView];
    }
    return self;
}

- (void)setLevel:(OGCurrentGlassLevel)level
{
    if (level == OGCurrentGlassLevelLive && !OGCurrentGlassLiveAvailable())
        level = OGCurrentGlassLevelStatic;
    if (_level == level)
        return;
    _level = level;
    [self setNeedsLayout];
}

- (void)setTint:(OGCurrentGlassTint)tint
{
    if (_tint == tint)
        return;
    _tint = tint;
    [self setNeedsLayout];
}

- (void)setCustomTintColor:(UIColor *)customTintColor
{
    if (_customTintColor == customTintColor || [_customTintColor isEqual:customTintColor])
        return;
    _customTintColor = customTintColor;
    [self setNeedsLayout];
}

- (void)setSolidColor:(UIColor *)solidColor
{
    if (_solidColor == solidColor || [_solidColor isEqual:solidColor])
        return;
    _solidColor = solidColor;
    [self setNeedsLayout];
}

- (void)setDark:(BOOL)dark
{
    if (_dark == dark)
        return;
    _dark = dark;
    [self setNeedsLayout];
}

- (void)setSharpBackdrop:(BOOL)sharpBackdrop
{
    if (_sharpBackdrop == sharpBackdrop)
        return;
    _sharpBackdrop = sharpBackdrop;
    [self setNeedsLayout];
}

- (void)setCornerRadius:(CGFloat)cornerRadius
{
    if (_cornerRadius == cornerRadius)
        return;
    _cornerRadius = cornerRadius;
    [self setNeedsLayout];
}

- (CGFloat)effectiveCornerRadius
{
    CGSize size = self.bounds.size;
    CGFloat maximum = MIN(size.width, size.height) * 0.5f;
    if (_cornerRadius < 0.0f)
        return MAX(1.0f, maximum);
    return MAX(1.0f, MIN(_cornerRadius, maximum));
}

- (UIColor *)fillColor
{
    if (_solidColor != nil)
        return _solidColor;
    switch (_tint)
    {
        case OGCurrentGlassTintPanel:
            if (_level == OGCurrentGlassLevelLive)
                return _dark ? [UIColor colorWithWhite:0.11f alpha:0.85f] : [UIColor colorWithWhite:1.0f alpha:0.7f];
            return _dark ? [UIColor colorWithWhite:0.11f alpha:0.94f] : [UIColor colorWithWhite:1.0f alpha:0.9f];
        case OGCurrentGlassTintClear:
            if (_level == OGCurrentGlassLevelLive)
                return [UIColor colorWithWhite:1.0f alpha:0.0f];
            return _dark ? [UIColor colorWithWhite:0.11f alpha:0.4f] : [UIColor colorWithWhite:1.0f alpha:0.3f];
        case OGCurrentGlassTintCustom:
            return _customTintColor != nil ? _customTintColor : [UIColor colorWithWhite:1.0f alpha:0.0f];
    }
    return [UIColor clearColor];
}

- (CGFloat)borderFactor
{
    return _tint == OGCurrentGlassTintClear ? 2.0f : 1.0f;
}

- (void)updateBackdropLayer
{
    BOOL live = _level == OGCurrentGlassLevelLive && _solidColor == nil;
    if (!live)
    {
        [_backdropLayer removeFromSuperlayer];
        _backdropLayer = nil;
        return;
    }
    if (_backdropLayer == nil)
    {
        _backdropLayer = [[NSClassFromString(@"CABackdropLayer") alloc] init];
        if (_backdropLayer == nil)
            return;
        if ([_backdropLayer respondsToSelector:NSSelectorFromString(@"setScale:")])
            [_backdropLayer setValue:[NSNumber numberWithDouble:1.0] forKey:@"scale"];
        [_backdropLayer setValue:[NSNumber numberWithDouble:1.0] forKey:@"rasterizationScale"];
        [_backdropContainerLayer addSublayer:_backdropLayer];
    }
    id blurFilter = OGCurrentGlassFilter(@"gaussianBlur");
    if (blurFilter == nil)
        return;
    CGFloat blurRadius = (_tint == OGCurrentGlassTintClear && !_sharpBackdrop) ? 6.0f : 2.0f;
    [blurFilter setValue:[NSNumber numberWithDouble:blurRadius] forKey:@"inputRadius"];
    if (_tint == OGCurrentGlassTintClear)
    {
        _backdropLayer.filters = [NSArray arrayWithObject:blurFilter];
        return;
    }
    id colorMatrixFilter = OGCurrentGlassFilter(@"colorMatrix");
    if (colorMatrixFilter == nil)
    {
        _backdropLayer.filters = [NSArray arrayWithObject:blurFilter];
        return;
    }
    OGCurrentColorMatrix matrix = OGCurrentGlassSaturationMatrix();
    [colorMatrixFilter setValue:[NSValue valueWithBytes:&matrix objCType:"{CAColorMatrix=ffffffffffffffffffff}"] forKey:@"inputColorMatrix"];
    [colorMatrixFilter setValue:[NSNumber numberWithBool:YES] forKey:@"inputBackdropAware"];
    _backdropLayer.filters = [NSArray arrayWithObjects:colorMatrixFilter, blurFilter, nil];
}

- (CABasicAnimation *)inheritedSizeAnimation
{
    CAAnimation *animation = [self.layer animationForKey:@"bounds.size"];
    if (animation == nil)
        animation = [self.layer animationForKey:@"bounds"];
    return [animation isKindOfClass:[CABasicAnimation class]] ? (CABasicAnimation *)animation : nil;
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect bounds = self.bounds;
    CGFloat radius = [self effectiveCornerRadius];
    UIColor *fillColor = [self fillColor];
    CGFloat components[4];
    OGCurrentGlassColorComponents(fillColor, components);
    NSString *appearance = [NSString stringWithFormat:@"%.2f:%d:%d:%d:%d:%d:%.3f:%.3f:%.3f:%.3f", radius, _solidColor != nil ? 1 : 0, _level, _tint, _dark ? 1 : 0, _sharpBackdrop ? 1 : 0, components[0], components[1], components[2], components[3]];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    if (![appearance isEqualToString:_appliedAppearance])
    {
        _appliedAppearance = appearance;
        BOOL solid = _solidColor != nil;
        _shadowLayer.hidden = solid;
        _foregroundLayer.hidden = solid;
        _backdropContainerLayer.masksToBounds = !solid;
        _backdropContainerLayer.backgroundColor = solid ? _solidColor.CGColor : NULL;
        if (!solid)
        {
            OGCurrentGlassApplyStretchableImage(_shadowLayer, OGCurrentGlassShadowImage(radius), radius);
            OGCurrentGlassApplyStretchableImage(_foregroundLayer, OGCurrentGlassForegroundImage(radius, fillColor, [self borderFactor], _dark), radius);
        }
        [self updateBackdropLayer];
    }

    CABasicAnimation *sizeAnimation = [self inheritedSizeAnimation];
    CGRect outsetFrame = CGRectInset(bounds, -OGCurrentGlassShadowInset, -OGCurrentGlassShadowInset);
    OGCurrentGlassSetLayerFrame(_shadowLayer, outsetFrame, sizeAnimation);
    OGCurrentGlassSetLayerFrame(_foregroundLayer, outsetFrame, sizeAnimation);
    OGCurrentGlassSetLayerFrame(_backdropContainerLayer, bounds, sizeAnimation);
    _backdropContainerLayer.cornerRadius = radius;
    OGCurrentGlassSetLayerFrame(_backdropLayer, CGRectMake(0.0f, 0.0f, bounds.size.width, bounds.size.height), sizeAnimation);

    [CATransaction commit];

    _contentView.frame = bounds;
}

@end
