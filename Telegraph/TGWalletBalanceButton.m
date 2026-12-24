#import "TGWalletBalanceButton.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGWalletCard.h"
#import "TGWalletCardView.h"

static const CGFloat TGWalletBalanceButtonHeight = 20.0f;
static const CGFloat TGWalletBalanceButtonInset = 8.0f;
static const CGFloat TGWalletBalanceButtonSpacing = 4.0f;
static const CGFloat TGWalletBalanceButtonIconSize = 14.0f;
static const CGFloat TGWalletBalanceButtonArrowWidth = 5.0f;

@interface TGWalletBalanceButton ()
{
    int64_t _balance;
    NSString *_titleText;
    NSString *_integralText;
    NSString *_fractionalText;
    UIImage *_iconImage;
    CGFloat _textScale;
}

@end

@implementation TGWalletBalanceButton

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.exclusiveTouch = true;
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.contentMode = UIViewContentModeRedraw;
        _textScale = 1.0f;
        [self updateTexts];
    }
    return self;
}

- (void)updateTexts
{
    _titleText = TGLocalized(@"OnegramWallet.BalanceTitle");
    NSString *formatted = TGWalletFormatGramAmount(_balance, 2);
    NSRange separatorRange = [formatted rangeOfString:TGWalletDecimalSeparator()];
    if (separatorRange.location != NSNotFound)
    {
        _integralText = [formatted substringToIndex:separatorRange.location];
        _fractionalText = [formatted substringFromIndex:separatorRange.location];
    }
    else
    {
        _integralText = formatted;
        _fractionalText = @"";
    }
    self.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@ %@", _titleText, formatted];
}

- (void)setBalance:(int64_t)balance
{
    _balance = balance;
    [self updateTexts];
    [self setNeedsDisplay];
}

- (void)setTextColor:(UIColor *)textColor
{
    if (TGObjectCompare(_textColor, textColor))
        return;
    _textColor = textColor;
    [self setNeedsDisplay];
}

- (void)setIconColor:(UIColor *)iconColor
{
    if (TGObjectCompare(_iconColor, iconColor))
        return;
    _iconColor = iconColor;
    _iconImage = nil;
    [self setNeedsDisplay];
}

- (void)setIconHighlightColor:(UIColor *)iconHighlightColor
{
    if (TGObjectCompare(_iconHighlightColor, iconHighlightColor))
        return;
    _iconHighlightColor = iconHighlightColor;
    _iconImage = nil;
    [self setNeedsDisplay];
}

- (void)setPillColor:(UIColor *)pillColor
{
    if (TGObjectCompare(_pillColor, pillColor))
        return;
    _pillColor = pillColor;
    [self setNeedsDisplay];
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6f : 1.0f;
}

- (CGFloat)textWidth:(NSString *)text font:(UIFont *)font
{
    if (text.length == 0)
        return 0.0f;
    return CGCeil([text sizeWithFont:font].width);
}

- (CGFloat)contentWidthForScale:(CGFloat)scale
{
    CGFloat width = [self textWidth:_titleText font:TGSystemFontOfSize(12.0f * scale)];
    width += TGWalletBalanceButtonSpacing + TGWalletBalanceButtonIconSize + TGWalletBalanceButtonSpacing;
    width += [self textWidth:_integralText font:TGSemiboldSystemFontOfSize(12.0f * scale)];
    width += [self textWidth:_fractionalText font:TGSemiboldSystemFontOfSize(9.0f * scale)];
    width += TGWalletBalanceButtonSpacing + TGWalletBalanceButtonArrowWidth;
    return width;
}

- (CGSize)sizeForMaxWidth:(CGFloat)maxWidth
{
    CGFloat fixedWidth = TGWalletBalanceButtonInset * 2.0f + TGWalletBalanceButtonSpacing * 3.0f + TGWalletBalanceButtonIconSize + TGWalletBalanceButtonArrowWidth;
    CGFloat textWidth = MAX(1.0f, [self contentWidthForScale:1.0f] - TGWalletBalanceButtonSpacing * 3.0f - TGWalletBalanceButtonIconSize - TGWalletBalanceButtonArrowWidth);
    CGFloat scale = MIN(1.0f, MAX(1.0f, maxWidth - fixedWidth) / textWidth);
    if (ABS(scale - _textScale) > FLT_EPSILON)
    {
        _textScale = scale;
        [self setNeedsDisplay];
    }
    CGFloat width = MIN(MAX(0.0f, maxWidth), CGCeil([self contentWidthForScale:scale] + TGWalletBalanceButtonInset * 2.0f));
    return CGSizeMake(width, TGWalletBalanceButtonHeight);
}

- (void)drawRect:(CGRect)__unused rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect bounds = self.bounds;
    UIColor *textColor = _textColor ?: [UIColor blackColor];

    if (_pillColor != nil)
    {
        CGContextSetFillColorWithColor(context, _pillColor.CGColor);
        CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:MIN(10.0f, bounds.size.height / 2.0f)].CGPath);
        CGContextFillPath(context);
    }

    UIFont *titleFont = TGSystemFontOfSize(12.0f * _textScale);
    UIFont *integralFont = TGSemiboldSystemFontOfSize(12.0f * _textScale);
    UIFont *fractionalFont = TGSemiboldSystemFontOfSize(9.0f * _textScale);
    CGFloat baseline = CGFloor((bounds.size.height - (integralFont.ascender - integralFont.descender)) / 2.0f) + integralFont.ascender;
    CGFloat x = TGWalletBalanceButtonInset;

    CGContextSaveGState(context);
    CGContextSetFillColorWithColor(context, textColor.CGColor);
    [_titleText drawAtPoint:CGPointMake(x, baseline - titleFont.ascender) withFont:titleFont];
    x += [self textWidth:_titleText font:titleFont] + TGWalletBalanceButtonSpacing;
    CGContextRestoreGState(context);

    if (_iconImage == nil)
        _iconImage = [TGWalletCardView gramIconWithSize:TGWalletBalanceButtonIconSize color:_iconColor ?: textColor highlightColor:_iconHighlightColor];
    [_iconImage drawInRect:CGRectMake(x, CGFloor((bounds.size.height - TGWalletBalanceButtonIconSize) / 2.0f), TGWalletBalanceButtonIconSize, TGWalletBalanceButtonIconSize)];
    x += TGWalletBalanceButtonIconSize + TGWalletBalanceButtonSpacing;

    CGContextSaveGState(context);
    CGContextSetFillColorWithColor(context, textColor.CGColor);
    [_integralText drawAtPoint:CGPointMake(x, baseline - integralFont.ascender) withFont:integralFont];
    x += [self textWidth:_integralText font:integralFont];
    if (_fractionalText.length != 0)
    {
        [_fractionalText drawAtPoint:CGPointMake(x, baseline - fractionalFont.ascender) withFont:fractionalFont];
        x += [self textWidth:_fractionalText font:fractionalFont];
    }
    CGContextRestoreGState(context);
    x += TGWalletBalanceButtonSpacing;

    CGFloat midY = bounds.size.height / 2.0f;
    CGContextSetStrokeColorWithColor(context, [textColor colorWithAlphaComponent:0.85f].CGColor);
    CGContextSetLineWidth(context, 1.33f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, x + 1.0f, midY - 3.5f);
    CGContextAddLineToPoint(context, x + TGWalletBalanceButtonArrowWidth - 0.5f, midY);
    CGContextAddLineToPoint(context, x + 1.0f, midY + 3.5f);
    CGContextStrokePath(context);
}

@end
