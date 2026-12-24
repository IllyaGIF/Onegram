#import "TGWalletReceiveView.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"

#import <QuartzCore/QuartzCore.h>

#import "TGQRCodeImage.h"
#import "TGWalletCard.h"
#import "TGWalletCardView.h"

static const CGFloat TGWalletReceiveTopInset = 30.0f;
static const CGFloat TGWalletReceiveBottomInset = 12.0f;
static const CGFloat TGWalletReceiveQrAreaWidth = 288.0f;
static const CGFloat TGWalletReceiveQrAreaHeight = 302.0f;
static const CGFloat TGWalletReceiveQrCardWidth = 212.0f;
static const CGFloat TGWalletReceiveQrCardHeight = 244.0f;
static const CGFloat TGWalletReceiveQrCardTop = 22.0f;
static const CGFloat TGWalletReceiveQrSide = 164.0f;
static const CGFloat TGWalletReceiveRingOutset = 12.0f;
static const CGFloat TGWalletReceiveRingRadius = 32.0f;
static const CGFloat TGWalletReceiveRingSpeed = 24.0f;

#define TGWalletBlueColor UIColorRGB(0x129eea)
#define TGWalletSheetBlueColor UIColorRGB(0x088fee)
#define TGWalletBlueLightColor UIColorRGB(0x45b8f7)

static UIImage *TGWalletReceiveCloseImage(void)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24.0f, 24.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 2.0f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextMoveToPoint(context, 6.0f, 6.0f);
    CGContextAddLineToPoint(context, 18.0f, 18.0f);
    CGContextMoveToPoint(context, 18.0f, 6.0f);
    CGContextAddLineToPoint(context, 6.0f, 18.0f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGWalletReceiveCopyImage(UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(14.0f, 14.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.4f);
    CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(4.2f, 4.2f, 8.6f, 8.6f) cornerRadius:2.0f].CGPath);
    CGContextStrokePath(context);
    CGContextMoveToPoint(context, 9.8f, 1.2f);
    CGContextAddLineToPoint(context, 3.2f, 1.2f);
    CGContextAddArcToPoint(context, 1.2f, 1.2f, 1.2f, 3.2f, 2.0f);
    CGContextAddLineToPoint(context, 1.2f, 9.8f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGWalletReceiveCheckImage(UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(16.0f, 16.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.6f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, 3.0f, 8.5f);
    CGContextAddLineToPoint(context, 6.5f, 12.0f);
    CGContextAddLineToPoint(context, 13.0f, 4.5f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static TGModernButton *TGWalletReceivePillButton(NSString *title, UIImage *icon)
{
    TGModernButton *button = [[TGModernButton alloc] init];
    button.backgroundColor = UIColorRGB(0xf0f9fe);
    button.layer.cornerRadius = 14.0f;
    button.titleLabel.font = TGMediumSystemFontOfSize(14.0f);
    button.adjustsImageWhenHighlighted = false;
    [button setTitleColor:TGWalletBlueColor];
    [button setTitle:title forState:UIControlStateNormal];
    if (icon != nil)
    {
        [button setImage:icon forState:UIControlStateNormal];
        button.titleEdgeInsets = UIEdgeInsetsMake(0.0f, 4.0f, 0.0f, -4.0f);
    }
    return button;
}

static CGSize TGWalletReceivePillSize(TGModernButton *button, bool hasIcon)
{
    CGFloat textWidth = CGCeil([[button titleForState:UIControlStateNormal] sizeWithFont:button.titleLabel.font].width);
    CGFloat width = textWidth + (hasIcon ? 10.0f + 14.0f + 4.0f + 12.0f : 24.0f);
    return CGSizeMake(width, 28.0f);
}

@interface TGWalletAddressRingView : UIView
{
    NSString *_ringText;
    NSArray *_glyphImages;
    CGFloat *_advances;
    NSUInteger _glyphCount;
    CGFloat _advanceScale;
    CGFloat _perimeter;
    CGFloat _addressWidth;
    CGFloat _offset;
    CGFloat _ascender;
    CGSize _layoutSize;
    NSString *_address;
    NSTimer *_timer;
    CFAbsoluteTime _lastTick;
    CFAbsoluteTime _perfWindowStart;
    int _perfDraws;
    double _perfDrawTotal;
    double _perfDrawMax;
}

- (instancetype)initWithAddress:(NSString *)address;

@end

@implementation TGWalletAddressRingView

- (instancetype)initWithAddress:(NSString *)address
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;
        NSString *text = [[address uppercaseString] stringByReplacingOccurrencesOfString:@"_" withString:@" "];
        text = [text stringByReplacingOccurrencesOfString:@"-" withString:@" "];
        _address = [text stringByAppendingString:@"   ·   "];
    }
    return self;
}

- (void)dealloc
{
    [_timer invalidate];
    if (_advances != NULL)
        free(_advances);
}

- (CGRect)ringRect
{
    CGFloat width = self.bounds.size.width;
    return CGRectMake((width - TGWalletReceiveQrCardWidth) / 2.0f - TGWalletReceiveRingOutset, TGWalletReceiveQrCardTop - TGWalletReceiveRingOutset, TGWalletReceiveQrCardWidth + TGWalletReceiveRingOutset * 2.0f, TGWalletReceiveQrCardHeight + TGWalletReceiveRingOutset * 2.0f);
}

- (void)rebuildIfNeeded
{
    CGSize size = self.bounds.size;
    if (CGSizeEqualToSize(size, _layoutSize) || size.width < 1.0f)
        return;
    _layoutSize = size;

    CGRect rect = [self ringRect];
    CGFloat radius = TGWalletReceiveRingRadius;
    _perimeter = 2.0f * (rect.size.width - radius * 2.0f) + 2.0f * (rect.size.height - radius * 2.0f) + (CGFloat)(2.0 * M_PI) * radius;

    UIFont *font = TGWalletMonospaceFont(12.0f, false);
    _ascender = font.ascender;
    CGFloat naturalAddressWidth = MAX(1.0f, [_address sizeWithFont:font].width);
    NSInteger repetitions = MAX((NSInteger)1, (NSInteger)round(_perimeter / naturalAddressWidth));
    NSMutableString *text = [[NSMutableString alloc] init];
    for (NSInteger index = 0; index < repetitions; index++)
        [text appendString:_address];
    _ringText = text;

    if (_advances != NULL)
        free(_advances);
    _glyphCount = _ringText.length;
    _advances = (CGFloat *)calloc(MAX((NSUInteger)1, _glyphCount), sizeof(CGFloat));
    NSMutableDictionary *imageCache = [[NSMutableDictionary alloc] init];
    NSMutableArray *images = [[NSMutableArray alloc] initWithCapacity:_glyphCount];
    UIColor *color = UIColorRGB(0x0072ce);
    CGFloat naturalRingWidth = 0.0f;
    for (NSUInteger index = 0; index < _glyphCount; index++)
    {
        NSString *glyph = [_ringText substringWithRange:NSMakeRange(index, 1)];
        CGSize glyphSize = [glyph sizeWithFont:font];
        _advances[index] = glyphSize.width;
        naturalRingWidth += glyphSize.width;
        id image = [imageCache objectForKey:glyph];
        if (image == nil)
        {
            if ([glyph isEqualToString:@" "] || glyphSize.width < 0.5f)
            {
                image = [NSNull null];
            }
            else
            {
                UIGraphicsBeginImageContextWithOptions(CGSizeMake(CGCeil(glyphSize.width), CGCeil(glyphSize.height)), false, 0.0f);
                CGContextSetFillColorWithColor(UIGraphicsGetCurrentContext(), color.CGColor);
                [glyph drawAtPoint:CGPointZero withFont:font];
                image = UIGraphicsGetImageFromCurrentImageContext();
                UIGraphicsEndImageContext();
                if (image == nil)
                    image = [NSNull null];
            }
            [imageCache setObject:image forKey:glyph];
        }
        [images addObject:image];
    }
    _glyphImages = images;
    _advanceScale = naturalRingWidth > 0.0f ? _perimeter / naturalRingWidth : 1.0f;
    _addressWidth = _perimeter / repetitions;
    _offset = 0.0f;
}

- (void)pointAtDistance:(CGFloat)distance rect:(CGRect)rect position:(CGPoint *)position angle:(CGFloat *)angle
{
    CGFloat radius = TGWalletReceiveRingRadius;
    CGFloat horizontal = rect.size.width - radius * 2.0f;
    CGFloat vertical = rect.size.height - radius * 2.0f;
    CGFloat arc = (CGFloat)M_PI_2 * radius;
    CGFloat minX = CGRectGetMinX(rect), minY = CGRectGetMinY(rect), maxX = CGRectGetMaxX(rect), maxY = CGRectGetMaxY(rect);

    CGFloat lengths[8] = {horizontal, arc, vertical, arc, horizontal, arc, vertical, arc};
    int segment = 0;
    while (segment < 8 && distance > lengths[segment])
    {
        distance -= lengths[segment];
        segment++;
    }
    if (segment >= 8)
    {
        segment = 7;
        distance = lengths[7];
    }
    CGFloat t = lengths[segment] > 0.0f ? distance / lengths[segment] : 0.0f;
    switch (segment)
    {
        case 0:
            *position = CGPointMake(minX + radius + horizontal * t, minY);
            *angle = 0.0f;
            break;
        case 2:
            *position = CGPointMake(maxX, minY + radius + vertical * t);
            *angle = (CGFloat)M_PI_2;
            break;
        case 4:
            *position = CGPointMake(maxX - radius - horizontal * t, maxY);
            *angle = (CGFloat)M_PI;
            break;
        case 6:
            *position = CGPointMake(minX, maxY - radius - vertical * t);
            *angle = (CGFloat)(-M_PI_2);
            break;
        default:
        {
            CGPoint center;
            CGFloat startAngle;
            if (segment == 1)
            {
                center = CGPointMake(maxX - radius, minY + radius);
                startAngle = (CGFloat)(-M_PI_2);
            }
            else if (segment == 3)
            {
                center = CGPointMake(maxX - radius, maxY - radius);
                startAngle = 0.0f;
            }
            else if (segment == 5)
            {
                center = CGPointMake(minX + radius, maxY - radius);
                startAngle = (CGFloat)M_PI_2;
            }
            else
            {
                center = CGPointMake(minX + radius, minY + radius);
                startAngle = (CGFloat)M_PI;
            }
            CGFloat theta = startAngle + (CGFloat)M_PI_2 * t;
            *position = CGPointMake(center.x + radius * (CGFloat)cos(theta), center.y + radius * (CGFloat)sin(theta));
            *angle = theta + (CGFloat)M_PI_2;
            break;
        }
    }
}

- (void)drawRect:(CGRect)__unused rect
{
    CFAbsoluteTime perfStart = CFAbsoluteTimeGetCurrent();
    [self rebuildIfNeeded];
    if (_glyphCount == 0 || _perimeter <= 0.0f)
        return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect ringRect = [self ringRect];
    CGFloat characterOffset = 0.0f;
    for (NSUInteger index = 0; index < _glyphCount; index++)
    {
        CGFloat advance = _advances[index] * _advanceScale;
        id image = [_glyphImages objectAtIndex:index];
        if ([image isKindOfClass:[UIImage class]])
        {
            CGFloat distance = (CGFloat)fmod(characterOffset + advance / 2.0f - _offset, _perimeter);
            if (distance < 0.0f)
                distance += _perimeter;
            CGPoint position = CGPointZero;
            CGFloat angle = 0.0f;
            [self pointAtDistance:distance rect:ringRect position:&position angle:&angle];
            CGContextSaveGState(context);
            CGContextTranslateCTM(context, position.x, position.y);
            CGContextRotateCTM(context, angle);
            UIImage *glyphImage = image;
            [glyphImage drawAtPoint:CGPointMake(-_advances[index] / 2.0f, 3.0f - _ascender)];
            CGContextRestoreGState(context);
        }
        characterOffset += advance;
    }
    double perfDraw = CFAbsoluteTimeGetCurrent() - perfStart;
    _perfDraws++;
    _perfDrawTotal += perfDraw;
    _perfDrawMax = MAX(_perfDrawMax, perfDraw);
    if (_perfWindowStart <= 0.0)
        _perfWindowStart = perfStart;
    else if (perfStart - _perfWindowStart >= 1.0)
    {
        OGPlatformDiagnosticLog(@"[WalletPerf] receive ring draws=%d avg=%.2fms max=%.2fms glyphs=%d", _perfDraws, _perfDrawTotal / _perfDraws * 1000.0, _perfDrawMax * 1000.0, (int)_glyphCount);
        _perfWindowStart = perfStart;
        _perfDraws = 0;
        _perfDrawTotal = 0.0;
        _perfDrawMax = 0.0;
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil && _timer == nil)
    {
        _lastTick = CFAbsoluteTimeGetCurrent();
        _timer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(tick) interval:1.0 / 30.0 repeat:true];
    }
    else if (self.window == nil)
    {
        [_timer invalidate];
        _timer = nil;
    }
}

- (void)tick
{
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    CGFloat delta = (CGFloat)MIN(0.25, MAX(0.0, now - _lastTick));
    _lastTick = now;
    if (_addressWidth <= 0.0f)
    {
        [self setNeedsDisplay];
        return;
    }
    _offset = (CGFloat)fmod(_offset + TGWalletReceiveRingSpeed * delta, _addressWidth);
    [self setNeedsDisplay];
}

@end

@interface TGWalletAddressGridView : UIView
{
    NSArray *_groups;
}

- (instancetype)initWithAddress:(NSString *)address;

@end

@implementation TGWalletAddressGridView

- (instancetype)initWithAddress:(NSString *)address
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;
        self.contentMode = UIViewContentModeRedraw;
        _groups = TGWalletAddressGroups([address stringByReplacingOccurrencesOfString:@" " withString:@""]);
        self.isAccessibilityElement = true;
        self.accessibilityLabel = address;
    }
    return self;
}

- (void)drawRect:(CGRect)__unused rect
{
    if (_groups.count == 0)
        return;
    CGSize size = self.bounds.size;
    NSUInteger lineCount = MIN((NSUInteger)4, (_groups.count + 2) / 3);
    UIFont *font = TGWalletMonospaceFont(18.0f, false);
    CGFloat lineHeight = CGCeil(font.ascender - font.descender);
    CGFloat spaceWidth = [@" " sizeWithFont:font].width;
    CGFloat maxLineWidth = 0.0f;
    for (NSUInteger line = 0; line < lineCount; line++)
    {
        CGFloat lineWidth = 0.0f;
        for (NSUInteger index = line * 3; index < MIN(_groups.count, line * 3 + 3); index++)
            lineWidth += (index > line * 3 ? spaceWidth : 0.0f) + [[_groups objectAtIndex:index] sizeWithFont:font].width;
        maxLineWidth = MAX(maxLineWidth, lineWidth);
    }
    if (maxLineWidth > size.width && maxLineWidth > 0.0f)
    {
        font = TGWalletMonospaceFont(18.0f * size.width / maxLineWidth, false);
        lineHeight = CGCeil(font.ascender - font.descender);
        spaceWidth = [@" " sizeWithFont:font].width;
    }
    CGFloat y = CGFloor((size.height - lineHeight * lineCount) / 2.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    for (NSUInteger line = 0; line < lineCount; line++)
    {
        CGFloat lineWidth = 0.0f;
        for (NSUInteger index = line * 3; index < MIN(_groups.count, line * 3 + 3); index++)
            lineWidth += (index > line * 3 ? spaceWidth : 0.0f) + [[_groups objectAtIndex:index] sizeWithFont:font].width;
        CGFloat x = CGFloor((size.width - lineWidth) / 2.0f);
        for (NSUInteger index = line * 3; index < MIN(_groups.count, line * 3 + 3); index++)
        {
            if (index > line * 3)
                x += spaceWidth;
            NSString *group = [_groups objectAtIndex:index];
            CGContextSetFillColorWithColor(context, (index % 2 == 1) ? UIColorRGB(0x8e8e93).CGColor : [UIColor blackColor].CGColor);
            [group drawAtPoint:CGPointMake(x, y) withFont:font];
            x += [group sizeWithFont:font].width;
        }
        y += lineHeight;
    }
}

@end

@interface TGWalletReceiveView ()
{
    NSString *_address;
    bool _isOwnWallet;

    CAGradientLayer *_gradientLayer;
    TGModernButton *_closeButton;
    UIView *_qrAreaView;
    TGWalletAddressRingView *_ringView;
    UIView *_qrCardView;
    UIView *_frontFace;
    UIView *_backFace;
    UIImageView *_qrImageView;
    UIButton *_qrTapButton;
    TGModernButton *_copyButton;
    TGWalletAddressGridView *_addressView;
    UIImageView *_copiedIconView;
    UILabel *_copiedLabel;
    TGModernButton *_showQrButton;
    UILabel *_descriptionLabel;

    bool _showingAddress;
    bool _flipping;
}

@end

@implementation TGWalletReceiveView

- (instancetype)initWithAddress:(NSString *)address isOwnWallet:(bool)isOwnWallet
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _address = address ?: @"";
        _isOwnWallet = isOwnWallet;
        self.backgroundColor = TGWalletBlueLightColor;

        _gradientLayer = [CAGradientLayer layer];
        _gradientLayer.colors = @[(__bridge id)TGWalletSheetBlueColor.CGColor, (__bridge id)TGWalletBlueLightColor.CGColor];
        _gradientLayer.locations = @[@0.15f, @0.53f];
        [self.layer addSublayer:_gradientLayer];

        _qrAreaView = [[UIView alloc] init];
        _qrAreaView.backgroundColor = [UIColor clearColor];
        [self addSubview:_qrAreaView];

        _ringView = [[TGWalletAddressRingView alloc] initWithAddress:_address];
        [_qrAreaView addSubview:_ringView];

        _qrCardView = [[UIView alloc] init];
        _qrCardView.backgroundColor = [UIColor whiteColor];
        _qrCardView.layer.cornerRadius = 20.0f;
        [_qrAreaView addSubview:_qrCardView];

        _frontFace = [[UIView alloc] init];
        _frontFace.backgroundColor = [UIColor clearColor];
        [_qrCardView addSubview:_frontFace];

        CFAbsoluteTime perfQrStart = CFAbsoluteTimeGetCurrent();
        UIImage *icon = [TGWalletCardView gramIconWithSize:64.0f color:TGWalletBlueColor highlightColor:UIColorRGBA(0xffffff, 0.55f)];
        _qrImageView = [[UIImageView alloc] initWithImage:[TGQRCodeImage imageWithString:[@"ton://transfer/" stringByAppendingString:_address] side:TGWalletReceiveQrSide foregroundColor:[UIColor blackColor] backgroundColor:[UIColor whiteColor] icon:icon]];
        [_frontFace addSubview:_qrImageView];
        OGPlatformDiagnosticLog(@"[WalletPerf] receive qr generated in %.2fms", (CFAbsoluteTimeGetCurrent() - perfQrStart) * 1000.0);

        _qrTapButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _qrTapButton.exclusiveTouch = true;
        _qrTapButton.accessibilityLabel = TGLocalized(@"OnegramWallet.CopyAddress");
        [_qrTapButton addTarget:self action:@selector(copyPressed) forControlEvents:UIControlEventTouchUpInside];
        [_frontFace addSubview:_qrTapButton];

        _copyButton = TGWalletReceivePillButton(TGLocalized(@"OnegramWallet.CopyAddress"), TGWalletReceiveCopyImage(TGWalletBlueColor));
        [_copyButton addTarget:self action:@selector(copyPressed) forControlEvents:UIControlEventTouchUpInside];
        [_frontFace addSubview:_copyButton];

        _backFace = [[UIView alloc] init];
        _backFace.backgroundColor = [UIColor clearColor];
        _backFace.hidden = true;
        [_qrCardView addSubview:_backFace];

        _addressView = [[TGWalletAddressGridView alloc] initWithAddress:_address];
        [_backFace addSubview:_addressView];

        _copiedIconView = [[UIImageView alloc] initWithImage:TGWalletReceiveCheckImage(TGWalletBlueColor)];
        [_backFace addSubview:_copiedIconView];

        _copiedLabel = [[UILabel alloc] init];
        _copiedLabel.backgroundColor = [UIColor clearColor];
        _copiedLabel.font = TGMediumSystemFontOfSize(14.0f);
        _copiedLabel.textColor = TGWalletBlueColor;
        _copiedLabel.text = TGLocalized(@"OnegramWallet.AddressCopied");
        [_backFace addSubview:_copiedLabel];

        _showQrButton = TGWalletReceivePillButton(TGLocalized(_isOwnWallet ? @"OnegramWallet.ShowMyQR" : @"OnegramWallet.ShowQR"), nil);
        [_showQrButton addTarget:self action:@selector(showQrPressed) forControlEvents:UIControlEventTouchUpInside];
        [_backFace addSubview:_showQrButton];

        if (_isOwnWallet)
        {
            _descriptionLabel = [[UILabel alloc] init];
            _descriptionLabel.backgroundColor = [UIColor clearColor];
            _descriptionLabel.font = TGSystemFontOfSize(14.0f);
            _descriptionLabel.textColor = [UIColor whiteColor];
            _descriptionLabel.textAlignment = NSTextAlignmentCenter;
            _descriptionLabel.numberOfLines = 0;
            _descriptionLabel.text = TGLocalized(@"OnegramWallet.ReceiveInfo");
            [self addSubview:_descriptionLabel];
        }

        _closeButton = [[TGModernButton alloc] init];
        _closeButton.adjustsImageWhenHighlighted = false;
        [_closeButton setImage:TGWalletReceiveCloseImage() forState:UIControlStateNormal];
        _closeButton.accessibilityLabel = TGLocalized(@"Common.Close");
        [_closeButton addTarget:self action:@selector(closePressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_closeButton];
    }
    return self;
}

- (CGFloat)descriptionHeightForWidth:(CGFloat)width
{
    if (_descriptionLabel == nil)
        return 0.0f;
    CGSize size = [_descriptionLabel.text sizeWithFont:_descriptionLabel.font constrainedToSize:CGSizeMake(MAX(1.0f, width - 48.0f), CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    return CGCeil(size.height);
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    CGFloat height = TGWalletReceiveTopInset + TGWalletReceiveQrAreaHeight;
    if (_descriptionLabel != nil)
        height += [self descriptionHeightForWidth:width] + 20.0f;
    return height + TGWalletReceiveBottomInset;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _gradientLayer.frame = self.bounds;
    [CATransaction commit];

    _closeButton.frame = CGRectMake(4.0f, 2.0f, 48.0f, 48.0f);

    CGFloat areaWidth = MIN(TGWalletReceiveQrAreaWidth, size.width);
    _qrAreaView.frame = CGRectMake(CGFloor((size.width - areaWidth) / 2.0f), TGWalletReceiveTopInset, areaWidth, TGWalletReceiveQrAreaHeight);
    _ringView.frame = _qrAreaView.bounds;

    _qrCardView.bounds = CGRectMake(0.0f, 0.0f, TGWalletReceiveQrCardWidth, TGWalletReceiveQrCardHeight);
    _qrCardView.center = CGPointMake(areaWidth / 2.0f, TGWalletReceiveQrCardTop + TGWalletReceiveQrCardHeight / 2.0f);
    _frontFace.frame = _qrCardView.bounds;
    _backFace.frame = _qrCardView.bounds;

    _qrImageView.frame = CGRectMake(CGFloor((TGWalletReceiveQrCardWidth - TGWalletReceiveQrSide) / 2.0f), 24.0f, TGWalletReceiveQrSide, TGWalletReceiveQrSide);
    _qrTapButton.frame = _qrImageView.frame;

    CGSize copySize = TGWalletReceivePillSize(_copyButton, true);
    _copyButton.frame = CGRectMake(CGFloor((TGWalletReceiveQrCardWidth - copySize.width) / 2.0f), 202.0f, copySize.width, copySize.height);

    _addressView.frame = CGRectMake(8.0f, 32.0f, TGWalletReceiveQrCardWidth - 16.0f, 112.0f);

    CGSize copiedSize = [_copiedLabel.text sizeWithFont:_copiedLabel.font];
    copiedSize.width = MIN(CGCeil(copiedSize.width), TGWalletReceiveQrCardWidth - 40.0f);
    CGFloat copiedX = CGFloor((TGWalletReceiveQrCardWidth - 16.0f - 3.0f - copiedSize.width) / 2.0f);
    _copiedIconView.frame = CGRectMake(copiedX, 149.0f + 6.0f, 16.0f, 16.0f);
    _copiedLabel.frame = CGRectMake(copiedX + 19.0f, 149.0f, copiedSize.width, 28.0f);

    CGSize showSize = TGWalletReceivePillSize(_showQrButton, false);
    _showQrButton.frame = CGRectMake(CGFloor((TGWalletReceiveQrCardWidth - showSize.width) / 2.0f), 202.0f, showSize.width, showSize.height);

    if (_descriptionLabel != nil)
        _descriptionLabel.frame = CGRectMake(24.0f, TGWalletReceiveTopInset + TGWalletReceiveQrAreaHeight, MAX(1.0f, size.width - 48.0f), [self descriptionHeightForWidth:size.width]);
}

- (void)closePressed
{
    [self.overlay dismissAnimated:true completion:nil];
}

- (void)copyPressed
{
    if (_showingAddress || _flipping || _address.length == 0)
        return;
    [[UIPasteboard generalPasteboard] setString:_address];
    [self setShowingAddress:true];
}

- (void)showQrPressed
{
    [self setShowingAddress:false];
}

- (CATransform3D)flipTransformWithAngle:(CGFloat)angle
{
    CATransform3D transform = CATransform3DIdentity;
    transform.m34 = -1.0f / 800.0f;
    return CATransform3DRotate(transform, angle, 0.0f, 1.0f, 0.0f);
}

- (void)setShowingAddress:(bool)showingAddress
{
    if (_showingAddress == showingAddress || _flipping)
        return;
    _flipping = true;
    _showingAddress = showingAddress;
    CGFloat direction = showingAddress ? 1.0f : -1.0f;
    [UIView animateWithDuration:0.17 delay:0.0 options:UIViewAnimationOptionCurveEaseIn animations:^
    {
        _qrCardView.layer.transform = [self flipTransformWithAngle:(CGFloat)M_PI_2 * direction];
    } completion:^(__unused BOOL finished)
    {
        _frontFace.hidden = showingAddress;
        _backFace.hidden = !showingAddress;
        _qrCardView.layer.transform = [self flipTransformWithAngle:(CGFloat)-M_PI_2 * direction];
        [UIView animateWithDuration:0.25 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^
        {
            _qrCardView.layer.transform = CATransform3DIdentity;
        } completion:^(__unused BOOL finished)
        {
            _flipping = false;
            UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, showingAddress ? _addressView : _qrTapButton);
        }];
    }];
}

@end
