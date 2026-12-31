#import "TGMaterialPlayerStyle.h"

#import "TGOnegramSettings.h"

static NSString *const TGMaterialPlayerStyleKeyPrefix = @"Onegram.PlayerStyle.";

@implementation TGMaterialPlayerStyle

+ (NSDictionary *)playerKeys
{
    static NSDictionary *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        keys = @{
            @"cover": TGOnegramSettingPlayerStyleCover,
            @"coverSize": TGOnegramSettingPlayerStyleCoverSize,
            @"coverRadius": TGOnegramSettingPlayerStyleCoverRadius,
            @"discSpin": TGOnegramSettingPlayerStyleDiscSpin,
            @"coverSwipe": TGOnegramSettingPlayerStyleCoverSwipe,
            @"coverExtend": TGOnegramSettingPlayerStyleCoverExtend,
            @"titleAlign": TGOnegramSettingPlayerStyleTitleAlign,
            @"titleSize": TGOnegramSettingPlayerStyleTitleSize,
            @"titleAbove": TGOnegramSettingPlayerStyleTitleAbove,
            @"showActions": TGOnegramSettingPlayerStyleShowActions,
            @"actionsStyle": TGOnegramSettingPlayerStyleActionsStyle,
            @"showModes": TGOnegramSettingPlayerStyleShowModes,
            @"showLike": TGOnegramSettingPlayerStyleShowLike,
            @"showSource": TGOnegramSettingPlayerStyleShowSource,
            @"wavy": TGOnegramSettingPlayerStyleWavy,
            @"controlsSize": TGOnegramSettingPlayerStyleControlsSize,
            @"colors": TGOnegramSettingPlayerStyleColors,
            @"background": TGOnegramSettingPlayerStyleBackground
        };
    });
    return keys;
}

+ (NSArray *)miniPlayerKeys
{
    return @[
        TGOnegramSettingPlayerStyleMiniCover,
        TGOnegramSettingPlayerStyleMiniShape,
        TGOnegramSettingPlayerStyleMiniProgress,
        TGOnegramSettingPlayerStyleMiniColors,
        TGOnegramSettingPlayerStyleMiniCompact,
        TGOnegramSettingPlayerStyleMiniArtist,
        TGOnegramSettingPlayerStyleMiniPrevious,
        TGOnegramSettingPlayerStyleMiniNext,
        TGOnegramSettingPlayerStyleMiniClose
    ];
}

+ (bool)affectedByNotification:(NSNotification *)notification
{
    return [notification.userInfo[TGOnegramSettingsChangedKey] hasPrefix:TGMaterialPlayerStyleKeyPrefix];
}

+ (bool)miniPlayerAffectedByNotification:(NSNotification *)notification
{
    return [[self miniPlayerKeys] containsObject:notification.userInfo[TGOnegramSettingsChangedKey]];
}

+ (NSArray *)blockOrder
{
    NSMutableArray *order = [[NSMutableArray alloc] init];
    NSArray *defaultOrder = @[@(TGMaterialPlayerBlockProgress), @(TGMaterialPlayerBlockControls), @(TGMaterialPlayerBlockActions)];
    for (NSString *component in [[TGOnegramSettings stringForKey:TGOnegramSettingPlayerStyleOrder] componentsSeparatedByString:@","])
    {
        NSNumber *block = @([component intValue]);
        if (component.length != 0 && [defaultOrder containsObject:block] && ![order containsObject:block])
            [order addObject:block];
    }
    for (NSNumber *block in defaultOrder)
    {
        if (![order containsObject:block])
            [order addObject:block];
    }
    return order;
}

+ (void)setBlockOrder:(NSArray *)blockOrder
{
    [TGOnegramSettings setString:[blockOrder componentsJoinedByString:@","] forKey:TGOnegramSettingPlayerStyleOrder];
}

+ (NSDictionary *)playerState
{
    NSMutableDictionary *state = [[NSMutableDictionary alloc] init];
    [[self playerKeys] enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *key, __unused BOOL *stop)
    {
        state[name] = @([TGOnegramSettings integerForKey:key]);
    }];
    state[@"order"] = [self blockOrder];
    return state;
}

+ (void)reset
{
    for (NSString *key in [[[self playerKeys] allValues] arrayByAddingObjectsFromArray:[self miniPlayerKeys]])
        [TGOnegramSettings resetValueForKey:key];
    [TGOnegramSettings resetValueForKey:TGOnegramSettingPlayerStyleOrder];
}

@end
