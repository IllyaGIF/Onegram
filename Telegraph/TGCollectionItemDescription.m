#import "TGCollectionItemDescription.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGPresentation.h"
#import "TGFlatControls.h"
#import "TGCollectionItemView.h"

UIFont *TGCollectionItemDescriptionFont(void)
{
    static UIFont *font = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        font = TGSystemFontOfSize(13.0f);
    });
    return font;
}

UILabel *TGCollectionItemDescriptionLabel(void)
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = TGCollectionItemDescriptionFont();
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentLeft;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    return label;
}

CGFloat TGCollectionItemDescriptionTextHeight(NSString *text, CGFloat width)
{
    if (text.length == 0 || width <= 0.0f)
        return 0.0f;
    CGSize size = OGPlatformTextSize(text, TGCollectionItemDescriptionFont(), CGSizeMake(width, CGFLOAT_MAX), UILineBreakModeWordWrap);
    return CGCeil(size.height);
}

UIFont *TGCollectionItemTitleFont(void)
{
    return [TGPresentation classicTelegramStyle] ? [TGPresentation classicTelegramBoldFontOfSize:17.0f] : TGSystemFontOfSize(17.0f);
}

static CGFloat TGCollectionItemTitleLineHeight(void)
{
    return CGCeil(OGPlatformFontLineHeight(TGCollectionItemTitleFont()));
}

CGFloat TGCollectionItemTitleHeight(NSString *title, CGFloat width)
{
    CGFloat lineHeight = TGCollectionItemTitleLineHeight();
    if (title.length == 0 || width <= 0.0f)
        return lineHeight;
    CGSize size = OGPlatformTextSize(title, TGCollectionItemTitleFont(), CGSizeMake(width, lineHeight * 2.0f + 1.0f), UILineBreakModeWordWrap);
    return MAX(lineHeight, MIN(lineHeight * 2.0f, CGCeil(size.height)));
}

static CGFloat TGCollectionItemSingleLineWidth(NSString *text)
{
    if (text.length == 0)
        return 0.0f;
    return CGCeil(OGPlatformTextSize(text, TGCollectionItemTitleFont(), CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), UILineBreakModeClip).width);
}

CGFloat TGCollectionItemVariantTitleWidth(NSString *title, NSString *variant, CGFloat availableWidth)
{
    CGFloat titleWidth = TGCollectionItemSingleLineWidth(title);
    CGFloat variantWidth = TGCollectionItemSingleLineWidth(variant);
    CGFloat spacing = variantWidth > 0.0f ? 8.0f : 0.0f;
    if (titleWidth + spacing + variantWidth <= availableWidth)
        return titleWidth;
    return MAX(0.0f, availableWidth - MIN(variantWidth, CGFloor(availableWidth * 0.4f)) - spacing);
}

static CGFloat TGCollectionItemTitleRowHeight(CGFloat titleHeight)
{
    if (titleHeight <= TGCollectionItemTitleLineHeight())
        return OGInterfaceMetric(44.0f);
    return MAX(OGInterfaceMetric(44.0f), TGCollectionItemDescriptionTitleTop + titleHeight + TGCollectionItemDescriptionBottom);
}

CGFloat TGCollectionItemDescriptionHorizontalInset(void)
{
    if ([TGPresentation classicTelegramStyle])
        return 5.0f;
    return [TGPresentation classicThemeStyle] ? 10.0f : 0.0f;
}

UIEdgeInsets TGCollectionItemContentInset(UIEdgeInsets safeAreaInset)
{
    CGFloat horizontalInset = TGCollectionItemDescriptionHorizontalInset();
    safeAreaInset.left += horizontalInset;
    safeAreaInset.right += horizontalInset;
    return safeAreaInset;
}

CGFloat TGCollectionItemDescriptionContentWidth(CGSize containerSize, UIEdgeInsets safeAreaInset, bool transparent)
{
    CGFloat width = transparent ? containerSize.width : TGCollectionItemViewGroupedWidth(containerSize.width);
    return MAX(0.0f, width - safeAreaInset.left - safeAreaInset.right);
}

CGFloat TGCollectionItemSwitchDescriptionWidth(CGFloat contentWidth)
{
    CGFloat inset = TGCollectionItemDescriptionHorizontalInset();
    CGFloat switchWidth = TGSwitchControlWidth();
    return contentWidth - (15.0f + inset) - (switchWidth + 20.0f) - 8.0f;
}

CGFloat TGCollectionItemVariantDescriptionWidth(CGFloat contentWidth, bool hasIcon, bool besideArrow)
{
    CGFloat inset = TGCollectionItemDescriptionHorizontalInset();
    return MAX(0.0f, contentWidth - (hasIcon ? 59.0f : 15.0f) - 15.0f - inset * 2.0f - (besideArrow ? 22.0f : 0.0f));
}

CGFloat TGCollectionItemSwitchHeightWithDescription(NSString *title, NSString *text, CGFloat contentWidth)
{
    CGFloat width = TGCollectionItemSwitchDescriptionWidth(contentWidth);
    CGFloat titleHeight = TGCollectionItemTitleHeight(title, width);
    CGFloat textHeight = TGCollectionItemDescriptionTextHeight(text, width);
    if (textHeight <= 0.0f)
        return TGCollectionItemTitleRowHeight(titleHeight);
    return MAX(OGInterfaceMetric(44.0f), TGCollectionItemDescriptionTitleTop + MAX(TGCollectionItemDescriptionTitleHeight, titleHeight) + TGCollectionItemDescriptionSpacing + textHeight + TGCollectionItemDescriptionBottom);
}

CGFloat TGCollectionItemVariantHeightWithDescription(NSString *title, NSString *variant, NSString *text, CGFloat contentWidth, bool hasIcon, bool hasArrow)
{
    CGFloat inset = TGCollectionItemDescriptionHorizontalInset();
    CGFloat availableWidth = contentWidth - (hasIcon ? 59.0f : 15.0f) - 15.0f - inset * 2.0f - (hasArrow ? 22.0f : 0.0f);
    CGFloat titleHeight = TGCollectionItemTitleHeight(title, TGCollectionItemVariantTitleWidth(title, variant, availableWidth));
    CGFloat rowHeight = TGCollectionItemTitleRowHeight(titleHeight);
    CGFloat textHeight = TGCollectionItemDescriptionTextHeight(text, TGCollectionItemVariantDescriptionWidth(contentWidth, hasIcon, hasArrow && variant.length == 0));
    if (textHeight <= 0.0f)
        return rowHeight;
    return rowHeight - OGInterfaceMetric(44.0f) + TGCollectionItemDescriptionVariantTop + textHeight + TGCollectionItemDescriptionBottom;
}
