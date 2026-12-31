#import "TGMessagesBubbleView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

#import "TGMessagesPresentationPallete.h"

@interface TGMessagesBubbleView ()
{
    UIImage *_bubbleImage;
    UIView *_shapeView;
    UIImageView *_gradientView;
}

- (void)updateGradientFrame;

@end

@implementation TGMessagesBubbleView

static CFMutableSetRef TGMessagesVisibleBubbleViews(void)
{
    static CFMutableSetRef views = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        views = CFSetCreateMutable(NULL, 0, NULL);
    });
    return views;
}

static void TGMessagesUpdateBubbleGradient(const void *value, __unused void *context)
{
    [(__bridge TGMessagesBubbleView *)value updateGradientFrame];
}

+ (void)updateGradients
{
    CFSetApplyFunction(TGMessagesVisibleBubbleViews(), &TGMessagesUpdateBubbleGradient, NULL);
}

+ (UIImage *)gradientImageWithColors:(NSArray *)gradientColors
{
    static NSCache *images = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        images = [[NSCache alloc] init];
        images.countLimit = 4;
    });
    NSString *key = [[NSString alloc] initWithFormat:@"%06x:%06x", TGColorHexCode(gradientColors[0]), TGColorHexCode(gradientColors[1])];
    UIImage *image = [images objectForKey:key];
    if (image == nil)
    {
        CGSize size = CGSizeMake(1.0f, 480.0f);
        UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        NSArray *colors = @[(id)((UIColor *)gradientColors[0]).CGColor, (id)((UIColor *)gradientColors[1]).CGColor];
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(context, gradient, CGPointZero, CGPointMake(0.0f, size.height), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(colorSpace);
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        if (image != nil)
            [images setObject:image forKey:key];
    }
    return image;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil && [CALayer instancesRespondToSelector:@selector(setMask:)] && [CALayer instancesRespondToSelector:@selector(setContentsCenter:)])
    {
        _shapeView = [[UIView alloc] initWithFrame:self.bounds];
        _gradientColors = @[[TGMessagesPresentationPallete gradientTopColor], [TGMessagesPresentationPallete gradientBottomColor]];
        _gradientView = [[UIImageView alloc] initWithImage:[TGMessagesBubbleView gradientImageWithColors:_gradientColors]];
        _gradientView.hidden = true;
        [self addSubview:_gradientView];
        _displaysGradient = true;
    }
    return self;
}

- (void)dealloc
{
    CFSetRemoveValue(TGMessagesVisibleBubbleViews(), (__bridge const void *)self);
}

- (UIImage *)image
{
    return _bubbleImage;
}

- (void)setImage:(UIImage *)image
{
    _bubbleImage = image;
    [self updateContents];
}

- (void)setGradientColors:(NSArray *)gradientColors
{
    if (gradientColors.count < 2 || [_gradientColors isEqualToArray:gradientColors])
        return;
    _gradientColors = gradientColors;
    _gradientView.image = [TGMessagesBubbleView gradientImageWithColors:gradientColors];
}

- (void)setDisplaysGradient:(bool)displaysGradient
{
    displaysGradient = displaysGradient && _gradientView != nil;
    if (_displaysGradient == displaysGradient)
        return;
    _displaysGradient = displaysGradient;
    [self updateContents];
}

- (void)updateContents
{
    bool masksGradient = _displaysGradient && _bubbleImage != nil;
    [super setImage:_displaysGradient ? nil : _bubbleImage];
    _gradientView.hidden = !masksGradient;
    if (_shapeView == nil)
        return;

    CALayer *shapeLayer = _shapeView.layer;
    if (!masksGradient)
    {
        self.layer.mask = nil;
        shapeLayer.contents = nil;
        return;
    }

    CGSize size = _bubbleImage.size;
    if ([shapeLayer respondsToSelector:@selector(setContentsScale:)])
        shapeLayer.contentsScale = _bubbleImage.scale;
    shapeLayer.contentsCenter = CGRectMake(_bubbleImage.leftCapWidth / size.width, _bubbleImage.topCapHeight / size.height, 1.0f / size.width, 1.0f / size.height);
    shapeLayer.contents = (__bridge id)_bubbleImage.CGImage;
    if (self.layer.mask != shapeLayer)
        self.layer.mask = shapeLayer;
    [self updateGradientFrame];
}

- (void)updateGradientFrame
{
    if (_gradientView == nil || _gradientView.hidden)
        return;

    CGRect bounds = self.bounds;
    if (!CGRectEqualToRect(_shapeView.frame, bounds))
        _shapeView.frame = bounds;

    UIView *referenceView = self;
    while (referenceView.superview != nil && ![referenceView.superview isKindOfClass:[UIWindow class]])
        referenceView = referenceView.superview;

    CGRect referenceFrame = [self convertRect:referenceView.bounds fromView:referenceView];
    CGRect gradientFrame = CGRectMake(0.0f, referenceFrame.origin.y, bounds.size.width, referenceFrame.size.height);
    if (!CGRectEqualToRect(_gradientView.frame, gradientFrame))
        _gradientView.frame = gradientFrame;
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    [self updateGradientFrame];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self updateGradientFrame];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil)
        CFSetAddValue(TGMessagesVisibleBubbleViews(), (__bridge const void *)self);
    else
        CFSetRemoveValue(TGMessagesVisibleBubbleViews(), (__bridge const void *)self);
    [self updateGradientFrame];
}

@end
