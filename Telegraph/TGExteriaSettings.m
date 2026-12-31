#import "TGExteriaSettings.h"

#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "../OnegramPlatform/OGPlatformInterfaceScale.h"
#import "../OnegramRuntime/OGLogCatalog.h"

#import "TGAppDelegate.h"
#import "TGAppearanceController.h"
#import "TGCloudTheme.h"
#import "TGCrashReportCenter.h"
#import "TGDatabase.h"
#import "TGIconBadge.h"
#import "TGLocalizationSignals.h"
#import "TGMainTabsController.h"
#import "TGMusicPlayer.h"
#import "TGNightPresentationPallete.h"
#import "TGOnegramBrowser.h"
#import "TGOnegramChatWallpapers.h"
#import "TGOnegramMessageFilters.h"
#import "TGOnegramPowerSaving.h"
#import "TGOnegramProxyTools.h"
#import "TGOnegramSettings.h"
#import "TGOnegramSettingsPages.h"
#import "TGOnegramTranslator.h"
#import "TGOwnGradientWallpaper.h"
#import "TGPresentation.h"
#import "TGPresentationCustomColors.h"
#import "TGProxyItem.h"
#import "TGProxySignals.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"
#import "TGWallpaperEffects.h"
#import "TGWallpaperManager.h"

typedef dispatch_block_t (^TGExteriaChange)(void);

typedef enum {
    TGExteriaNightModeOff = 0,
    TGExteriaNightModeScheduled,
    TGExteriaNightModeAdaptive,
    TGExteriaNightModeSystem
} TGExteriaNightMode;

typedef enum {
    TGExteriaWallpaperStandard = 0,
    TGExteriaWallpaperColors,
    TGExteriaWallpaperPhoto
} TGExteriaWallpaperKind;

typedef enum {
    TGExteriaTabChats = 0,
    TGExteriaTabContacts,
    TGExteriaTabSettings,
    TGExteriaTabProfile,
    TGExteriaTabCalls,
    TGExteriaTabNews
} TGExteriaTab;

typedef enum {
    TGExteriaPeerUser = 1,
    TGExteriaPeerGroup = 2,
    TGExteriaPeerChannel = 3
} TGExteriaPeerKind;

static NSString *const TGExteriaBundleIdentifier = @"com.sqmrak.exteria";
static NSString *const TGExteriaMobileLibraryPath = @"/var/mobile/Library";
static NSString *const TGExteriaWallpaperKindKey = @"exteria.wallpaper.kind";
static const int TGExteriaMinimumSystemVersion = 5;
static const NSInteger TGExteriaDoubleTapReaction = 1;
static const NSInteger TGExteriaMaximumBubbleRadius = 17;
static const CGFloat TGExteriaMinimumFontSize = 14.0f;
static const CGFloat TGExteriaMaximumFontSize = 26.0f;
static const CGFloat TGExteriaAccentBrightness = 0.745f;
static const CGFloat TGExteriaWallpaperMaximumDimming = 0.8f;
static const NSInteger TGExteriaOLEDSurfaceTone = 5;
static const int32_t TGExteriaNightPalleteIndex = 2;
static const NSUInteger TGExteriaTabSlotCount = 4;
static const uint32_t TGExteriaLiteChatStickers = 2;
static const uint32_t TGExteriaLiteChatEmoji = 16 | 4096;
static const uint32_t TGExteriaLiteDust = 65536;
static const int TGExteriaSecondsPerDay = 24 * 60 * 60;

static TGCloudTheme *TGExteriaStoredTheme(NSString *identifier)
{
    if (identifier == nil)
        return nil;
    for (TGCloudTheme *theme in [TGCloudTheme storedThemes])
    {
        if ([theme.identifier isEqualToString:identifier])
            return theme;
    }
    return nil;
}

static dispatch_block_t TGExteriaSetColor(UIColor *color, TGPresentationColorParameter *parameter, TGPresentationPallete *pallete)
{
    UIColor *previousColor = [TGPresentationCustomColors hasCustomColorForParameter:parameter pallete:pallete] ? [TGPresentationCustomColors colorForParameter:parameter pallete:pallete] : nil;
    [TGPresentationCustomColors setColor:color forParameter:parameter pallete:pallete];
    return ^
    {
        [TGPresentationCustomColors setColor:previousColor forParameter:parameter pallete:pallete];
    };
}

static void TGExteriaSetCacheDuration(NSNumber *seconds)
{
    [[NSUserDefaults standardUserDefaults] setObject:seconds forKey:@"keepMediaSeconds"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [TGDatabaseInstance() processAndScheduleMediaCleanup];
}

@interface TGExteriaSettings ()
{
    NSDictionary *_values;
    NSString *_supportPath;
    NSMutableArray *_interfaceChanges;
    NSMutableDictionary *_changes;
    NSMutableArray *_reverts;
    bool _requiresRestart;
    bool _classicStyle;
    bool _appleStyle;
    bool _automaticNight;
    bool _darkBase;
}

@property (nonatomic, strong) NSString *importedThemeIdentifier;

@end

@implementation TGExteriaSettings

#pragma mark - Source

+ (void)loadInstalledSettings:(void (^)(TGExteriaSettings *settings))completion
{
    if (iosMajorVersion() < TGExteriaMinimumSystemVersion)
    {
        completion(nil);
        return;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        NSString *libraryPath = nil;
        NSDictionary *values = [self latestValuesWithLibraryPath:&libraryPath];
        dispatch_async(dispatch_get_main_queue(), ^
        {
            completion(values == nil ? nil : [[TGExteriaSettings alloc] initWithValues:values libraryPath:libraryPath]);
        });
    });
}

+ (NSDictionary *)latestValuesWithLibraryPath:(NSString *__autoreleasing *)latestLibraryPath
{
    NSMutableArray *libraryPaths = [[NSMutableArray alloc] initWithObjects:TGExteriaMobileLibraryPath, nil];
    for (NSString *documentsPath in [OGLogCatalog containerDocumentsPathsForBundleIdentifier:TGExteriaBundleIdentifier])
        [libraryPaths addObject:[[documentsPath stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"Library"]];

    NSDictionary *latestValues = nil;
    NSDate *latestDate = nil;
    for (NSString *libraryPath in libraryPaths)
    {
        NSString *preferencesPath = [[libraryPath stringByAppendingPathComponent:@"Preferences"] stringByAppendingPathComponent:[TGExteriaBundleIdentifier stringByAppendingPathExtension:@"plist"]];
        NSDictionary *values = [[NSDictionary alloc] initWithContentsOfFile:preferencesPath];
        if (values.count == 0)
            continue;
        NSDate *date = [[[NSFileManager defaultManager] attributesOfItemAtPath:preferencesPath error:NULL] fileModificationDate] ?: [NSDate distantPast];
        if (latestDate != nil && [latestDate compare:date] != NSOrderedAscending)
            continue;
        latestValues = values;
        latestDate = date;
        *latestLibraryPath = libraryPath;
    }
    return latestValues;
}

- (instancetype)initWithValues:(NSDictionary *)values libraryPath:(NSString *)libraryPath
{
    self = [super init];
    if (self != nil)
    {
        _values = values;
        _supportPath = [[libraryPath stringByAppendingPathComponent:@"Application Support"] stringByAppendingPathComponent:@"Exteria"];
        _interfaceChanges = [[NSMutableArray alloc] init];
        _changes = [[NSMutableDictionary alloc] init];
        [self collectTheme];
        [self collectAppearance];
        [self collectTabs];
        [self collectChatList];
        [self collectChats];
        [self collectGestures];
        [self collectNotifications];
        [self collectPrivacy];
        [self collectTranslator];
        [self collectPowerSaving];
        [self collectConnection];
        [self collectUnsupported];
    }
    return self;
}

- (NSNumber *)numberForKey:(NSString *)key
{
    id value = _values[key];
    return [value isKindOfClass:[NSNumber class]] ? value : nil;
}

- (NSString *)stringForKey:(NSString *)key
{
    id value = _values[key];
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

- (NSArray *)arrayForKey:(NSString *)key
{
    id value = _values[key];
    return [value isKindOfClass:[NSArray class]] ? value : nil;
}

- (NSInteger)integerForKey:(NSString *)key minimum:(NSInteger)minimum maximum:(NSInteger)maximum fallback:(NSInteger)fallback
{
    NSNumber *value = [self numberForKey:key];
    return value == nil ? fallback : MAX(minimum, MIN(maximum, [value integerValue]));
}

- (NSString *)readableSupportFileNamed:(NSString *)name
{
    if (name.length == 0)
        return nil;
    NSString *path = [_supportPath stringByAppendingPathComponent:[name lastPathComponent]];
    return [[NSFileManager defaultManager] isReadableFileAtPath:path] ? path : nil;
}

#pragma mark - Changes

- (NSIndexSet *)sections
{
    NSMutableIndexSet *sections = [[NSMutableIndexSet alloc] init];
    if (_interfaceChanges.count != 0)
        [sections addIndex:TGExteriaSectionAppearance];
    for (NSNumber *section in _changes)
        [sections addIndex:[section unsignedIntegerValue]];
    return sections;
}

- (NSUInteger)changeCountInSections:(NSIndexSet *)sections
{
    __block NSUInteger count = [sections containsIndex:TGExteriaSectionAppearance] ? _interfaceChanges.count : 0;
    [sections enumerateIndexesUsingBlock:^(NSUInteger section, __unused BOOL *stop)
    {
        NSArray *changes = _changes[@(section)];
        count += changes.count;
    }];
    return count;
}

- (bool)requiresRestartForSections:(NSIndexSet *)sections
{
    return _requiresRestart && [sections containsIndex:TGExteriaSectionAppearance];
}

- (void)addInterfaceChange:(TGExteriaChange)change
{
    [_interfaceChanges addObject:[change copy]];
}

- (void)addChangeInSection:(TGExteriaSection)section change:(TGExteriaChange)change
{
    NSMutableArray *changes = _changes[@(section)];
    if (changes == nil)
    {
        changes = [[NSMutableArray alloc] init];
        _changes[@(section)] = changes;
    }
    [changes addObject:[change copy]];
}

- (void)setBool:(bool)value forKey:(NSString *)key section:(TGExteriaSection)section
{
    if ([TGOnegramSettings boolForKey:key] == value)
        return;
    [self addChangeInSection:section change:^dispatch_block_t
    {
        bool previousValue = [TGOnegramSettings boolForKey:key];
        [TGOnegramSettings setBool:value forKey:key];
        return ^
        {
            [TGOnegramSettings setBool:previousValue forKey:key];
        };
    }];
}

- (void)setInteger:(NSInteger)value forKey:(NSString *)key section:(TGExteriaSection)section
{
    if ([TGOnegramSettings integerForKey:key] == value)
        return;
    [self addChangeInSection:section change:^dispatch_block_t
    {
        NSInteger previousValue = [TGOnegramSettings integerForKey:key];
        [TGOnegramSettings setInteger:value forKey:key];
        return ^
        {
            [TGOnegramSettings setInteger:previousValue forKey:key];
        };
    }];
}

- (void)setString:(NSString *)value forKey:(NSString *)key section:(TGExteriaSection)section
{
    if ([[TGOnegramSettings stringForKey:key] isEqualToString:value])
        return;
    [self addChangeInSection:section change:^dispatch_block_t
    {
        NSString *previousValue = [TGOnegramSettings stringForKey:key];
        [TGOnegramSettings setString:value forKey:key];
        return ^
        {
            [TGOnegramSettings setString:previousValue forKey:key];
        };
    }];
}

- (void)setArray:(NSArray *)value forKey:(NSString *)key section:(TGExteriaSection)section
{
    if ([[TGOnegramSettings arrayForKey:key] isEqualToArray:value])
        return;
    [self addChangeInSection:section change:^dispatch_block_t
    {
        NSArray *previousValue = [TGOnegramSettings arrayForKey:key];
        [TGOnegramSettings setArray:value forKey:key];
        return ^
        {
            [TGOnegramSettings setArray:previousValue forKey:key];
        };
    }];
}

- (void)setSecret:(NSString *)secret forKey:(NSString *)key section:(TGExteriaSection)section
{
    if ([[TGOnegramSettings secretForKey:key] isEqualToString:secret])
        return;
    [self addChangeInSection:section change:^dispatch_block_t
    {
        NSString *previousSecret = [TGOnegramSettings secretForKey:key];
        [TGOnegramSettings setSecret:secret forKey:key];
        return ^
        {
            [TGOnegramSettings setSecret:previousSecret forKey:key];
        };
    }];
}

- (void)transferSwitches:(NSDictionary *)keys section:(TGExteriaSection)section inverted:(bool)inverted
{
    for (NSString *key in keys)
    {
        NSNumber *value = [self numberForKey:key];
        if (value != nil)
            [self setBool:[value boolValue] != inverted forKey:keys[key] section:section];
    }
}

- (void)transferChoiceForKey:(NSString *)key values:(NSDictionary *)values toKey:(NSString *)targetKey section:(TGExteriaSection)section
{
    NSNumber *value = [self numberForKey:key];
    if (value == nil)
        return;
    NSNumber *target = values[@([value integerValue])];
    if (target == nil)
        _unsupportedCount++;
    else
        [self setInteger:[target integerValue] forKey:targetKey section:section];
}

- (void)applySections:(NSIndexSet *)sections
{
    NSMutableArray *reverts = [[NSMutableArray alloc] init];
    [TGAppDelegateInstance rebuildInterfaceAnimated:false applyingChange:^
    {
        void (^applyChanges)(NSArray *) = ^(NSArray *changes)
        {
            for (TGExteriaChange change in changes)
            {
                dispatch_block_t revert = change();
                if (revert != nil)
                    [reverts addObject:[revert copy]];
            }
        };
        if ([sections containsIndex:TGExteriaSectionAppearance] && _interfaceChanges.count != 0)
        {
            [reverts addObject:[self interfaceRevert]];
            applyChanges(_interfaceChanges);
        }
        [sections enumerateIndexesUsingBlock:^(NSUInteger section, __unused BOOL *stop)
        {
            applyChanges(_changes[@(section)]);
        }];
        [TGOnegramPowerSaving invalidate];
        [TGAppDelegateInstance saveSettings];
    }];
    _reverts = reverts;
}

- (void)revert
{
    NSArray *reverts = _reverts;
    _reverts = nil;
    [TGAppDelegateInstance rebuildInterfaceAnimated:false applyingChange:^
    {
        if (_importedThemeIdentifier != nil)
            [TGCloudTheme removeStoredThemeWithIdentifier:_importedThemeIdentifier];
        _importedThemeIdentifier = nil;
        for (dispatch_block_t revert in [reverts reverseObjectEnumerator])
            revert();
        [TGOnegramPowerSaving invalidate];
        [TGAppDelegateInstance saveSettings];
    }];
}

- (dispatch_block_t)interfaceRevert
{
    TGInterfaceStyle style = [TGPresentation interfaceStyle];
    TGPresentationPallete *pallete = [TGPresentation currentSavedPallete];
    NSString *themeIdentifier = [TGCloudTheme activeThemeIdentifier];
    TGWallpaperInfo *wallpaper = [[TGWallpaperManager instance] savedWallpaperInfo];
    if ([wallpaper isKindOfClass:[TGCustomImageWallpaperInfo class]] && [wallpaper imageData] == nil)
        wallpaper = [[TGCustomImageWallpaperInfo alloc] initWithImage:[[TGWallpaperManager instance] currentWallpaperImage]];
    return ^
    {
        [TGPresentation setInterfaceStyle:style];
        TGCloudTheme *theme = TGExteriaStoredTheme(themeIdentifier);
        if (theme != nil)
            [theme apply];
        else
        {
            [TGCloudTheme resetInstalledTheme];
            [TGPresentation switchToPallete:pallete];
        }
        if (wallpaper != nil)
            [[TGWallpaperManager instance] setCurrentWallpaperWithInfo:wallpaper];
    };
}

#pragma mark - Theme

- (void)collectTheme
{
    [self collectInterfaceStyle];
    [self collectDarkTheme];
    bool importedTheme = [self collectImportedTheme];
    if (!importedTheme)
        [self collectAccentColor];
    [self collectAutomaticNight];
    [self collectWallpaper];
    [self collectChatWallpapers];
}

- (void)collectInterfaceStyle
{
    NSNumber *classicValue = [self numberForKey:@"ExteriaClassicTheme"];
    NSNumber *appleValue = [self numberForKey:@"exteria.theme.apple"];
    bool classicAvailable = iosMajorVersion() <= 10 || [[self numberForKey:@"exteria.developer.classicAnywhere"] boolValue];
    _classicStyle = classicAvailable && (classicValue != nil ? [classicValue boolValue] : iosMajorVersion() <= 6);
    _appleStyle = !_classicStyle && [appleValue boolValue];
    if (classicValue == nil && appleValue == nil)
        return;
    if (!_classicStyle && !_appleStyle)
    {
        _unsupportedCount++;
        return;
    }
    TGInterfaceStyle style = _classicStyle ? TGInterfaceStyleClassic : TGInterfaceStyleModern;
    if ([TGPresentation interfaceStyle] == style)
        return;
    if (_classicStyle && ![TGPresentation classicThemeStyleAvailable])
    {
        _unsupportedCount++;
        return;
    }
    [self addInterfaceChange:^dispatch_block_t
    {
        [TGPresentation setInterfaceStyle:style];
        return nil;
    }];
}

- (void)collectDarkTheme
{
    TGExteriaNightMode nightMode = [self nightMode];
    _automaticNight = nightMode == TGExteriaNightModeScheduled || nightMode == TGExteriaNightModeAdaptive;
    _darkBase = !_automaticNight && [[self numberForKey:@"ExteriaDarkTheme"] boolValue];
    if (_darkBase)
    {
        [self addInterfaceChange:^dispatch_block_t
        {
            [TGAppearanceController applyPallete:[[TGNightPresentationPallete alloc] init]];
            return nil;
        }];
    }
    if ((_darkBase || _automaticNight) && !_classicStyle && !_appleStyle && [[self numberForKey:@"exteria.theme.oled"] boolValue])
        [self setInteger:TGExteriaOLEDSurfaceTone forKey:TGOnegramSettingAppearanceNightSurface section:TGExteriaSectionAppearance];
}

- (TGExteriaNightMode)nightMode
{
    return (TGExteriaNightMode)[self integerForKey:@"exteria.night.mode" minimum:TGExteriaNightModeOff maximum:TGExteriaNightModeSystem fallback:TGExteriaNightModeOff];
}

- (void)collectAutomaticNight
{
    TGPresentationAutoNightPreferences *(^update)(TGPresentationAutoNightPreferences *) = nil;
    switch ([self nightMode])
    {
        case TGExteriaNightModeOff:
            return;
        case TGExteriaNightModeSystem:
            _unsupportedCount++;
            return;
        case TGExteriaNightModeAdaptive:
        {
            CGFloat threshold = [self integerForKey:@"exteria.night.threshold" minimum:0 maximum:100 fallback:25] / 100.0f;
            update = ^TGPresentationAutoNightPreferences *(TGPresentationAutoNightPreferences *preferences)
            {
                return [preferences brightnessModeWithThreshold:threshold];
            };
            break;
        }
        case TGExteriaNightModeScheduled:
        {
            NSNumber *latitude = [self numberForKey:@"exteria.night.latitude"];
            NSNumber *longitude = [self numberForKey:@"exteria.night.longitude"];
            if ([[self numberForKey:@"exteria.night.bysun"] boolValue] && latitude != nil && longitude != nil)
            {
                update = ^TGPresentationAutoNightPreferences *(TGPresentationAutoNightPreferences *preferences)
                {
                    return [preferences sunsetSunriseModeWithLatitude:[latitude doubleValue] longitude:[longitude doubleValue] cachedLocationName:nil];
                };
                break;
            }
            int32_t start = (int32_t)[self integerForKey:@"exteria.night.from" minimum:0 maximum:24 * 60 - 1 fallback:22 * 60] * 60;
            int32_t end = (int32_t)[self integerForKey:@"exteria.night.to" minimum:0 maximum:24 * 60 - 1 fallback:8 * 60] * 60;
            update = ^TGPresentationAutoNightPreferences *(TGPresentationAutoNightPreferences *preferences)
            {
                return [preferences scheduledModeWithStart:start end:end];
            };
            break;
        }
    }
    [self addInterfaceChange:^dispatch_block_t
    {
        __block TGPresentationAutoNightPreferences *previousPreferences = nil;
        [TGPresentation updateAutoNightPreferences:^TGPresentationAutoNightPreferences *(TGPresentationAutoNightPreferences *preferences)
        {
            previousPreferences = preferences;
            return [update(preferences) preferredPalette:TGExteriaNightPalleteIndex];
        }];
        return ^
        {
            [TGPresentation updateAutoNightPreferences:^TGPresentationAutoNightPreferences *(__unused TGPresentationAutoNightPreferences *preferences)
            {
                return previousPreferences;
            }];
        };
    }];
}

- (bool)collectImportedTheme
{
    if (_classicStyle || _appleStyle)
        return false;
    NSString *selectionKey = _darkBase ? @"exteria.imported-theme.dark" : @"exteria.imported-theme.day";
    if (_automaticNight && [[self numberForKey:@"exteria.imported-theme.dark"] boolValue])
        _unsupportedCount++;
    if (![[self numberForKey:selectionKey] boolValue])
        return false;
    NSString *path = [self readableSupportFileNamed:_darkBase ? @"imported-night.tgios-theme" : @"imported-day.tgios-theme"];
    if (path == nil)
    {
        _unsupportedCount++;
        return true;
    }
    TGWallpaperInfo *(^wallpaper)(void) = [self wallpaperGenerator];
    __weak TGExteriaSettings *weakSelf = self;
    [self addInterfaceChange:^dispatch_block_t
    {
        id<SDisposable> disposable = [[[TGCloudTheme themeWithFileAtPath:path fileName:[path lastPathComponent]] deliverOn:[SQueue mainQueue]] startWithNext:^(TGCloudTheme *theme)
        {
            NSArray *previousIdentifiers = [[TGCloudTheme storedThemes] valueForKey:@"identifier"];
            [TGAppDelegateInstance rebuildInterfaceAnimated:false applyingChange:^
            {
                [theme install];
                if (![previousIdentifiers containsObject:theme.identifier])
                    [weakSelf setImportedThemeIdentifier:theme.identifier];
                TGWallpaperInfo *info = wallpaper == nil ? nil : wallpaper();
                if (info != nil)
                    [[TGWallpaperManager instance] setCurrentWallpaperWithInfo:info];
            }];
        } error:^(__unused id error)
        {
            TGLog(@"[Onegram] exteria theme could not be opened");
        } completed:nil];
        return ^
        {
            [disposable dispose];
        };
    }];
    return true;
}

- (void)collectAccentColor
{
    NSString *suffix = _appleStyle ? @".apple" : @"";
    if (![[self numberForKey:[@"ExteriaThemeCustomTintOn" stringByAppendingString:suffix]] boolValue])
        return;
    CGFloat hue = [[self numberForKey:[@"ExteriaThemeCustomTintHue" stringByAppendingString:suffix]] floatValue];
    CGFloat saturation = [[self numberForKey:[@"ExteriaThemeCustomTintSaturation" stringByAppendingString:suffix]] floatValue];
    NSNumber *storedBrightness = [self numberForKey:[@"ExteriaThemeCustomTintBrightness" stringByAppendingString:suffix]];
    CGFloat brightness = (storedBrightness == nil ? 1.0f : [storedBrightness floatValue]) * (_appleStyle ? 1.0f : TGExteriaAccentBrightness);
    UIColor *color = [UIColor colorWithHue:MAX(0.0f, MIN(1.0f, hue / 360.0f)) saturation:MAX(0.0f, MIN(1.0f, saturation)) brightness:MAX(0.0f, MIN(1.0f, brightness)) alpha:1.0f];
    bool colorsNightPallete = _automaticNight;
    [self addInterfaceChange:^dispatch_block_t
    {
        NSMutableArray *reverts = [[NSMutableArray alloc] init];
        for (TGPresentationColorParameter *parameter in [TGPresentationCustomColors parametersInSection:TGPresentationColorSectionGeneral])
        {
            if (parameter.preview != TGPresentationColorPreviewAccent)
                continue;
            [reverts addObject:TGExteriaSetColor(color, parameter, TGPresentation.current.pallete)];
            if (colorsNightPallete)
                [reverts addObject:TGExteriaSetColor(color, parameter, [[TGNightPresentationPallete alloc] init])];
        }
        return ^
        {
            for (dispatch_block_t revert in [reverts reverseObjectEnumerator])
                revert();
        };
    }];
}

#pragma mark - Wallpaper

- (NSString *)wallpaperKey:(NSString *)name chat:(NSString *)chat dark:(bool)dark
{
    NSString *key = [@"exteria.wallpaper." stringByAppendingString:name];
    if (chat.length != 0)
        key = [key stringByAppendingFormat:@".%@", chat];
    return dark ? [key stringByAppendingString:@".dark"] : key;
}

- (bool)wallpaperColorsFrom:(uint32_t)first to:(uint32_t)second fitDarkTone:(bool)dark
{
    CGFloat lightness = 0.0f;
    uint32_t colors[2] = {first, second};
    for (int index = 0; index < 2; index++)
        lightness += (0.299f * ((colors[index] >> 16) & 0xff) + 0.587f * ((colors[index] >> 8) & 0xff) + 0.114f * (colors[index] & 0xff)) / 255.0f / 2.0f;
    return dark ? lightness <= 0.45f : lightness >= 0.4f;
}

- (UIImage *(^)(void))photoGeneratorForPath:(NSString *)path chat:(NSString *)chat dark:(bool)dark
{
    NSNumber *storedBlur = [self numberForKey:[self wallpaperKey:@"blur" chat:chat dark:dark]] ?: [self numberForKey:@"exteria.chat.blurwallpaper"];
    bool blur = storedBlur == nil || [storedBlur boolValue];
    CGFloat dimming = [self integerForKey:[self wallpaperKey:@"dim" chat:chat dark:dark] minimum:0 maximum:100 fallback:0] / 100.0f * TGExteriaWallpaperMaximumDimming;
    return [^UIImage *
    {
        UIImage *image = [[UIImage alloc] initWithContentsOfFile:path];
        if (image != nil && blur)
            image = TGWallpaperBlurredImage(image);
        return TGWallpaperDimmedImage(image, dimming);
    } copy];
}

- (TGOwnGradientWallpaperInfo *)gradientForChat:(NSString *)chat keysDark:(bool)keysDark toneDark:(bool)toneDark
{
    uint32_t top = (uint32_t)[self integerForKey:[self wallpaperKey:@"top" chat:chat dark:keysDark] minimum:0 maximum:0xffffff fallback:0xd6e2ee];
    uint32_t bottom = (uint32_t)[self integerForKey:[self wallpaperKey:@"bottom" chat:chat dark:keysDark] minimum:0 maximum:0xffffff fallback:0xc1d2e7];
    if (![self wallpaperColorsFrom:top to:bottom fitDarkTone:toneDark])
        return nil;
    NSInteger angle = [self integerForKey:[self wallpaperKey:@"angle" chat:chat dark:keysDark] minimum:0 maximum:359 fallback:45];
    NSArray *colors = top == bottom ? @[@(top)] : @[@(top), @(bottom)];
    return [[TGOwnGradientWallpaperInfo alloc] initWithColors:colors angle:(int32_t)((angle + 270) % 360) blur:100 dimming:0];
}

- (bool)wallpaperUsesDarkKeys
{
    return _darkBase && [self numberForKey:[self wallpaperKey:@"kind" chat:nil dark:true]] != nil;
}

- (TGWallpaperInfo *(^)(void))wallpaperGenerator
{
    bool keysDark = [self wallpaperUsesDarkKeys];
    NSInteger kind = [[self numberForKey:[self wallpaperKey:@"kind" chat:nil dark:keysDark]] integerValue];
    if (kind == TGExteriaWallpaperColors)
    {
        TGOwnGradientWallpaperInfo *gradient = [self gradientForChat:nil keysDark:keysDark toneDark:_darkBase];
        if (gradient == nil)
            return nil;
        return [^TGWallpaperInfo *
        {
            return gradient;
        } copy];
    }
    if (kind == TGExteriaWallpaperPhoto && keysDark == _darkBase)
    {
        NSString *path = [self readableSupportFileNamed:_darkBase ? @"wallpaper-dark.jpg" : @"wallpaper.jpg"];
        if (path == nil)
            return nil;
        UIImage *(^photo)(void) = [self photoGeneratorForPath:path chat:nil dark:keysDark];
        return [^TGWallpaperInfo *
        {
            UIImage *image = photo();
            return image == nil ? nil : [[TGCustomImageWallpaperInfo alloc] initWithImage:image];
        } copy];
    }
    return nil;
}

- (void)collectWallpaper
{
    if (_automaticNight && [[self numberForKey:[self wallpaperKey:@"kind" chat:nil dark:true]] integerValue] != TGExteriaWallpaperStandard)
        _unsupportedCount++;
    bool keysDark = [self wallpaperUsesDarkKeys];
    NSInteger kind = [[self numberForKey:[self wallpaperKey:@"kind" chat:nil dark:keysDark]] integerValue];
    if (kind == TGExteriaWallpaperStandard)
        return;
    TGWallpaperInfo *(^wallpaper)(void) = [self wallpaperGenerator];
    if (wallpaper == nil)
    {
        if (kind == TGExteriaWallpaperPhoto && keysDark == _darkBase)
            _unsupportedCount++;
        return;
    }
    if (kind == TGExteriaWallpaperColors && [self integerForKey:[self wallpaperKey:@"pattern" chat:nil dark:keysDark] minimum:0 maximum:1 fallback:1] != 0 && [self integerForKey:[self wallpaperKey:@"intensity" chat:nil dark:keysDark] minimum:0 maximum:100 fallback:50] > 0)
        _unsupportedCount++;
    [self addInterfaceChange:^dispatch_block_t
    {
        TGWallpaperInfo *info = wallpaper();
        if (info != nil)
            [[TGWallpaperManager instance] setCurrentWallpaperWithInfo:info];
        return nil;
    }];
}

- (int64_t)peerIdForChat:(NSString *)chat
{
    NSArray *components = [[chat substringFromIndex:@"chat".length] componentsSeparatedByString:@"_"];
    if (components.count != 2)
        return 0;
    int64_t identifier = [components[1] longLongValue];
    switch ([components[0] intValue])
    {
        case TGExteriaPeerUser: return TGPeerIdFromUserId(identifier);
        case TGExteriaPeerGroup: return TGPeerIdFromGroupId(identifier);
        case TGExteriaPeerChannel: return TGPeerIdFromChannelId(identifier);
        default: return 0;
    }
}

- (void)collectChatWallpapers
{
    NSString *prefix = [TGExteriaWallpaperKindKey stringByAppendingString:@".chat"];
    NSMutableDictionary *images = [[NSMutableDictionary alloc] init];
    for (NSString *key in _values)
    {
        if (![key isKindOfClass:[NSString class]] || ![key hasPrefix:prefix] || [key hasSuffix:@".dark"] != _darkBase)
            continue;
        NSString *chat = [key substringFromIndex:TGExteriaWallpaperKindKey.length + 1];
        if (_darkBase)
            chat = [chat substringToIndex:chat.length - @".dark".length];
        int64_t peerId = [self peerIdForChat:chat];
        NSInteger kind = [[self numberForKey:key] integerValue];
        if (peerId == 0 || kind == TGExteriaWallpaperStandard)
            continue;
        UIImage *(^image)(void) = nil;
        if (kind == TGExteriaWallpaperColors)
        {
            TGOwnGradientWallpaperInfo *gradient = [self gradientForChat:chat keysDark:_darkBase toneDark:_darkBase];
            if (gradient == nil)
                continue;
            image = ^UIImage *
            {
                return [gradient image];
            };
        }
        else if (kind == TGExteriaWallpaperPhoto)
        {
            NSString *path = [self readableSupportFileNamed:[[NSString alloc] initWithFormat:@"wallpaper-%@%@.jpg", chat, _darkBase ? @"-dark" : @""]];
            if (path != nil)
                image = [self photoGeneratorForPath:path chat:chat dark:_darkBase];
        }
        if (image == nil)
            _unsupportedCount++;
        else
            images[@(peerId)] = [image copy];
    }
    for (NSNumber *peerId in images)
    {
        UIImage *(^image)(void) = images[peerId];
        [self addChangeInSection:TGExteriaSectionAppearance change:^dispatch_block_t
        {
            int64_t identifier = [peerId longLongValue];
            UIImage *previousImage = [TGOnegramChatWallpapers imageForPeerId:identifier];
            [TGOnegramChatWallpapers setImage:image() forPeerId:identifier];
            return ^
            {
                if (previousImage != nil)
                    [TGOnegramChatWallpapers setImage:previousImage forPeerId:identifier];
                else
                    [TGOnegramChatWallpapers removeImageForPeerId:identifier];
            };
        }];
    }
}

#pragma mark - Appearance

- (void)collectAppearance
{
    NSNumber *textSize = [self numberForKey:@"exteria.chat.textsize"];
    if (textSize != nil)
    {
        CGFloat fontSize = MAX(TGExteriaMinimumFontSize, MIN(TGExteriaMaximumFontSize, (CGFloat)[textSize integerValue]));
        if (ABS([TGPresentation fontSize] - fontSize) > FLT_EPSILON)
        {
            [self addChangeInSection:TGExteriaSectionAppearance change:^dispatch_block_t
            {
                CGFloat previousFontSize = [TGPresentation fontSize];
                [TGPresentation setFontSize:fontSize];
                return ^
                {
                    [TGPresentation resetFontSize];
                    if (ABS([TGPresentation fontSize] - previousFontSize) > FLT_EPSILON)
                        [TGPresentation setFontSize:previousFontSize];
                };
            }];
        }
    }

    NSNumber *scale = [self numberForKey:@"exteria.interface.scale"];
    if (scale != nil && OGInterfaceScaleStoredPercent() != [scale integerValue])
    {
        _requiresRestart = true;
        [self addChangeInSection:TGExteriaSectionAppearance change:^dispatch_block_t
        {
            NSInteger previousPercent = OGInterfaceScaleStoredPercent();
            OGInterfaceScaleSetStoredPercent([scale integerValue]);
            return ^
            {
                OGInterfaceScaleSetStoredPercent(previousPercent);
            };
        }];
    }

    if ([self stringForKey:@"ExteriaCustomFontPostScript"].length != 0)
    {
        NSString *fontPath = [self readableSupportFileNamed:[self stringForKey:@"ExteriaCustomFontFile"]];
        if (fontPath == nil)
            _unsupportedCount++;
        else
        {
            _requiresRestart = true;
            [self addChangeInSection:TGExteriaSectionAppearance change:^dispatch_block_t
            {
                NSString *previousFamily = [TGFont customFontFamily];
                NSString *family = [TGFont importFontAtPath:fontPath];
                if (family.length == 0)
                    return nil;
                [TGFont setCustomFontFamily:family];
                return ^
                {
                    [TGFont setCustomFontFamily:previousFamily];
                };
            }];
        }
    }

    NSString *language = [self stringForKey:@"exteria.language"];
    if (language.length != 0)
    {
        NSString *code = @{@"en": @"en", @"ru": @"ru", @"sqmrak": @"ru"}[language];
        if (code == nil)
            _unsupportedCount++;
        else if (![effectiveLocalization().code isEqualToString:code])
        {
            [self addChangeInSection:TGExteriaSectionAppearance change:^dispatch_block_t
            {
                NSString *previousCode = effectiveLocalization().code;
                id<SDisposable> disposable = [[TGLocalizationSignals applyLocalization:code] startWithNext:nil];
                return ^
                {
                    [disposable dispose];
                    [[TGLocalizationSignals applyLocalization:previousCode] startWithNext:nil];
                };
            }];
        }
    }

    NSNumber *snow = [self numberForKey:@"exteria.chat.snow"];
    if (snow != nil)
        [self setInteger:[snow boolValue] ? 1 : 0 forKey:TGOnegramSettingAppearanceSnowfall section:TGExteriaSectionAppearance];

    [self collectAvatarShape];

    NSNumber *bubbleRadius = [self numberForKey:@"exteria.chat.bubbleradius"];
    if (bubbleRadius != nil && !_appleStyle)
        [self setInteger:[bubbleRadius integerValue] >= TGExteriaMaximumBubbleRadius ? -1 : MAX(0, [bubbleRadius integerValue]) forKey:TGOnegramSettingMessagesBubbleRadius section:TGExteriaSectionAppearance];
}

- (void)collectAvatarShape
{
    NSNumber *shape = [self numberForKey:@"exteria.avatar.shape"];
    NSNumber *corner = [self numberForKey:@"exteria.avatar.corner"];
    if (_appleStyle || (shape == nil && corner == nil))
        return;
    NSInteger shapeValue = [shape integerValue];
    if (!_classicStyle || shapeValue > 1 || (shapeValue == 0 && corner == nil))
    {
        _unsupportedCount++;
        return;
    }
    NSInteger roundness = shapeValue == 1 ? 100 : MAX(0, MIN(100, [corner integerValue]));
    [self setInteger:roundness forKey:TGOnegramSettingAppearanceAvatarRoundness section:TGExteriaSectionAppearance];
}

#pragma mark - Tabs

- (NSArray *)storedTabs
{
    NSArray *stored = [self arrayForKey:@"exteria.taborder"];
    NSMutableSet *uniqueTabs = [[NSMutableSet alloc] init];
    for (id tab in stored)
    {
        if ([tab isKindOfClass:[NSNumber class]] && [tab integerValue] >= TGExteriaTabChats && [tab integerValue] <= TGExteriaTabNews)
            [uniqueTabs addObject:@([tab integerValue])];
    }
    if (stored.count == TGExteriaTabSlotCount && uniqueTabs.count == TGExteriaTabSlotCount && [uniqueTabs containsObject:@(TGExteriaTabChats)] && [uniqueTabs containsObject:@(TGExteriaTabSettings)])
        return stored;
    NSNumber *layout = [self numberForKey:@"exteria.tablayout"];
    if (layout == nil)
        return nil;
    if ([layout integerValue] == 1)
        return @[@(TGExteriaTabContacts), @(TGExteriaTabCalls), @(TGExteriaTabChats), @(TGExteriaTabSettings)];
    return @[@(TGExteriaTabChats), @(TGExteriaTabContacts), @(TGExteriaTabSettings), @(TGExteriaTabProfile)];
}

- (void)collectTabs
{
    NSArray *tabs = _appleStyle ? nil : [self storedTabs];
    if (tabs == nil)
        return;
    NSDictionary *indices = @{
        @(TGExteriaTabChats): @(TGMainTabsChatsLogicalIndex),
        @(TGExteriaTabContacts): @(TGMainTabsContactsLogicalIndex),
        @(TGExteriaTabSettings): @(TGMainTabsSettingsLogicalIndex),
        @(TGExteriaTabProfile): @(TGMainTabsProfileLogicalIndex),
        @(TGExteriaTabCalls): @(TGMainTabsCallsLogicalIndex)
    };
    NSMutableArray *visibleTabs = [[NSMutableArray alloc] init];
    for (NSNumber *tab in tabs)
    {
        NSNumber *index = indices[@([tab integerValue])];
        if (index == nil)
            _unsupportedCount++;
        else
            [visibleTabs addObject:index];
    }

    bool showsProfile = [visibleTabs containsObject:@(TGMainTabsProfileLogicalIndex)];
    if (showsProfile && _classicStyle)
    {
        [visibleTabs removeObject:@(TGMainTabsProfileLogicalIndex)];
        showsProfile = false;
        _unsupportedCount++;
    }
    if (!_classicStyle)
        [self setBool:showsProfile forKey:TGOnegramSettingInterfaceModern section:TGExteriaSectionAppearance];

    NSArray *defaultOrder = [TGMainTabsController defaultTabOrderForModernLayout:showsProfile];
    NSMutableArray *order = [[NSMutableArray alloc] initWithArray:visibleTabs];
    for (NSNumber *index in defaultOrder)
    {
        if (![order containsObject:index])
            [order addObject:index];
    }
    [self setBool:![visibleTabs containsObject:@(TGMainTabsContactsLogicalIndex)] forKey:TGOnegramSettingInterfaceHideContactsTab section:TGExteriaSectionAppearance];
    [self setArray:[order isEqualToArray:defaultOrder] ? @[] : order forKey:TGOnegramSettingInterfaceTabOrder section:TGExteriaSectionAppearance];

    bool showsCalls = [visibleTabs containsObject:@(TGMainTabsCallsLogicalIndex)];
    if ((TGAppDelegateInstance.showCallsTab != 0) != showsCalls)
    {
        [self addChangeInSection:TGExteriaSectionAppearance change:^dispatch_block_t
        {
            int previousValue = TGAppDelegateInstance.showCallsTab;
            TGAppDelegateInstance.showCallsTab = showsCalls;
            return ^
            {
                TGAppDelegateInstance.showCallsTab = previousValue;
            };
        }];
    }
}

#pragma mark - Chat List

- (void)collectChatList
{
    [self transferChoiceForKey:@"exteria.chatlist.title" values:@{@0: @0, @1: @1, @2: @2, @3: @3} toKey:TGOnegramSettingChatListTitleMode section:TGExteriaSectionChatList];
    NSString *customTitle = [self stringForKey:@"exteria.chatlist.customtitle"];
    if (customTitle.length != 0)
        [self setString:customTitle forKey:TGOnegramSettingChatListCustomTitle section:TGExteriaSectionChatList];
    [self transferChoiceForKey:@"exteria.chat.foldertabs" values:@{@0: @0, @1: @2, @2: @1} toKey:TGOnegramSettingChatListFolderTabStyle section:TGExteriaSectionChatList];
    [self transferSwitches:@{@"exteria.chat.liststyle": TGOnegramSettingChatListCompact} section:TGExteriaSectionChatList inverted:true];
    [self transferSwitches:@{
        @"exteria.chat.hidesearch": TGOnegramSettingChatListHideSearch,
        @"exteria.chat.hidestories": TGOnegramSettingChatListHideStories,
        @"exteria.chat.hidealltab": TGOnegramSettingChatListHideAllChatsTab,
        @"ExteriaArchiveHidden": TGOnegramSettingGeneralHideArchive,
        @"exteria.chat.nounarchiveswipe": TGOnegramSettingGeneralDisableUnarchiveSwipe
    } section:TGExteriaSectionChatList inverted:false];
}

#pragma mark - Chats

- (void)collectChats
{
    [self transferSwitches:@{
        @"exteria.chat.notail": TGOnegramSettingMessagesBubbleTails,
        @"exteria.chat.relativeseen": TGOnegramSettingGeneralExactLastSeen
    } section:TGExteriaSectionChats inverted:true];
    [self transferSwitches:@{
        @"exteria.chat.sendbyenter": TGOnegramSettingInputSendWithReturn,
        @"exteria.chat.mentioncomma": TGOnegramSettingMessagesCommaAfterMention,
        @"exteria.chat.hidesendas": TGOnegramSettingInputHideSendAs,
        @"exteria.chat.hideshare": TGOnegramSettingMessagesHideShareButton,
        @"exteria.chat.editedicon": TGOnegramSettingMessagesEditedPencil,
        @"exteria.chat.pollresultsfirst": TGOnegramSettingMessagesPollResultsFirst,
        @"exteria.chat.hidestickertime": TGOnegramSettingMessagesHideStickerTime,
        @"exteria.chat.hidecameratile": TGOnegramSettingMediaHideCameraTile,
        @"exteria.chat.alwayshd": TGOnegramSettingMessagesHDPhotos,
        @"exteria.chat.pausevoice": TGOnegramSettingMessagesPauseVoiceOnMinimize,
        @"exteria.chat.pauseround": TGOnegramSettingMessagesPauseRoundOnMinimize,
        @"exteria.chat.noautonextvoice": TGOnegramSettingMessagesNoAutoNextVoice,
        @"exteria.chat.pauseonrecord": TGOnegramSettingPauseMusicOnRecording,
        @"exteria.chat.raisetolisten": TGOnegramSettingRaiseToListen,
        @"exteria.chat.raisetospeak": TGOnegramSettingRaiseToRecord,
        @"exteria.chat.replycolors": TGOnegramSettingMessagesReplyAuthorColor,
        @"exteria.chat.nolinkpreview": TGOnegramSettingMessagesNoLinkPreview,
        @"exteria.chat.deleteforme": TGOnegramSettingMessagesDeleteForMe,
        @"exteria.chat.noreactionsprivate": TGOnegramSettingMessagesHideReactionsPrivate,
        @"exteria.chat.noreactionsgroups": TGOnegramSettingMessagesHideReactionsGroups,
        @"exteria.chat.noreactionschannels": TGOnegramSettingMessagesHideReactionsChannels,
        @"exteria.chat.seconds": TGOnegramSettingGeneralShowSeconds,
        @"exteria.chat.exactnumbers": TGOnegramSettingGeneralExactNumbers,
        @"exteria.chat.zalgo": TGOnegramSettingGeneralFilterZalgo,
        @"exteria.chat.showids": TGOnegramSettingGeneralShowPeerIds,
        @"exteria.chat.localpremium": TGOnegramSettingGeneralLocalPremium,
        @"exteria.chat.askcall": TGOnegramSettingConfirmCalls,
        @"exteria.chat.askrepeat": TGOnegramSettingConfirmRepeat,
        @"exteria.chat.askbotcommand": TGOnegramSettingConfirmBotCommands
    } section:TGExteriaSectionChats inverted:false];
    [self transferSwitches:@{@"exteria.chat.askrecording": TGOnegramSettingConfirmVoiceMessages} section:TGExteriaSectionChats inverted:false];
    [self transferSwitches:@{@"exteria.chat.askrecording": TGOnegramSettingConfirmVideoMessages} section:TGExteriaSectionChats inverted:false];

    [self transferChoiceForKey:@"exteria.chat.linkconfirm" values:@{@0: @0, @1: @1, @2: @2} toKey:TGOnegramSettingConfirmLinks section:TGExteriaSectionChats];
    [self transferChoiceForKey:@"exteria.chat.seek" values:@{@5: @0, @10: @1, @15: @2, @30: @3} toKey:TGOnegramSettingMediaSeekInterval section:TGExteriaSectionChats];
    [self transferChoiceForKey:@"exteria.chat.stickershape" values:@{@0: @0, @1: @1, @2: @2} toKey:TGOnegramSettingMessagesStickerShape section:TGExteriaSectionChats];
    NSNumber *stickerScale = [self numberForKey:@"exteria.chat.stickerscale"];
    if (stickerScale != nil)
        [self setInteger:MAX(50, MIN(130, [stickerScale integerValue])) forKey:TGOnegramSettingMessagesStickerScale section:TGExteriaSectionChats];

    [self collectTimeZone];
    [self collectBrowser];
    [self collectCacheDuration];
    [self collectMusic];
}

- (void)collectTimeZone
{
    NSNumber *timeZone = [self numberForKey:@"exteria.timeZoneMinutes"];
    if (timeZone == nil)
        return;
    NSInteger minutes = [timeZone integerValue];
    if (minutes < -720 || minutes > 840)
    {
        _unsupportedCount++;
        return;
    }
    if ([TGOnegramSettings boolForKey:TGOnegramSettingGeneralTimeZoneManual] && [TGOnegramSettings integerForKey:TGOnegramSettingGeneralTimeZoneOffset] == minutes)
        return;
    [self addChangeInSection:TGExteriaSectionChats change:^dispatch_block_t
    {
        NSInteger previousMinutes = [TGOnegramSettings integerForKey:TGOnegramSettingGeneralTimeZoneOffset];
        bool previousManual = [TGOnegramSettings boolForKey:TGOnegramSettingGeneralTimeZoneManual];
        [TGOnegramSettings setInteger:minutes forKey:TGOnegramSettingGeneralTimeZoneOffset];
        [TGOnegramSettings setBool:true forKey:TGOnegramSettingGeneralTimeZoneManual];
        return ^
        {
            [TGOnegramSettings setInteger:previousMinutes forKey:TGOnegramSettingGeneralTimeZoneOffset];
            [TGOnegramSettings setBool:previousManual forKey:TGOnegramSettingGeneralTimeZoneManual];
        };
    }];
}

- (void)collectBrowser
{
    NSString *browser = [self stringForKey:@"exteria.browser.choice"];
    if (browser.length == 0)
        return;
    NSNumber *target = @{@"exteria": @(TGOnegramBrowserMatterhorn), @"safari": @(TGOnegramBrowserSafari)}[browser];
    if (target == nil)
        _unsupportedCount++;
    else
        [self setInteger:[target integerValue] forKey:TGOnegramSettingGeneralBrowser section:TGExteriaSectionChats];
}

- (void)collectCacheDuration
{
    NSNumber *days = [self numberForKey:@"exteria.cache.keepdays"];
    if (days == nil)
        return;
    NSNumber *seconds = @{@0: @(INT_MAX), @3: @(3 * TGExteriaSecondsPerDay), @7: @(7 * TGExteriaSecondsPerDay), @30: @(28 * TGExteriaSecondsPerDay)}[@([days integerValue])];
    if (seconds == nil)
    {
        _unsupportedCount++;
        return;
    }
    NSNumber *current = [[NSUserDefaults standardUserDefaults] objectForKey:@"keepMediaSeconds"] ?: @(INT_MAX);
    if ([current isEqual:seconds])
        return;
    [self addChangeInSection:TGExteriaSectionChats change:^dispatch_block_t
    {
        TGExteriaSetCacheDuration(seconds);
        return ^
        {
            TGExteriaSetCacheDuration(current);
        };
    }];
}

- (void)collectMusic
{
    if ([[self numberForKey:@"exteria.music.shuffle"] boolValue])
    {
        [self addChangeInSection:TGExteriaSectionChats change:^dispatch_block_t
        {
            NSNumber *previousOrderType = [[NSUserDefaults standardUserDefaults] objectForKey:@"musicPlayerOrderType_v2"] ?: @(TGMusicPlayerOrderTypeOldestFirst);
            [TGTelegraphInstance.musicPlayer controlSetOrderType:TGMusicPlayerOrderTypeShuffle];
            return ^
            {
                [TGTelegraphInstance.musicPlayer controlSetOrderType:(TGMusicPlayerOrderType)[previousOrderType intValue]];
            };
        }];
    }
    NSNumber *repeatType = @{@1: @(TGMusicPlayerRepeatTypeAll), @2: @(TGMusicPlayerRepeatTypeOne)}[@([[self numberForKey:@"exteria.music.repeat"] integerValue])];
    if (repeatType != nil)
    {
        [self addChangeInSection:TGExteriaSectionChats change:^dispatch_block_t
        {
            NSNumber *previousRepeatType = [[NSUserDefaults standardUserDefaults] objectForKey:@"musicPlayerRepeatType_v1"] ?: @(TGMusicPlayerRepeatTypeNone);
            [TGTelegraphInstance.musicPlayer controlSetRepeatType:(TGMusicPlayerRepeatType)[repeatType intValue]];
            return ^
            {
                [TGTelegraphInstance.musicPlayer controlSetRepeatType:(TGMusicPlayerRepeatType)[previousRepeatType intValue]];
            };
        }];
    }
}

#pragma mark - Gestures

- (void)collectGestures
{
    bool reactionDisabled = [[self numberForKey:@"exteria.chat.quickreaction.off"] integerValue] != 0;
    if (reactionDisabled)
        _unsupportedCount++;
    [self collectDoubleTapForKey:@"exteria.chat.doubletap.in" outgoing:false reactionDisabled:reactionDisabled];
    [self collectDoubleTapForKey:@"exteria.chat.doubletap.out" outgoing:true reactionDisabled:reactionDisabled];

    NSString *reaction = [self stringForKey:@"exteria.chat.quickreaction"];
    if ([reaction hasPrefix:@"animated_"])
        _unsupportedCount++;
    else if (reaction.length != 0)
        [self setString:[reaction isEqualToString:@"\u2764"] ? @"\u2764\ufe0f" : reaction forKey:TGOnegramSettingMessagesQuickReaction section:TGExteriaSectionChats];

    [self collectMessageMenu];
}

- (void)collectDoubleTapForKey:(NSString *)key outgoing:(bool)outgoing reactionDisabled:(bool)reactionDisabled
{
    NSNumber *stored = [self numberForKey:key];
    if (stored == nil || ([stored integerValue] == TGExteriaDoubleTapReaction && reactionDisabled))
        return;
    NSArray *actions = @[@"", @"none", @"reaction", @"translate", @"reply", @"forward", @"saveMessage", @"repeat", @"edit", @"delete"];
    NSInteger value = [stored integerValue];
    NSUInteger index = NSNotFound;
    if (value > 0 && value < (NSInteger)actions.count)
        index = [TGOnegramDoubleTapActions(outgoing) indexOfObject:actions[(NSUInteger)value]];
    if (index == NSNotFound)
        _unsupportedCount++;
    else
        [self setInteger:(NSInteger)index forKey:outgoing ? TGOnegramSettingMessagesDoubleTapOutgoing : TGOnegramSettingMessagesDoubleTapIncoming section:TGExteriaSectionChats];
}

- (void)collectMessageMenu
{
    NSDictionary *extraKeys = @{@"saveMessage": @"exteria.chat.menusave", @"repeat": @"exteria.chat.menurepeat", @"copyPhoto": @"exteria.chat.menucopyphoto", @"bookmark": @"exteria.chat.menubookmark", @"details": @"exteria.chat.menudetails"};
    NSArray *currentActions = [TGOnegramSettings arrayForKey:TGOnegramSettingMessagesMenuExtraActions];
    NSMutableArray *extraActions = [[NSMutableArray alloc] init];
    for (NSString *action in TGOnegramMenuExtraActionIdentifiers())
    {
        NSString *key = extraKeys[action];
        NSNumber *enabled = key == nil ? nil : [self numberForKey:key];
        if (enabled == nil ? [currentActions containsObject:action] : [enabled boolValue])
            [extraActions addObject:action];
    }
    [self setArray:extraActions forKey:TGOnegramSettingMessagesMenuExtraActions section:TGExteriaSectionChats];

    NSNumber *report = [self numberForKey:@"exteria.chat.menureport"];
    if (report == nil)
        return;
    NSMutableArray *hiddenActions = [[NSMutableArray alloc] initWithArray:[TGOnegramSettings arrayForKey:TGOnegramSettingMessagesMenuHiddenActions]];
    [hiddenActions removeObject:@"report"];
    if (![report boolValue])
        [hiddenActions addObject:@"report"];
    [self setArray:hiddenActions forKey:TGOnegramSettingMessagesMenuHiddenActions section:TGExteriaSectionChats];
}

#pragma mark - Notifications

- (void)collectNotifications
{
    [self transferSwitches:@{@"exteria.notify.pinned": TGOnegramSettingNotificationsNoPinned} section:TGExteriaSectionNotifications inverted:true];

    NSNumber *sounds = [self numberForKey:@"exteria.notify.inapp.sounds"];
    if (sounds != nil && TGAppDelegateInstance.soundEnabled != [sounds boolValue])
    {
        [self addChangeInSection:TGExteriaSectionNotifications change:^dispatch_block_t
        {
            bool previousValue = TGAppDelegateInstance.soundEnabled;
            TGAppDelegateInstance.soundEnabled = [sounds boolValue];
            return ^
            {
                TGAppDelegateInstance.soundEnabled = previousValue;
            };
        }];
    }
    NSNumber *vibration = [self numberForKey:@"exteria.notify.inapp.vibrate"];
    if (vibration != nil && TGAppDelegateInstance.vibrationEnabled != [vibration boolValue])
    {
        [self addChangeInSection:TGExteriaSectionNotifications change:^dispatch_block_t
        {
            bool previousValue = TGAppDelegateInstance.vibrationEnabled;
            TGAppDelegateInstance.vibrationEnabled = [vibration boolValue];
            return ^
            {
                TGAppDelegateInstance.vibrationEnabled = previousValue;
            };
        }];
    }
    NSNumber *banner = [self numberForKey:@"exteria.notify.inapp.preview"];
    if (banner != nil && TGAppDelegateInstance.bannerEnabled != [banner boolValue])
    {
        [self addChangeInSection:TGExteriaSectionNotifications change:^dispatch_block_t
        {
            bool previousValue = TGAppDelegateInstance.bannerEnabled;
            TGAppDelegateInstance.bannerEnabled = [banner boolValue];
            return ^
            {
                TGAppDelegateInstance.bannerEnabled = previousValue;
            };
        }];
    }
    NSNumber *mutedBadge = [self numberForKey:@"exteria.notify.badge.muted"];
    if (mutedBadge != nil && [TGIconBadge includesMutedChats] != [mutedBadge boolValue])
    {
        [self addChangeInSection:TGExteriaSectionNotifications change:^dispatch_block_t
        {
            bool previousValue = [TGIconBadge includesMutedChats];
            [TGIconBadge setIncludesMutedChats:[mutedBadge boolValue]];
            return ^
            {
                [TGIconBadge setIncludesMutedChats:previousValue];
            };
        }];
    }
    NSNumber *messagesBadge = [self numberForKey:@"exteria.notify.badge.messages"];
    if (messagesBadge != nil && [TGIconBadge countsMessages] != [messagesBadge boolValue])
    {
        [self addChangeInSection:TGExteriaSectionNotifications change:^dispatch_block_t
        {
            bool previousValue = [TGIconBadge countsMessages];
            [TGIconBadge setCountsMessages:[messagesBadge boolValue]];
            return ^
            {
                [TGIconBadge setCountsMessages:previousValue];
            };
        }];
    }
}

#pragma mark - Privacy

- (void)collectPrivacy
{
    [self transferSwitches:@{
        @"exteria.chat.hidephone": TGOnegramSettingGeneralHidePhone,
        @"exteria.ayu.noread": TGOnegramSettingGhostNoRead,
        @"exteria.ayu.nostories": TGOnegramSettingGhostNoStories,
        @"exteria.ayu.offline": TGOnegramSettingGhostOffline,
        @"exteria.ayu.regex": TGOnegramSettingFiltersEnabled,
        @"exteria.ayu.savedeleted": TGOnegramSettingHistorySaveDeleted,
        @"exteria.ayu.saveedits": TGOnegramSettingHistorySaveEdits,
        @"exteria.ayu.deletedprivate": TGOnegramSettingHistoryDeletedPrivate,
        @"exteria.ayu.deletedgroups": TGOnegramSettingHistoryDeletedGroups,
        @"exteria.ayu.deletedchannels": TGOnegramSettingHistoryDeletedChannels,
        @"exteria.ayu.deletedbots": TGOnegramSettingHistoryDeletedBots,
        @"exteria.ayu.translucent": TGOnegramSettingHistoryFadeDeleted,
        @"exteria.ayu.copyprotected": TGOnegramSettingHistoryCopyProtected
    } section:TGExteriaSectionPrivacy inverted:false];

    NSMutableArray *patterns = [[NSMutableArray alloc] initWithArray:[TGOnegramMessageFilters patterns]];
    for (id pattern in [self arrayForKey:@"exteria.ayu.regexlist"])
    {
        if (![pattern isKindOfClass:[NSString class]] || [patterns containsObject:pattern])
            continue;
        if ([TGOnegramMessageFilters isValidPattern:pattern])
            [patterns addObject:pattern];
        else
            _unsupportedCount++;
    }
    [self setArray:patterns forKey:TGOnegramSettingFiltersPatterns section:TGExteriaSectionPrivacy];

    NSNumber *crashReports = [self numberForKey:@"exteria.chat.crashreports"];
    if (crashReports != nil && ![crashReports boolValue] && [TGCrashReportCenter reportsEnabled])
    {
        [self addChangeInSection:TGExteriaSectionPrivacy change:^dispatch_block_t
        {
            [TGCrashReportCenter setReportsEnabled:false];
            return ^
            {
                [TGCrashReportCenter setReportsEnabled:true];
            };
        }];
    }

    if ([self stringForKey:@"exteria.passcode.hash"].length != 0)
        _unsupportedCount++;
    NSNumber *lockTimeout = [self numberForKey:@"exteria.passcode.autolock"];
    if (lockTimeout == nil)
        return;
    int32_t timeout = [lockTimeout intValue];
    if (![@[@0, @60, @300, @3600, @18000] containsObject:@(timeout)])
        _unsupportedCount++;
    else if (TGAppDelegateInstance.automaticLockTimeout != timeout)
    {
        [self addChangeInSection:TGExteriaSectionPrivacy change:^dispatch_block_t
        {
            int32_t previousValue = TGAppDelegateInstance.automaticLockTimeout;
            TGAppDelegateInstance.automaticLockTimeout = timeout;
            return ^
            {
                TGAppDelegateInstance.automaticLockTimeout = previousValue;
            };
        }];
    }
}

#pragma mark - Translator

- (NSString *)supportedLanguage:(NSString *)code
{
    if (![code isKindOfClass:[NSString class]])
        return nil;
    NSString *language = [[code lowercaseString] componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]][0];
    return [[TGOnegramTranslator languageCodes] containsObject:language] ? language : nil;
}

- (void)collectTranslator
{
    [self transferSwitches:@{@"exteria.tr.show": TGOnegramSettingTranslatorShowButton} section:TGExteriaSectionTranslator inverted:false];
    [self transferChoiceForKey:@"exteria.tr.provider" values:@{
        @1: @(TGOnegramTranslatorProviderGoogle),
        @3: @(TGOnegramTranslatorProviderYandex),
        @5: @(TGOnegramTranslatorProviderMicrosoft),
        @7: @(TGOnegramTranslatorProviderDeepL),
        @8: @(TGOnegramTranslatorProviderTelegram),
        @10: @(TGOnegramTranslatorProviderLLM)
    } toKey:TGOnegramSettingTranslatorProvider section:TGExteriaSectionTranslator];

    NSString *target = [self stringForKey:@"exteria.tr.target"];
    if (target.length != 0)
    {
        NSString *language = [self supportedLanguage:target];
        if (language == nil)
            _unsupportedCount++;
        else
            [self setString:language forKey:TGOnegramSettingTranslatorTargetLanguage section:TGExteriaSectionTranslator];
    }

    NSArray *skipped = [self arrayForKey:@"exteria.tr.skipped"];
    if (skipped != nil)
    {
        NSMutableArray *languages = [[NSMutableArray alloc] init];
        for (id code in skipped)
        {
            NSString *language = [self supportedLanguage:code];
            if (language == nil)
                _unsupportedCount++;
            else if (![languages containsObject:language])
                [languages addObject:language];
        }
        [self setArray:languages forKey:TGOnegramSettingTranslatorSkipLanguages section:TGExteriaSectionTranslator];
    }

    NSString *deepLKey = [self stringForKey:@"exteria.tr.deepl.key"];
    if (deepLKey.length != 0)
        [self setSecret:deepLKey forKey:TGOnegramSecretTranslatorDeepLKey section:TGExteriaSectionTranslator];
    if ([self stringForKey:@"exteria.tr.google.key"].length != 0)
        _unsupportedCount++;
    [self collectLanguageModel];
}

- (void)collectLanguageModel
{
    NSInteger preset = [[self numberForKey:@"exteria.tr.llm.preset"] integerValue];
    NSString *storedKeys = [self stringForKey:[[NSString alloc] initWithFormat:@"exteria.tr.llm.key.%d", (int)preset]];
    if (storedKeys.length == 0)
        return;

    NSDictionary *endpoints = @{
        @0: @"https://generativelanguage.googleapis.com/v1beta/openai",
        @1: @"https://api.openai.com/v1",
        @2: @"https://generativelanguage.googleapis.com/v1beta/openai",
        @3: @"https://api.groq.com/openai/v1",
        @4: @"https://api.deepseek.com/v1",
        @5: @"https://api.x.ai/v1",
        @6: @"https://api.cerebras.ai/v1",
        @7: @"https://ollama.com/v1",
        @8: @"https://openrouter.ai/api/v1",
        @9: @"https://ai-gateway.vercel.sh/v1"
    };
    NSDictionary *defaultModels = @{
        @1: @"gpt-5.6-luna",
        @2: @"gemini-flash-lite-latest",
        @3: @"openai/gpt-oss-120b",
        @4: @"deepseek-v4-flash",
        @6: @"gpt-oss-120b",
        @7: @"gemma4:31b",
        @8: @"openrouter/free",
        @9: @"google/gemma-4-31b-it"
    };
    NSString *endpoint = endpoints[@(preset)];
    NSString *customEndpoint = [self stringForKey:@"exteria.tr.llm.url"];
    if (preset == 0 && customEndpoint.length != 0)
        endpoint = customEndpoint;
    NSString *model = [self stringForKey:[[NSString alloc] initWithFormat:@"exteria.tr.llm.model.%d", (int)preset]];
    if (model.length == 0)
        model = defaultModels[@(preset)];
    NSMutableCharacterSet *separators = [[NSCharacterSet whitespaceAndNewlineCharacterSet] mutableCopy];
    [separators addCharactersInString:@",;"];
    NSString *key = nil;
    for (NSString *component in [storedKeys componentsSeparatedByCharactersInSet:separators])
    {
        if (key == nil && component.length != 0)
            key = component;
    }
    if (endpoint == nil || model.length == 0 || key == nil)
    {
        _unsupportedCount++;
        return;
    }
    [self setString:endpoint forKey:TGOnegramSettingTranslatorLLMEndpoint section:TGExteriaSectionTranslator];
    [self setString:model forKey:TGOnegramSettingTranslatorLLMModel section:TGExteriaSectionTranslator];
    [self setSecret:key forKey:TGOnegramSecretTranslatorLLMKey section:TGExteriaSectionTranslator];
    NSString *prompt = [self stringForKey:@"exteria.tr.llm.system"];
    if (prompt.length != 0)
        [self setString:prompt forKey:TGOnegramSettingTranslatorLLMPrompt section:TGExteriaSectionTranslator];
}

#pragma mark - Power Saving

- (void)collectPowerSaving
{
    NSNumber *level = [self numberForKey:@"exteria.lite.level"];
    if (level != nil)
    {
        NSInteger percent = [level integerValue];
        TGOnegramPowerSavingMode mode = percent <= 0 ? TGOnegramPowerSavingModeOff : (percent >= 100 ? TGOnegramPowerSavingModeAlways : TGOnegramPowerSavingModeAutomatic);
        [self setInteger:mode forKey:TGOnegramSettingPowerSavingMode section:TGExteriaSectionPowerSaving];
        if (mode == TGOnegramPowerSavingModeAutomatic)
            [self setInteger:MAX(5, MIN(80, percent)) forKey:TGOnegramSettingPowerSavingThreshold section:TGExteriaSectionPowerSaving];
    }
    [self transferChoiceForKey:@"exteria.lite.class" values:@{@0: @0, @1: @1, @2: @2, @3: @3} toKey:TGOnegramSettingPowerSavingPerformanceClass section:TGExteriaSectionPowerSaving];

    NSNumber *flags = [self numberForKey:@"exteria.lite"];
    if (flags == nil)
        return;
    uint32_t enabled = [flags unsignedIntValue];
    [self setBool:(enabled & TGExteriaLiteChatStickers) != 0 forKey:TGOnegramSettingMessagesAnimatedStickers section:TGExteriaSectionPowerSaving];
    [self setBool:(enabled & TGExteriaLiteChatEmoji) != 0 forKey:TGOnegramSettingMessagesAnimatedEmoji section:TGExteriaSectionPowerSaving];
    [self setBool:(enabled & TGExteriaLiteDust) != 0 forKey:TGOnegramSettingMessagesDustDelete section:TGExteriaSectionPowerSaving];
}

#pragma mark - Connection

- (NSArray *)storedProxiesWithSelectedIndex:(NSUInteger *)selectedIndex
{
    *selectedIndex = 0;
    NSString *path = [self readableSupportFileNamed:@"proxy-link"];
    NSData *data = path == nil ? nil : [[NSData alloc] initWithContentsOfFile:path];
    if (data.length == 0)
        return @[];
    NSArray *links = nil;
    id record = [NSPropertyListSerialization propertyListFromData:data mutabilityOption:NSPropertyListImmutable format:NULL errorDescription:NULL];
    if ([record isKindOfClass:[NSDictionary class]] && [record[@"links"] isKindOfClass:[NSArray class]])
    {
        links = record[@"links"];
        if ([record[@"selected"] isKindOfClass:[NSNumber class]])
            *selectedIndex = [record[@"selected"] unsignedIntegerValue];
    }
    else
    {
        NSString *link = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        links = link.length == 0 ? @[] : @[link];
    }
    NSMutableArray *proxies = [[NSMutableArray alloc] init];
    for (id link in links)
    {
        TGProxyItem *proxy = [link isKindOfClass:[NSString class]] ? [[TGOnegramProxyTools proxiesFromText:link] firstObject] : nil;
        [proxies addObject:proxy ?: [NSNull null]];
    }
    return proxies;
}

- (void)collectConnection
{
    bool proxyEnabled = [[self numberForKey:@"exteria.proxy.enabled"] boolValue];
    NSUInteger selectedIndex = 0;
    NSArray *storedProxies = [self storedProxiesWithSelectedIndex:&selectedIndex];
    TGProxyItem *selectedProxy = selectedIndex < storedProxies.count && [storedProxies[selectedIndex] isKindOfClass:[TGProxyItem class]] ? storedProxies[selectedIndex] : nil;
    NSMutableArray *proxies = [[NSMutableArray alloc] initWithArray:storedProxies];
    [proxies removeObjectIdenticalTo:[NSNull null]];
    if (proxyEnabled && selectedProxy == nil)
        _unsupportedCount++;
    if (proxies.count != 0)
    {
        [self addChangeInSection:TGExteriaSectionConnection change:^dispatch_block_t
        {
            bool previousInactive = false;
            TGProxyItem *previousProxy = [TGProxySignals currentProxy:&previousInactive];
            NSArray *previousProxies = [TGProxySignals loadStoredProxies];
            bool appliesProxy = proxyEnabled && selectedProxy != nil;
            [TGOnegramProxyTools importProxies:proxies];
            if (appliesProxy)
                [TGProxySignals applyProxy:selectedProxy inactive:false];
            return ^
            {
                if (appliesProxy)
                    [TGProxySignals applyProxy:previousProxy inactive:previousProxy == nil || previousInactive];
                [TGProxySignals storeProxies:previousProxies];
            };
        }];
    }

    OGOnegramCoreMode mode = OGOnegramCoreModeNone;
    if ([[self numberForKey:@"exteria.shiro.enabled"] boolValue])
        mode = OGOnegramCoreModeWARP;
    else if ([[self numberForKey:@"exteria.proxy.websocket.enabled"] boolValue] && !proxyEnabled)
        mode = OGOnegramCoreModeWebSocket;
    if (mode != OGOnegramCoreModeNone && [[TGTelegramNetworking instance] onegramCoreMode] == OGOnegramCoreModeNone)
    {
        [self addChangeInSection:TGExteriaSectionConnection change:^dispatch_block_t
        {
            OGOnegramCoreMode previousMode = [[TGTelegramNetworking instance] onegramCoreMode];
            [[TGTelegramNetworking instance] setOnegramCoreMode:mode];
            return ^
            {
                [[TGTelegramNetworking instance] setOnegramCoreMode:previousMode];
            };
        }];
    }
}

#pragma mark - Unsupported

- (void)collectUnsupported
{
    NSDictionary *defaultValues = @{
        @"exteria.chat.largeemoji": @true,
        @"exteria.chat.nextmediatap": @false,
        @"exteria.chat.pauseonmedia": @true,
        @"exteria.chat.bluetoothmic": @false,
        @"exteria.chat.dynamicpackorder": @true,
        @"exteria.chat.forwarddate": @false,
        @"exteria.chat.forwardauthor": @false,
        @"exteria.chat.unmutevolume": @false,
        @"exteria.chat.menuhistory": @false,
        @"exteria.chat.menunoquote": @false,
        @"exteria.chat.menuremind": @false,
        @"exteria.chat.menureplyprivate": @false,
        @"exteria.chat.replybackground": @true,
        @"exteria.chat.messageemojistatus": @true,
        @"exteria.chat.replycustomemoji": @true,
        @"exteria.chat.senderavatars": @false,
        @"exteria.chat.hidevpn": @false,
        @"exteria.chat.hidewaves": @false,
        @"exteria.chat.boykisser": @false,
        @"exteria.chat.foxes": @false,
        @"exteria.chat.swipe": @0,
        @"exteria.chat.recordlock": @5,
        @"exteria.ayu.copyviewonce": @false,
        @"exteria.ayu.replyquote": @true,
        @"exteria.send.shape": @0,
        @"exteria.list.density": @0,
        @"exteria.tab.indicator": @0,
        @"exteria.section.radius": @22,
        @"exteria.classic.gloss": @1,
        @"exteria.classic.material": @0,
        @"exteria.classic.texture": @0,
        @"exteria.classic.texturestrength": @100,
        @"exteria.classic.texturehue": @0,
        @"exteria.classic.avatargloss": @1,
        @"exteria.classic.avatarshadow": @0,
        @"exteria.classic.separators": @0,
        @"exteria.theme.apple.opaque": @false,
        @"exteria.lite.smooth": @true,
        @"exteria.notify.enabled": @true,
        @"exteria.notify.saving": @false,
        @"exteria.notify.inchat": @false,
        @"exteria.notify.badge.shown": @true,
        @"exteria.notify.repeat": @60,
        @"exteria.notify.callvibrate": @0,
        @"exteria.contacts.sortbyname": @false,
        @"exteria.music.speed": @1,
        @"exteria.proxy.websocket.tcp": @true,
        @"exteria.proxy.websocket.cloudflare": @false,
        @"exteria.proxy.websocket.cloudflare.tls": @true,
        @"exteria.tr.original": @0,
        @"exteria.tr.keep": @false,
        @"exteria.tr.google.new": @true,
        @"exteria.tr.deepl.formality": @0,
        @"exteria.tr.llm.context": @false,
        @"ExteriaNewsCompact": @false,
        @"ExteriaNewsHideMedia": @false,
        @"ExteriaNewsAddedFirst": @false
    };
    for (NSString *key in defaultValues)
    {
        NSNumber *value = [self numberForKey:key];
        if (value != nil && ![value isEqualToNumber:defaultValues[key]])
            _unsupportedCount++;
    }
    for (NSString *key in @[@"exteria.icon", @"exteria.tr.preferred", @"exteria.tr.llm.user"])
    {
        if ([self stringForKey:key].length != 0)
            _unsupportedCount++;
    }
    for (NSString *key in @[@"exteria.plugins.enabled", @"exteria.notify.chat.novibration"])
    {
        NSDictionary *dictionary = [_values[key] isKindOfClass:[NSDictionary class]] ? _values[key] : nil;
        if (dictionary.count != 0 || [self arrayForKey:key].count != 0)
            _unsupportedCount++;
    }
}

@end
