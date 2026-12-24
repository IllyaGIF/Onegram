#import "TGModernUnreadHeaderView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

static UIImage *OGCompatUnreadHeaderGlossImage(void)
{
    static UIImage *glossImage = nil;
    static dispatch_once_t glossToken;
    dispatch_once(&glossToken, ^
    {
        const CGFloat width = 2.0f;
        const CGFloat height = 25.0f;
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(width, height), false, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();

        if (ctx != NULL)
        {
            const CGFloat glossLocations[] = {0.0f, 0.48f, 1.0f};
            OGPlatformDrawGradient(ctx, CGPointZero, CGPointMake(0.0f, height), @[UIColorRGB(0xf8fafc), UIColorRGB(0xdce2e8), UIColorRGB(0xaeb8c2)], glossLocations);
        }

        struct { CGFloat y; int rgb; CGFloat alpha; } lines[] = {
            { 0.0f, 0xffffff, 0.9f },
            { height - 1.0f, 0x7d8995, 1.0f },
            { height - 2.0f, 0xffffff, 0.35f }
        };
        for (size_t i = 0; i < sizeof(lines) / sizeof(lines[0]); i++)
        {
            CGContextSetFillColorWithColor(ctx, UIColorRGBA(lines[i].rgb, lines[i].alpha).CGColor);
            CGContextFillRect(ctx, CGRectMake(0.0f, lines[i].y, width, 1.0f));
        }

        glossImage = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return glossImage;
}

static const CGFloat TGClassicUnreadHeaderTextY = 7.0f;

static UIImage *TGClassicUnreadHeaderBackgroundImage(TGPresentation *presentation)
{
    if (![TGPresentation classicTelegramStyle])
        return OGCompatUnreadHeaderGlossImage();
    return presentation.images.classicUnreadDividerImage;
}

static UIColor *TGClassicUnreadHeaderTextColor(TGPresentation *presentation)
{
    if (![TGPresentation classicTelegramStyle])
        return UIColorRGB(0x43576b);
    return [TGPresentation classicTelegramArtworkStyle] ? UIColorRGB(0x506e8d) : presentation.pallete.chatUnreadTextColor;
}

static CGFloat TGClassicUnreadHeaderShadowAlpha(TGPresentation *presentation)
{
    if (![TGPresentation classicTelegramStyle])
        return 0.9f;
    return presentation.pallete.isDark ? 0.0f : 0.6f;
}

static CGFloat TGUnreadHeaderBackgroundHeight(TGPresentation *presentation)
{
    return [TGPresentation classicTelegramStyle] ? presentation.images.classicUnreadDividerImage.size.height : 25.0f;
}

static CGRect TGClassicUnreadHeaderArrowFrame(UIImage *image, CGFloat containerWidth)
{
    return CGRectMake(containerWidth - image.size.width - 7.0f, 13.0f + TGRetinaPixel, image.size.width, image.size.height);
}

static void OGCompatUnreadHeaderStyleViews(UIImageView *backgroundView, UILabel *label, TGPresentation *presentation)
{
    if ([TGPresentation classicThemeStyle])
    {
        backgroundView.image = TGClassicUnreadHeaderBackgroundImage(presentation);
        label.textColor = TGClassicUnreadHeaderTextColor(presentation);
        label.font = TGBoldSystemFontOfSize(13.0f);
        label.shadowColor = UIColorRGBA(0xffffff, TGClassicUnreadHeaderShadowAlpha(presentation));
        label.shadowOffset = CGSizeMake(0.0f, 1.0f);
    }
    else
    {
        backgroundView.image = presentation.images.chatUnreadBackground;
        label.textColor = presentation.pallete.chatUnreadTextColor;
        label.font = TGSystemFontOfSize(13.0f);
        label.shadowColor = [UIColor clearColor];
        label.shadowOffset = CGSizeZero;
    }
}

static OGConversationAppearance *TGBrandedUnreadHeaderAppearance(void)
{
    if (![TGPresentation brandedIOS6Style])
        return nil;
    OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
    return appearance.unreadHeaderSurfaceStyle != nil ? appearance : nil;
}

static CGRect TGBrandedUnreadHeaderBackgroundFrame(OGConversationAppearance *appearance, CGSize containerSize)
{
    CGFloat inset = appearance.backgroundCardHorizontalInset;
    return CGRectMake(inset, (containerSize.height - appearance.unreadHeaderHeight) / 2.0f, MAX(0.0f, containerSize.width - inset * 2.0f), appearance.unreadHeaderHeight);
}

static CGFloat TGBrandedUnreadHeaderTextY(OGConversationAppearance *appearance, CGSize containerSize, CGFloat textHeight)
{
    CGRect backgroundFrame = TGBrandedUnreadHeaderBackgroundFrame(appearance, containerSize);
    return CGFloor(backgroundFrame.origin.y + (backgroundFrame.size.height - textHeight) / 2.0f + appearance.unreadHeaderTextVerticalOffset);
}

@interface TGModernUnreadHeaderView ()
{
    TGPresentation *_presentation;
    UIImageView *_backgroundView;
    UIImageView *_arrowView;
    UILabel *_labelView;
}

@property (nonatomic, strong) NSString *viewIdentifier;
@property (nonatomic, strong) NSString *viewStateIdentifier;

@end

@implementation TGModernUnreadHeaderView

+ (void)drawHeaderForContainerWidth:(CGFloat)containerWidth inContext:(CGContextRef)context andBindBackgroundToContainer:(UIView *)backgroundContainer atPosition:(CGPoint)position presentation:(TGPresentation *)presentation
{
    OGConversationAppearance *brandedAppearance = TGBrandedUnreadHeaderAppearance();
    if (brandedAppearance != nil)
    {
        CGSize brandedContainerSize = CGSizeMake(containerWidth, 31.0f);
        CGRect brandedBackgroundFrame = TGBrandedUnreadHeaderBackgroundFrame(brandedAppearance, brandedContainerSize);
        UIImageView *brandedBackgroundView = [[UIImageView alloc] initWithImage:[TGPresentation brandedIOS6UnreadHeaderImageForWidth:brandedBackgroundFrame.size.width]];
        brandedBackgroundView.frame = CGRectOffset(brandedBackgroundFrame, position.x, position.y);
        [backgroundContainer addSubview:brandedBackgroundView];

        NSString *brandedText = TGLocalized(@"Conversation.UnreadMessages");
        CGSize brandedTextSize = [brandedText sizeWithFont:brandedAppearance.unreadHeaderFont];
        CGContextSaveGState(context);
        CGContextSetShadowWithColor(context, brandedAppearance.unreadHeaderTextShadowOffset, 0.5f, brandedAppearance.unreadHeaderTextShadowColor.CGColor);
        CGContextSetFillColorWithColor(context, brandedAppearance.unreadHeaderTextColor.CGColor);
        [brandedText drawAtPoint:CGPointMake(CGFloor((containerWidth - brandedTextSize.width) / 2.0f), TGBrandedUnreadHeaderTextY(brandedAppearance, brandedContainerSize, brandedTextSize.height)) withFont:brandedAppearance.unreadHeaderFont];
        CGContextRestoreGState(context);
        return;
    }

    bool glossy = [TGPresentation classicThemeStyle];
    UIImageView *stripView = [[UIImageView alloc] initWithImage:glossy ? TGClassicUnreadHeaderBackgroundImage(presentation) : presentation.images.chatUnreadBackground];
    stripView.frame = CGRectOffset(CGRectMake(0.0f, 3.0f, containerWidth, TGUnreadHeaderBackgroundHeight(presentation)), position.x, position.y);
    [backgroundContainer addSubview:stripView];
    if ([TGPresentation classicTelegramStyle])
    {
        UIImageView *arrowView = [[UIImageView alloc] initWithImage:presentation.images.classicUnreadDividerArrowImage];
        arrowView.frame = CGRectOffset(TGClassicUnreadHeaderArrowFrame(arrowView.image, containerWidth), position.x, position.y);
        [backgroundContainer addSubview:arrowView];
    }

    NSString *text = TGLocalized(@"Conversation.UnreadMessages");
    UIFont *textFont = glossy ? TGBoldSystemFontOfSize(13.0f) : TGSystemFontOfSize(13.0f);
    UIColor *textColor = glossy ? TGClassicUnreadHeaderTextColor(presentation) : presentation.pallete.chatUnreadTextColor;
    CGSize textSize = [text sizeWithFont:textFont];

    CGContextSaveGState(context);
    if (glossy)
        CGContextSetShadowWithColor(context, CGSizeMake(0.0f, 1.0f), 0.0f, UIColorRGBA(0xffffff, TGClassicUnreadHeaderShadowAlpha(presentation)).CGColor);
    CGContextSetFillColorWithColor(context, textColor.CGColor);
    [text drawAtPoint:CGPointMake(CGFloor((containerWidth - textSize.width) / 2) + 1, TGClassicUnreadHeaderTextY + TGRetinaPixel) withFont:textFont];
    CGContextRestoreGState(context);
}

- (id)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:frame];
    if (self)
    {
        self.viewIdentifier = @"_unread";
        
        _presentation = presentation;
        _backgroundView = [[UIImageView alloc] init];
        [self addSubview:_backgroundView];
        
        _arrowView = [[UIImageView alloc] init];
        _arrowView.transform = CGAffineTransformMakeRotation((CGFloat)M_PI);
        [self addSubview:_arrowView];
        
        _labelView = [[UILabel alloc] init];
        _labelView.backgroundColor = [UIColor clearColor];
        OGCompatUnreadHeaderStyleViews(_backgroundView, _labelView, presentation);
        _labelView.text = TGLocalized(@"Conversation.UnreadMessages");
        _labelView.transform = CGAffineTransformMakeRotation((CGFloat)M_PI);
        [_labelView sizeToFit];
        [self addSubview:_labelView];

        [self applyBrandedStyle];
    }
    return self;
}

- (void)applyBrandedStyle
{
    OGConversationAppearance *appearance = TGBrandedUnreadHeaderAppearance();
    if (appearance == nil)
        return;
    _backgroundView.image = nil;
    _labelView.textColor = appearance.unreadHeaderTextColor;
    _labelView.font = appearance.unreadHeaderFont;
    _labelView.shadowColor = appearance.unreadHeaderTextShadowColor;
    _labelView.shadowOffset = appearance.unreadHeaderTextShadowOffset;
    [_labelView sizeToFit];
    [self setNeedsLayout];
}
- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    OGCompatUnreadHeaderStyleViews(_backgroundView, _labelView, presentation);
    [_labelView sizeToFit];
    [self setNeedsLayout];
    [self applyBrandedStyle];
}

- (void)willBecomeRecycled
{
}

- (void)updateAssets
{
}

- (void)layoutSubviews
{
    bool telegramStyle = [TGPresentation classicTelegramStyle];
    _arrowView.image = telegramStyle ? _presentation.images.classicUnreadDividerArrowImage : nil;
    _backgroundView.transform = telegramStyle ? CGAffineTransformMakeRotation((CGFloat)M_PI) : CGAffineTransformIdentity;
    if (telegramStyle)
    {
        CGSize size = self.frame.size;
        CGFloat backgroundHeight = TGUnreadHeaderBackgroundHeight(_presentation);
        CGRect arrowFrame = TGClassicUnreadHeaderArrowFrame(_arrowView.image, size.width);
        CGSize labelSize = _labelView.bounds.size;
        _backgroundView.frame = CGRectMake(0.0f, size.height - 3.0f - backgroundHeight, size.width, backgroundHeight);
        _arrowView.frame = CGRectMake(size.width - CGRectGetMaxX(arrowFrame), size.height - CGRectGetMaxY(arrowFrame), arrowFrame.size.width, arrowFrame.size.height);
        _labelView.frame = CGRectMake(CGFloor((size.width - labelSize.width) / 2.0f), size.height - TGClassicUnreadHeaderTextY - TGRetinaPixel - labelSize.height, labelSize.width, labelSize.height);
        return;
    }
    
    OGConversationAppearance *brandedAppearance = TGBrandedUnreadHeaderAppearance();
    if (brandedAppearance != nil)
    {
        CGRect backgroundFrame = TGBrandedUnreadHeaderBackgroundFrame(brandedAppearance, self.frame.size);
        if (_backgroundView.image == nil || ABS(_backgroundView.image.size.width - backgroundFrame.size.width) > FLT_EPSILON)
            _backgroundView.image = [TGPresentation brandedIOS6UnreadHeaderImageForWidth:backgroundFrame.size.width];
        _backgroundView.frame = backgroundFrame;
        CGRect brandedLabelFrame = _labelView.frame;
        brandedLabelFrame.origin = CGPointMake(CGFloor((self.frame.size.width - brandedLabelFrame.size.width) / 2.0f), self.frame.size.height - TGBrandedUnreadHeaderTextY(brandedAppearance, self.frame.size, brandedLabelFrame.size.height) - brandedLabelFrame.size.height);
        _labelView.frame = brandedLabelFrame;
        return;
    }

    _backgroundView.frame = CGRectMake(0.0f, 3.0f, self.frame.size.width, 25.0f);
    CGRect labelFrame = _labelView.frame;
    labelFrame.origin = CGPointMake(CGFloor((self.frame.size.width - labelFrame.size.width) / 2.0f), 7.0f + TGRetinaPixel);
    _labelView.frame = labelFrame;
}

@end
