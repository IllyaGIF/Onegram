#import "TGMaterialTheme.h"

#import "../OnegramMaterial/Public/OGMaterial.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentationPallete.h"

static const CGFloat TGMaterialThemeDistinctBarContrast = 1.3f;

static CGFloat TGMaterialThemeLinearComponent(CGFloat component)
{
    return component <= 0.04045f ? component / 12.92f : (CGFloat)pow((component + 0.055f) / 1.055f, 2.4f);
}

static CGFloat TGMaterialThemeLuminance(UIColor *color)
{
    CGColorRef cgColor = color.CGColor;
    size_t count = CGColorGetNumberOfComponents(cgColor);
    const CGFloat *components = CGColorGetComponents(cgColor);
    if (components == NULL || count == 0)
        return 0.0f;
    if (count < 3)
        return TGMaterialThemeLinearComponent(components[0]);
    return 0.2126f * TGMaterialThemeLinearComponent(components[0]) + 0.7152f * TGMaterialThemeLinearComponent(components[1]) + 0.0722f * TGMaterialThemeLinearComponent(components[2]);
}

static bool TGMaterialThemeHasDistinctBar(TGPresentationPallete *pallete)
{
    if (pallete.barBackgroundColor == nil || pallete.backgroundColor == nil)
        return false;
    CGFloat bar = TGMaterialThemeLuminance(pallete.barBackgroundColor) + 0.05f;
    CGFloat background = TGMaterialThemeLuminance(pallete.backgroundColor) + 0.05f;
    return MAX(bar, background) / MIN(bar, background) >= TGMaterialThemeDistinctBarContrast;
}

@implementation TGMaterialTheme

+ (NSDictionary *)themeForPallete:(TGPresentationPallete *)pallete
{
    NSMutableDictionary *theme = [[NSMutableDictionary alloc] init];
    if (pallete == nil)
        return theme;

    bool distinctBar = TGMaterialThemeHasDistinctBar(pallete);
    [theme setObject:[NSNumber numberWithBool:pallete.isDark] forKey:OGMaterialThemeDark];
    [self setColor:pallete.accentColor forKey:OGMaterialThemeAccent inTheme:theme];
    [self setColor:pallete.accentContrastColor forKey:OGMaterialThemeOnAccent inTheme:theme];
    [self setColor:pallete.backgroundColor forKey:OGMaterialThemeBackground inTheme:theme];
    [self setColor:pallete.barBackgroundColor forKey:OGMaterialThemeBar inTheme:theme];
    [self setColor:pallete.textColor forKey:OGMaterialThemeText inTheme:theme];
    [self setColor:pallete.secondaryTextColor forKey:OGMaterialThemeSecondaryText inTheme:theme];
    [self setColor:pallete.destructiveColor forKey:OGMaterialThemeDestructive inTheme:theme];
    [self setColor:pallete.dialogEncryptedColor forKey:OGMaterialThemeEncrypted inTheme:theme];
    [self setColor:distinctBar ? pallete.barBackgroundColor : pallete.backgroundColor forKey:OGMaterialThemeAppBar inTheme:theme];
    [self setColor:distinctBar ? pallete.navigationTitleColor : pallete.textColor forKey:OGMaterialThemeAppBarText inTheme:theme];
    return theme;
}

+ (void)setColor:(UIColor *)color forKey:(NSString *)key inTheme:(NSMutableDictionary *)theme
{
    if (color != nil)
        [theme setObject:color forKey:key];
}

+ (TGNavigationBarPallete *)navigationBarPalleteForPallete:(TGPresentationPallete *)pallete
{
    bool distinctBar = TGMaterialThemeHasDistinctBar(pallete);
    UIColor *backgroundColor = distinctBar ? pallete.barBackgroundColor : pallete.backgroundColor;
    UIColor *titleColor = distinctBar ? pallete.navigationTitleColor : pallete.textColor;
    UIColor *tintColor = distinctBar ? pallete.navigationButtonColor : pallete.accentColor;
    return [TGNavigationBarPallete palleteWithBackgroundColor:backgroundColor separatorColor:pallete.barSeparatorColor titleColor:titleColor tintColor:tintColor];
}

@end
