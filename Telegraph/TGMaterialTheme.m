#import "TGMaterialTheme.h"

#import "../OnegramMaterial/Public/OGMaterial.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentationPallete.h"

@implementation TGMaterialTheme

+ (NSDictionary *)themeForPallete:(TGPresentationPallete *)pallete
{
    NSMutableDictionary *theme = [[NSMutableDictionary alloc] init];
    if (pallete == nil)
        return theme;

    [theme setObject:[NSNumber numberWithBool:pallete.isDark] forKey:OGMaterialThemeDark];
    [self setColor:pallete.accentColor forKey:OGMaterialThemeAccent inTheme:theme];
    [self setColor:pallete.accentContrastColor forKey:OGMaterialThemeOnAccent inTheme:theme];
    [self setColor:pallete.backgroundColor forKey:OGMaterialThemeBackground inTheme:theme];
    [self setColor:pallete.barBackgroundColor forKey:OGMaterialThemeBar inTheme:theme];
    [self setColor:pallete.textColor forKey:OGMaterialThemeText inTheme:theme];
    [self setColor:pallete.secondaryTextColor forKey:OGMaterialThemeSecondaryText inTheme:theme];
    [self setColor:pallete.destructiveColor forKey:OGMaterialThemeDestructive inTheme:theme];
    [self setColor:pallete.dialogEncryptedColor forKey:OGMaterialThemeEncrypted inTheme:theme];
    [self setColor:pallete.collectionMenuBackgroundColor forKey:OGMaterialThemeAppBar inTheme:theme];
    [self setColor:pallete.collectionMenuBackgroundColor forKey:OGMaterialThemePage inTheme:theme];
    [self setColor:pallete.collectionMenuCellBackgroundColor forKey:OGMaterialThemeCard inTheme:theme];
    [self setColor:pallete.raisedSurfaceColor forKey:OGMaterialThemeRaised inTheme:theme];
    [self setColor:pallete.accentContainerColor forKey:OGMaterialThemeContainer inTheme:theme];
    [self setColor:pallete.accentContainerTextColor forKey:OGMaterialThemeOnContainer inTheme:theme];
    [self setColor:pallete.secondaryContainerColor forKey:OGMaterialThemeSecondaryContainer inTheme:theme];
    [self setColor:pallete.textColor forKey:OGMaterialThemeAppBarText inTheme:theme];
    return theme;
}

+ (void)setColor:(UIColor *)color forKey:(NSString *)key inTheme:(NSMutableDictionary *)theme
{
    if (color != nil)
        [theme setObject:color forKey:key];
}

+ (TGNavigationBarPallete *)navigationBarPalleteForPallete:(TGPresentationPallete *)pallete
{
    return [TGNavigationBarPallete palleteWithBackgroundColor:pallete.collectionMenuBackgroundColor separatorColor:pallete.barSeparatorColor titleColor:pallete.textColor tintColor:pallete.accentColor];
}

@end
