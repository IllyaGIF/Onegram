#import "TGClassicPlayerStyle.h"

#import "TGOnegramSettings.h"

NSString *const TGClassicPlayerElementTopBar = @"topBar";

static NSString *const TGClassicPlayerStyleKeyPrefix = @"Onegram.ClassicPlayer.";

@implementation TGClassicPlayerStyle

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _cover = (TGClassicPlayerCover)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerCover];
        _coverSize = [TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerCoverSize];
        _coverRadius = [TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerCoverRadius];
        _discSpin = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerDiscSpin];
        _coverSwipe = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerCoverSwipe];
        _coverFlow = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerCoverFlow];
        _coverShrink = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerCoverShrink];
        _coverFade = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerCoverFade];
        _colors = (TGClassicPlayerColors)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerColors];
        _background = (TGClassicPlayerBackground)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerBackground];
        _titleAbove = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerTitleAbove];
        _titleAlign = [TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerTitleAlign];
        _titleSize = [TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerTitleSize];
        _wavy = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerWavy];
        _handle = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerHandle];
        _trackSize = [TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerTrackSize];
        _controlsSize = [TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerControlsSize];
        _showModes = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerShowModes];
        _showLyrics = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerShowLyrics];
        _showQueue = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerShowQueue];
        _actionsStyle = [TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerActionsStyle];
        _showFormat = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerShowFormat];
        _showLike = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerShowLike];
        _showSearch = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerShowSearch];
        _showShare = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerShowShare];
        _glassButtons = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerGlassButtons];
        _glassPanel = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerGlassPanel];
        _miniCover = (TGClassicMiniCover)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerMiniCover];
        _miniShape = (TGClassicMiniShape)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerMiniShape];
        _miniProgress = (TGClassicMiniProgress)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerMiniProgress];
        _miniColors = (TGClassicMiniColors)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerMiniColors];
        _miniAlign = [TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerMiniAlign];
        _miniCompact = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerMiniCompact];
        _miniArtist = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerMiniArtist];
        _miniPrevious = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerMiniPrevious];
        _miniNext = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerMiniNext];
        _miniClose = [TGOnegramSettings boolForKey:TGOnegramSettingClassicPlayerMiniClose];
        _miniGlassShape = (TGClassicMiniGlassShape)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerMiniGlassShape];
        _miniGlassTint = (TGClassicMiniGlassTint)[TGOnegramSettings integerForKey:TGOnegramSettingClassicPlayerMiniGlassTint];
        _blockOrder = [TGClassicPlayerStyle storedBlockOrder];
    }
    return self;
}

+ (TGClassicPlayerStyle *)currentStyle
{
    return [[TGClassicPlayerStyle alloc] init];
}

+ (bool)affectedByNotification:(NSNotification *)notification
{
    return [notification.userInfo[TGOnegramSettingsChangedKey] hasPrefix:TGClassicPlayerStyleKeyPrefix];
}

+ (void)reset
{
    [TGOnegramSettings resetValuesForKeysWithPrefix:TGClassicPlayerStyleKeyPrefix];
}

+ (NSArray *)storedBlockOrder
{
    NSMutableArray *order = [[NSMutableArray alloc] init];
    NSArray *defaultOrder = @[@(TGClassicPlayerBlockProgress), @(TGClassicPlayerBlockControls), @(TGClassicPlayerBlockActions)];
    for (NSString *component in [[TGOnegramSettings stringForKey:TGOnegramSettingClassicPlayerOrder] componentsSeparatedByString:@","])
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
    [TGOnegramSettings setString:[blockOrder componentsJoinedByString:@","] forKey:TGOnegramSettingClassicPlayerOrder];
}

@end
