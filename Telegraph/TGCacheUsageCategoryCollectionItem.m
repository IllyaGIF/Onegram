#import "TGCacheUsageCategoryCollectionItem.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"

static const CGFloat TGCacheUsageCategoryCheckSide = 22.0f;
static const CGFloat TGCacheUsageCategoryCheckSpacing = 14.0f;
static const CGFloat TGCacheUsageCategorySideInset = 15.0f;
static const NSTimeInterval TGCacheUsageCategoryAnimationDuration = 0.2;

@interface TGCacheUsageCategoryCollectionItemView : TGCollectionItemView
{
    UIView *_ringView;
    UIView *_fillView;
    CAShapeLayer *_checkLayer;
    UILabel *_titleLabel;
    UILabel *_percentLabel;
    UILabel *_sizeLabel;
}

- (void)setTitle:(NSString *)title sizeText:(NSString *)sizeText percentText:(NSString *)percentText color:(UIColor *)color;
- (void)setChecked:(bool)checked animated:(bool)animated;

@end

@implementation TGCacheUsageCategoryCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        CGRect checkFrame = CGRectMake(0.0f, 0.0f, TGCacheUsageCategoryCheckSide, TGCacheUsageCategoryCheckSide);

        _ringView = [[UIView alloc] initWithFrame:checkFrame];
        _ringView.userInteractionEnabled = false;
        _ringView.backgroundColor = [UIColor clearColor];
        _ringView.layer.cornerRadius = TGCacheUsageCategoryCheckSide / 2.0f;
        _ringView.layer.borderWidth = 1.5f;
        [self.contentView addSubview:_ringView];

        _fillView = [[UIView alloc] initWithFrame:checkFrame];
        _fillView.userInteractionEnabled = false;
        _fillView.layer.cornerRadius = TGCacheUsageCategoryCheckSide / 2.0f;
        [self.contentView addSubview:_fillView];

        UIBezierPath *checkPath = [UIBezierPath bezierPath];
        [checkPath moveToPoint:CGPointMake(6.5f, 11.5f)];
        [checkPath addLineToPoint:CGPointMake(9.8f, 14.7f)];
        [checkPath addLineToPoint:CGPointMake(15.8f, 8.2f)];
        _checkLayer = [CAShapeLayer layer];
        _checkLayer.frame = checkFrame;
        _checkLayer.path = checkPath.CGPath;
        _checkLayer.fillColor = [UIColor clearColor].CGColor;
        _checkLayer.strokeColor = [UIColor whiteColor].CGColor;
        _checkLayer.lineWidth = 2.0f;
        _checkLayer.lineCap = kCALineCapRound;
        _checkLayer.lineJoin = kCALineJoinRound;
        OGCompatLayerSetContentsScale(_checkLayer, TGScreenScaling());
        [_fillView.layer addSublayer:_checkLayer];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSystemFontOfSize(17.0f);
        [self.contentView addSubview:_titleLabel];

        _percentLabel = [[UILabel alloc] init];
        _percentLabel.backgroundColor = [UIColor clearColor];
        _percentLabel.font = TGSystemFontOfSize(17.0f);
        [self.contentView addSubview:_percentLabel];

        _sizeLabel = [[UILabel alloc] init];
        _sizeLabel.backgroundColor = [UIColor clearColor];
        _sizeLabel.font = TGSystemFontOfSize(17.0f);
        _sizeLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_sizeLabel];

        self.separatorInset = TGCacheUsageCategorySideInset + TGCacheUsageCategoryCheckSide + TGCacheUsageCategoryCheckSpacing;
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _ringView.layer.borderColor = [presentation.pallete.collectionMenuVariantColor colorWithAlphaComponent:0.6f].CGColor;
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _percentLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    _sizeLabel.textColor = presentation.pallete.collectionMenuVariantColor;
}

- (void)setTitle:(NSString *)title sizeText:(NSString *)sizeText percentText:(NSString *)percentText color:(UIColor *)color
{
    _titleLabel.text = title;
    _sizeLabel.text = sizeText;
    _percentLabel.text = percentText;
    _fillView.backgroundColor = color;
    [self setNeedsLayout];
}

- (void)setChecked:(bool)checked animated:(bool)animated
{
    [CATransaction begin];
    [CATransaction setDisableActions:!animated];
    if (animated)
    {
        [CATransaction setAnimationDuration:TGCacheUsageCategoryAnimationDuration];
        [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]];
    }
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    _checkLayer.opacity = checked ? 1.0f : 0.0f;
#else
    _checkLayer.strokeEnd = checked ? 1.0f : 0.0f;
#endif
    [CATransaction commit];

    void (^changes)(void) = ^
    {
        _fillView.alpha = checked ? 1.0f : 0.0f;
        _fillView.transform = checked ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.4f, 0.4f);
    };
    if (animated)
        [UIView animateWithDuration:TGCacheUsageCategoryAnimationDuration delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:changes completion:nil];
    else
        changes();
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect bounds = self.bounds;
    CGFloat classicInset = [TGPresentation classicThemeStyle] ? 10.0f : 0.0f;
    CGFloat left = TGCacheUsageCategorySideInset + classicInset + self.safeAreaInset.left;
    CGFloat right = bounds.size.width - TGCacheUsageCategorySideInset - classicInset - self.safeAreaInset.right;

    CGPoint checkCenter = CGPointMake(left + TGCacheUsageCategoryCheckSide / 2.0f, CGFloor(bounds.size.height / 2.0f));
    _ringView.center = checkCenter;
    _fillView.center = checkCenter;

    CGFloat textLeft = left + TGCacheUsageCategoryCheckSide + TGCacheUsageCategoryCheckSpacing;
    CGFloat labelHeight = 22.0f;
    CGFloat labelY = CGFloor((bounds.size.height - labelHeight) / 2.0f);

    CGFloat sizeWidth = MIN(CGCeil([_sizeLabel.text sizeWithFont:_sizeLabel.font].width), MAX(0.0f, right - textLeft));
    _sizeLabel.frame = CGRectMake(right - sizeWidth, labelY, sizeWidth, labelHeight);

    CGFloat available = MAX(0.0f, CGRectGetMinX(_sizeLabel.frame) - 10.0f - textLeft);
    CGFloat percentWidth = MIN(CGCeil([_percentLabel.text sizeWithFont:_percentLabel.font].width), available);
    CGFloat titleWidth = MIN(CGCeil([_titleLabel.text sizeWithFont:_titleLabel.font].width), MAX(0.0f, available - percentWidth - 6.0f));
    _titleLabel.frame = CGRectMake(textLeft, labelY, titleWidth, labelHeight);
    _percentLabel.frame = CGRectMake(CGRectGetMaxX(_titleLabel.frame) + 6.0f, labelY, percentWidth, labelHeight);
}

@end

@interface TGCacheUsageCategoryCollectionItem ()
{
    NSString *_title;
    UIColor *_color;
    NSString *_sizeText;
    NSString *_percentText;
}

@end

@implementation TGCacheUsageCategoryCollectionItem

- (instancetype)initWithType:(NSInteger)type title:(NSString *)title color:(UIColor *)color sizeText:(NSString *)sizeText percentText:(NSString *)percentText checked:(bool)checked
{
    self = [super init];
    if (self != nil)
    {
        _type = type;
        _title = title;
        _color = color;
        _sizeText = sizeText;
        _percentText = percentText;
        _checked = checked;
        self.deselectAutomatically = true;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGCacheUsageCategoryCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, 44.0f);
}

- (void)bindView:(TGCacheUsageCategoryCollectionItemView *)view
{
    [super bindView:view];
    [view setTitle:_title sizeText:_sizeText percentText:_percentText color:_color];
    [view setChecked:_checked animated:false];
}

- (void)itemSelected:(id)__unused actionTarget
{
    _checked = !_checked;
    [(TGCacheUsageCategoryCollectionItemView *)[self boundView] setChecked:_checked animated:true];
    if (_toggled != nil)
        _toggled(self);
}

@end
