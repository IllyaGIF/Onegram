#import "TGBrandedPlayerStyle.h"

#import "TGOnegramSettings.h"

static NSString *const TGBrandedPlayerStyleKeyPrefix = @"Onegram.BrandedPlayer.";

@implementation TGBrandedPlayerStyle

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _center = (TGBrandedPlayerCenter)[TGOnegramSettings integerForKey:TGOnegramSettingBrandedPlayerCenter];
        _display = (OGPlayerDisplayColor)[TGOnegramSettings integerForKey:TGOnegramSettingBrandedPlayerDisplay];
        _displayCover = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerDisplayCover];
        _titleAlign = [TGOnegramSettings integerForKey:TGOnegramSettingBrandedPlayerTitleAlign];
        _time = (TGBrandedPlayerTime)[TGOnegramSettings integerForKey:TGOnegramSettingBrandedPlayerTime];
        _knob = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerKnob];
        _controlsSize = [TGOnegramSettings integerForKey:TGOnegramSettingBrandedPlayerControlsSize];
        _showModes = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerShowModes];
        _showVolume = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerShowVolume];
        _showRowIcon = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerShowRowIcon];
        _showRowDuration = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerShowRowDuration];
        _miniDisplay = (OGPlayerDisplayColor)[TGOnegramSettings integerForKey:TGOnegramSettingBrandedPlayerMiniDisplay];
        _miniIcon = (TGBrandedMiniIcon)[TGOnegramSettings integerForKey:TGOnegramSettingBrandedPlayerMiniIcon];
        _miniTime = (TGBrandedMiniTime)[TGOnegramSettings integerForKey:TGOnegramSettingBrandedPlayerMiniTime];
        _miniProgress = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerMiniProgress];
        _miniNext = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerMiniNext];
        _miniClose = [TGOnegramSettings boolForKey:TGOnegramSettingBrandedPlayerMiniClose];
    }
    return self;
}

+ (TGBrandedPlayerStyle *)currentStyle
{
    return [[TGBrandedPlayerStyle alloc] init];
}

+ (bool)affectedByNotification:(NSNotification *)notification
{
    return [notification.userInfo[TGOnegramSettingsChangedKey] hasPrefix:TGBrandedPlayerStyleKeyPrefix];
}

+ (void)reset
{
    [TGOnegramSettings resetValuesForKeysWithPrefix:TGBrandedPlayerStyleKeyPrefix];
}

@end
