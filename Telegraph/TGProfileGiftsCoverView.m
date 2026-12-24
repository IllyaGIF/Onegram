#import "TGProfileGiftsCoverView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>

#import "TGStarGift.h"
#import "TGAnimatedStickerView.h"

static const NSUInteger TGProfileGiftsCoverMaxCount = 6;
static const CGFloat TGProfileGiftsCoverStickerSide = 32.0f;
static const CGFloat TGProfileGiftsCoverGlowSide = 64.0f;
static const CGFloat TGProfileGiftsCoverEdgeInset = 6.0f;
static NSString *const TGProfileGiftsCoverFloatAnimationKey = @"floating";

typedef struct
{
    CGFloat x;
    CGFloat y;
} TGProfileGiftsCoverSlot;

static const TGProfileGiftsCoverSlot TGProfileGiftsCoverSlots[TGProfileGiftsCoverMaxCount] = {
    {-1.86f, 0.62f},
    {2.0f, -0.3f},
    {1.5f, -0.96f},
    {-2.02f, -0.38f},
    {-1.46f, -0.98f},
    {1.92f, 0.66f}
};

static void TGProfileGiftsCoverRGB(int32_t rgb, CGFloat *r, CGFloat *g, CGFloat *b)
{
    *r = ((rgb >> 16) & 0xff) / 255.0f;
    *g = ((rgb >> 8) & 0xff) / 255.0f;
    *b = (rgb & 0xff) / 255.0f;
}

static void TGProfileGiftsCoverAddSparkle(CGContextRef context, CGPoint center, CGFloat radius)
{
    CGFloat waist = radius * 0.22f;
    CGContextMoveToPoint(context, center.x, center.y - radius);
    CGContextAddQuadCurveToPoint(context, center.x + waist, center.y - waist, center.x + radius, center.y);
    CGContextAddQuadCurveToPoint(context, center.x + waist, center.y + waist, center.x, center.y + radius);
    CGContextAddQuadCurveToPoint(context, center.x - waist, center.y + waist, center.x - radius, center.y);
    CGContextAddQuadCurveToPoint(context, center.x - waist, center.y - waist, center.x, center.y - radius);
    CGContextClosePath(context);
}

static UIImage *TGProfileGiftsCoverGlowImage(int32_t rgb)
{
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 32;
    });
    NSNumber *key = @(rgb);
    UIImage *image = [cache objectForKey:key];
    if (image != nil)
        return image;

    CGFloat side = TGProfileGiftsCoverGlowSide;
    CGFloat r = 0.0f, g = 0.0f, b = 0.0f;
    TGProfileGiftsCoverRGB(rgb, &r, &g, &b);

    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGFloat components[] = {
        r, g, b, 0.62f,
        r, g, b, 0.26f,
        r, g, b, 0.0f
    };
    CGFloat locations[] = {0.0f, 0.55f, 1.0f};
    CGGradientRef gradient = CGGradientCreateWithColorComponents(colorSpace, components, locations, 3);
    CGPoint center = CGPointMake(side / 2.0f, side / 2.0f);
    CGContextDrawRadialGradient(context, gradient, center, 0.0f, center, side / 2.0f, kCGGradientDrawsBeforeStartLocation);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colorSpace);

    CGFloat sparkleR = r + (1.0f - r) * 0.6f;
    CGFloat sparkleG = g + (1.0f - g) * 0.6f;
    CGFloat sparkleB = b + (1.0f - b) * 0.6f;
    CGContextSetRGBFillColor(context, sparkleR, sparkleG, sparkleB, 0.85f);
    TGProfileGiftsCoverAddSparkle(context, CGPointMake(side * 0.17f, side * 0.66f), 3.2f);
    TGProfileGiftsCoverAddSparkle(context, CGPointMake(side * 0.8f, side * 0.24f), 2.6f);
    TGProfileGiftsCoverAddSparkle(context, CGPointMake(side * 0.86f, side * 0.74f), 2.0f);
    TGProfileGiftsCoverAddSparkle(context, CGPointMake(side * 0.27f, side * 0.18f), 1.8f);
    CGContextFillPath(context);

    image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (image != nil)
        [cache setObject:image forKey:key];
    return image;
}

@interface TGProfileGiftsCoverItemView : UIControl
{
    UIImageView *_glowView;
    TGAnimatedStickerView *_stickerView;
    bool _stickerPlayed;
}

@property (nonatomic, strong) TGSavedStarGift *savedGift;
@property (nonatomic) NSUInteger slotIndex;

- (instancetype)initWithSavedGift:(TGSavedStarGift *)savedGift;

@end

@implementation TGProfileGiftsCoverItemView

- (instancetype)initWithSavedGift:(TGSavedStarGift *)savedGift
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, TGProfileGiftsCoverGlowSide, TGProfileGiftsCoverGlowSide)];
    if (self != nil)
    {
        _savedGift = savedGift;
        TGStarGift *gift = savedGift.gift;
        self.exclusiveTouch = true;
        self.accessibilityLabel = gift.title;

        _glowView = [[UIImageView alloc] initWithFrame:self.bounds];
        _glowView.userInteractionEnabled = false;
        _glowView.image = gift.hasBackdrop ? TGProfileGiftsCoverGlowImage(gift.backdropCenterColor) : nil;
        [self addSubview:_glowView];

        CGFloat stickerOrigin = CGFloor((TGProfileGiftsCoverGlowSide - TGProfileGiftsCoverStickerSide) / 2.0f);
        _stickerView = [[TGAnimatedStickerView alloc] initWithFrame:CGRectMake(stickerOrigin, stickerOrigin, TGProfileGiftsCoverStickerSide, TGProfileGiftsCoverStickerSide)];
        _stickerView.userInteractionEnabled = false;
        _stickerView.loops = false;
        _stickerView.usesSourceFrameRate = true;
        _stickerView.restsOnLastFrame = true;
        [self addSubview:_stickerView];

        TGDocumentMediaAttachment *sticker = gift.sticker;
        if (sticker != nil)
            [_stickerView setDocument:sticker placeholderUri:[TGAnimatedStickerView placeholderUriForDocument:sticker size:CGSizeMake(TGProfileGiftsCoverStickerSide * 2.0f, TGProfileGiftsCoverStickerSide * 2.0f)]];
    }
    return self;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    CGFloat radius = TGProfileGiftsCoverStickerSide / 2.0f + 8.0f;
    CGFloat dx = point.x - self.bounds.size.width / 2.0f;
    CGFloat dy = point.y - self.bounds.size.height / 2.0f;
    return dx * dx + dy * dy <= radius * radius;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    _stickerView.alpha = highlighted ? 0.6f : 1.0f;
}

- (void)updateFloatingAnimation
{
    if (self.window == nil || [self.layer animationForKey:TGProfileGiftsCoverFloatAnimationKey] != nil)
        return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    animation.fromValue = @(-2.5f);
    animation.toValue = @(2.5f);
    animation.duration = 2.2 + 0.37 * (double)(_slotIndex % 4);
    animation.autoreverses = true;
    animation.repeatCount = HUGE_VALF;
    animation.removedOnCompletion = false;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    animation.timeOffset = animation.duration * 0.45 * (double)_slotIndex;
    [self.layer addAnimation:animation forKey:TGProfileGiftsCoverFloatAnimationKey];
}

- (void)updateStickerPlayback
{
    bool visible = self.window != nil && !self.hidden;
    if (!visible)
    {
        _stickerView.playing = false;
        return;
    }
    if (!_stickerPlayed)
    {
        _stickerPlayed = true;
        [_stickerView restart];
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window == nil)
        _stickerPlayed = false;
    [self updateStickerPlayback];
    [self updateFloatingAnimation];
}

@end

@interface TGProfileGiftsCoverView ()
{
    NSArray *_itemViews;
    CGRect _avatarFrame;
}

@end

@implementation TGProfileGiftsCoverView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = false;
        _itemViews = @[];
    }
    return self;
}

- (NSString *)identityForGift:(TGSavedStarGift *)savedGift
{
    TGStarGift *gift = savedGift.gift;
    return gift.slug.length != 0 ? gift.slug : [[NSString alloc] initWithFormat:@"%lld:%lld", gift.giftId, savedGift.savedId];
}

- (bool)hasSameGifts:(NSArray *)gifts
{
    if (gifts.count != _gifts.count)
        return false;
    for (NSUInteger index = 0; index < gifts.count; index++)
    {
        TGSavedStarGift *lhs = gifts[index];
        TGSavedStarGift *rhs = _gifts[index];
        if (![[self identityForGift:lhs] isEqualToString:[self identityForGift:rhs]])
            return false;
        if (lhs.gift.backdropCenterColor != rhs.gift.backdropCenterColor || lhs.gift.sticker.documentId != rhs.gift.sticker.documentId)
            return false;
    }
    return true;
}

- (void)setGifts:(NSArray *)gifts
{
    NSArray *displayed = gifts.count > TGProfileGiftsCoverMaxCount ? [gifts subarrayWithRange:NSMakeRange(0, TGProfileGiftsCoverMaxCount)] : (gifts ?: @[]);
    if ([self hasSameGifts:displayed])
    {
        _gifts = displayed;
        for (NSUInteger index = 0; index < _itemViews.count; index++)
            ((TGProfileGiftsCoverItemView *)_itemViews[index]).savedGift = displayed[index];
        return;
    }

    bool appearing = _gifts.count == 0 && displayed.count != 0 && self.window != nil;
    _gifts = displayed;
    for (UIView *view in _itemViews)
        [view removeFromSuperview];

    NSMutableArray *itemViews = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < displayed.count; index++)
    {
        TGProfileGiftsCoverItemView *itemView = [[TGProfileGiftsCoverItemView alloc] initWithSavedGift:displayed[index]];
        itemView.slotIndex = index;
        [itemView addTarget:self action:@selector(itemPressed:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:itemView];
        [itemViews addObject:itemView];
    }
    _itemViews = itemViews;
    [self layoutItems];

    if (appearing)
    {
        for (UIView *itemView in _itemViews)
        {
            itemView.alpha = 0.0f;
            itemView.transform = CGAffineTransformMakeScale(0.4f, 0.4f);
        }
        [UIView animateWithDuration:0.3 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^
        {
            for (UIView *itemView in _itemViews)
            {
                itemView.alpha = 1.0f;
                itemView.transform = CGAffineTransformIdentity;
            }
        } completion:nil];
    }
}

- (void)itemPressed:(TGProfileGiftsCoverItemView *)itemView
{
    if (_giftPressed != nil && itemView.savedGift != nil)
        _giftPressed(itemView.savedGift);
}

- (void)layoutAroundAvatarFrame:(CGRect)avatarFrame
{
    _avatarFrame = avatarFrame;
    [self layoutItems];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self layoutItems];
}

- (void)layoutItems
{
    if (_itemViews.count == 0 || CGRectIsEmpty(_avatarFrame))
        return;
    CGSize size = self.bounds.size;
    CGFloat radius = _avatarFrame.size.width / 2.0f;
    CGPoint avatarCenter = CGPointMake(CGRectGetMidX(_avatarFrame), CGRectGetMidY(_avatarFrame));
    CGFloat stickerHalf = TGProfileGiftsCoverStickerSide / 2.0f;
    CGFloat minX = stickerHalf + TGProfileGiftsCoverEdgeInset;
    CGFloat maxX = MAX(minX, size.width - stickerHalf - TGProfileGiftsCoverEdgeInset);
    CGFloat minY = stickerHalf + 2.0f;
    for (TGProfileGiftsCoverItemView *itemView in _itemViews)
    {
        TGProfileGiftsCoverSlot slot = TGProfileGiftsCoverSlots[itemView.slotIndex % TGProfileGiftsCoverMaxCount];
        CGFloat x = MIN(maxX, MAX(minX, avatarCenter.x + slot.x * radius));
        CGFloat y = MAX(minY, avatarCenter.y + slot.y * radius);
        CGAffineTransform transform = itemView.transform;
        itemView.transform = CGAffineTransformIdentity;
        itemView.center = CGPointMake(CGFloor(x), CGFloor(y));
        itemView.transform = transform;
    }
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *result = [super hitTest:point withEvent:event];
    return result == self ? nil : result;
}

@end
