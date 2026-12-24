#import "TGCacheUsageChartCollectionItem.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

static const CGFloat TGCacheUsageChartDiameter = 176.0f;
static const CGFloat TGCacheUsageChartLineWidth = 26.0f;
static const CGFloat TGCacheUsageChartTopInset = 12.0f;
static const CGFloat TGCacheUsageChartTitleSpacing = 18.0f;
static const CGFloat TGCacheUsageChartTitleHeight = 26.0f;
static const CGFloat TGCacheUsageChartSubtitleSpacing = 4.0f;
static const CGFloat TGCacheUsageChartBottomInset = 14.0f;
static const CGFloat TGCacheUsageChartSideInset = 15.0f;
static const CGFloat TGCacheUsageChartSegmentGap = 3.0f;
static const CGFloat TGCacheUsageChartMinimumFraction = 0.02f;
static const NSTimeInterval TGCacheUsageChartAnimationDuration = 0.45;

static UIFont *TGCacheUsageChartSubtitleFont(void)
{
    return TGSystemFontOfSize(15.0f);
}

static CGFloat TGCacheUsageChartSubtitleHeight(NSString *text, CGFloat width)
{
    if (text.length == 0)
        return 0.0f;
    CGSize size = [text sizeWithFont:TGCacheUsageChartSubtitleFont() constrainedToSize:CGSizeMake(MAX(1.0f, width), CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    return CGCeil(size.height);
}

static CGFloat TGCacheUsageChartRadius(void)
{
    return (TGCacheUsageChartDiameter - TGCacheUsageChartLineWidth) / 2.0f;
}

@interface TGCacheUsageChartCollectionItemView : TGCollectionItemView
{
    UIView *_chartView;
    CAShapeLayer *_trackLayer;
    CAShapeLayer *_spinnerLayer;
    NSMutableArray *_segmentLayers;
    UILabel *_totalLabel;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    NSArray *_sizes;
    NSArray *_colors;
    bool _loading;
}

- (void)setSizes:(NSArray *)sizes colors:(NSArray *)colors totalText:(NSString *)totalText title:(NSString *)title subtitle:(NSString *)subtitle loading:(bool)loading animated:(bool)animated;

@end

static void TGCacheUsageSetRingRange(CAShapeLayer *layer, CGFloat start, CGFloat end)
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    CGPoint center = CGPointMake(CGRectGetMidX(layer.bounds), CGRectGetMidY(layer.bounds));
    CGFloat angle = (CGFloat)(2.0 * M_PI);
    CGMutablePathRef path = CGPathCreateMutable();
    if (end > start)
        CGPathAddArc(path, NULL, center.x, center.y, TGCacheUsageChartRadius(), start * angle - (CGFloat)M_PI_2, end * angle - (CGFloat)M_PI_2, false);
    layer.path = path;
    CGPathRelease(path);
#else
    layer.strokeStart = start;
    layer.strokeEnd = end;
#endif
}

@implementation TGCacheUsageChartCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;

        _chartView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGCacheUsageChartDiameter, TGCacheUsageChartDiameter)];
        _chartView.userInteractionEnabled = false;
        [self.contentView addSubview:_chartView];

        _trackLayer = [self ringLayer];
        [_chartView.layer addSublayer:_trackLayer];

        _segmentLayers = [[NSMutableArray alloc] init];

        _spinnerLayer = [self ringLayer];
        _spinnerLayer.lineCap = kCALineCapRound;
        TGCacheUsageSetRingRange(_spinnerLayer, 0.0f, 0.22f);
        _spinnerLayer.hidden = true;
        [_chartView.layer addSublayer:_spinnerLayer];

        _totalLabel = [[UILabel alloc] init];
        _totalLabel.backgroundColor = [UIColor clearColor];
        _totalLabel.font = TGSemiboldSystemFontOfSize(22.0f);
        _totalLabel.textAlignment = NSTextAlignmentCenter;
        _totalLabel.adjustsFontSizeToFitWidth = true;
        OGPlatformSetLabelMinimumScaleFactor(_totalLabel, 0.6f);
        [_chartView addSubview:_totalLabel];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGBoldSystemFontOfSize(20.0f);
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.font = TGCacheUsageChartSubtitleFont();
        _subtitleLabel.textAlignment = NSTextAlignmentCenter;
        _subtitleLabel.numberOfLines = 0;
        _subtitleLabel.lineBreakMode = NSLineBreakByWordWrapping;
        [self.contentView addSubview:_subtitleLabel];
    }
    return self;
}

- (CAShapeLayer *)ringLayer
{
    CGRect bounds = CGRectMake(0.0f, 0.0f, TGCacheUsageChartDiameter, TGCacheUsageChartDiameter);
    CGPoint center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.frame = bounds;
    layer.path = [UIBezierPath bezierPathWithArcCenter:center radius:TGCacheUsageChartRadius() startAngle:(CGFloat)-M_PI_2 endAngle:(CGFloat)(M_PI * 1.5) clockwise:true].CGPath;
    layer.fillColor = [UIColor clearColor].CGColor;
    layer.lineWidth = TGCacheUsageChartLineWidth;
    layer.lineCap = kCALineCapButt;
    OGCompatLayerSetContentsScale(layer, TGScreenScaling());
    return layer;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _trackLayer.strokeColor = [presentation.pallete.collectionMenuVariantColor colorWithAlphaComponent:0.18f].CGColor;
    _spinnerLayer.strokeColor = presentation.pallete.collectionMenuAccentColor.CGColor;
    [CATransaction commit];
    _totalLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _subtitleLabel.textColor = presentation.pallete.collectionMenuVariantColor;
}

- (void)setText:(NSString *)text label:(UILabel *)label animated:(bool)animated
{
    if (TGStringCompare(label.text, text))
        return;
    if (animated && label.text.length != 0)
    {
        CATransition *transition = [CATransition animation];
        transition.type = kCATransitionFade;
        transition.duration = 0.2;
        [label.layer addAnimation:transition forKey:@"text"];
    }
    label.text = text;
}

- (void)setSizes:(NSArray *)sizes colors:(NSArray *)colors totalText:(NSString *)totalText title:(NSString *)title subtitle:(NSString *)subtitle loading:(bool)loading animated:(bool)animated
{
    bool segmentsChanged = ![_sizes isEqualToArray:sizes] || ![_colors isEqualToArray:colors];
    _sizes = sizes;
    _colors = colors;

    [self setText:totalText label:_totalLabel animated:animated];
    _titleLabel.text = title;
    [self setText:subtitle label:_subtitleLabel animated:animated];

    if (_loading != loading)
    {
        _loading = loading;
        [self updateSpinner];
    }
    if (segmentsChanged)
        [self updateSegmentsAnimated:animated];
    [self setNeedsLayout];
}

- (void)updateSegmentsAnimated:(bool)animated
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    while (_segmentLayers.count < _sizes.count)
    {
        CAShapeLayer *layer = [self ringLayer];
        TGCacheUsageSetRingRange(layer, 0.0f, 0.0f);
        [_chartView.layer insertSublayer:layer below:_spinnerLayer];
        [_segmentLayers addObject:layer];
    }
    while (_segmentLayers.count > _sizes.count)
    {
        [[_segmentLayers lastObject] removeFromSuperlayer];
        [_segmentLayers removeLastObject];
    }
    [CATransaction commit];

    double total = 0.0;
    NSUInteger visibleCount = 0;
    for (NSNumber *size in _sizes)
    {
        if ([size longLongValue] > 0)
        {
            total += [size doubleValue];
            visibleCount++;
        }
    }

    NSMutableArray *fractions = [[NSMutableArray alloc] init];
    double fractionsSum = 0.0;
    for (NSNumber *size in _sizes)
    {
        double fraction = total > 0.0 && [size longLongValue] > 0 ? MAX([size doubleValue] / total, (double)TGCacheUsageChartMinimumFraction) : 0.0;
        fractionsSum += fraction;
        [fractions addObject:@(fraction)];
    }

    CGFloat halfGap = visibleCount > 1 ? TGCacheUsageChartSegmentGap / (2.0f * (CGFloat)M_PI * TGCacheUsageChartRadius()) / 2.0f : 0.0f;

    [CATransaction begin];
    [CATransaction setDisableActions:!animated];
    if (animated)
    {
        [CATransaction setAnimationDuration:TGCacheUsageChartAnimationDuration];
        [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
    }
    CGFloat position = 0.0f;
    for (NSUInteger index = 0; index < _segmentLayers.count; index++)
    {
        CAShapeLayer *layer = _segmentLayers[index];
        CGFloat fraction = fractionsSum > 0.0 ? (CGFloat)([fractions[index] doubleValue] / fractionsSum) : 0.0f;
        if (index < _colors.count)
            layer.strokeColor = ((UIColor *)_colors[index]).CGColor;
        CGFloat inset = fraction > 0.0f ? halfGap : 0.0f;
        CGFloat start = MIN(1.0f, position + inset);
        CGFloat end = MAX(start, MIN(1.0f, position + fraction - inset));
        TGCacheUsageSetRingRange(layer, start, end);
        position += fraction;
    }
    [CATransaction commit];
}

- (void)updateSpinner
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _spinnerLayer.hidden = !_loading;
    [CATransaction commit];

    if (_loading && self.window != nil)
    {
        if ([_spinnerLayer animationForKey:@"rotation"] == nil)
        {
            CABasicAnimation *rotation = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            rotation.fromValue = @0.0;
            rotation.toValue = @(M_PI * 2.0);
            rotation.duration = 1.0;
            rotation.repeatCount = HUGE_VALF;
            [_spinnerLayer addAnimation:rotation forKey:@"rotation"];
        }
    }
    else
    {
        [_spinnerLayer removeAnimationForKey:@"rotation"];
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    [self updateSpinner];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect bounds = self.bounds;
    CGFloat left = self.safeAreaInset.left;
    CGFloat width = bounds.size.width - self.safeAreaInset.left - self.safeAreaInset.right;
    _chartView.frame = CGRectMake(left + CGFloor((width - TGCacheUsageChartDiameter) / 2.0f), TGCacheUsageChartTopInset, TGCacheUsageChartDiameter, TGCacheUsageChartDiameter);

    CGFloat totalInset = TGCacheUsageChartLineWidth + 6.0f;
    _totalLabel.frame = CGRectMake(totalInset, CGFloor((TGCacheUsageChartDiameter - 30.0f) / 2.0f), TGCacheUsageChartDiameter - totalInset * 2.0f, 30.0f);

    CGFloat textWidth = MAX(0.0f, width - TGCacheUsageChartSideInset * 2.0f);
    _titleLabel.frame = CGRectMake(left + TGCacheUsageChartSideInset, CGRectGetMaxY(_chartView.frame) + TGCacheUsageChartTitleSpacing, textWidth, TGCacheUsageChartTitleHeight);
    _subtitleLabel.frame = CGRectMake(left + TGCacheUsageChartSideInset, CGRectGetMaxY(_titleLabel.frame) + TGCacheUsageChartSubtitleSpacing, textWidth, TGCacheUsageChartSubtitleHeight(_subtitleLabel.text, textWidth));
}

@end

@interface TGCacheUsageChartCollectionItem ()
{
    NSArray *_sizes;
    NSArray *_colors;
    NSString *_totalText;
    NSString *_title;
    NSString *_subtitle;
    bool _loading;
}

@end

@implementation TGCacheUsageChartCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGCacheUsageChartCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    CGFloat subtitleHeight = TGCacheUsageChartSubtitleHeight(_subtitle, containerSize.width - TGCacheUsageChartSideInset * 2.0f);
    return CGSizeMake(containerSize.width, TGCacheUsageChartTopInset + TGCacheUsageChartDiameter + TGCacheUsageChartTitleSpacing + TGCacheUsageChartTitleHeight + TGCacheUsageChartSubtitleSpacing + subtitleHeight + TGCacheUsageChartBottomInset);
}

- (void)bindView:(TGCacheUsageChartCollectionItemView *)view
{
    [super bindView:view];
    [view setSizes:_sizes colors:_colors totalText:_totalText title:_title subtitle:_subtitle loading:_loading animated:false];
}

- (void)setSizes:(NSArray *)sizes colors:(NSArray *)colors totalText:(NSString *)totalText title:(NSString *)title subtitle:(NSString *)subtitle loading:(bool)loading animated:(bool)animated
{
    _sizes = sizes;
    _colors = colors;
    _totalText = totalText;
    _title = title;
    _subtitle = subtitle;
    _loading = loading;
    [(TGCacheUsageChartCollectionItemView *)[self boundView] setSizes:sizes colors:colors totalText:totalText title:title subtitle:subtitle loading:loading animated:animated];
}

@end
