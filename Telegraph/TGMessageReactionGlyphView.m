#import "TGMessageReactionGlyphView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMessageReactionsLayout.h"
#import "TGRichMessageInlineImageStore.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

#import <QuartzCore/QuartzCore.h>

static UIImage *TGMessageReactionGlyphPaidImage(CGFloat side)
{
    if (side < 1.0f)
        return nil;
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 8;
    });
    NSNumber *cacheKey = @((NSInteger)CGCeil(side * 2.0f));
    UIImage *cached = [cache objectForKey:cacheKey];
    if (cached != nil)
        return cached;

    UIImage *image = OGPlatformRenderImage(CGSizeMake(side, side), 0.0f, false, ^(CGContextRef context)
    {
        CGPoint center = CGPointMake(side / 2.0f, side / 2.0f + side * 0.04f);
        CGFloat outerRadius = side * 0.47f;
        CGFloat innerRadius = outerRadius * 0.5f;
        CGMutablePathRef path = CGPathCreateMutable();
        for (int index = 0; index < 10; index++)
        {
            CGFloat radius = (index % 2 == 0) ? outerRadius : innerRadius;
            CGFloat angle = (CGFloat)(-M_PI_2 + index * M_PI / 5.0);
            CGPoint point = CGPointMake(center.x + radius * cosf(angle), center.y + radius * sinf(angle));
            if (index == 0)
                CGPathMoveToPoint(path, NULL, point.x, point.y);
            else
                CGPathAddLineToPoint(path, NULL, point.x, point.y);
        }
        CGPathCloseSubpath(path);
        CGContextAddPath(context, path);
        CGContextClip(context);
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGFloat components[8] = { 1.0f, 0.851f, 0.318f, 1.0f, 1.0f, 0.698f, 0.133f, 1.0f };
        CGFloat locations[2] = { 0.0f, 1.0f };
        CGGradientRef gradient = CGGradientCreateWithColorComponents(colorSpace, components, locations, 2);
        CGContextDrawLinearGradient(context, gradient, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, side), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(colorSpace);
        CGPathRelease(path);
    });
    if (image != nil)
        [cache setObject:image forKey:cacheKey];
    return image;
}

@interface TGMessageReactionGlyphView ()
{
    UIImageView *_imageView;
    UILabel *_label;
    UIView *_placeholderView;
    TGMessageReactionItem *_item;
    NSString *_pendingImageKey;
}

@end

@implementation TGMessageReactionGlyphView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];

        _placeholderView = [[UIView alloc] init];
        _placeholderView.hidden = true;
        [self addSubview:_placeholderView];

        _imageView = [[UIImageView alloc] init];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_imageView];

        _label = [[UILabel alloc] init];
        _label.backgroundColor = [UIColor clearColor];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.hidden = true;
        [self addSubview:_label];
    }
    return self;
}

- (void)dealloc
{
    [self stopObservingPendingImage];
}

- (void)stopObservingPendingImage
{
    if (_pendingImageKey == nil)
        return;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
    _pendingImageKey = nil;
}

- (void)setPlaceholderColor:(UIColor *)placeholderColor
{
    _placeholderColor = placeholderColor;
    _placeholderView.backgroundColor = placeholderColor;
}

- (void)setReaction:(NSString *)reaction
{
    if (TGStringCompare(_reaction, reaction))
        return;
    _reaction = [reaction copy];
    _item = [[TGMessageReactionItem itemsWithSummary:_reaction chosenReaction:nil] firstObject];
    [self stopObservingPendingImage];
    [self updateContents];
}

- (void)inlineImageLoaded:(NSNotification *)notification
{
    NSString *loadedKey = notification.userInfo[@"key"];
    __weak TGMessageReactionGlyphView *weakSelf = self;
    TGDispatchOnMainThread(^
    {
        __strong TGMessageReactionGlyphView *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_pendingImageKey == nil || ![loadedKey isEqualToString:strongSelf->_pendingImageKey])
            return;
        [strongSelf stopObservingPendingImage];
        [strongSelf updateContents];
    });
}

- (void)updateContents
{
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    UIImage *image = nil;
    NSString *text = nil;
    bool pending = false;
    if (_item.paid)
        image = TGMessageReactionGlyphPaidImage(side);
    else if (_item.customEmojiId != 0)
    {
        NSString *imageKey = [TGRichMessageInlineImageStore customEmojiKey:_item.customEmojiId];
        image = [TGRichMessageInlineImageStore imageForKey:imageKey];
        if (image == nil)
        {
            pending = true;
            if (_pendingImageKey == nil)
            {
                int64_t documentId = _item.customEmojiId;
                _pendingImageKey = imageKey;
                [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(inlineImageLoaded:) name:TGRichMessageInlineImageLoadedNotification object:nil];
                [TGRichMessageInlineImageStore requestImageForKey:imageKey signalGenerator:^SSignal *
                {
                    return [TGRichMessageInlineImageStore customEmojiImageSignal:documentId];
                }];
            }
        }
    }
    else if (_item.reaction.length != 0)
    {
        image = side >= 1.0f ? TGEmojiImageOfSize(_item.reaction, side) : nil;
        if (image == nil)
            text = _item.reaction;
    }

    _imageView.image = image;
    _imageView.hidden = image == nil;
    _label.text = text;
    _label.font = TGEmojiFontOfSize(MAX(1.0f, CGFloor(side * 0.85f)));
    _label.hidden = text.length == 0;
    _placeholderView.hidden = !pending;
    self.accessibilityLabel = _item.paid ? TGLocalized(@"MessageReactions.PaidReaction") : (_item.customEmojiId != 0 ? TGLocalized(@"MessageReactions.CustomReaction") : _item.reaction);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat side = MIN(bounds.size.width, bounds.size.height);
    CGRect contentFrame = CGRectMake(CGFloor((bounds.size.width - side) / 2.0f), CGFloor((bounds.size.height - side) / 2.0f), side, side);
    bool sideChanged = fabs(_imageView.frame.size.width - side) > FLT_EPSILON;
    _imageView.frame = contentFrame;
    _label.frame = bounds;
    CGFloat placeholderSide = CGFloor(side * 0.5f);
    _placeholderView.frame = CGRectMake(CGFloor((bounds.size.width - placeholderSide) / 2.0f), CGFloor((bounds.size.height - placeholderSide) / 2.0f), placeholderSide, placeholderSide);
    _placeholderView.layer.cornerRadius = placeholderSide / 2.0f;
    if (sideChanged)
        [self updateContents];
}

@end

@implementation TGMessageReactionGlyphButton

- (instancetype)initWithReaction:(NSString *)reaction glyphSide:(CGFloat)glyphSide
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _glyphSide = glyphSide;
        _glyphView = [[TGMessageReactionGlyphView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, glyphSide, glyphSide)];
        _glyphView.reaction = reaction;
        [self addSubview:_glyphView];
        self.accessibilityLabel = _glyphView.accessibilityLabel;
    }
    return self;
}

- (void)setGlyphSide:(CGFloat)glyphSide
{
    _glyphSide = glyphSide;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat side = MIN(_glyphSide, MIN(bounds.size.width, bounds.size.height));
    _glyphView.frame = CGRectMake(CGFloor((bounds.size.width - side) / 2.0f), CGFloor((bounds.size.height - side) / 2.0f), side, side);
}

@end
