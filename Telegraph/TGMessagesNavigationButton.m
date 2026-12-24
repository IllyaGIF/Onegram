#import "TGMessagesNavigationButton.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const CGFloat TGMessagesNavigationButtonHeight = 44.0f;
static const CGFloat TGMessagesNavigationButtonEdgeInset = 3.0f;
static const CGFloat TGMessagesNavigationButtonTouchInset = 8.0f;
static const CGFloat TGMessagesNavigationButtonFontSize = 17.0f;
static const CGFloat TGMessagesNavigationButtonIndicatorSpacing = 6.0f;
static const CGFloat TGMessagesNavigationButtonHighlightedAlpha = 0.3f;

static UIImage *TGMessagesNavigationButtonIndicatorImage(UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(13.0f, 21.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 2.65f);
    CGContextSetLineJoin(context, kCGLineJoinMiter);
    CGContextMoveToPoint(context, 11.75f, 1.1f);
    CGContextAddLineToPoint(context, 2.1f, 10.5f);
    CGContextAddLineToPoint(context, 11.75f, 19.9f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGMessagesNavigationButton ()
{
    TGMessagesNavigationButtonPlacement _placement;
    CGSize _captionSize;
    CGSize _indicatorSize;
}

@end

@implementation TGMessagesNavigationButton

+ (bool)isRequired
{
    return iosMajorVersion() < 7 && [TGPresentation messagesStyle] && ![TGPresentation glossyMessagesStyle];
}

+ (CGFloat)captionTopForHeight:(CGFloat)captionHeight inBarHeight:(CGFloat)barHeight
{
    return CGFloor((barHeight - captionHeight) / 2.0f) - 1.0f;
}

- (instancetype)initWithPlacement:(TGMessagesNavigationButtonPlacement)placement caption:(NSString *)caption emphasized:(bool)emphasized
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _placement = placement;
        self.exclusiveTouch = true;
        self.adjustsImageWhenHighlighted = false;
        self.titleLabel.font = emphasized ? TGBoldSystemFontOfSize(TGMessagesNavigationButtonFontSize) : TGSystemFontOfSize(TGMessagesNavigationButtonFontSize);
        self.titleLabel.lineBreakMode = NSLineBreakByClipping;
        [self updateColors];
        self.caption = caption;
    }
    return self;
}

- (void)updateColors
{
    UIColor *color = TGPresentation.current.pallete.navigationButtonColor;
    [self setTitleColor:color forState:UIControlStateNormal];
    if (_placement == TGMessagesNavigationButtonPlacementBack)
    {
        UIImage *indicatorImage = TGMessagesNavigationButtonIndicatorImage(color);
        _indicatorSize = indicatorImage.size;
        [self setImage:indicatorImage forState:UIControlStateNormal];
    }
}

- (void)setCaption:(NSString *)caption
{
    if (TGStringCompare(_caption, caption))
        return;
    _caption = [caption copy];
    self.accessibilityLabel = caption;
    CGSize captionSize = [caption sizeWithFont:self.titleLabel.font];
    _captionSize = CGSizeMake(CGCeil(captionSize.width), CGCeil(captionSize.height));
    [self setTitle:caption forState:UIControlStateNormal];

    CGRect frame = self.frame;
    frame.size = CGSizeMake(TGMessagesNavigationButtonEdgeInset + [self indicatorAreaWidth] + _captionSize.width, TGMessagesNavigationButtonHeight);
    self.frame = frame;
    [self setNeedsLayout];
}

- (CGFloat)indicatorAreaWidth
{
    return _indicatorSize.width > FLT_EPSILON ? _indicatorSize.width + TGMessagesNavigationButtonIndicatorSpacing : 0.0f;
}

- (CGRect)titleRectForContentRect:(CGRect)contentRect
{
    CGFloat originX = _placement == TGMessagesNavigationButtonPlacementTrailing ? 0.0f : TGMessagesNavigationButtonEdgeInset + [self indicatorAreaWidth];
    return CGRectMake(originX, [TGMessagesNavigationButton captionTopForHeight:_captionSize.height inBarHeight:contentRect.size.height], _captionSize.width, _captionSize.height);
}

- (CGRect)imageRectForContentRect:(CGRect)contentRect
{
    return CGRectMake(TGMessagesNavigationButtonEdgeInset, TGScreenPixelFloor((contentRect.size.height - _indicatorSize.height) / 2.0f), _indicatorSize.width, _indicatorSize.height);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    return CGRectContainsPoint(CGRectInset(self.bounds, -TGMessagesNavigationButtonTouchInset, 0.0f), point);
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    CGFloat alpha = highlighted ? TGMessagesNavigationButtonHighlightedAlpha : 1.0f;
    self.titleLabel.alpha = alpha;
    self.imageView.alpha = alpha;
}

@end
