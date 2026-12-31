#import "TGMaterialPlayerStyleEditorView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialBundle.h"
#import "TGMaterialMusicPlayerMiniView.h"
#import "TGMaterialPlayerStyle.h"
#import "TGMaterialPlayerStyleControls.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"

typedef enum {
    TGMaterialStyleEditorTabCover = 0,
    TGMaterialStyleEditorTabElements = 1,
    TGMaterialStyleEditorTabMiniPlayer = 2
} TGMaterialStyleEditorTab;

static NSInteger TGMaterialStyleEditorLastTab = TGMaterialStyleEditorTabCover;

@interface TGMaterialStyleMiniPreview : TGMaterialStyleElementView
{
    TGMaterialMusicPlayerMiniView *_miniView;
}

@end

@implementation TGMaterialStyleMiniPreview

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.sideMargin = 0.0f;
        self.topMargin = 12.0f;
        _miniView = [[TGMaterialMusicPlayerMiniView alloc] initPreviewWithPresentation:presentation];
        [self addSubview:_miniView];
    }
    return self;
}

- (CGFloat)heightForWidth:(CGFloat)__unused width
{
    return [TGMaterialMusicPlayerMiniView cardHeight] + 12.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _miniView.frame = CGRectMake(0.0f, 4.0f, self.bounds.size.width, [TGMaterialMusicPlayerMiniView cardHeight]);
}

@end

@interface TGMaterialPlayerStyleEditorView ()
{
    TGMaterialStyleSegments *_coverSegments;
    TGMaterialStyleSlider *_coverSizeSlider;
    TGMaterialStyleSlider *_coverRadiusSlider;
    TGMaterialStyleChips *_coverChips;
    TGMaterialStyleLabel *_colorsHeader;
    TGMaterialStyleSegments *_colorsSegments;
    TGMaterialStyleSegments *_backgroundSegments;

    TGMaterialStyleLabel *_elementsInfo;
    TGMaterialStyleCard *_titleCard;
    TGMaterialStyleSegments *_titlePositionSegments;
    NSArray *_titleElements;
    NSDictionary *_blockCards;

    NSArray *_miniPlayerElements;
}

@end

@implementation TGMaterialPlayerStyleEditorView

- (NSArray *)tabNames
{
    return @[@"TabCover", @"TabElements", @"TabMiniPlayer"];
}

- (NSInteger)rememberedTab
{
    return TGMaterialStyleEditorLastTab;
}

- (void)rememberTab:(NSInteger)tab
{
    TGMaterialStyleEditorLastTab = tab;
}

- (bool)styleAffectedByNotification:(NSNotification *)notification
{
    return [TGMaterialPlayerStyle affectedByNotification:notification];
}

- (void)resetStyle
{
    [TGMaterialPlayerStyle reset];
}

- (NSArray *)createElements
{
    [self createCoverElements];
    [self createCards];
    [self createMiniPlayerElements];
    return [[@[_coverSegments, _coverSizeSlider, _coverRadiusSlider, _coverChips, _colorsHeader, _colorsSegments, _backgroundSegments, _elementsInfo, _titleCard] arrayByAddingObjectsFromArray:[_blockCards allValues]] arrayByAddingObjectsFromArray:_miniPlayerElements];
}

- (NSArray *)cards
{
    return [@[_titleCard] arrayByAddingObjectsFromArray:[_blockCards allValues]];
}

- (NSInteger)tabForElement:(NSString *)element
{
    if ([element isEqualToString:OGMaterialPlayerElementCover])
        return TGMaterialStyleEditorTabCover;
    return [self cardForElement:element] != nil ? TGMaterialStyleEditorTabElements : -1;
}

- (TGMaterialStyleCard *)cardForElement:(NSString *)element
{
    if ([element isEqualToString:OGMaterialPlayerElementTitle])
        return _titleCard;
    if ([element isEqualToString:OGMaterialPlayerElementProgress])
        return _blockCards[@(TGMaterialPlayerBlockProgress)];
    if ([element isEqualToString:OGMaterialPlayerElementControls])
        return _blockCards[@(TGMaterialPlayerBlockControls)];
    if ([element isEqualToString:OGMaterialPlayerElementActions])
        return _blockCards[@(TGMaterialPlayerBlockActions)];
    return nil;
}

- (void)createCoverElements
{
    _coverSegments = [self segmentsWithSetting:TGOnegramSettingPlayerStyleCover names:@[@"CoverCard", @"CoverWide", @"CoverFull", @"CoverDisc"] values:@[@(TGMaterialPlayerCoverCard), @(TGMaterialPlayerCoverWide), @(TGMaterialPlayerCoverFull), @(TGMaterialPlayerCoverDisc)]];
    _coverSegments.topMargin = 16.0f;
    _coverSizeSlider = [self sliderWithSetting:TGOnegramSettingPlayerStyleCoverSize name:@"CoverSize" valueFormat:@"%d%%" minimum:60 maximum:100 step:5];
    _coverRadiusSlider = [self sliderWithSetting:TGOnegramSettingPlayerStyleCoverRadius name:@"CoverRadius" valueFormat:@"%d" minimum:0 maximum:48 step:2];
    _coverChips = [self chipsWithSettings:@[TGOnegramSettingPlayerStyleDiscSpin, TGOnegramSettingPlayerStyleCoverSwipe, TGOnegramSettingPlayerStyleCoverExtend] names:@[@"DiscSpin", @"CoverSwipe", @"CoverExtend"]];
    _colorsHeader = [self headerWithName:@"Colors"];
    _colorsSegments = [self segmentsWithSetting:TGOnegramSettingPlayerStyleColors names:@[@"ColorsCover", @"ColorsTheme"] values:@[@(TGMaterialPlayerColorsCover), @(TGMaterialPlayerColorsTheme)]];
    _colorsSegments.topMargin = 8.0f;
    _backgroundSegments = [self segmentsWithSetting:TGOnegramSettingPlayerStyleBackground names:@[@"BackgroundSolid", @"BackgroundGradient", @"BackgroundBlur"] values:@[@0, @1, @2]];
    _backgroundSegments.topMargin = 8.0f;
}

- (void)createCards
{
    _elementsInfo = [[TGMaterialStyleLabel alloc] initInfoWithText:TGLocalized(@"OnegramPlayerStyle.ElementsInfo")];

    _titlePositionSegments = [self cardSegmentsWithSetting:TGOnegramSettingPlayerStyleTitleAbove names:@[@"TitleBelow", @"TitleAbove"] values:@[@0, @1]];
    _titleElements = @[
        [self cardSegmentsWithSetting:TGOnegramSettingPlayerStyleTitleAlign names:@[@"TitleStart", @"TitleCenter"] values:@[@0, @1]],
        [self cardSegmentsWithSetting:TGOnegramSettingPlayerStyleTitleSize names:@[@"SizeSmall", @"SizeNormal", @"SizeLarge"] values:@[@0, @1, @2]],
        [self chipsWithSettings:@[TGOnegramSettingPlayerStyleShowLike, TGOnegramSettingPlayerStyleShowSource] names:@[@"ShowLike", @"ShowSource"]]
    ];
    _titleCard = [self cardWithName:@"ElementTitle" movable:false visibilitySetting:nil];
    _titleCard.topMargin = 12.0f;
    _titleCard.firstInGroup = true;

    TGMaterialStyleCard *progressCard = [self cardWithName:@"ElementProgress" movable:true visibilitySetting:nil];
    progressCard.elements = @[[self chipsWithSettings:@[TGOnegramSettingPlayerStyleWavy] names:@[@"Wavy"]]];

    TGMaterialStyleCard *controlsCard = [self cardWithName:@"ElementControls" movable:true visibilitySetting:nil];
    controlsCard.elements = @[
        [self cardSegmentsWithSetting:TGOnegramSettingPlayerStyleControlsSize names:@[@"SizeSmall", @"SizeNormal", @"SizeLarge"] values:@[@0, @1, @2]],
        [self chipsWithSettings:@[TGOnegramSettingPlayerStyleShowModes] names:@[@"ShowModes"]]
    ];

    TGMaterialStyleCard *actionsCard = [self cardWithName:@"ElementActions" movable:true visibilitySetting:TGOnegramSettingPlayerStyleShowActions];
    actionsCard.elements = @[[self cardSegmentsWithSetting:TGOnegramSettingPlayerStyleActionsStyle names:@[@"ActionsButtons", @"ActionsIsland"] values:@[@0, @1]]];

    _blockCards = @{
        @(TGMaterialPlayerBlockProgress): progressCard,
        @(TGMaterialPlayerBlockControls): controlsCard,
        @(TGMaterialPlayerBlockActions): actionsCard
    };
    __weak TGMaterialPlayerStyleEditorView *weakSelf = self;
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
    _miniPlayerElements = @[
        [[TGMaterialStyleMiniPreview alloc] initWithPresentation:self.presentation],
        [self headerWithName:@"MiniCover"],
        [self segmentsWithSetting:TGOnegramSettingPlayerStyleMiniCover names:@[@"MiniCoverRounded", @"MiniCoverRound", @"MiniCoverHidden"] values:@[@(TGMaterialMiniCoverRounded), @(TGMaterialMiniCoverRound), @(TGMaterialMiniCoverHidden)]],
        [self headerWithName:@"MiniShape"],
        [self segmentsWithSetting:TGOnegramSettingPlayerStyleMiniShape names:@[@"MiniShapeRounded", @"MiniShapePill", @"MiniShapeSquare"] values:@[@(TGMaterialMiniShapeRounded), @(TGMaterialMiniShapePill), @(TGMaterialMiniShapeSquare)]],
        [self headerWithName:@"MiniProgress"],
        [self segmentsWithSetting:TGOnegramSettingPlayerStyleMiniProgress names:@[@"MiniProgressRing", @"MiniProgressLine", @"MiniProgressBorder", @"MiniProgressNone"] values:@[@(TGMaterialMiniProgressRing), @(TGMaterialMiniProgressLine), @(TGMaterialMiniProgressBorder), @(TGMaterialMiniProgressNone)]],
        [self headerWithName:@"Colors"],
        [self segmentsWithSetting:TGOnegramSettingPlayerStyleMiniColors names:@[@"ColorsCover", @"ColorsTheme"] values:@[@(TGMaterialPlayerColorsCover), @(TGMaterialPlayerColorsTheme)]],
        [self chipsWithSettings:@[TGOnegramSettingPlayerStyleMiniCompact, TGOnegramSettingPlayerStyleMiniArtist, TGOnegramSettingPlayerStyleMiniPrevious, TGOnegramSettingPlayerStyleMiniNext, TGOnegramSettingPlayerStyleMiniClose] names:@[@"MiniCompact", @"MiniArtist", @"MiniPrevious", @"MiniNext", @"MiniClose"]]
    ];
    for (NSUInteger index = 2; index < _miniPlayerElements.count; index += 2)
        ((TGMaterialStyleElementView *)_miniPlayerElements[index]).topMargin = 8.0f;
}

- (NSArray *)elementsForTab:(NSInteger)tab
{
    if (tab == TGMaterialStyleEditorTabMiniPlayer)
        return _miniPlayerElements;

    NSInteger cover = [TGOnegramSettings integerForKey:TGOnegramSettingPlayerStyleCover];
    bool framed = cover == TGMaterialPlayerCoverCard || cover == TGMaterialPlayerCoverDisc;
    if (tab == TGMaterialStyleEditorTabElements)
    {
        NSMutableArray *elements = [[NSMutableArray alloc] initWithObjects:_elementsInfo, _titleCard, nil];
        for (NSNumber *block in [TGMaterialPlayerStyle blockOrder])
            [elements addObject:_blockCards[block]];
        return elements;
    }

    NSMutableArray *elements = [[NSMutableArray alloc] initWithObjects:_coverSegments, nil];
    if (framed)
        [elements addObject:_coverSizeSlider];
    if (cover == TGMaterialPlayerCoverCard)
        [elements addObject:_coverRadiusSlider];
    if (cover != TGMaterialPlayerCoverFull)
        [elements addObject:_coverChips];
    [elements addObjectsFromArray:@[_colorsHeader, _colorsSegments]];
    if (cover != TGMaterialPlayerCoverFull)
        [elements addObject:_backgroundSegments];
    return elements;
}

- (void)updateConditionalElements
{
    NSInteger cover = [TGOnegramSettings integerForKey:TGOnegramSettingPlayerStyleCover];
    if (cover == TGMaterialPlayerCoverDisc)
        [_coverChips setVisibleSettings:@[TGOnegramSettingPlayerStyleDiscSpin, TGOnegramSettingPlayerStyleCoverSwipe]];
    else if (cover == TGMaterialPlayerCoverWide)
        [_coverChips setVisibleSettings:@[TGOnegramSettingPlayerStyleCoverExtend]];
    else if (cover == TGMaterialPlayerCoverCard)
        [_coverChips setVisibleSettings:@[TGOnegramSettingPlayerStyleCoverSwipe]];

    bool framed = cover == TGMaterialPlayerCoverCard || cover == TGMaterialPlayerCoverDisc;
    NSArray *titleElements = framed ? [@[_titlePositionSegments] arrayByAddingObjectsFromArray:_titleElements] : _titleElements;
    [self setElements:titleElements ofCard:_titleCard];

    NSArray *order = [TGMaterialPlayerStyle blockOrder];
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
    NSMutableArray *order = [[TGMaterialPlayerStyle blockOrder] mutableCopy];
    NSInteger index = (NSInteger)[order indexOfObject:block];
    NSInteger target = index + direction;
    if (target < 0 || target >= (NSInteger)order.count)
        return;
    [order exchangeObjectAtIndex:(NSUInteger)index withObjectAtIndex:(NSUInteger)target];
    [TGMaterialPlayerStyle setBlockOrder:order];
}

@end
