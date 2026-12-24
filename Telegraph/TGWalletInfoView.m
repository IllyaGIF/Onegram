#import "TGWalletInfoView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import <QuartzCore/QuartzCore.h>

#import "TGPresentation.h"
#import "TGWalletCardView.h"

static const CGFloat TGWalletInfoSideInset = 36.0f;
static const CGFloat TGWalletInfoDiamondSide = 160.0f;
static const CGFloat TGWalletInfoButtonHeight = 48.0f;
static NSString *const TGWalletInfoTermsUrl = @"https://telegram.org/tos";

typedef enum {
    TGWalletInfoIconInstant,
    TGWalletInfoIconFees,
    TGWalletInfoIconVerified
} TGWalletInfoIcon;

static UIImage *TGWalletInfoIconImage(TGWalletInfoIcon icon, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(28.0f, 28.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.8f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    switch (icon)
    {
        case TGWalletInfoIconInstant:
            CGContextMoveToPoint(context, 15.5f, 3.5f);
            CGContextAddLineToPoint(context, 6.5f, 15.5f);
            CGContextAddLineToPoint(context, 13.5f, 15.5f);
            CGContextAddLineToPoint(context, 12.0f, 24.5f);
            CGContextAddLineToPoint(context, 21.5f, 12.0f);
            CGContextAddLineToPoint(context, 14.5f, 12.0f);
            CGContextClosePath(context);
            CGContextStrokePath(context);
            break;
        case TGWalletInfoIconFees:
            CGContextAddEllipseInRect(context, CGRectMake(3.5f, 3.5f, 21.0f, 21.0f));
            CGContextStrokePath(context);
            CGContextMoveToPoint(context, 18.5f, 9.5f);
            CGContextAddLineToPoint(context, 9.5f, 18.5f);
            CGContextStrokePath(context);
            CGContextFillEllipseInRect(context, CGRectMake(8.6f, 8.6f, 3.4f, 3.4f));
            CGContextFillEllipseInRect(context, CGRectMake(16.0f, 16.0f, 3.4f, 3.4f));
            break;
        case TGWalletInfoIconVerified:
            CGContextMoveToPoint(context, 14.0f, 3.5f);
            CGContextAddLineToPoint(context, 23.0f, 7.0f);
            CGContextAddLineToPoint(context, 23.0f, 13.5f);
            CGContextAddCurveToPoint(context, 23.0f, 19.0f, 19.0f, 22.8f, 14.0f, 24.5f);
            CGContextAddCurveToPoint(context, 9.0f, 22.8f, 5.0f, 19.0f, 5.0f, 13.5f);
            CGContextAddLineToPoint(context, 5.0f, 7.0f);
            CGContextClosePath(context);
            CGContextStrokePath(context);
            CGContextMoveToPoint(context, 10.0f, 14.0f);
            CGContextAddLineToPoint(context, 13.0f, 17.0f);
            CGContextAddLineToPoint(context, 18.5f, 11.0f);
            CGContextStrokePath(context);
            break;
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGWalletInfoRow : NSObject

@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *textLabel;

@end

@implementation TGWalletInfoRow

@end

@interface TGWalletTermsButton : UIControl
{
    NSString *_prefix;
    NSString *_link;
    NSString *_suffix;
}

@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic, strong) UIColor *linkColor;

- (CGFloat)heightForWidth:(CGFloat)width;

@end

@implementation TGWalletTermsButton

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        self.exclusiveTouch = true;
        NSString *format = TGLocalized(@"OnegramWallet.TermsText");
        _link = TGLocalized(@"OnegramWallet.TermsLink");
        NSRange range = [format rangeOfString:@"%@"];
        if (range.location == NSNotFound)
        {
            _prefix = [format stringByAppendingString:@" "];
            _suffix = @"";
        }
        else
        {
            _prefix = [format substringToIndex:range.location];
            _suffix = [format substringFromIndex:range.location + range.length];
        }
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitLink;
        self.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@%@%@", _prefix, _link, _suffix];
    }
    return self;
}

- (UIFont *)font
{
    return TGSystemFontOfSize(13.0f);
}

- (bool)fitsSingleLine:(CGFloat)width
{
    UIFont *font = [self font];
    CGFloat total = [_prefix sizeWithFont:font].width + [_link sizeWithFont:font].width + [_suffix sizeWithFont:font].width;
    return total <= width;
}

- (CGFloat)lineHeight
{
    UIFont *font = [self font];
    return CGCeil(font.ascender - font.descender) + 2.0f;
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    return [self lineHeight] * ([self fitsSingleLine:width] ? 1.0f : 2.0f);
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6f : 1.0f;
}

- (void)drawRect:(CGRect)__unused rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIFont *font = [self font];
    CGFloat width = self.bounds.size.width;
    CGFloat lineHeight = [self lineHeight];
    CGFloat prefixWidth = [_prefix sizeWithFont:font].width;
    CGFloat linkWidth = [_link sizeWithFont:font].width;
    CGFloat suffixWidth = [_suffix sizeWithFont:font].width;
    if ([self fitsSingleLine:width])
    {
        CGFloat x = CGFloor((width - prefixWidth - linkWidth - suffixWidth) / 2.0f);
        CGContextSetFillColorWithColor(context, _textColor.CGColor);
        [_prefix drawAtPoint:CGPointMake(x, 1.0f) withFont:font];
        CGContextSetFillColorWithColor(context, _linkColor.CGColor);
        [_link drawAtPoint:CGPointMake(x + prefixWidth, 1.0f) withFont:font];
        CGContextSetFillColorWithColor(context, _textColor.CGColor);
        [_suffix drawAtPoint:CGPointMake(x + prefixWidth + linkWidth, 1.0f) withFont:font];
        return;
    }
    NSString *firstLine = [_prefix stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    CGFloat firstWidth = MIN(width, [firstLine sizeWithFont:font].width);
    CGContextSetFillColorWithColor(context, _textColor.CGColor);
    [firstLine drawInRect:CGRectMake(CGFloor((width - firstWidth) / 2.0f), 1.0f, firstWidth, lineHeight) withFont:font lineBreakMode:NSLineBreakByTruncatingTail];
    CGFloat secondWidth = MIN(width, linkWidth + suffixWidth);
    CGFloat x = CGFloor((width - secondWidth) / 2.0f);
    CGContextSetFillColorWithColor(context, _linkColor.CGColor);
    [_link drawInRect:CGRectMake(x, lineHeight + 1.0f, MIN(linkWidth, width), lineHeight) withFont:font lineBreakMode:NSLineBreakByTruncatingTail];
    CGContextSetFillColorWithColor(context, _textColor.CGColor);
    [_suffix drawAtPoint:CGPointMake(x + linkWidth, lineHeight + 1.0f) withFont:font];
}

@end

@interface TGWalletInfoView ()
{
    TGPresentationPallete *_pallete;
    UIImageView *_diamondView;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    NSArray *_rows;
    TGModernButton *_gotItButton;
    TGWalletTermsButton *_termsButton;
}

@end

@implementation TGWalletInfoView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _pallete = [TGPresentation current].pallete;
        self.backgroundColor = _pallete.menuBackgroundColor;

        _diamondView = [[UIImageView alloc] initWithImage:[TGWalletCardView gramIconWithSize:96.0f color:UIColorRGB(0x129eea) highlightColor:UIColorRGBA(0xffffff, 0.55f)]];
        _diamondView.contentMode = UIViewContentModeCenter;
        [self addSubview:_diamondView];

        _titleLabel = [self labelWithFont:TGMediumSystemFontOfSize(17.0f) color:_pallete.menuTextColor text:TGLocalized(@"OnegramWallet.HowItWorksTitle")];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _subtitleLabel = [self labelWithFont:TGSystemFontOfSize(14.0f) color:_pallete.menuSecondaryTextColor text:TGLocalized(@"OnegramWallet.HowItWorksText")];
        _subtitleLabel.textAlignment = NSTextAlignmentCenter;

        NSMutableArray *rows = [[NSMutableArray alloc] init];
        NSArray *items = @[
            @[@(TGWalletInfoIconInstant), @"OnegramWallet.InstantTitle", @"OnegramWallet.InstantText"],
            @[@(TGWalletInfoIconFees), @"OnegramWallet.FeesTitle", @"OnegramWallet.FeesText"],
            @[@(TGWalletInfoIconVerified), @"OnegramWallet.VerifiedTitle", @"OnegramWallet.VerifiedText"]
        ];
        for (NSArray *item in items)
        {
            TGWalletInfoRow *row = [[TGWalletInfoRow alloc] init];
            row.iconView = [[UIImageView alloc] initWithImage:TGWalletInfoIconImage((TGWalletInfoIcon)[[item objectAtIndex:0] intValue], _pallete.menuTextColor)];
            [self addSubview:row.iconView];
            row.titleLabel = [self labelWithFont:TGBoldSystemFontOfSize(14.0f) color:_pallete.menuTextColor text:TGLocalized([item objectAtIndex:1])];
            row.textLabel = [self labelWithFont:TGSystemFontOfSize(14.0f) color:_pallete.menuSecondaryTextColor text:TGLocalized([item objectAtIndex:2])];
            [rows addObject:row];
        }
        _rows = rows;

        _gotItButton = [[TGModernButton alloc] init];
        _gotItButton.backgroundColor = _pallete.menuAccentColor;
        _gotItButton.layer.cornerRadius = TGWalletInfoButtonHeight / 2.0f;
        _gotItButton.titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        [_gotItButton setTitleColor:_pallete.accentContrastColor];
        [_gotItButton setTitle:TGLocalized(@"OnegramWallet.GotIt") forState:UIControlStateNormal];
        [_gotItButton addTarget:self action:@selector(gotItPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_gotItButton];

        _termsButton = [[TGWalletTermsButton alloc] initWithFrame:CGRectZero];
        _termsButton.textColor = _pallete.menuSecondaryTextColor;
        _termsButton.linkColor = _pallete.menuAccentColor;
        [_termsButton addTarget:self action:@selector(termsPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_termsButton];
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font color:(UIColor *)color text:(NSString *)text
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.text = text;
    [self addSubview:label];
    return label;
}

- (CGFloat)textHeight:(UILabel *)label width:(CGFloat)width
{
    if (label.text.length == 0)
        return 0.0f;
    return CGCeil([label.text sizeWithFont:label.font constrainedToSize:CGSizeMake(MAX(1.0f, width), CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping].height);
}

- (CGFloat)layoutForWidth:(CGFloat)width apply:(bool)apply
{
    CGFloat contentWidth = MAX(1.0f, width - TGWalletInfoSideInset * 2.0f);
    CGFloat y = -12.0f;
    if (apply)
        _diamondView.frame = CGRectMake(CGFloor((width - TGWalletInfoDiamondSide) / 2.0f), y, TGWalletInfoDiamondSide, TGWalletInfoDiamondSide);
    y += TGWalletInfoDiamondSide - 8.0f;

    CGFloat titleHeight = [self textHeight:_titleLabel width:contentWidth];
    if (apply)
        _titleLabel.frame = CGRectMake(TGWalletInfoSideInset, y, contentWidth, titleHeight);
    y += titleHeight + 6.0f;

    CGFloat subtitleHeight = [self textHeight:_subtitleLabel width:contentWidth];
    if (apply)
        _subtitleLabel.frame = CGRectMake(TGWalletInfoSideInset, y, contentWidth, subtitleHeight);
    y += subtitleHeight + 24.0f;

    CGFloat rowTextX = TGWalletInfoSideInset + 28.0f + 14.0f;
    CGFloat rowTextWidth = MAX(1.0f, width - rowTextX - TGWalletInfoSideInset);
    for (TGWalletInfoRow *row in _rows)
    {
        y += 8.0f;
        CGFloat rowTitleHeight = [self textHeight:row.titleLabel width:rowTextWidth];
        CGFloat rowTextHeight = [self textHeight:row.textLabel width:rowTextWidth];
        if (apply)
        {
            row.iconView.frame = CGRectMake(TGWalletInfoSideInset, y + 2.0f, 28.0f, 28.0f);
            row.titleLabel.frame = CGRectMake(rowTextX, y, rowTextWidth, rowTitleHeight);
            row.textLabel.frame = CGRectMake(rowTextX, y + rowTitleHeight + 2.0f, rowTextWidth, rowTextHeight);
        }
        y += MAX(30.0f, rowTitleHeight + 2.0f + rowTextHeight + 2.0f) + 8.0f;
    }
    y += 14.0f;

    if (apply)
        _gotItButton.frame = CGRectMake(TGWalletInfoSideInset, y, contentWidth, TGWalletInfoButtonHeight);
    y += TGWalletInfoButtonHeight + 12.0f;

    CGFloat termsHeight = [_termsButton heightForWidth:contentWidth];
    if (apply)
    {
        _termsButton.frame = CGRectMake(TGWalletInfoSideInset, y, contentWidth, termsHeight);
        [_termsButton setNeedsDisplay];
    }
    y += termsHeight + 6.0f + 14.0f;
    return CGCeil(y);
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    return [self layoutForWidth:width apply:false];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self layoutForWidth:self.bounds.size.width apply:true];
}

- (void)gotItPressed
{
    [self.overlay dismissAnimated:true completion:nil];
}

- (void)termsPressed
{
    NSURL *url = [NSURL URLWithString:TGWalletInfoTermsUrl];
    [self.overlay dismissAnimated:true completion:^
    {
        [[UIApplication sharedApplication] openURL:url];
    }];
}

@end
