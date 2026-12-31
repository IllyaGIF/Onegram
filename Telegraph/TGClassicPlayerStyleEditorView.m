#import "TGClassicPlayerStyleEditorView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../OnegramMaterial/Public/OGMaterial.h"
#import "TGClassicMiniPlayerPreviewView.h"
#import "TGClassicPlayerStyle.h"
#import "TGMaterialPlayerStyleControls.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"

typedef enum {
    TGClassicStyleEditorTabCover = 0,
    TGClassicStyleEditorTabElements = 1,
    TGClassicStyleEditorTabMiniPlayer = 2
} TGClassicStyleEditorTab;

static NSInteger TGClassicStyleEditorLastTab = TGClassicStyleEditorTabCover;

@interface TGClassicPlayerStyleEditorView ()
{
    TGMaterialStyleSegments *_coverSegments;
    TGMaterialStyleSlider *_coverSizeSlider;
    TGMaterialStyleSlider *_coverRadiusSlider;
    TGMaterialStyleChips *_coverChips;
    TGMaterialStyleLabel *_backgroundHeader;
    TGMaterialStyleSegments *_backgroundSegments;
    TGMaterialStyleSegments *_colorsSegments;
    TGMaterialStyleLabel *_glassHeader;
    TGMaterialStyleChips *_glassChips;

    TGMaterialStyleLabel *_elementsInfo;
    TGMaterialStyleCard *_topBarCard;
    TGMaterialStyleCard *_titleCard;
    TGMaterialStyleSegments *_titlePositionSegments;
    NSArray *_titleElements;
    NSDictionary *_blockCards;

    NSArray *_miniPlayerElements;
}

@end

@implementation TGClassicPlayerStyleEditorView

+ (UIColor *)backdropColor
{
    return UIColorRGB(0x0b0b0c);
}

+ (UIColor *)borderColor
{
    return UIColorRGB(0x48484a);
}

+ (NSDictionary *)palette
{
    bool glass = [TGPresentation currentStyle];
    return @{
        OGMaterialPalettePrimary: [UIColor whiteColor],
        OGMaterialPaletteOnPrimary: [UIColor blackColor],
        OGMaterialPaletteSurfaceContainer: UIColorRGB(0x1c1c1e),
        OGMaterialPaletteSurfaceHigh: UIColorRGB(0x2c2c2e),
        OGMaterialPaletteSurfaceLow: [self backdropColor],
        OGMaterialPaletteOnSurface: [UIColor whiteColor],
        OGMaterialPaletteOnSurfaceVariant: UIColorRGB(0xaeaeb2),
        OGMaterialPaletteOutlineVariant: [self borderColor],
        OGMaterialPaletteSecondaryContainer: UIColorRGB(0x636366),
        OGMaterialPaletteOnSecondaryContainer: [UIColor whiteColor],
        TGMaterialStylePaletteOuterRadius: glass ? @22.0f : @10.0f,
        TGMaterialStylePaletteInnerRadius: glass ? @8.0f : @3.0f,
        TGMaterialStylePalettePanelRadius: glass ? @30.0f : @14.0f
    };
}

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    return [super initWithFrame:CGRectZero presentation:presentation palette:[TGClassicPlayerStyleEditorView palette]];
}

- (NSArray *)tabNames
{
    return @[@"TabCover", @"TabElements", @"TabMiniPlayer"];
}

- (NSInteger)rememberedTab
{
    return TGClassicStyleEditorLastTab;
}

- (void)rememberTab:(NSInteger)tab
{
    TGClassicStyleEditorLastTab = tab;
}

- (bool)styleAffectedByNotification:(NSNotification *)notification
{
    return [TGClassicPlayerStyle affectedByNotification:notification];
}

- (void)resetStyle
{
    [TGClassicPlayerStyle reset];
}

- (NSArray *)createElements
{
    [self createCoverElements];
    [self createCards];
    [self createMiniPlayerElements];
    NSMutableArray *elements = [[NSMutableArray alloc] initWithObjects:_coverSegments, _coverSizeSlider, _coverRadiusSlider, _coverChips, _backgroundHeader, _backgroundSegments, _colorsSegments, _glassHeader, _glassChips, _elementsInfo, nil];
    [elements addObjectsFromArray:[self cards]];
    [elements addObjectsFromArray:_miniPlayerElements];
    return elements;
}

- (NSArray *)cards
{
    return [@[_topBarCard, _titleCard] arrayByAddingObjectsFromArray:[_blockCards allValues]];
}

- (NSInteger)tabForElement:(NSString *)element
{
    if ([element isEqualToString:OGMaterialPlayerElementCover])
        return TGClassicStyleEditorTabCover;
    return [self cardForElement:element] != nil ? TGClassicStyleEditorTabElements : -1;
}

- (TGMaterialStyleCard *)cardForElement:(NSString *)element
{
    if ([element isEqualToString:TGClassicPlayerElementTopBar])
        return _topBarCard;
    if ([element isEqualToString:OGMaterialPlayerElementTitle])
        return _titleCard;
    if ([element isEqualToString:OGMaterialPlayerElementProgress])
        return _blockCards[@(TGClassicPlayerBlockProgress)];
    if ([element isEqualToString:OGMaterialPlayerElementControls])
        return _blockCards[@(TGClassicPlayerBlockControls)];
    if ([element isEqualToString:OGMaterialPlayerElementActions])
        return _blockCards[@(TGClassicPlayerBlockActions)];
    return nil;
}

- (void)createCoverElements
{
    _coverSegments = [self segmentsWithSetting:TGOnegramSettingClassicPlayerCover names:@[@"CoverCard", @"CoverWide", @"CoverFull", @"CoverDisc"] values:@[@(TGClassicPlayerCoverCard), @(TGClassicPlayerCoverWide), @(TGClassicPlayerCoverFull), @(TGClassicPlayerCoverDisc)]];
    _coverSegments.topMargin = 16.0f;
    _coverSizeSlider = [self sliderWithSetting:TGOnegramSettingClassicPlayerCoverSize name:@"CoverSize" valueFormat:@"%d%%" minimum:60 maximum:100 step:5];
    _coverRadiusSlider = [self sliderWithSetting:TGOnegramSettingClassicPlayerCoverRadius name:@"CoverRadius" valueFormat:@"%d" minimum:0 maximum:48 step:2];
    _coverChips = [self chipsWithSettings:@[TGOnegramSettingClassicPlayerDiscSpin, TGOnegramSettingClassicPlayerCoverSwipe, TGOnegramSettingClassicPlayerCoverFlow, TGOnegramSettingClassicPlayerCoverShrink, TGOnegramSettingClassicPlayerCoverFade] names:@[@"DiscSpin", @"CoverSwipe", @"CoverFlow", @"CoverShrink", @"CoverFade"]];
    _backgroundHeader = [self headerWithName:@"Background"];
    _backgroundSegments = [self segmentsWithSetting:TGOnegramSettingClassicPlayerBackground names:@[@"BackgroundSolid", @"BackgroundGradient", @"BackgroundBlur"] values:@[@(TGClassicPlayerBackgroundSolid), @(TGClassicPlayerBackgroundGradient), @(TGClassicPlayerBackgroundBlur)]];
    _backgroundSegments.topMargin = 8.0f;
    _colorsSegments = [self segmentsWithSetting:TGOnegramSettingClassicPlayerColors names:@[@"ColorsCover", @"ColorsTheme"] values:@[@(TGClassicPlayerColorsCover), @(TGClassicPlayerColorsTheme)]];
    _colorsSegments.topMargin = 8.0f;
    _glassHeader = [self headerWithName:@"Glass"];
    _glassChips = [self chipsWithSettings:@[TGOnegramSettingClassicPlayerGlassButtons, TGOnegramSettingClassicPlayerGlassPanel] names:@[@"GlassButtons", @"GlassPanel"]];
}

- (void)createCards
{
    _elementsInfo = [[TGMaterialStyleLabel alloc] initInfoWithText:TGLocalized(@"OnegramPlayerStyle.ElementsInfo")];

    _topBarCard = [self cardWithName:@"ElementTopBar" movable:false visibilitySetting:nil];
    _topBarCard.topMargin = 12.0f;
    _topBarCard.firstInGroup = true;
    _topBarCard.elements = @[[self chipsWithSettings:@[TGOnegramSettingClassicPlayerShowFormat, TGOnegramSettingClassicPlayerShowLike, TGOnegramSettingClassicPlayerShowSearch, TGOnegramSettingClassicPlayerShowShare] names:@[@"ShowFormat", @"ShowLike", @"ShowSearch", @"ShowShare"]]];

    _titlePositionSegments = [self cardSegmentsWithSetting:TGOnegramSettingClassicPlayerTitleAbove names:@[@"TitleBelow", @"TitleAbove"] values:@[@0, @1]];
    _titleElements = @[
        [self cardSegmentsWithSetting:TGOnegramSettingClassicPlayerTitleAlign names:@[@"TitleStart", @"TitleCenter"] values:@[@0, @1]],
        [self cardSegmentsWithSetting:TGOnegramSettingClassicPlayerTitleSize names:@[@"SizeSmall", @"SizeNormal", @"SizeLarge"] values:@[@0, @1, @2]]
    ];
    _titleCard = [self cardWithName:@"ElementTitle" movable:false visibilitySetting:nil];

    TGMaterialStyleChips *progressChips = [self chipsWithSettings:@[TGOnegramSettingClassicPlayerWavy, TGOnegramSettingClassicPlayerHandle] names:@[@"Wavy", @"Handle"]];
    TGMaterialStyleCard *progressCard = [self cardWithName:@"ElementProgress" movable:true visibilitySetting:nil];
    progressCard.elements = @[
        [self cardSegmentsWithSetting:TGOnegramSettingClassicPlayerTrackSize names:@[@"TrackThin", @"SizeNormal", @"TrackThick"] values:@[@0, @1, @2]],
        progressChips
    ];

    TGMaterialStyleCard *controlsCard = [self cardWithName:@"ElementControls" movable:true visibilitySetting:nil];
    controlsCard.elements = @[[self cardSegmentsWithSetting:TGOnegramSettingClassicPlayerControlsSize names:@[@"SizeSmall", @"SizeNormal", @"SizeLarge"] values:@[@0, @1, @2]]];

    TGMaterialStyleCard *actionsCard = [self cardWithName:@"ElementActions" movable:true visibilitySetting:nil];
    actionsCard.elements = @[
        [self cardSegmentsWithSetting:TGOnegramSettingClassicPlayerActionsStyle names:@[@"ActionsButtons", @"ActionsIsland"] values:@[@0, @1]],
        [self chipsWithSettings:@[TGOnegramSettingClassicPlayerShowModes, TGOnegramSettingClassicPlayerShowLyrics, TGOnegramSettingClassicPlayerShowQueue] names:@[@"ShowModes", @"ShowLyrics", @"ShowQueue"]]
    ];

    _blockCards = @{
        @(TGClassicPlayerBlockProgress): progressCard,
        @(TGClassicPlayerBlockControls): controlsCard,
        @(TGClassicPlayerBlockActions): actionsCard
    };
    __weak TGClassicPlayerStyleEditorView *weakSelf = self;
    [_blockCards enumerateKeysAndObjectsUsingBlock:^(NSNumber *block, TGMaterialStyleCard *card, __unused BOOL *stop)
    {
        card.movePressed = ^(NSInteger direction)
        {
            [weakSelf moveBlock:block direction:direction];
        };
    }];
}

- (void)createMiniPlayerElements
{
    NSArray *shapeSection = nil;
    if ([TGPresentation currentStyle])
    {
        shapeSection = @[
            [self headerWithName:@"MiniShape"],
            [self segmentsWithSetting:TGOnegramSettingClassicPlayerMiniGlassShape names:@[@"MiniShapePill", @"MiniShapeRounded"] values:@[@(TGClassicMiniGlassShapePill), @(TGClassicMiniGlassShapeRounded)]],
            [self headerWithName:@"GlassTint"],
            [self segmentsWithSetting:TGOnegramSettingClassicPlayerMiniGlassTint names:@[@"GlassTintPanel", @"GlassTintClear", @"GlassTintAccent"] values:@[@(TGClassicMiniGlassTintPanel), @(TGClassicMiniGlassTintClear), @(TGClassicMiniGlassTintAccent)]]
        ];
    }
    else
    {
        shapeSection = @[
            [self headerWithName:@"MiniShape"],
            [self segmentsWithSetting:TGOnegramSettingClassicPlayerMiniShape names:@[@"MiniShapeBar", @"MiniShapeRounded", @"MiniShapePill"] values:@[@(TGClassicMiniShapeBar), @(TGClassicMiniShapeRounded), @(TGClassicMiniShapePill)]]
        ];
    }
    NSMutableArray *elements = [[NSMutableArray alloc] init];
    [elements addObject:[[TGClassicMiniPlayerPreviewView alloc] initWithPresentation:self.presentation]];
    [elements addObjectsFromArray:@[
        [self headerWithName:@"MiniCover"],
        [self segmentsWithSetting:TGOnegramSettingClassicPlayerMiniCover names:@[@"MiniCoverHidden", @"MiniCoverRounded", @"MiniCoverRound"] values:@[@(TGClassicMiniCoverHidden), @(TGClassicMiniCoverRounded), @(TGClassicMiniCoverRound)]]
    ]];
    [elements addObjectsFromArray:shapeSection];
    [elements addObjectsFromArray:@[
        [self headerWithName:@"MiniProgress"],
        [self segmentsWithSetting:TGOnegramSettingClassicPlayerMiniProgress names:@[@"MiniProgressBottom", @"MiniProgressTop", @"MiniProgressFill", @"MiniProgressNone"] values:@[@(TGClassicMiniProgressBottom), @(TGClassicMiniProgressTop), @(TGClassicMiniProgressFill), @(TGClassicMiniProgressNone)]],
        [self headerWithName:@"Colors"],
        [self segmentsWithSetting:TGOnegramSettingClassicPlayerMiniColors names:@[@"ColorsTheme", @"ColorsCover"] values:@[@(TGClassicMiniColorsTheme), @(TGClassicMiniColorsCover)]],
        [self headerWithName:@"ElementTitle"],
        [self segmentsWithSetting:TGOnegramSettingClassicPlayerMiniAlign names:@[@"TitleCenter", @"TitleStart"] values:@[@0, @1]],
        [self chipsWithSettings:@[TGOnegramSettingClassicPlayerMiniCompact, TGOnegramSettingClassicPlayerMiniArtist, TGOnegramSettingClassicPlayerMiniPrevious, TGOnegramSettingClassicPlayerMiniNext, TGOnegramSettingClassicPlayerMiniClose] names:@[@"MiniSingleLine", @"MiniArtist", @"MiniPrevious", @"MiniNext", @"MiniClose"]]
    ]];
    for (NSUInteger index = 2; index < elements.count; index += 2)
        ((TGMaterialStyleElementView *)elements[index]).topMargin = 8.0f;
    _miniPlayerElements = elements;
}

- (NSArray *)elementsForTab:(NSInteger)tab
{
    if (tab == TGClassicStyleEditorTabMiniPlayer)
        return _miniPlayerElements;

    TGClassicPlayerStyle *style = [TGClassicPlayerStyle currentStyle];
    if (tab == TGClassicStyleEditorTabElements)
    {
        NSMutableArray *elements = [[NSMutableArray alloc] initWithObjects:_elementsInfo, _topBarCard, _titleCard, nil];
        for (NSNumber *block in style.blockOrder)
            [elements addObject:_blockCards[block]];
        return elements;
    }

    NSMutableArray *elements = [[NSMutableArray alloc] initWithObjects:_coverSegments, nil];
    if (style.cover == TGClassicPlayerCoverCard || style.cover == TGClassicPlayerCoverDisc)
        [elements addObject:_coverSizeSlider];
    if (style.cover == TGClassicPlayerCoverCard)
        [elements addObject:_coverRadiusSlider];
    [elements addObject:_coverChips];
    if (style.cover != TGClassicPlayerCoverFull)
    {
        [elements addObjectsFromArray:@[_backgroundHeader, _backgroundSegments]];
        if (style.background != TGClassicPlayerBackgroundBlur)
            [elements addObject:_colorsSegments];
    }
    if ([TGPresentation currentStyle])
        [elements addObjectsFromArray:@[_glassHeader, _glassChips]];
    return elements;
}

- (NSArray *)visibleCoverSettingsForStyle:(TGClassicPlayerStyle *)style
{
    if (style.cover == TGClassicPlayerCoverFull)
        return @[TGOnegramSettingClassicPlayerCoverSwipe];
    if (style.cover == TGClassicPlayerCoverWide)
        return @[TGOnegramSettingClassicPlayerCoverSwipe, TGOnegramSettingClassicPlayerCoverFade];
    NSMutableArray *settings = [[NSMutableArray alloc] init];
    if (style.cover == TGClassicPlayerCoverDisc)
        [settings addObject:TGOnegramSettingClassicPlayerDiscSpin];
    [settings addObject:TGOnegramSettingClassicPlayerCoverSwipe];
    if (style.coverSwipe)
        [settings addObject:TGOnegramSettingClassicPlayerCoverFlow];
    [settings addObject:TGOnegramSettingClassicPlayerCoverShrink];
    return settings;
}

- (void)updateConditionalElements
{
    TGClassicPlayerStyle *style = [TGClassicPlayerStyle currentStyle];
    [_coverChips setVisibleSettings:[self visibleCoverSettingsForStyle:style]];

    bool framed = style.cover == TGClassicPlayerCoverCard || style.cover == TGClassicPlayerCoverDisc;
    [self setElements:framed ? [@[_titlePositionSegments] arrayByAddingObjectsFromArray:_titleElements] : _titleElements ofCard:_titleCard];

    NSArray *order = style.blockOrder;
    for (NSUInteger index = 0; index < order.count; index++)
    {
        TGMaterialStyleCard *card = _blockCards[order[index]];
        card.movableUp = index != 0;
        card.movableDown = index + 1 != order.count;
        card.lastInGroup = index + 1 == order.count;
    }
}

- (void)moveBlock:(NSNumber *)block direction:(NSInteger)direction
{
    NSMutableArray *order = [[TGClassicPlayerStyle currentStyle].blockOrder mutableCopy];
    NSInteger index = (NSInteger)[order indexOfObject:block];
    NSInteger target = index + direction;
    if (target < 0 || target >= (NSInteger)order.count)
        return;
    [order exchangeObjectAtIndex:(NSUInteger)index withObjectAtIndex:(NSUInteger)target];
    [TGClassicPlayerStyle setBlockOrder:order];
}

@end
