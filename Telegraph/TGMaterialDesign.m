#import "TGMaterialDesign.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../OnegramPlatform/OGPlatformText.h"

#import "TGOnegramPowerSaving.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"

@implementation TGMaterialDesign

+ (bool)configurable
{
    return ![TGPresentation materialStyle];
}

+ (NSArray *)settingKeys
{
    NSArray *keys = @[TGOnegramSettingMaterialLoading, TGOnegramSettingMaterialSliders, TGOnegramSettingMaterialSwitches, TGOnegramSettingMaterialChatHeader, TGOnegramSettingMaterialNavigationBar, TGOnegramSettingMaterialFloatingButton, TGOnegramSettingMaterialProfileButtons];
    if (![TGPresentation materialStyleAvailable])
        return keys;
    return [keys arrayByAddingObjectsFromArray:@[TGOnegramSettingPlayerMaterial, TGOnegramSettingPlayerMaterialMini]];
}

+ (NSArray *)settingTitles
{
    NSArray *titles = @[TGLocalized(@"OnegramMaterial.Loading"), TGLocalized(@"OnegramMaterial.Sliders"), TGLocalized(@"OnegramMaterial.Switches"), TGLocalized(@"OnegramMaterial.ChatHeader"), TGLocalized(@"OnegramMaterial.NavigationBar"), TGLocalized(@"OnegramMaterial.FloatingButton"), TGLocalized(@"OnegramMaterial.ProfileButtons")];
    if (![TGPresentation materialStyleAvailable])
        return titles;
    return [titles arrayByAddingObjectsFromArray:@[TGLocalized(@"OnegramMaterial.Player"), TGLocalized(@"OnegramMaterial.MiniPlayer")]];
}

+ (bool)loadingEnabled
{
    return [TGPresentation materialStyle] || [TGOnegramSettings boolForKey:TGOnegramSettingMaterialLoading];
}

+ (bool)slidersEnabled
{
    return [TGPresentation materialStyle] || [TGOnegramSettings boolForKey:TGOnegramSettingMaterialSliders];
}

+ (bool)switchesEnabled
{
    return [TGPresentation materialStyle] || [TGOnegramSettings boolForKey:TGOnegramSettingMaterialSwitches];
}

+ (bool)profileButtonsEnabled
{
    return [TGPresentation materialStyle] || [TGOnegramSettings boolForKey:TGOnegramSettingMaterialProfileButtons];
}

+ (UIColor *)floatingSurfaceColorForPallete:(TGPresentationPallete *)pallete
{
    return pallete.isDark ? pallete.raisedSurfaceColor : pallete.collectionMenuCellBackgroundColor;
}

+ (UIColor *)pageColorForPallete:(TGPresentationPallete *)pallete
{
    return pallete.collectionMenuBackgroundColor;
}

+ (CGFloat)titleTopForFont:(UIFont *)font centerY:(CGFloat)centerY
{
    CGFloat baseline = centerY + OGPlatformFontCapHeight(font) / 2.0f;
    return TGScreenPixelFloor(baseline - CGCeil(font.ascender) + TGScreenPixel / 2.0f);
}

+ (UIColor *)controlColorForPallete:(TGPresentationPallete *)pallete
{
    if ([TGPresentation materialStyle])
        return pallete.textColor;
    return pallete.isDark ? [UIColor whiteColor] : [UIColor blackColor];
}

+ (bool)chatHeaderEnabled
{
    return [TGPresentation materialStyle] || [TGOnegramSettings boolForKey:TGOnegramSettingMaterialChatHeader];
}

+ (bool)personalChatEnabled
{
    return [TGPresentation materialStyle] && [TGOnegramSettings integerForKey:TGOnegramSettingMaterialChatLook] == TGMaterialChatLookPersonal;
}

+ (bool)rotatesAvatars
{
    return [TGPresentation materialStyle] && [TGOnegramSettings boolForKey:TGOnegramSettingMaterialRotatingAvatars] && ![TGOnegramPowerSaving restricts:TGOnegramPowerSavingOptionEffects];
}

+ (bool)navigationBarEnabled
{
    return [TGPresentation materialStyle] || [TGOnegramSettings boolForKey:TGOnegramSettingMaterialNavigationBar];
}

+ (bool)floatingButtonEnabled
{
    return ![TGPresentation materialStyle] && [TGOnegramSettings boolForKey:TGOnegramSettingMaterialFloatingButton];
}

@end
