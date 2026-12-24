#import "TGWalletSettingsCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGCollectionItemView.h"
#import "TGCollectionItemDescription.h"
#import "TGPresentation.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGSettingsAppearance.h"
#import "../OnegramUI/Lists/OGSettingsCell.h"
#import "TGWalletCard.h"
#import "TGWalletModels.h"
#import "TGWalletUI.h"

static const CGFloat TGWalletSettingsBadgeHeight = 16.0f;

static NSString *TGWalletSettingsBalanceText(int64_t balance)
{
    if (balance <= TGWalletMinimumVisibleIncomingAmount)
        return nil;
    NSString *separator = TGWalletDecimalSeparator();
    NSMutableString *text = [[NSMutableString alloc] initWithString:TGWalletFormatGramAmount(balance, 2)];
    NSRange range = [text rangeOfString:separator];
    if (range.location == NSNotFound)
    {
        [text appendString:separator];
        [text appendString:@"00"];
    }
    else
    {
        NSUInteger digits = text.length - range.location - range.length;
        for (NSUInteger index = digits; index < 2; index++)
            [text appendString:@"0"];
    }
    return text;
}

@interface TGWalletSettingsCollectionItemView : TGCollectionItemView
{
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UIView *_badgeView;
    UILabel *_badgeLabel;
    TGWalletAmountView *_balanceView;
    UIImageView *_disclosureView;
    NSString *_balanceText;
    bool _brandedSettingsStyle;
    NSString *_brandedSettingsIconName;
}

- (void)setBalance:(int64_t)balance;
- (void)setBrandedSettingsStyle:(bool)brandedSettingsStyle iconName:(NSString *)iconName;

@end

@implementation TGWalletSettingsCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _iconView = [[UIImageView alloc] initWithImage:TGImageNamed(@"SettingsMoneyIcon.png")];
        [self addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSystemFontOfSize(17.0f);
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];

        _badgeView = [[UIView alloc] init];
        _badgeView.layer.cornerRadius = 4.0f;
        _badgeView.userInteractionEnabled = false;
        [self addSubview:_badgeView];


        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.backgroundColor = [UIColor clearColor];
        _badgeLabel.font = TGBoldSystemFontOfSize(11.0f);
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        [_badgeView addSubview:_badgeLabel];

        _balanceView = [[TGWalletAmountView alloc] init];
        [self addSubview:_balanceView];

        _disclosureView = [[UIImageView alloc] init];
        [self addSubview:_disclosureView];

        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        self.separatorInset = 59.0f;
#endif
    }
    return self;
}

- (bool)usesBrandedSettingsStyle
{
    return _brandedSettingsStyle && [TGPresentation brandedIOS6Style];
}

- (void)setBrandedSettingsStyle:(bool)brandedSettingsStyle iconName:(NSString *)iconName
{
    if (_brandedSettingsStyle == brandedSettingsStyle && (_brandedSettingsIconName == iconName || [_brandedSettingsIconName isEqualToString:iconName]))
        return;
    _brandedSettingsStyle = brandedSettingsStyle;
    _brandedSettingsIconName = iconName;
    if (self.presentation != nil)
        [self setPresentation:self.presentation];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    if ([self usesBrandedSettingsStyle])
    {
        OGTheme *theme = [OGTheme brandedTheme];
        [OGSettingsCell applyLegacyBrandedTitleStyleWithTheme:theme titleLabel:_titleLabel];
        _iconView.image = _brandedSettingsIconName.length == 0 ? nil : [TGPresentation brandedIOS6ResourceImage:_brandedSettingsIconName];
        if (_iconView.image != nil)
            [OGSettingsCell applyLegacyBrandedIconStyleWithTheme:theme iconView:_iconView];
        _disclosureView.image = [OGSettingsCell legacyBrandedDisclosureImageWithTheme:theme] ?: presentation.images.collectionMenuDisclosureIcon;
    }
    else
    {
        _titleLabel.font = TGCollectionItemTitleFont();
        _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
        _titleLabel.shadowColor = nil;
        _titleLabel.shadowOffset = CGSizeZero;
        _iconView.image = TGImageNamed(@"SettingsMoneyIcon.png");
        _iconView.contentMode = UIViewContentModeScaleToFill;
        _disclosureView.image = presentation.images.collectionMenuDisclosureIcon;
        _badgeView.backgroundColor = presentation.pallete.collectionMenuAccentColor;
        _badgeView.layer.cornerRadius = 4.0f;
        _badgeLabel.font = TGBoldSystemFontOfSize(11.0f);
        _badgeLabel.textColor = presentation.pallete.accentContrastColor;
        _badgeLabel.shadowColor = nil;
        _badgeLabel.shadowOffset = CGSizeZero;
    }
    bool telegramStyle = [TGPresentation classicTelegramStyle];
    _titleLabel.highlightedTextColor = telegramStyle ? [UIColor whiteColor] : nil;
    _disclosureView.highlightedImage = telegramStyle ? [TGPresentation classicIOS6ResourceImage:@"MenuDisclosureIndicator_Highlighted"] : nil;
    [_disclosureView sizeToFit];
    [self updateBalance];
}

- (void)setBalance:(int64_t)balance
{
    _balanceText = TGWalletSettingsBalanceText(balance);
    [self updateBalance];
}

- (void)updateBalance
{
    _titleLabel.text = TGLocalized(@"Settings.Money");
    _badgeLabel.text = TGLocalized(@"Settings.New");
    _balanceView.hidden = _balanceText == nil;
    if ([self usesBrandedSettingsStyle])
    {
        OGSettingsAppearance *appearance = [OGTheme brandedTheme].settingsAppearance;
        UIFont *variantFont = appearance.variantFont ?: TGSystemFontOfSize(17.0f);
        [_balanceView setText:_balanceText integralFont:variantFont fractionalFont:[variantFont fontWithSize:CGFloor(variantFont.pointSize * 0.76f)] color:appearance.variantColor ?: self.presentation.pallete.collectionMenuVariantColor];
    }
    else
        [_balanceView setText:_balanceText integralFont:TGSystemFontOfSize(17.0f) fractionalFont:TGSystemFontOfSize(13.0f) color:self.presentation.pallete.collectionMenuVariantColor];
    self.accessibilityLabel = _balanceText == nil ? _titleLabel.text : [[NSString alloc] initWithFormat:@"%@, %@", _titleLabel.text, _balanceText];
    [self setNeedsLayout];
}

- (void)layoutBrandedSubviews
{
    CGRect bounds = self.bounds;
    OGTheme *theme = [OGTheme brandedTheme];
    _iconView.hidden = _iconView.image == nil;
    [OGSettingsCell applyLegacyBrandedStyleWithTheme:theme titleLabel:_titleLabel iconView:_iconView disclosureView:_disclosureView bounds:bounds safeAreaInsets:self.safeAreaInset];

    CGRect titleFrame = _titleLabel.frame;
    CGFloat trailing = CGRectGetMaxX(titleFrame);

    CGSize balanceSize = _balanceView.hidden ? CGSizeZero : [_balanceView sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    _balanceView.frame = CGRectMake(trailing - balanceSize.width, CGFloor((bounds.size.height - balanceSize.height) / 2.0f), balanceSize.width, balanceSize.height);

    CGFloat titleLimit = _balanceView.hidden ? trailing : CGRectGetMinX(_balanceView.frame) - 8.0f;
    CGFloat titleWidth = MIN(MAX(0.0f, titleLimit - titleFrame.origin.x), CGCeil(OGPlatformTextSize(_titleLabel.text ?: @"", _titleLabel.font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width) + 1.0f);
    titleFrame.size.width = titleWidth;
    _titleLabel.frame = titleFrame;

    _badgeView.hidden = true;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if ([self usesBrandedSettingsStyle])
    {
        [self layoutBrandedSubviews];
        return;
    }
    CGRect bounds = self.bounds;
    _iconView.hidden = false;
    CGFloat classicInset = TGCollectionItemDescriptionHorizontalInset();
    CGFloat left = classicInset + self.safeAreaInset.left;
    CGFloat right = bounds.size.width - classicInset - self.safeAreaInset.right;

    CGSize iconSize = _iconView.image.size;
    _iconView.frame = CGRectMake(CGFloor(left + 29.0f - iconSize.width / 2.0f), CGFloor((bounds.size.height - iconSize.height) / 2.0f), iconSize.width, iconSize.height);

    CGSize disclosureSize = _disclosureView.frame.size;
    _disclosureView.frame = CGRectMake(right - 15.0f - disclosureSize.width, CGFloor((bounds.size.height - disclosureSize.height) / 2.0f), disclosureSize.width, disclosureSize.height);
    CGFloat trailing = CGRectGetMinX(_disclosureView.frame) - 10.0f;

    CGFloat titleX = left + 59.0f;
    CGSize balanceSize = _balanceView.hidden ? CGSizeZero : [_balanceView sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    _balanceView.frame = CGRectMake(trailing - balanceSize.width, CGFloor((bounds.size.height - balanceSize.height) / 2.0f) + TGRetinaPixel, balanceSize.width, balanceSize.height);

    CGFloat badgeTextWidth = CGCeil(OGPlatformTextSize(_badgeLabel.text ?: @"", _badgeLabel.font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width);
    CGFloat badgeWidth = _badgeLabel.text.length == 0 ? 0.0f : badgeTextWidth + 10.0f;
    CGFloat titleHeight = CGCeil(OGPlatformFontLineHeight(_titleLabel.font));
    CGFloat titleLimit = (_balanceView.hidden ? trailing : CGRectGetMinX(_balanceView.frame) - 8.0f) - (badgeWidth > 0.0f ? badgeWidth + 6.0f : 0.0f);
    CGFloat titleWidth = MIN(MAX(0.0f, titleLimit - titleX), CGCeil(OGPlatformTextSize(_titleLabel.text ?: @"", _titleLabel.font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width));
    _titleLabel.frame = CGRectMake(titleX, CGFloor((bounds.size.height - titleHeight) / 2.0f) + TGRetinaPixel, titleWidth, titleHeight);

    _badgeView.hidden = badgeWidth <= 0.0f;
    _badgeView.frame = CGRectMake(CGRectGetMaxX(_titleLabel.frame) + 6.0f, CGFloor((bounds.size.height - TGWalletSettingsBadgeHeight) / 2.0f) + TGRetinaPixel, badgeWidth, TGWalletSettingsBadgeHeight);
    _badgeLabel.frame = _badgeView.bounds;
}

@end

@implementation TGWalletSettingsCollectionItem


- (bool)scalesWithInterface
{
    return false;
}
- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = true;
        self.highlightable = true;
        self.deselectAutomatically = true;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletSettingsCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, _brandedSettingsStyle && [TGPresentation brandedIOS6Style] ? 35.0f : 44.0f);
}

- (void)bindView:(TGWalletSettingsCollectionItemView *)view
{
    [super bindView:view];
    [view setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
    [view setBalance:_balance];
}

- (void)setBrandedSettingsStyle:(bool)brandedSettingsStyle
{
    _brandedSettingsStyle = brandedSettingsStyle;
    [(TGWalletSettingsCollectionItemView *)self.boundView setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
}

- (void)setBrandedSettingsIconName:(NSString *)brandedSettingsIconName
{
    _brandedSettingsIconName = brandedSettingsIconName;
    [(TGWalletSettingsCollectionItemView *)self.boundView setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
}

- (void)setBalance:(int64_t)balance
{
    if (_balance == balance)
        return;
    _balance = balance;
    [(TGWalletSettingsCollectionItemView *)self.boundView setBalance:balance];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed();
}

@end
