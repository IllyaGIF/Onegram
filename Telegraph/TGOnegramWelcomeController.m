#import "TGOnegramWelcomeController.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGRootController.h"
#import "TGMainTabsController.h"
#import "TGDialogListController.h"
#import "TGPresentation.h"
#import "TGPresentationCustomColors.h"
#import "TGDefaultPresentationPallete.h"
#import "TGClassicPresentationPallete.h"
#import "TGDayPresentationPallete.h"
#import "TGNightBluePresentationPallete.h"
#import "TGNightPresentationPallete.h"
#import "TGOnegramSettings.h"
#import "TGAppearanceController.h"
#import "TGSnowflakesView.h"
#import "TGTabBarEditorView.h"

typedef enum {
    TGWelcomeStepStyle = 0,
    TGWelcomeStepTheme,
    TGWelcomeStepAccent,
    TGWelcomeStepProfile,
    TGWelcomeStepTabBar,
    TGWelcomeStepChats,
    TGWelcomeStepFolders
} TGWelcomeStep;

typedef enum {
    TGWelcomeGroupChoice = 0,
    TGWelcomeGroupToggles,
    TGWelcomeGroupColors
} TGWelcomeGroupKind;

static const CGFloat TGWelcomePillHeight = 34.0f;
static const CGFloat TGWelcomePillPadding = 14.0f;
static const CGFloat TGWelcomePillSpacing = 8.0f;
static const CGFloat TGWelcomePillGlyphSide = 12.0f;
static const CGFloat TGWelcomePillGlyphSpacing = 6.0f;
static const CGFloat TGWelcomeCaptionHeight = 18.0f;
static const CGFloat TGWelcomeCaptionSpacing = 6.0f;
static const CGFloat TGWelcomeColorSide = 30.0f;
static const CGFloat TGWelcomeColorMaximumSpacing = 12.0f;
static const CGFloat TGWelcomeColorTrayInset = 8.0f;
static const NSInteger TGWelcomeSquareAvatarRoundness = 0;
static const NSInteger TGWelcomeRoundAvatarRoundness = 100;

@interface TGOnegramWelcomeGroup : NSObject

@property (nonatomic) TGWelcomeGroupKind kind;
@property (nonatomic, strong) NSString *caption;
@property (nonatomic, strong) NSArray *titles;
@property (nonatomic, strong) NSArray *colors;
@property (nonatomic, strong) NSIndexSet *selection;
@property (nonatomic) bool usesTray;
@property (nonatomic, copy) void (^pressed)(NSUInteger index);

@end

@implementation TGOnegramWelcomeGroup

+ (instancetype)groupWithKind:(TGWelcomeGroupKind)kind titles:(NSArray *)titles selection:(NSIndexSet *)selection pressed:(void (^)(NSUInteger index))pressed
{
    TGOnegramWelcomeGroup *group = [[TGOnegramWelcomeGroup alloc] init];
    group.kind = kind;
    group.titles = titles;
    group.selection = selection;
    group.pressed = pressed;
    return group;
}

@end

@interface TGOnegramWelcomeGroupView : UIView
{
    TGOnegramWelcomeGroup *_group;
    UILabel *_captionLabel;
    UIView *_trayView;
    NSArray *_buttons;
}

- (instancetype)initWithGroup:(TGOnegramWelcomeGroup *)group pallete:(TGPresentationPallete *)pallete panelColor:(UIColor *)panelColor;
- (CGFloat)layoutForWidth:(CGFloat)width;

@end

@implementation TGOnegramWelcomeGroupView

- (instancetype)initWithGroup:(TGOnegramWelcomeGroup *)group pallete:(TGPresentationPallete *)pallete panelColor:(UIColor *)panelColor
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _group = group;
        if (group.caption.length != 0)
        {
            _captionLabel = TGInterfacePreviewLabel(TGSystemFontOfSize(13.0f));
            _captionLabel.text = group.caption;
            _captionLabel.textColor = pallete.secondaryTextColor;
            [self addSubview:_captionLabel];
        }
        if (group.usesTray)
        {
            _trayView = [[UIView alloc] init];
            _trayView.userInteractionEnabled = false;
            _trayView.backgroundColor = TGInterfacePreviewBlend(panelColor, pallete.textColor, 0.3f);
            _trayView.layer.cornerRadius = TGWelcomeColorSide / 2.0f + TGWelcomeColorTrayInset;
            [self addSubview:_trayView];
        }
        NSMutableArray *buttons = [[NSMutableArray alloc] initWithCapacity:group.titles.count];
        for (NSUInteger index = 0; index < group.titles.count; index++)
        {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.tag = (NSInteger)index;
            bool selected = [group.selection containsIndex:index];
            if (group.kind == TGWelcomeGroupColors)
                [self configureColorButton:button color:group.colors[index] title:group.titles[index] selected:selected];
            else
                [self configurePillButton:button title:group.titles[index] selected:selected pallete:pallete panelColor:panelColor];
            button.accessibilityTraits = selected ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
            [button addTarget:self action:@selector(buttonPressed:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:button];
            [buttons addObject:button];
        }
        _buttons = buttons;
    }
    return self;
}

- (void)configureColorButton:(UIButton *)button color:(UIColor *)color title:(NSString *)title selected:(bool)selected
{
    button.backgroundColor = color;
    button.layer.cornerRadius = TGWelcomeColorSide / 2.0f;
    button.accessibilityLabel = title;
    if (selected)
        [button setImage:TGInterfacePreviewGlyph(true, 14.0f, TGInterfacePreviewContrastColor(color)) forState:UIControlStateNormal];
}

- (void)configurePillButton:(UIButton *)button title:(NSString *)title selected:(bool)selected pallete:(TGPresentationPallete *)pallete panelColor:(UIColor *)panelColor
{
    bool toggle = _group.kind == TGWelcomeGroupToggles;
    UIColor *backgroundColor = TGInterfacePreviewBlend(panelColor, pallete.textColor, 0.08f);
    UIColor *titleColor = pallete.textColor;
    if (selected)
    {
        backgroundColor = toggle ? TGInterfacePreviewBlend(panelColor, pallete.accentColor, 0.18f) : pallete.accentColor;
        titleColor = toggle ? pallete.accentColor : pallete.accentContrastColor;
    }
    button.backgroundColor = backgroundColor;
    button.layer.cornerRadius = TGWelcomePillHeight / 2.0f;
    button.titleLabel.font = TGMediumSystemFontOfSize(14.0f);
    button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:titleColor forState:UIControlStateNormal];
    [button setTitleColor:[titleColor colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
    if (toggle)
    {
        [button setImage:TGInterfacePreviewGlyph(selected, TGWelcomePillGlyphSide, titleColor) forState:UIControlStateNormal];
        button.imageEdgeInsets = UIEdgeInsetsMake(0.0f, -TGWelcomePillGlyphSpacing / 2.0f, 0.0f, TGWelcomePillGlyphSpacing / 2.0f);
        button.titleEdgeInsets = UIEdgeInsetsMake(0.0f, TGWelcomePillGlyphSpacing / 2.0f, 0.0f, -TGWelcomePillGlyphSpacing / 2.0f);
    }
}

- (void)buttonPressed:(UIButton *)button
{
    void (^pressed)(NSUInteger) = _group.pressed;
    if (pressed != nil)
        pressed((NSUInteger)button.tag);
}

- (CGFloat)layoutForWidth:(CGFloat)width
{
    CGFloat top = 0.0f;
    if (_captionLabel != nil)
    {
        _captionLabel.frame = CGRectMake(0.0f, 0.0f, width, TGWelcomeCaptionHeight);
        top = TGWelcomeCaptionHeight + TGWelcomeCaptionSpacing;
    }
    return _group.kind == TGWelcomeGroupColors ? [self layoutColorsForWidth:width top:top] : [self layoutPillsForWidth:width top:top];
}

- (CGFloat)layoutColorsForWidth:(CGFloat)width top:(CGFloat)top
{
    NSUInteger count = _buttons.count;
    if (count == 0)
        return top;
    CGFloat inset = _trayView != nil ? TGWelcomeColorTrayInset : 0.0f;
    CGFloat spacing = count == 1 ? 0.0f : MAX(0.0f, MIN(TGWelcomeColorMaximumSpacing, CGFloor((width - inset * 2.0f - TGWelcomeColorSide * count) / (count - 1))));
    CGFloat contentWidth = TGWelcomeColorSide * count + spacing * (count - 1);
    CGFloat left = CGFloor((width - contentWidth) / 2.0f);
    CGFloat height = TGWelcomeColorSide + inset * 2.0f;
    _trayView.frame = CGRectMake(left - inset, top, contentWidth + inset * 2.0f, height);
    for (NSUInteger index = 0; index < count; index++)
        ((UIView *)_buttons[index]).frame = CGRectMake(left + (TGWelcomeColorSide + spacing) * index, top + inset, TGWelcomeColorSide, TGWelcomeColorSide);
    return top + height;
}

- (CGFloat)widthOfPill:(UIButton *)button maximumWidth:(CGFloat)maximumWidth
{
    CGFloat width = CGCeil([[button titleForState:UIControlStateNormal] sizeWithFont:button.titleLabel.font].width) + TGWelcomePillPadding * 2.0f;
    if (_group.kind == TGWelcomeGroupToggles)
        width += TGWelcomePillGlyphSide + TGWelcomePillGlyphSpacing;
    return MIN(width, maximumWidth);
}

- (CGFloat)layoutPillsForWidth:(CGFloat)width top:(CGFloat)top
{
    NSUInteger index = 0;
    while (index < _buttons.count)
    {
        NSUInteger end = index;
        CGFloat rowWidth = 0.0f;
        while (end < _buttons.count)
        {
            CGFloat nextWidth = rowWidth + (end == index ? 0.0f : TGWelcomePillSpacing) + [self widthOfPill:_buttons[end] maximumWidth:width];
            if (end != index && nextWidth > width)
                break;
            rowWidth = nextWidth;
            end++;
        }
        CGFloat left = CGFloor((width - rowWidth) / 2.0f);
        for (; index < end; index++)
        {
            CGFloat pillWidth = [self widthOfPill:_buttons[index] maximumWidth:width];
            ((UIView *)_buttons[index]).frame = CGRectMake(left, top, pillWidth, TGWelcomePillHeight);
            left += pillWidth + TGWelcomePillSpacing;
        }
        top += TGWelcomePillHeight + (index < _buttons.count ? TGWelcomePillSpacing : 0.0f);
    }
    return top;
}

@end

@interface TGOnegramWelcomeController ()
{
    NSArray *_steps;
    NSUInteger _stepIndex;
    UILabel *_hintLabel;
    NSArray *_groupViews;
    TGTabBarEditorView *_tabBarEditor;
}

@end

@implementation TGOnegramWelcomeController

+ (bool)interfaceWasConfigured
{
    if ([TGMainTabsController musicTabOffered])
        return true;
    NSArray *keys = @[@"TGInterfaceStyle", TGOnegramSettingInterfaceModern, TGOnegramSettingInterfaceTabOrder, TGOnegramSettingInterfaceMusicTab, TGOnegramSettingInterfaceHideContactsTab, TGOnegramSettingAppearanceNightSurface, TGOnegramSettingAppearanceSeparators, TGOnegramSettingAppearanceSnowfall, TGOnegramSettingAppearanceAvatarRoundness, TGOnegramSettingMessagesBubbleRadius, TGOnegramSettingChatListCompact, TGOnegramSettingChatListThreeLines, TGOnegramSettingChatListFolderTabsBottom, TGOnegramSettingChatListFolderTabStyle];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    for (NSString *key in keys)
    {
        if ([defaults objectForKey:key] != nil)
            return true;
    }
    return false;
}

- (TGPresentationPallete *)pallete
{
    return TGPresentation.current.pallete;
}

- (void)loadView
{
    [super loadView];
    [_leadingButton setTitle:TGLocalized(@"Common.Back") forState:UIControlStateNormal];
    [_leadingButton addTarget:self action:@selector(backPressed) forControlEvents:UIControlEventTouchUpInside];
    [_trailingButton setTitle:TGLocalized(@"OnegramWelcome.Skip") forState:UIControlStateNormal];
    [_trailingButton addTarget:self action:@selector(finish) forControlEvents:UIControlEventTouchUpInside];
    [_nextButton addTarget:self action:@selector(nextPressed) forControlEvents:UIControlEventTouchUpInside];
    [self addSwipeWithDirection:UISwipeGestureRecognizerDirectionLeft action:@selector(nextPressed)];
    [self addSwipeWithDirection:UISwipeGestureRecognizerDirectionRight action:@selector(backPressed)];

    _hintLabel = TGInterfacePreviewLabel(TGSystemFontOfSize(14.0f));
    _hintLabel.numberOfLines = 0;
    _hintLabel.lineBreakMode = NSLineBreakByWordWrapping;
    [_panelView addSubview:_hintLabel];

    [self showStepAtIndex:0];
}

#pragma mark - Steps

- (TGDialogListController *)dialogListController
{
    return TGAppDelegateInstance.rootController.dialogListController;
}

- (NSArray *)currentSteps
{
    NSMutableArray *steps = [[NSMutableArray alloc] initWithObjects:@(TGWelcomeStepStyle), nil];
    if (![TGPresentation messagesStyle])
        [steps addObject:@(TGWelcomeStepTheme)];
    if (![TGPresentation brandedIOS6Style] && ![TGPresentation messagesStyle])
        [steps addObject:@(TGWelcomeStepAccent)];
    if ([TGPresentation materialStyle])
        return steps;
    if ([TGPresentation interfaceStyle] == TGInterfaceStyleModern)
        [steps addObject:@(TGWelcomeStepProfile)];
    [steps addObject:@(TGWelcomeStepTabBar)];
    [steps addObject:@(TGWelcomeStepChats)];
    if ([[self dialogListController] dialogFolders].count > 1)
        [steps addObject:@(TGWelcomeStepFolders)];
    return steps;
}

- (TGWelcomeStep)currentStep
{
    return (TGWelcomeStep)[_steps[_stepIndex] intValue];
}

- (NSString *)titleForStep:(TGWelcomeStep)step
{
    switch (step)
    {
        case TGWelcomeStepStyle: return TGLocalized(@"OnegramWelcome.StyleTitle");
        case TGWelcomeStepTheme: return TGLocalized(@"OnegramWelcome.ThemeTitle");
        case TGWelcomeStepAccent: return TGLocalized(@"OnegramWelcome.AccentTitle");
        case TGWelcomeStepProfile: return TGLocalized(@"OnegramSettings.Profile");
        case TGWelcomeStepTabBar: return TGLocalized(@"OnegramTabBar.Title");
        case TGWelcomeStepChats: return TGLocalized(@"OnegramSettings.ChatList");
        case TGWelcomeStepFolders: return TGLocalized(@"OnegramWelcome.FoldersTitle");
    }
    return nil;
}

- (NSString *)hintForStep:(TGWelcomeStep)step
{
    switch (step)
    {
        case TGWelcomeStepStyle: return TGLocalized(@"OnegramWelcome.StyleHint");
        case TGWelcomeStepTheme: return TGLocalized(@"OnegramWelcome.ThemeHint");
        case TGWelcomeStepAccent: return TGLocalized(@"OnegramWelcome.AccentHint");
        case TGWelcomeStepProfile: return TGLocalized(@"OnegramWelcome.ProfileHint");
        case TGWelcomeStepTabBar: return TGLocalized(@"OnegramWelcome.TabBarHint");
        case TGWelcomeStepChats: return TGLocalized(@"OnegramWelcome.ChatsHint");
        case TGWelcomeStepFolders: return TGLocalized(@"OnegramWelcome.FoldersHint");
    }
    return nil;
}

- (TGInterfacePreviewFocus)previewFocus
{
    switch ([self currentStep])
    {
        case TGWelcomeStepStyle:
        case TGWelcomeStepTheme:
            return TGInterfacePreviewFocusScreen;
        case TGWelcomeStepAccent:
        case TGWelcomeStepProfile:
        case TGWelcomeStepChats:
            return TGInterfacePreviewFocusTop;
        case TGWelcomeStepTabBar:
            return TGInterfacePreviewFocusBottom;
        case TGWelcomeStepFolders:
            return [TGOnegramSettings boolForKey:TGOnegramSettingChatListFolderTabsBottom] ? TGInterfacePreviewFocusBottom : TGInterfacePreviewFocusTop;
    }
    return TGInterfacePreviewFocusScreen;
}

#pragma mark - Options

- (TGOnegramWelcomeGroup *)choiceWithTitles:(NSArray *)titles selectedIndex:(NSUInteger)selectedIndex apply:(void (^)(NSUInteger index))apply
{
    __weak TGOnegramWelcomeController *weakSelf = self;
    return [TGOnegramWelcomeGroup groupWithKind:TGWelcomeGroupChoice titles:titles selection:selectedIndex == NSNotFound ? [NSIndexSet indexSet] : [NSIndexSet indexSetWithIndex:selectedIndex] pressed:^(NSUInteger index)
    {
        if (index == selectedIndex)
            return;
        apply(index);
        [weakSelf optionsChanged];
    }];
}

- (TGOnegramWelcomeGroup *)colorsWithTitles:(NSArray *)titles colors:(NSArray *)colors selectedIndex:(NSUInteger)selectedIndex apply:(void (^)(NSUInteger index))apply
{
    TGOnegramWelcomeGroup *group = [self choiceWithTitles:titles selectedIndex:selectedIndex apply:apply];
    group.kind = TGWelcomeGroupColors;
    group.colors = colors;
    return group;
}

- (TGOnegramWelcomeGroup *)choiceForSettingKey:(NSString *)key values:(NSArray *)values titles:(NSArray *)titles
{
    return [self choiceWithTitles:titles selectedIndex:[values indexOfObject:@([TGOnegramSettings integerForKey:key])] apply:^(NSUInteger index)
    {
        [TGOnegramSettings setInteger:[values[index] integerValue] forKey:key];
    }];
}

- (NSArray *)groupsForStep:(TGWelcomeStep)step
{
    switch (step)
    {
        case TGWelcomeStepStyle: return @[[self styleGroup]];
        case TGWelcomeStepTheme: return [self themeGroups];
        case TGWelcomeStepAccent: return [self accentGroups];
        case TGWelcomeStepProfile: return @[[self profileGroup]];
        case TGWelcomeStepTabBar: return @[];
        case TGWelcomeStepChats: return [self chatGroups];
        case TGWelcomeStepFolders: return [self folderGroups];
    }
    return @[];
}

- (TGOnegramWelcomeGroup *)styleGroup
{
    NSMutableArray *values = [[NSMutableArray alloc] initWithObjects:@(TGInterfaceStyleModern), @(TGInterfaceStyleClassic), @(TGInterfaceStyleFekla), nil];
    NSMutableArray *titles = [[NSMutableArray alloc] initWithObjects:TGLocalized(@"Appearance.InterfaceStyleModern"), TGLocalized(@"Appearance.InterfaceStyleClassic"), TGLocalized(@"Appearance.InterfaceStyleFekla"), nil];
    if ([TGPresentation materialStyleAvailable])
    {
        [values addObject:@(TGInterfaceStyleMaterial)];
        [titles addObject:TGLocalized(@"Appearance.InterfaceStyleMaterial")];
    }
    [values addObject:@(TGInterfaceStyleCurrent)];
    [titles addObject:TGLocalized(@"Appearance.InterfaceStyleCurrent")];
    [values addObject:@(TGInterfaceStyleMessages)];
    [titles addObject:TGLocalized(@"Appearance.InterfaceStyleMessages")];
    [values addObject:@(TGInterfaceStyleGlossyMessages)];
    [titles addObject:TGLocalized(@"Appearance.InterfaceStyleGlossyMessages")];
    return [self choiceWithTitles:titles selectedIndex:[values indexOfObject:@([TGPresentation interfaceStyle])] apply:^(NSUInteger index)
    {
        TGInterfaceStyle style = (TGInterfaceStyle)[values[index] intValue];
        [TGAppDelegateInstance rebuildInterfaceAnimated:false applyingChange:^
        {
            [TGPresentation setInterfaceStyle:style];
        }];
    }];
}

- (NSArray *)themeGroups
{
    NSArray *classes = nil;
    NSArray *titles = nil;
    if ([TGPresentation brandedIOS6Style])
    {
        classes = @[[TGDefaultPresentationPallete class], [TGNightPresentationPallete class]];
        titles = @[TGLocalized(@"Appearance.ThemeWhite"), TGLocalized(@"Appearance.ThemeBlack")];
    }
    else
    {
        classes = @[[TGDefaultPresentationPallete class], [TGDayPresentationPallete class], [TGNightBluePresentationPallete class], [TGNightPresentationPallete class]];
        titles = @[TGLocalized(@"Appearance.ThemeDayClassic"), TGLocalized(@"Appearance.ThemeDay"), TGLocalized(@"Appearance.ThemeNightBlue"), TGLocalized(@"Appearance.ThemeNight")];
    }
    TGPresentationPallete *pallete = [self pallete];
    NSUInteger selectedIndex = NSNotFound;
    for (NSUInteger index = 0; index < classes.count; index++)
    {
        if ([pallete isMemberOfClass:classes[index]] || (classes[index] == [TGDefaultPresentationPallete class] && [TGClassicPresentationPallete isDefaultThemePallete:pallete]))
            selectedIndex = index;
    }
    NSMutableArray *groups = [[NSMutableArray alloc] init];
    [groups addObject:[self choiceWithTitles:titles selectedIndex:selectedIndex apply:^(NSUInteger index)
    {
        Class palleteClass = classes[index];
        [TGAppDelegateInstance rebuildInterfaceAnimated:false applyingChange:^
        {
            [TGAppearanceController applyPallete:[[palleteClass alloc] init]];
        }];
    }]];
    if (![TGPresentation brandedIOS6Style] && [pallete isMemberOfClass:[TGNightPresentationPallete class]])
        [groups addObject:[self nightSurfaceGroup]];
    return groups;
}

- (TGOnegramWelcomeGroup *)nightSurfaceGroup
{
    NSMutableArray *titles = [[NSMutableArray alloc] init];
    NSMutableArray *colors = [[NSMutableArray alloc] init];
    for (NSUInteger tone = 0; tone < [TGNightPresentationPallete surfaceToneCount]; tone++)
    {
        [titles addObject:TGLocalized([[NSString alloc] initWithFormat:@"OnegramAppearance.NightSurface.%d", (int)tone])];
        [colors addObject:UIColorRGB([TGNightPresentationPallete surfaceColorForTone:tone])];
    }
    NSUInteger tone = (NSUInteger)MAX(0, MIN((NSInteger)titles.count - 1, [TGOnegramSettings integerForKey:TGOnegramSettingAppearanceNightSurface]));
    TGOnegramWelcomeGroup *group = [self colorsWithTitles:titles colors:colors selectedIndex:tone apply:^(NSUInteger index)
    {
        [TGOnegramSettings setInteger:(NSInteger)index forKey:TGOnegramSettingAppearanceNightSurface];
    }];
    group.caption = [[NSString alloc] initWithFormat:@"%@: %@", TGLocalized(@"OnegramAppearance.NightSurfaceHeader"), titles[tone]];
    group.usesTray = true;
    return group;
}

- (TGPresentationColorParameter *)accentParameter
{
    for (TGPresentationColorParameter *parameter in [TGPresentationCustomColors parametersInSection:TGPresentationColorSectionGeneral])
    {
        if (parameter.preview == TGPresentationColorPreviewAccent)
            return parameter;
    }
    return nil;
}

- (NSArray *)accentGroups
{
    TGPresentationPallete *pallete = [self pallete];
    TGPresentationColorParameter *parameter = [self accentParameter];
    UIColor *themeColor = ((TGPresentationPallete *)[[[pallete class] alloc] init]).accentColor;
    NSArray *colors = @[themeColor, UIColorRGB(0x2ea6ff), UIColorRGB(0x29b327), UIColorRGB(0xeba239), UIColorRGB(0xff7519), UIColorRGB(0xff3b30), UIColorRGB(0xff5da2), UIColorRGB(0x7748ff)];
    NSMutableArray *titles = [[NSMutableArray alloc] initWithObjects:TGLocalized(@"OnegramWelcome.AccentTheme"), nil];
    NSUInteger selectedIndex = [TGPresentationCustomColors hasCustomColorForParameter:parameter pallete:pallete] ? NSNotFound : 0;
    for (NSUInteger index = 1; index < colors.count; index++)
    {
        [titles addObject:[[NSString alloc] initWithFormat:@"#%06x", (unsigned int)(TGColorHexCode(colors[index]) & 0xffffff)]];
        if (selectedIndex == NSNotFound && (TGColorHexCode(colors[index]) & 0xffffff) == (TGColorHexCode(pallete.accentColor) & 0xffffff))
            selectedIndex = index;
    }
    NSMutableArray *groups = [[NSMutableArray alloc] init];
    [groups addObject:[self colorsWithTitles:titles colors:colors selectedIndex:selectedIndex apply:^(NSUInteger index)
    {
        [TGPresentationCustomColors setColor:index == 0 ? nil : colors[index] forParameter:parameter pallete:pallete];
    }]];
    TGOnegramWelcomeGroup *detailsGroup = [TGPresentation materialStyle] ? nil : [self detailsGroup];
    if (detailsGroup != nil)
        [groups addObject:detailsGroup];
    return groups;
}

- (TGOnegramWelcomeGroup *)detailsGroup
{
    NSMutableArray *titles = [[NSMutableArray alloc] init];
    NSMutableIndexSet *selection = [[NSMutableIndexSet alloc] init];
    bool offersSeparators = ![TGPresentation classicThemeStyle];
    if (offersSeparators)
    {
        [titles addObject:TGLocalized(@"OnegramAppearance.Separators")];
        if ([TGOnegramSettings boolForKey:TGOnegramSettingAppearanceSeparators])
            [selection addIndex:0];
    }
    if (TGSnowflakesSupportedForPallete([self pallete]))
    {
        if (TGSnowfallSettingEnabled())
            [selection addIndex:titles.count];
        [titles addObject:TGLocalized(@"OnegramAppearance.Snowfall")];
    }
    if (titles.count == 0)
        return nil;
    __weak TGOnegramWelcomeController *weakSelf = self;
    return [TGOnegramWelcomeGroup groupWithKind:TGWelcomeGroupToggles titles:titles selection:selection pressed:^(NSUInteger index)
    {
        bool enabled = ![selection containsIndex:index];
        if (offersSeparators && index == 0)
            [TGOnegramSettings setBool:enabled forKey:TGOnegramSettingAppearanceSeparators];
        else
            [TGOnegramSettings setInteger:enabled ? 1 : 0 forKey:TGOnegramSettingAppearanceSnowfall];
        [weakSelf optionsChanged];
    }];
}

- (TGOnegramWelcomeGroup *)profileGroup
{
    return [self choiceWithTitles:@[TGLocalized(@"OnegramWelcome.ProfileClassic"), TGLocalized(@"OnegramSettings.ModernInterface")] selectedIndex:[TGOnegramSettings boolForKey:TGOnegramSettingInterfaceModern] ? 1 : 0 apply:^(NSUInteger index)
    {
        [TGOnegramSettings setBool:index == 1 forKey:TGOnegramSettingInterfaceModern];
    }];
}

- (NSArray *)chatGroups
{
    bool compact = [TGOnegramSettings boolForKey:TGOnegramSettingChatListCompact];
    bool threeLines = [TGOnegramSettings boolForKey:TGOnegramSettingChatListThreeLines] && ![TGPresentation brandedIOS6Style];
    NSMutableArray *lineTitles = [[NSMutableArray alloc] initWithObjects:TGLocalized(@"OnegramWelcome.LinesOne"), TGLocalized(@"OnegramWelcome.LinesTwo"), nil];
    if (![TGPresentation brandedIOS6Style])
        [lineTitles addObject:TGLocalized(@"OnegramWelcome.LinesThree")];
    NSMutableArray *groups = [[NSMutableArray alloc] init];
    [groups addObject:[self choiceWithTitles:lineTitles selectedIndex:compact ? 0 : (threeLines ? 2 : 1) apply:^(NSUInteger index)
    {
        if ([TGOnegramSettings boolForKey:TGOnegramSettingChatListCompact] != (index == 0))
            [TGOnegramSettings setBool:index == 0 forKey:TGOnegramSettingChatListCompact];
        if ([TGOnegramSettings boolForKey:TGOnegramSettingChatListThreeLines] != (index == 2))
            [TGOnegramSettings setBool:index == 2 forKey:TGOnegramSettingChatListThreeLines];
    }]];
    if ([TGPresentation classicThemeStyle])
    {
        TGOnegramWelcomeGroup *avatarGroup = [self choiceForSettingKey:TGOnegramSettingAppearanceAvatarRoundness values:@[@(TGWelcomeSquareAvatarRoundness), @(-1), @(TGWelcomeRoundAvatarRoundness)] titles:@[TGLocalized(@"OnegramWelcome.ShapeSquare"), TGLocalized(@"OnegramWelcome.ShapeStandard"), TGLocalized(@"OnegramWelcome.ShapeRound")]];
        avatarGroup.caption = TGLocalized(@"OnegramSettings.Avatars");
        [groups addObject:avatarGroup];
    }
    bool onlineDot = [TGOnegramSettings boolForKey:TGOnegramSettingChatListOnlineDot];
    __weak TGOnegramWelcomeController *weakSelf = self;
    [groups addObject:[TGOnegramWelcomeGroup groupWithKind:TGWelcomeGroupToggles titles:@[TGLocalized(@"OnegramSettings.ChatListOnlineDot")] selection:onlineDot ? [NSIndexSet indexSetWithIndex:0] : [NSIndexSet indexSet] pressed:^(__unused NSUInteger index)
    {
        [TGOnegramSettings setBool:!onlineDot forKey:TGOnegramSettingChatListOnlineDot];
        [weakSelf optionsChanged];
    }]];
    return groups;
}

- (NSArray *)folderGroups
{
    TGOnegramWelcomeGroup *positionGroup = [self choiceWithTitles:@[TGLocalized(@"OnegramWelcome.FoldersTop"), TGLocalized(@"OnegramWelcome.FoldersBottom")] selectedIndex:[TGOnegramSettings boolForKey:TGOnegramSettingChatListFolderTabsBottom] ? 1 : 0 apply:^(NSUInteger index)
    {
        [TGOnegramSettings setBool:index == 1 forKey:TGOnegramSettingChatListFolderTabsBottom];
    }];
    TGOnegramWelcomeGroup *styleGroup = [self choiceForSettingKey:TGOnegramSettingChatListFolderTabStyle values:@[@0, @1, @2] titles:@[TGLocalized(@"OnegramSettings.FolderTabStyleTitle"), TGLocalized(@"OnegramSettings.FolderTabStyleBoth"), TGLocalized(@"OnegramSettings.FolderTabStyleIcon")]];
    return @[positionGroup, styleGroup];
}

- (void)optionsChanged
{
    TGWelcomeStep step = [self currentStep];
    _steps = [self currentSteps];
    NSUInteger index = [_steps indexOfObject:@(step)];
    _stepIndex = index == NSNotFound ? MIN(_stepIndex, _steps.count - 1) : index;
    [self showPreviewScreen];
    [self reloadStep];
}

#pragma mark - Content

- (void)showStepAtIndex:(NSUInteger)index
{
    _steps = [self currentSteps];
    _stepIndex = MIN(index, _steps.count - 1);
    if ([self currentStep] == TGWelcomeStepTabBar)
        [TGMainTabsController markMusicTabOffered];
    [self showPreviewScreen];
    [self reloadStep];
}

- (void)reloadStep
{
    TGWelcomeStep step = [self currentStep];
    [self applyColors];
    _hintLabel.textColor = [self pallete].secondaryTextColor;
    [self reloadProgressWithStepCount:_steps.count stepIndex:_stepIndex];

    for (UIView *view in _groupViews)
        [view removeFromSuperview];
    NSMutableArray *groupViews = [[NSMutableArray alloc] init];
    for (TGOnegramWelcomeGroup *group in [self groupsForStep:step])
    {
        TGOnegramWelcomeGroupView *view = [[TGOnegramWelcomeGroupView alloc] initWithGroup:group pallete:[self pallete] panelColor:[self panelColor]];
        [_panelView addSubview:view];
        [groupViews addObject:view];
    }
    _groupViews = groupViews;

    [_tabBarEditor removeFromSuperview];
    _tabBarEditor = nil;
    if (step == TGWelcomeStepTabBar)
    {
        _tabBarEditor = [[TGTabBarEditorView alloc] init];
        _tabBarEditor.outlined = false;
        _tabBarEditor.presentation = [TGPresentation current];
        [_panelView addSubview:_tabBarEditor];
    }

    _titleLabel.text = [self titleForStep:step];
    _hintLabel.text = [self hintForStep:step];
    _leadingButton.hidden = _stepIndex == 0;
    [_nextButton setTitle:TGLocalized(_stepIndex + 1 == _steps.count ? @"Common.Done" : @"Common.Next") forState:UIControlStateNormal];
    [self updateLayoutAnimated];
}

#pragma mark - Layout

- (CGFloat)layoutPanelContentsForWidth:(CGFloat)width
{
    bool compact = [self compactLayout];
    bool sideBySide = [self sideBySideLayout];
    UIEdgeInsets insets = [self screenInsets];
    CGFloat trailingInset = sideBySide ? insets.right : 0.0f;
    CGFloat contentWidth = MIN(width - trailingInset - 32.0f, TGInterfacePreviewContentMaximumWidth);
    CGFloat contentLeft = CGFloor((width - trailingInset - contentWidth) / 2.0f);
    CGFloat spacing = compact ? 10.0f : 14.0f;
    CGFloat y = sideBySide ? insets.top + 8.0f : spacing;

    _hintLabel.hidden = compact && _tabBarEditor == nil;
    if (!_hintLabel.hidden)
    {
        CGFloat hintHeight = CGCeil([_hintLabel sizeThatFits:CGSizeMake(contentWidth, CGFLOAT_MAX)].height);
        _hintLabel.frame = CGRectMake(contentLeft, y, contentWidth, hintHeight);
        y += hintHeight + spacing;
    }
    for (TGOnegramWelcomeGroupView *view in _groupViews)
    {
        CGFloat groupHeight = [view layoutForWidth:contentWidth];
        view.frame = CGRectMake(contentLeft, y, contentWidth, groupHeight);
        y += groupHeight + spacing;
    }
    if (_tabBarEditor != nil)
    {
        CGFloat editorHeight = [TGTabBarEditorView height];
        _tabBarEditor.frame = CGRectMake(0.0f, y, width - trailingInset, editorHeight);
        y += editorHeight + (compact ? 2.0f : 8.0f);
    }
    CGFloat bottomInset = MAX(insets.bottom, compact ? 10.0f : 16.0f);
    if (sideBySide)
        y = MAX(y, self.view.bounds.size.height - bottomInset - TGInterfacePreviewButtonHeight);
    _nextButton.frame = CGRectMake(contentLeft, y, contentWidth, TGInterfacePreviewButtonHeight);
    return y + TGInterfacePreviewButtonHeight + bottomInset;
}

#pragma mark - Preview

- (void)showPreviewScreen
{
    TGMainTabsController *tabsController = TGAppDelegateInstance.rootController.mainTabsController;
    if (tabsController == nil)
        return;

    UIViewController *rootContentController = [TGAppDelegateInstance.rootController mainRootController];
    UINavigationController *navigationController = rootContentController.navigationController;
    if (navigationController.viewControllers.count > 1 && [navigationController.viewControllers containsObject:rootContentController])
        [navigationController popToViewController:rootContentController animated:false];

    NSUInteger tabIndex = TGMainTabsChatsLogicalIndex;
    if (!_finished && [self currentStep] == TGWelcomeStepProfile)
        tabIndex = [tabsController modernTabsEnabled] && [TGMainTabsController musicTabIndex] != TGMainTabsProfileLogicalIndex ? TGMainTabsProfileLogicalIndex : TGMainTabsSettingsLogicalIndex;
    if ([tabsController logicalSelectedIndex] != tabIndex)
        [tabsController setSelectedIndex:tabIndex];
}

#pragma mark - Navigation

- (void)nextPressed
{
    if (_finished)
        return;
    NSUInteger index = [[self currentSteps] indexOfObject:@([self currentStep])];
    NSUInteger nextIndex = (index == NSNotFound ? _stepIndex : index) + 1;
    if (nextIndex >= [self currentSteps].count)
        [self finish];
    else
        [self showStepAtIndex:nextIndex];
}

- (void)backPressed
{
    if (!_finished && _stepIndex != 0)
        [self showStepAtIndex:_stepIndex - 1];
}

- (void)finish
{
    if (_finished)
        return;
    _finished = true;
    [self showPreviewScreen];
    [self dismissPreview];
}

@end
