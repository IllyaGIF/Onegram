#import "TGBrandedPlayerStyleEditorView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../OnegramMaterial/Public/OGMaterial.h"
#import "TGBrandedPlayerStyle.h"
#import "TGClassicMiniPlayerPreviewView.h"
#import "TGMaterialPlayerStyleControls.h"
#import "TGOnegramSettings.h"

NSString *const TGBrandedPlayerElementDisplay = @"display";
NSString *const TGBrandedPlayerElementCenter = @"center";
NSString *const TGBrandedPlayerElementControls = @"controls";

typedef enum {
    TGBrandedStyleEditorTabDisplay = 0,
    TGBrandedStyleEditorTabElements = 1,
    TGBrandedStyleEditorTabMiniPlayer = 2
} TGBrandedStyleEditorTab;

static NSInteger TGBrandedStyleEditorLastTab = TGBrandedStyleEditorTabDisplay;

@interface TGBrandedPlayerStyleEditorView ()
{
    NSArray *_displayElements;
    NSArray *_centerElements;
    NSArray *_playlistElements;
    NSArray *_centerCoverElements;
    NSArray *_controlsElements;
    NSArray *_miniPlayerElements;
}

@end

@implementation TGBrandedPlayerStyleEditorView

+ (NSDictionary *)palette
{
    return @{
        OGMaterialPalettePrimary: UIColorRGB(0x3a6ea5),
        OGMaterialPaletteOnPrimary: [UIColor whiteColor],
        OGMaterialPaletteSurfaceContainer: UIColorRGB(0xd3d7dd),
        OGMaterialPaletteSurfaceHigh: UIColorRGB(0xf7f7f7),
        OGMaterialPaletteSurfaceLow: UIColorRGB(0x23272e),
        OGMaterialPaletteOnSurface: UIColorRGB(0x24292f),
        OGMaterialPaletteOnSurfaceVariant: UIColorRGB(0x4c566c),
        OGMaterialPaletteOutlineVariant: UIColorRGB(0xa4abb6),
        OGMaterialPaletteSecondaryContainer: UIColorRGB(0x4a7db3),
        OGMaterialPaletteOnSecondaryContainer: [UIColor whiteColor],
        TGMaterialStylePaletteOuterRadius: @8.0f,
        TGMaterialStylePaletteInnerRadius: @2.0f,
        TGMaterialStylePalettePanelRadius: @10.0f,
        TGMaterialStylePaletteGloss: @true
    };
}

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    return [super initWithFrame:CGRectZero presentation:presentation palette:[TGBrandedPlayerStyleEditorView palette]];
}

- (NSArray *)tabNames
{
    return @[@"TabDisplay", @"TabElements", @"TabMiniPlayer"];
}

- (NSInteger)rememberedTab
{
    return TGBrandedStyleEditorLastTab;
}

- (void)rememberTab:(NSInteger)tab
{
    TGBrandedStyleEditorLastTab = tab;
}

- (bool)styleAffectedByNotification:(NSNotification *)notification
{
    return [TGBrandedPlayerStyle affectedByNotification:notification];
}

- (void)resetStyle
{
    [TGBrandedPlayerStyle reset];
}

- (NSArray *)sectionWithName:(NSString *)name segments:(TGMaterialStyleSegments *)segments
{
    segments.topMargin = 8.0f;
    return @[[self headerWithName:name], segments];
}

- (NSArray *)displayColorSectionWithSetting:(NSString *)setting
{
    return [self sectionWithName:@"DisplayColor" segments:[self segmentsWithSetting:setting names:@[@"DisplayOriginal", @"DisplayWhite", @"DisplayBlue", @"DisplayDark"] values:@[@(OGPlayerDisplayColorOriginal), @(OGPlayerDisplayColorWhite), @(OGPlayerDisplayColorBlue), @(OGPlayerDisplayColorDark)]]];
}

- (NSArray *)createElements
{
    NSMutableArray *displayElements = [[NSMutableArray alloc] init];
    [displayElements addObjectsFromArray:[self displayColorSectionWithSetting:TGOnegramSettingBrandedPlayerDisplay]];
    [displayElements addObjectsFromArray:[self sectionWithName:@"Time" segments:[self segmentsWithSetting:TGOnegramSettingBrandedPlayerTime names:@[@"TimeElapsed", @"TimeRemaining", @"TimeBoth"] values:@[@(TGBrandedPlayerTimeElapsed), @(TGBrandedPlayerTimeRemaining), @(TGBrandedPlayerTimeBoth)]]]];
    [displayElements addObjectsFromArray:[self sectionWithName:@"ElementTitle" segments:[self segmentsWithSetting:TGOnegramSettingBrandedPlayerTitleAlign names:@[@"TitleCenter", @"TitleStart"] values:@[@0, @1]]]];
    [displayElements addObject:[self chipsWithSettings:@[TGOnegramSettingBrandedPlayerDisplayCover, TGOnegramSettingBrandedPlayerKnob] names:@[@"DisplayCover", @"Handle"]]];
    _displayElements = displayElements;

    _centerElements = [self sectionWithName:@"Center" segments:[self segmentsWithSetting:TGOnegramSettingBrandedPlayerCenter names:@[@"CenterPlaylist", @"CenterCover"] values:@[@(TGBrandedPlayerCenterPlaylist), @(TGBrandedPlayerCenterCover)]]];
    _playlistElements = @[[self chipsWithSettings:@[TGOnegramSettingBrandedPlayerShowRowIcon, TGOnegramSettingBrandedPlayerShowRowDuration] names:@[@"RowIcon", @"RowDuration"]]];
    _centerCoverElements = @[[[TGMaterialStyleLabel alloc] initInfoWithText:TGLocalized(@"OnegramPlayerStyle.CenterCoverInfo")]];
    _controlsElements = [[self sectionWithName:@"ElementControls" segments:[self segmentsWithSetting:TGOnegramSettingBrandedPlayerControlsSize names:@[@"SizeSmall", @"SizeNormal", @"SizeLarge"] values:@[@0, @1, @2]]] arrayByAddingObject:[self chipsWithSettings:@[TGOnegramSettingBrandedPlayerShowModes, TGOnegramSettingBrandedPlayerShowVolume] names:@[@"ShowModes", @"Volume"]]];

    NSMutableArray *miniPlayerElements = [[NSMutableArray alloc] init];
    [miniPlayerElements addObject:[[TGClassicMiniPlayerPreviewView alloc] initWithPresentation:self.presentation]];
    [miniPlayerElements addObjectsFromArray:[self displayColorSectionWithSetting:TGOnegramSettingBrandedPlayerMiniDisplay]];
    [miniPlayerElements addObjectsFromArray:[self sectionWithName:@"MiniIcon" segments:[self segmentsWithSetting:TGOnegramSettingBrandedPlayerMiniIcon names:@[@"MiniIconNote", @"MiniCover", @"MiniProgressNone"] values:@[@(TGBrandedMiniIconNote), @(TGBrandedMiniIconCover), @(TGBrandedMiniIconNone)]]]];
    [miniPlayerElements addObjectsFromArray:[self sectionWithName:@"Time" segments:[self segmentsWithSetting:TGOnegramSettingBrandedPlayerMiniTime names:@[@"TimeRemaining", @"TimeElapsed", @"MiniProgressNone"] values:@[@(TGBrandedMiniTimeRemaining), @(TGBrandedMiniTimeElapsed), @(TGBrandedMiniTimeNone)]]]];
    [miniPlayerElements addObject:[self chipsWithSettings:@[TGOnegramSettingBrandedPlayerMiniProgress, TGOnegramSettingBrandedPlayerMiniNext, TGOnegramSettingBrandedPlayerMiniClose] names:@[@"MiniProgress", @"MiniNext", @"MiniClose"]]];
    _miniPlayerElements = miniPlayerElements;

    NSMutableArray *elements = [[NSMutableArray alloc] init];
    for (NSArray *group in @[_displayElements, _centerElements, _playlistElements, _centerCoverElements, _controlsElements, _miniPlayerElements])
        [elements addObjectsFromArray:group];
    return elements;
}

- (NSArray *)elementsForTab:(NSInteger)tab
{
    if (tab == TGBrandedStyleEditorTabDisplay)
        return _displayElements;
    if (tab == TGBrandedStyleEditorTabMiniPlayer)
        return _miniPlayerElements;
    bool centerCover = [TGBrandedPlayerStyle currentStyle].center == TGBrandedPlayerCenterCover;
    NSArray *elements = [_centerElements arrayByAddingObjectsFromArray:centerCover ? _centerCoverElements : _playlistElements];
    return [elements arrayByAddingObjectsFromArray:_controlsElements];
}

- (NSArray *)cards
{
    return @[];
}

- (NSInteger)tabForElement:(NSString *)element
{
    return [element isEqualToString:TGBrandedPlayerElementDisplay] ? TGBrandedStyleEditorTabDisplay : TGBrandedStyleEditorTabElements;
}

- (TGMaterialStyleCard *)cardForElement:(__unused NSString *)element
{
    return nil;
}

@end
