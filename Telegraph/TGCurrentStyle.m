#import "TGCurrentStyle.h"

#import "../OnegramRuntime/OGDeviceTier.h"
#import "../OnegramPlatform/OGPlatformVersion.h"

#import "TGOnegramSettings.h"
#import "TGOnegramPowerSaving.h"

@implementation TGCurrentStyle

+ (OGCurrentGlassLevel)glassLevel
{
    if (!OGCurrentGlassLiveAvailable())
        return OGCurrentGlassLevelStatic;
    switch ((TGCurrentGlassSetting)[TGOnegramSettings integerForKey:TGOnegramSettingCurrentGlass])
    {
        case TGCurrentGlassSettingLive:
            return OGCurrentGlassLevelLive;
        case TGCurrentGlassSettingStatic:
            return OGCurrentGlassLevelStatic;
        case TGCurrentGlassSettingAutomatic:
            break;
    }
    if (OGDeviceTierCurrent() == OGDeviceTierLow || [TGOnegramPowerSaving restricts:TGOnegramPowerSavingOptionEffects])
        return OGCurrentGlassLevelStatic;
    return OGCurrentGlassLevelLive;
}

+ (bool)sharpBackdrop
{
    return OGPlatformSystemVersionAtLeast(17.0f) && OGDeviceTierCurrent() == OGDeviceTierHigh;
}

+ (void)configureGlassView:(OGCurrentGlassView *)glassView dark:(bool)dark
{
    glassView.level = [self glassLevel];
    glassView.sharpBackdrop = [self sharpBackdrop];
    glassView.dark = dark;
}

@end
