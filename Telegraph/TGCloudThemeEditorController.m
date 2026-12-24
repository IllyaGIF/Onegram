#import "TGCloudThemeEditorController.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGWallpaperInfo.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGColorWallpaperInfo.h"

#import "TGAppDelegate.h"
#import "TGRootController.h"
#import "TGMainTabsController.h"
#import "TGModernConversationController.h"
#import "TGThemeSampleConversationCompanion.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"
#import "TGDayPresentationPallete.h"
#import "TGPresentationCustomColors.h"
#import "TGWallpaperManager.h"
#import "TGOnegramChatWallpapers.h"
#import "TGOnegramColorPreview.h"
#import "TGCloudTheme.h"
#import "TGCloudThemeCardsCollectionItem.h"

typedef enum {
    TGThemeEditorTargetParameter = 0,
    TGThemeEditorTargetWallpaperColor,
    TGThemeEditorTargetWallpaperSecondColor,
    TGThemeEditorTargetWallpaperPhoto,
    TGThemeEditorTargetWallpaperCurrent
} TGThemeEditorTargetKind;

typedef enum {
    TGThemeEditorScreenNone = 0,
    TGThemeEditorScreenChatList,
    TGThemeEditorScreenChat,
    TGThemeEditorScreenSettings
} TGThemeEditorScreen;

static const CGFloat TGThemeEditorSideInset = 16.0f;
static const CGFloat TGThemeEditorChipHeight = 32.0f;
static const CGFloat TGThemeEditorChipPadding = 13.0f;
static const CGFloat TGThemeEditorSwatchSide = 34.0f;
static const CGFloat TGThemeEditorSwatchGlyphSide = 14.0f;
static const CGFloat TGThemeEditorSliderHeight = 32.0f;
static const CGFloat TGThemeEditorInfoHeight = 30.0f;
static const CGFloat TGThemeEditorSpacing = 8.0f;
static const NSTimeInterval TGThemeEditorMinimumUpdateInterval = 0.1;
static const NSUInteger TGThemeEditorBaseStep = 0;

@interface TGThemeEditorTarget : NSObject

@property (nonatomic) TGThemeEditorTargetKind kind;
@property (nonatomic, strong) TGPresentationColorParameter *parameter;
@property (nonatomic, strong) NSString *title;
@property (nonatomic) TGThemeEditorScreen screen;
@property (nonatomic) TGInterfacePreviewFocus focus;

@end

@implementation TGThemeEditorTarget

+ (instancetype)targetWithIdentifier:(NSString *)identifier screen:(TGThemeEditorScreen)screen focus:(TGInterfacePreviewFocus)focus
{
    for (TGPresentationColorParameter *parameter in [TGPresentationCustomColors parameters])
    {
        if (![parameter.identifier isEqualToString:identifier])
            continue;
        TGThemeEditorTarget *target = [[TGThemeEditorTarget alloc] init];
        target.kind = TGThemeEditorTargetParameter;
        target.parameter = parameter;
        target.title = parameter.title;
        target.screen = screen;
        target.focus = focus;
        return target;
    }
    return nil;
}

+ (instancetype)targetWithKind:(TGThemeEditorTargetKind)kind title:(NSString *)title
{
    TGThemeEditorTarget *target = [[TGThemeEditorTarget alloc] init];
    target.kind = kind;
    target.title = title;
    target.screen = TGThemeEditorScreenChat;
    target.focus = TGInterfacePreviewFocusCenter;
    return target;
}

- (bool)picksColor
{
    return _kind != TGThemeEditorTargetWallpaperPhoto && _kind != TGThemeEditorTargetWallpaperCurrent;
}

@end

@interface TGThemeEditorStep : NSObject

@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSArray *targets;

@end

@implementation TGThemeEditorStep

+ (instancetype)stepWithTitle:(NSString *)title targets:(NSArray *)targets
{
    TGThemeEditorStep *step = [[TGThemeEditorStep alloc] init];
    step.title = title;
    step.targets = targets;
    return step;
}

@end

@interface TGCloudThemeEditorController ()
{
    TGCloudTheme *_draft;
    NSMutableDictionary *_draftsByBase;
    TGPresentationPallete *_basePallete;
    NSArray *_steps;
    NSUInteger _stepIndex;
    NSUInteger _targetIndex;
    bool _changed;
    bool _showsSliders;
    bool _colorUpdateScheduled;
    bool _previewEnded;
    NSTimeInterval _nextUpdateTime;
    CGFloat _hue;
    CGFloat _saturation;
    CGFloat _brightness;

    TGThemeEditorScreen _screen;
    NSArray *_previousStack;
    NSArray *_previousDetailStack;
    NSUInteger _previousTabIndex;
    TGModernConversationController *_chatController;
    TGWallpaperInfo *_previewWallpaperInfo;
    TGWallpaperInfo *_previousWallpaperInfo;
    UIImage *_previousWallpaperImage;

    UIScrollView *_baseScrollView;
    NSArray *_baseCardViews;
    UILabel *_hintLabel;
    UIScrollView *_chipsScrollView;
    NSArray *_chipButtons;
    UIScrollView *_swatchesScrollView;
    NSArray *_swatchButtons;
    NSArray *_sliders;
    UIButton *_modeButton;
    UIButton *_hexButton;
    UIButton *_resetButton;
    UIButton *_backButton;
}

@end

@implementation TGCloudThemeEditorController

#pragma mark - Presentation

+ (void)presentForNewTheme
{
    TGPresentationPallete *pallete = [TGPresentation currentSavedPallete];
    NSMutableDictionary *choices = [[NSMutableDictionary alloc] init];
    if ([TGCloudTheme activeThemeIdentifier] == nil)
    {
        [choices addEntriesFromDictionary:[TGPresentationCustomColors customColorsForPalleteClass:[pallete class]] ?: @{}];
        if ([pallete isMemberOfClass:[TGDayPresentationPallete class]] && TGColorHexCode(pallete.accentColor) != TGColorHexCode([[TGDayPresentationPallete alloc] init].accentColor))
            choices[@"Accent"] = @(TGColorHexCode(pallete.accentColor));
    }
    [self presentWithDraft:[TGCloudTheme draftWithBase:[TGCloudTheme baseForPallete:pallete] choices:choices]];
}

+ (void)presentWithDraft:(TGCloudTheme *)draft
{
    [TGAppDelegateInstance.rootController.view endEditing:true];
    [TGAppDelegateInstance presentInterfacePreview:^TGInterfacePreviewController *(UIWindow *previewWindow, dispatch_block_t completion)
    {
        return [[TGCloudThemeEditorController alloc] initWithDraft:draft previewWindow:previewWindow completion:completion];
    }];
}

- (instancetype)initWithDraft:(TGCloudTheme *)draft previewWindow:(UIWindow *)previewWindow completion:(dispatch_block_t)completion
{
    self = [super initWithPreviewWindow:previewWindow completion:completion];
    if (self != nil)
    {
        _draft = draft;
        _draftsByBase = [[NSMutableDictionary alloc] init];
        _basePallete = [[[draft basePalleteClass] alloc] init];
        _steps = [TGCloudThemeEditorController editorSteps];
    }
    return self;
}

+ (NSArray *)editorSteps
{
    TGThemeEditorTarget *(^list)(NSString *, TGInterfacePreviewFocus) = ^TGThemeEditorTarget *(NSString *identifier, TGInterfacePreviewFocus focus)
    {
        return [TGThemeEditorTarget targetWithIdentifier:identifier screen:TGThemeEditorScreenChatList focus:focus];
    };
    TGThemeEditorTarget *(^chat)(NSString *, TGInterfacePreviewFocus) = ^TGThemeEditorTarget *(NSString *identifier, TGInterfacePreviewFocus focus)
    {
        return [TGThemeEditorTarget targetWithIdentifier:identifier screen:TGThemeEditorScreenChat focus:focus];
    };
    TGThemeEditorTarget *(^settings)(NSString *) = ^TGThemeEditorTarget *(NSString *identifier)
    {
        return [TGThemeEditorTarget targetWithIdentifier:identifier screen:TGThemeEditorScreenSettings focus:TGInterfacePreviewFocusCenter];
    };

    NSMutableArray *wallpaperTargets = [[NSMutableArray alloc] init];
    [wallpaperTargets addObject:[TGThemeEditorTarget targetWithKind:TGThemeEditorTargetWallpaperColor title:TGLocalized(@"OnegramThemeEditor.WallpaperColor")]];
    [wallpaperTargets addObject:[TGThemeEditorTarget targetWithKind:TGThemeEditorTargetWallpaperSecondColor title:TGLocalized(@"OnegramThemeEditor.WallpaperGradient")]];
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary])
        [wallpaperTargets addObject:[TGThemeEditorTarget targetWithKind:TGThemeEditorTargetWallpaperPhoto title:TGLocalized(@"OnegramThemeEditor.WallpaperPhoto")]];
    [wallpaperTargets addObject:[TGThemeEditorTarget targetWithKind:TGThemeEditorTargetWallpaperCurrent title:TGLocalized(@"OnegramThemeEditor.WallpaperCurrent")]];

    return @[
        [TGThemeEditorStep stepWithTitle:TGLocalized(@"OnegramThemeEditor.StepBase") targets:@[]],
        [TGThemeEditorStep stepWithTitle:TGLocalized(@"OnegramThemeEditor.StepAccent") targets:@[
            list(@"Accent", TGInterfacePreviewFocusTop)
        ]],
        [TGThemeEditorStep stepWithTitle:TGLocalized(@"OnegramThemeEditor.StepMessages") targets:@[
            chat(@"OutgoingBubble", TGInterfacePreviewFocusBottom),
            chat(@"IncomingBubble", TGInterfacePreviewFocusBottom),
            chat(@"OutgoingText", TGInterfacePreviewFocusBottom),
            chat(@"IncomingText", TGInterfacePreviewFocusBottom),
            chat(@"OutgoingSecondary", TGInterfacePreviewFocusBottom),
            chat(@"IncomingSecondary", TGInterfacePreviewFocusBottom),
            chat(@"OutgoingLink", TGInterfacePreviewFocusBottom),
            chat(@"IncomingLink", TGInterfacePreviewFocusBottom)
        ]],
        [TGThemeEditorStep stepWithTitle:TGLocalized(@"OnegramThemeEditor.StepWallpaper") targets:wallpaperTargets],
        [TGThemeEditorStep stepWithTitle:TGLocalized(@"OnegramThemeEditor.StepChat") targets:@[
            chat(@"InputPanel", TGInterfacePreviewFocusBottom),
            chat(@"SendButton", TGInterfacePreviewFocusBottom),
            chat(@"SystemBackground", TGInterfacePreviewFocusCenter),
            chat(@"SystemText", TGInterfacePreviewFocusCenter)
        ]],
        [TGThemeEditorStep stepWithTitle:TGLocalized(@"OnegramThemeEditor.StepBackground") targets:@[
            list(@"ListBackground", TGInterfacePreviewFocusTop),
            settings(@"ScreenBackground"),
            list(@"Bars", TGInterfacePreviewFocusTop),
            list(@"BarTitle", TGInterfacePreviewFocusTop),
            list(@"TabIcons", TGInterfacePreviewFocusBottom),
            list(@"Separators", TGInterfacePreviewFocusTop)
        ]],
        [TGThemeEditorStep stepWithTitle:TGLocalized(@"OnegramThemeEditor.StepText") targets:@[
            settings(@"Text"),
            settings(@"SecondaryText"),
            list(@"DialogTitle", TGInterfacePreviewFocusTop),
            list(@"DialogText", TGInterfacePreviewFocusTop),
            list(@"DialogDate", TGInterfacePreviewFocusTop),
            list(@"DialogBadge", TGInterfacePreviewFocusTop),
            list(@"DialogBadgeText", TGInterfacePreviewFocusTop)
        ]]
    ];
}

#pragma mark - View

- (UIButton *)textButtonWithFont:(UIFont *)font action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.titleLabel.font = font;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_panelView addSubview:button];
    return button;
}

- (void)setColor:(UIColor *)color ofTextButton:(UIButton *)button
{
    [button setTitleColor:color forState:UIControlStateNormal];
    [button setTitleColor:[color colorWithAlphaComponent:0.4f] forState:UIControlStateHighlighted];
}

- (UIScrollView *)horizontalScrollView
{
    UIScrollView *scrollView = [[UIScrollView alloc] init];
    scrollView.backgroundColor = [UIColor clearColor];
    scrollView.showsHorizontalScrollIndicator = false;
    scrollView.showsVerticalScrollIndicator = false;
    scrollView.scrollsToTop = false;
    [_panelView addSubview:scrollView];
    return scrollView;
}

- (void)loadView
{
    [super loadView];
    [_leadingButton setTitle:TGLocalized(@"Common.Cancel") forState:UIControlStateNormal];
    [_leadingButton addTarget:self action:@selector(cancelPressed) forControlEvents:UIControlEventTouchUpInside];
    [_trailingButton setTitle:TGLocalized(@"OnegramThemeEditor.Save") forState:UIControlStateNormal];
    [_trailingButton addTarget:self action:@selector(savePressed) forControlEvents:UIControlEventTouchUpInside];
    [_nextButton addTarget:self action:@selector(nextPressed) forControlEvents:UIControlEventTouchUpInside];
    [self addSwipeWithDirection:UISwipeGestureRecognizerDirectionLeft action:@selector(swipedForward)];
    [self addSwipeWithDirection:UISwipeGestureRecognizerDirectionRight action:@selector(backPressed)];

    _baseScrollView = [self horizontalScrollView];
    NSMutableArray *baseCardViews = [[NSMutableArray alloc] init];
    for (NSNumber *base in @[@(TGCloudThemeBaseClassic), @(TGCloudThemeBaseDay), @(TGCloudThemeBaseNightTinted), @(TGCloudThemeBaseNight)])
    {
        TGCloudThemeCardView *cardView = [[TGCloudThemeCardView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGCloudThemeCardWidth, TGCloudThemeCardHeight)];
        cardView.tag = [base integerValue];
        [cardView addTarget:self action:@selector(basePressed:) forControlEvents:UIControlEventTouchUpInside];
        [_baseScrollView addSubview:cardView];
        [baseCardViews addObject:cardView];
    }
    _baseCardViews = baseCardViews;

    _hintLabel = TGInterfacePreviewLabel(TGSystemFontOfSize(14.0f));
    _hintLabel.numberOfLines = 0;
    _hintLabel.lineBreakMode = NSLineBreakByWordWrapping;
    _hintLabel.text = TGLocalized(@"OnegramThemeEditor.BaseHint");
    [_panelView addSubview:_hintLabel];

    _chipsScrollView = [self horizontalScrollView];
    _swatchesScrollView = [self horizontalScrollView];
    NSMutableArray *swatchButtons = [[NSMutableArray alloc] init];
    NSArray *presets = TGOnegramColorPresets();
    for (NSUInteger i = 0; i < presets.count; i++)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = (NSInteger)i;
        button.accessibilityLabel = TGOnegramColorHexString(UIColorRGB([presets[i] unsignedIntValue]));
        [button addTarget:self action:@selector(swatchPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_swatchesScrollView addSubview:button];
        [swatchButtons addObject:button];
    }
    _swatchButtons = swatchButtons;

    NSArray *sliderTitles = @[TGLocalized(@"OnegramColors.Hue"), TGLocalized(@"OnegramColors.Saturation"), TGLocalized(@"OnegramColors.Brightness")];
    NSMutableArray *sliders = [[NSMutableArray alloc] init];
    for (NSUInteger i = 0; i < sliderTitles.count; i++)
    {
        UISlider *slider = [[UISlider alloc] init];
        slider.tag = (NSInteger)i;
        slider.minimumValue = 0.0f;
        slider.maximumValue = 1.0f;
        slider.accessibilityLabel = sliderTitles[i];
        [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
        [_panelView addSubview:slider];
        [sliders addObject:slider];
    }
    _sliders = sliders;

    _modeButton = [self textButtonWithFont:TGSystemFontOfSize(15.0f) action:@selector(modePressed)];
    _hexButton = [self textButtonWithFont:TGSystemFontOfSize(15.0f) action:@selector(hexPressed)];
    _resetButton = [self textButtonWithFont:TGSystemFontOfSize(15.0f) action:@selector(resetPressed)];
    [_resetButton setTitle:TGLocalized(@"OnegramThemeEditor.Reset") forState:UIControlStateNormal];
    _backButton = [self textButtonWithFont:TGSystemFontOfSize(17.0f) action:@selector(backPressed)];
    [_backButton setTitle:TGLocalized(@"Common.Back") forState:UIControlStateNormal];

    [self rememberControllers];
    _previousWallpaperInfo = [[TGWallpaperManager instance] currentWallpaperInfo];
    _previousWallpaperImage = [[TGWallpaperManager instance] currentWallpaperImage];
    [self showDraft];
    [self reloadStep];
}

#pragma mark - State

- (TGPresentationPallete *)pallete
{
    return _basePallete;
}

- (TGInterfacePreviewFocus)previewFocus
{
    TGThemeEditorTarget *target = [self currentTarget];
    return target != nil ? target.focus : TGInterfacePreviewFocusScreen;
}

- (TGThemeEditorStep *)currentStep
{
    return _steps[_stepIndex];
}

- (TGThemeEditorTarget *)currentTarget
{
    NSArray *targets = [self currentStep].targets;
    return _targetIndex < targets.count ? targets[_targetIndex] : nil;
}

- (UIColor *)pickedColor
{
    return [UIColor colorWithHue:_hue saturation:_saturation brightness:_brightness alpha:1.0f];
}

- (UIColor *)colorForTarget:(TGThemeEditorTarget *)target
{
    if (target.kind == TGThemeEditorTargetParameter)
        return [_draft colorForParameter:target.parameter];
    return [_draft wallpaperColorAtIndex:target.kind == TGThemeEditorTargetWallpaperSecondColor ? 1 : 0];
}

- (bool)targetIsChanged:(TGThemeEditorTarget *)target
{
    if (target.kind == TGThemeEditorTargetParameter)
        return [_draft hasChoiceForParameter:target.parameter];
    return [_draft hasOwnWallpaper];
}

- (void)reloadStep
{
    TGPresentationPallete *pallete = [self pallete];
    bool baseStep = _stepIndex == TGThemeEditorBaseStep;
    [self applyColors];
    [self reloadProgressWithStepCount:_steps.count stepIndex:_stepIndex];
    _titleLabel.text = [self currentStep].title;
    _hintLabel.textColor = pallete.secondaryTextColor;
    [self setColor:pallete.accentColor ofTextButton:_modeButton];
    [self setColor:pallete.secondaryTextColor ofTextButton:_hexButton];
    [self setColor:pallete.accentColor ofTextButton:_resetButton];
    [self setColor:pallete.accentColor ofTextButton:_backButton];
    [_nextButton setTitle:TGLocalized(_stepIndex + 1 == _steps.count ? @"OnegramThemeEditor.Save" : @"Common.Next") forState:UIControlStateNormal];

    _baseScrollView.hidden = !baseStep;
    _chipsScrollView.hidden = baseStep;
    _modeButton.hidden = baseStep;
    _hexButton.hidden = baseStep;
    _backButton.hidden = baseStep;

    for (UIView *view in _chipButtons)
        [view removeFromSuperview];
    NSMutableArray *chipButtons = [[NSMutableArray alloc] init];
    NSArray *targets = [self currentStep].targets;
    for (NSUInteger i = 0; i < targets.count; i++)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = (NSInteger)i;
        button.titleLabel.font = TGSystemFontOfSize(14.0f);
        button.layer.cornerRadius = TGThemeEditorChipHeight / 2.0f;
        [button setTitle:((TGThemeEditorTarget *)targets[i]).title forState:UIControlStateNormal];
        [button addTarget:self action:@selector(chipPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_chipsScrollView addSubview:button];
        [chipButtons addObject:button];
    }
    _chipButtons = chipButtons;
    _chipsScrollView.contentOffset = CGPointZero;
    if (baseStep)
        [self updateBaseCards];
    [self reloadTarget];
}

- (void)updateBaseCards
{
    for (TGCloudThemeCardView *cardView in _baseCardViews)
    {
        TGCloudThemeBase base = (TGCloudThemeBase)cardView.tag;
        [cardView setTheme:[TGCloudTheme builtinThemeWithBase:base title:nil] title:[TGCloudThemeEditorController titleForBase:base] active:base == _draft.base pallete:[self pallete]];
    }
}

+ (NSString *)titleForBase:(TGCloudThemeBase)base
{
    switch (base)
    {
        case TGCloudThemeBaseDay:
            return TGLocalized(@"Appearance.ThemeDay");
        case TGCloudThemeBaseNight:
            return TGLocalized(@"Appearance.ThemeNight");
        case TGCloudThemeBaseNightTinted:
            return TGLocalized(@"Appearance.ThemeNightBlue");
        default:
            return TGLocalized(@"Appearance.ThemeDayClassic");
    }
}

- (void)reloadTarget
{
    TGPresentationPallete *pallete = [self pallete];
    for (UIButton *button in _chipButtons)
    {
        bool selected = (NSUInteger)button.tag == _targetIndex;
        button.backgroundColor = selected ? pallete.accentColor : [pallete.textColor colorWithAlphaComponent:0.08f];
        [button setTitleColor:selected ? pallete.accentContrastColor : pallete.textColor forState:UIControlStateNormal];
    }
    [self showScreen:[self currentTarget] != nil ? [self currentTarget].screen : TGThemeEditorScreenChatList];
    [self loadColorFromDraft];
    [self updateLayoutAnimated];
}

- (void)loadColorFromDraft
{
    TGThemeEditorTarget *target = [self currentTarget];
    if (target != nil)
        TGOnegramColorGetHSB([self colorForTarget:target], &_hue, &_saturation, &_brightness);
    [self updateColorControls];
}

- (void)updateColorControls
{
    TGThemeEditorTarget *target = [self currentTarget];
    _swatchesScrollView.hidden = target == nil || _showsSliders;
    CGFloat values[] = {_hue, _saturation, _brightness};
    for (UISlider *slider in _sliders)
    {
        slider.hidden = target == nil || !_showsSliders;
        if (!slider.tracking)
            slider.value = (float)values[slider.tag];
        [self updateTrackOfSlider:slider];
    }
    [_modeButton setTitle:TGLocalized(_showsSliders ? @"OnegramThemeEditor.ReadyColors" : @"OnegramThemeEditor.CustomColor") forState:UIControlStateNormal];
    [_hexButton setTitle:target != nil ? TGOnegramColorHexString([self pickedColor]) : @"" forState:UIControlStateNormal];
    _resetButton.hidden = target == nil || ![self targetIsChanged:target];
    if (target != nil && !_showsSliders)
        [self updateSwatches];
}

- (void)updateSwatches
{
    NSArray *presets = TGOnegramColorPresets();
    UIColor *borderColor = [[self pallete].textColor colorWithAlphaComponent:0.12f];
    uint32_t selectedColor = TGColorHexCode([self pickedColor]) & 0xffffff;
    for (UIButton *button in _swatchButtons)
    {
        uint32_t rgb = [presets[(NSUInteger)button.tag] unsignedIntValue] & 0xffffff;
        UIColor *color = UIColorRGB(rgb);
        [button setBackgroundImage:TGOnegramColorSwatchImage(color, TGThemeEditorSwatchSide, borderColor) forState:UIControlStateNormal];
        [button setImage:rgb == selectedColor ? TGInterfacePreviewGlyph(true, TGThemeEditorSwatchGlyphSide, TGInterfacePreviewContrastColor(color)) : nil forState:UIControlStateNormal];
    }
}

- (void)updateTrackOfSlider:(UISlider *)slider
{
    CGFloat width = [slider trackRectForBounds:slider.bounds].size.width;
    if (width <= 1.0f)
        return;
    UIImage *track = TGOnegramColorSliderTrackImage((TGOnegramColorSliderKind)slider.tag, _hue, _saturation, _brightness, width);
    [slider setMinimumTrackImage:track forState:UIControlStateNormal];
    [slider setMaximumTrackImage:track forState:UIControlStateNormal];
}

- (void)applyPickedColor
{
    TGThemeEditorTarget *target = [self currentTarget];
    if (target == nil || ![target picksColor])
        return;
    _changed = true;
    [self updateColorControls];
    if (_colorUpdateScheduled)
        return;
    _colorUpdateScheduled = true;
    __weak TGCloudThemeEditorController *weakSelf = self;
    TGDispatchAfter(MAX(0.0, _nextUpdateTime - CFAbsoluteTimeGetCurrent()), dispatch_get_main_queue(), ^
    {
        [weakSelf commitPickedColor];
    });
}

- (void)commitPickedColor
{
    if (!_colorUpdateScheduled || _finished)
        return;
    _colorUpdateScheduled = false;
    NSTimeInterval startTime = CFAbsoluteTimeGetCurrent();
    TGThemeEditorTarget *target = [self currentTarget];
    UIColor *color = [self pickedColor];
    if (target.kind == TGThemeEditorTargetParameter)
        [_draft setColor:color forParameter:target.parameter];
    else
        [_draft setWallpaperColor:color atIndex:target.kind == TGThemeEditorTargetWallpaperSecondColor ? 1 : 0];
    _resetButton.hidden = false;
    [self showDraft];
    NSTimeInterval endTime = CFAbsoluteTimeGetCurrent();
    _nextUpdateTime = endTime + MAX(TGThemeEditorMinimumUpdateInterval, endTime - startTime);
}

#pragma mark - Interface

- (void)showDraft
{
    TGWallpaperInfo *wallpaperInfo = [_draft wallpaperInfo];
    if (wallpaperInfo != nil && ![wallpaperInfo isEqual:_previewWallpaperInfo])
    {
        _previewWallpaperInfo = wallpaperInfo;
        [[TGWallpaperManager instance] setCurrentWallpaperWithInfo:wallpaperInfo temporary:true];
    }
    [TGPresentation previewPallete:[_draft previewPallete]];
}

- (UINavigationController *)interfaceNavigationController
{
    return [TGAppDelegateInstance.rootController mainRootController].navigationController;
}

- (bool)showsChatBesideList
{
    return TGIsPad() && [TGAppDelegateInstance.rootController currentSizeClass] != UIUserInterfaceSizeClassCompact;
}

- (void)rememberControllers
{
    TGRootController *rootController = TGAppDelegateInstance.rootController;
    _previousStack = [self interfaceNavigationController].viewControllers;
    _previousTabIndex = [rootController.mainTabsController logicalSelectedIndex];
    NSMutableArray *detailStack = [[NSMutableArray alloc] initWithArray:[rootController viewControllers]];
    [detailStack removeObjectsInArray:_previousStack];
    _previousDetailStack = detailStack;
}

- (void)showScreen:(TGThemeEditorScreen)screen
{
    if (_screen == screen)
        return;
    _screen = screen;

    TGRootController *rootController = TGAppDelegateInstance.rootController;
    UIViewController *mainController = [rootController mainRootController];
    if (screen == TGThemeEditorScreenChat && [self showsChatBesideList])
    {
        if (_chatController == nil)
        {
            _chatController = [TGThemeSampleConversationCompanion conversationController];
            [rootController pushContentController:_chatController];
        }
        return;
    }

    NSArray *stack = @[mainController];
    if (screen == TGThemeEditorScreenChat)
        stack = @[mainController, [TGThemeSampleConversationCompanion conversationController]];
    else if (screen == TGThemeEditorScreenSettings && [TGPresentation materialStyle])
    {
        stack = _previousStack;
        for (UIViewController *controller in stack)
        {
            if ([controller respondsToSelector:@selector(setPresentation:)])
                [controller performSelector:@selector(setPresentation:) withObject:TGPresentation.current];
        }
    }
    [[self interfaceNavigationController] setViewControllers:stack animated:false];

    if (screen != TGThemeEditorScreenChat)
        [self selectTabIndex:screen == TGThemeEditorScreenSettings ? TGMainTabsSettingsLogicalIndex : TGMainTabsChatsLogicalIndex];
}

- (void)selectTabIndex:(NSUInteger)tabIndex
{
    TGMainTabsController *tabsController = TGAppDelegateInstance.rootController.mainTabsController;
    if ([tabsController logicalSelectedIndex] != tabIndex)
        [tabsController setSelectedIndex:(int)tabIndex];
}

- (void)restoreControllers
{
    [self selectTabIndex:_previousTabIndex];
    [[self interfaceNavigationController] setViewControllers:_previousStack animated:false];
    if (_chatController != nil)
    {
        if (_previousDetailStack.count == 0)
            [TGAppDelegateInstance.rootController clearContentControllers];
        else
            [_chatController.navigationController setViewControllers:_previousDetailStack animated:false];
        _chatController = nil;
    }
}

- (void)restorePreviewWindow
{
    [super restorePreviewWindow];
    [self endPreview];
}

- (void)endPreview
{
    if (_previewEnded)
        return;
    _previewEnded = true;
    if (_previousWallpaperInfo == [[TGWallpaperManager instance] savedWallpaperInfo])
        [[TGWallpaperManager instance] restoreCurrentWallpaper];
    else
        [[TGWallpaperManager instance] setCurrentWallpaperWithInfo:_previousWallpaperInfo temporary:true];
    [TGPresentation finishPreviewingPallete];
}

- (void)finishWithDraft:(TGCloudTheme *)draft
{
    if (_finished)
        return;
    _finished = true;
    [self restoreControllers];
    [self endPreview];
    if (draft != nil)
    {
        [TGAppDelegateInstance rebuildInterfaceAnimated:false applyingChange:^
        {
            [draft install];
        }];
    }
    [self dismissPreview];
}

#pragma mark - Actions

- (void)showStep:(NSUInteger)stepIndex
{
    [self commitPickedColor];
    _stepIndex = stepIndex;
    _targetIndex = 0;
    [self reloadStep];
}

- (void)backPressed
{
    if (_stepIndex != 0)
        [self showStep:_stepIndex - 1];
}

- (void)swipedForward
{
    if (_stepIndex + 1 < _steps.count)
        [self showStep:_stepIndex + 1];
}

- (void)nextPressed
{
    if (_stepIndex + 1 < _steps.count)
        [self showStep:_stepIndex + 1];
    else
        [self savePressed];
}

- (void)basePressed:(TGCloudThemeCardView *)cardView
{
    TGCloudThemeBase base = (TGCloudThemeBase)cardView.tag;
    if (base == _draft.base)
        return;
    _changed = true;
    _draftsByBase[@(_draft.base)] = _draft;
    _draft = _draftsByBase[@(base)] ?: [_draft draftWithBase:base];
    _basePallete = [[[_draft basePalleteClass] alloc] init];
    [self showDraft];
    [self reloadStep];
}

- (void)chipPressed:(UIButton *)button
{
    [self commitPickedColor];
    TGThemeEditorTarget *target = [self currentStep].targets[(NSUInteger)button.tag];
    if (target.kind == TGThemeEditorTargetWallpaperPhoto)
    {
        [self presentPhotoPicker];
        return;
    }
    if (target.kind == TGThemeEditorTargetWallpaperCurrent)
    {
        [self useCurrentWallpaper];
        return;
    }
    if ((NSUInteger)button.tag == _targetIndex)
        return;
    _targetIndex = (NSUInteger)button.tag;
    [self reloadTarget];
    [_chipsScrollView scrollRectToVisible:CGRectInset(button.frame, -TGThemeEditorSideInset * 2.0f, 0.0f) animated:true];
}

- (void)modePressed
{
    _showsSliders = !_showsSliders;
    [self updateColorControls];
    [self updateLayoutAnimated];
}

- (void)swatchPressed:(UIButton *)button
{
    TGOnegramColorGetHSB(UIColorRGB([TGOnegramColorPresets()[(NSUInteger)button.tag] unsignedIntValue]), &_hue, &_saturation, &_brightness);
    [self applyPickedColor];
}

- (void)sliderChanged:(UISlider *)slider
{
    if (slider.tag == TGOnegramColorSliderHue)
        _hue = slider.value;
    else if (slider.tag == TGOnegramColorSliderSaturation)
        _saturation = slider.value;
    else
        _brightness = slider.value;
    [self applyPickedColor];
}

- (void)hexPressed
{
    __weak TGCloudThemeEditorController *weakSelf = self;
    [TGCustomAlertView presentTextInputAlertWithTitle:TGLocalized(@"OnegramThemeEditor.HexTitle") message:nil placeholder:@"#RRGGBB" text:TGOnegramColorHexString([self pickedColor]) keyboardType:UIKeyboardTypeASCIICapable cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(NSString *text)
    {
        [weakSelf applyHexString:text];
    }];
}

- (void)applyHexString:(NSString *)text
{
    NSString *hex = [[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] stringByReplacingOccurrencesOfString:@"#" withString:@""];
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    if (hex.length != 6 || [hex rangeOfCharacterFromSet:invalid].location != NSNotFound)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramThemeEditor.HexInvalid") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }
    uint32_t rgb = (uint32_t)strtoul([hex UTF8String], NULL, 16);
    TGOnegramColorGetHSB(UIColorRGB(rgb), &_hue, &_saturation, &_brightness);
    [self applyPickedColor];
}

- (void)resetPressed
{
    _colorUpdateScheduled = false;
    TGThemeEditorTarget *target = [self currentTarget];
    if (target == nil)
        return;
    _changed = true;
    if (target.kind == TGThemeEditorTargetParameter)
        [_draft setColor:nil forParameter:target.parameter];
    else
        [_draft resetWallpaper];
    [self loadColorFromDraft];
    [self showDraft];
}

- (void)wallpaperChanged
{
    _changed = true;
    [self loadColorFromDraft];
    [self showDraft];
}

- (void)useCurrentWallpaper
{
    TGWallpaperInfo *info = _previousWallpaperInfo;
    if ([info isKindOfClass:[TGColorWallpaperInfo class]])
    {
        uint32_t rgb = ((TGColorWallpaperInfo *)info).color & 0xffffff;
        [_draft resetWallpaper];
        [_draft setWallpaperColor:UIColorRGB(rgb) atIndex:0];
    }
    else
    {
        if (_previousWallpaperImage == nil)
            return;
        [_draft setWallpaperImage:_previousWallpaperImage];
    }
    [self wallpaperChanged];
}

- (void)presentPhotoPicker
{
    __weak TGCloudThemeEditorController *weakSelf = self;
    [TGOnegramChatWallpapers presentPhotoLibraryFromController:self completion:^(UINavigationController *libraryController, UIImage *image)
    {
        [libraryController.presentingViewController dismissViewControllerAnimated:true completion:nil];
        __strong TGCloudThemeEditorController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf->_draft setWallpaperImage:[TGOnegramChatWallpapers scaledImage:image]];
        [strongSelf wallpaperChanged];
    }];
}

- (void)cancelPressed
{
    if (!_changed)
    {
        [self finishWithDraft:nil];
        return;
    }
    __weak TGCloudThemeEditorController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramThemeEditor.DiscardTitle") message:TGLocalized(@"OnegramThemeEditor.DiscardText") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramThemeEditor.Discard") destructive:true completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [weakSelf finishWithDraft:nil];
    } disableKeyboardWorkaround:false];
}

- (void)savePressed
{
    [self commitPickedColor];
    if (_draft.title.length != 0)
    {
        [self finishWithDraft:_draft];
        return;
    }
    __weak TGCloudThemeEditorController *weakSelf = self;
    [TGCustomAlertView presentTextInputAlertWithTitle:TGLocalized(@"OnegramThemeEditor.NameTitle") message:nil placeholder:TGLocalized(@"OnegramThemeEditor.DefaultName") text:@"" keyboardType:UIKeyboardTypeDefault cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramThemeEditor.Save") completionBlock:^(NSString *text)
    {
        NSString *title = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        [weakSelf saveWithTitle:title.length != 0 ? title : TGLocalized(@"OnegramThemeEditor.DefaultName")];
    }];
}

- (void)saveWithTitle:(NSString *)title
{
    [_draft renameTo:title];
    [self finishWithDraft:_draft];
}

#pragma mark - Layout

- (CGFloat)widthOfTextButton:(UIButton *)button
{
    return CGCeil([[button titleForState:UIControlStateNormal] sizeWithFont:button.titleLabel.font].width) + 4.0f;
}

- (void)layoutButtons:(NSArray *)buttons inScrollView:(UIScrollView *)scrollView sizes:(CGSize (^)(UIButton *button))sizes inset:(CGFloat)inset
{
    CGFloat x = inset;
    CGFloat height = scrollView.bounds.size.height;
    for (UIButton *button in buttons)
    {
        CGSize size = sizes(button);
        button.frame = CGRectMake(x, CGFloor((height - size.height) / 2.0f), size.width, size.height);
        x += size.width + TGThemeEditorSpacing;
    }
    scrollView.contentSize = CGSizeMake(x - TGThemeEditorSpacing + inset, height);
}

- (CGFloat)layoutPanelContentsForWidth:(CGFloat)width
{
    bool compact = [self compactLayout];
    bool sideBySide = [self sideBySideLayout];
    UIEdgeInsets insets = [self screenInsets];
    CGFloat availableWidth = width - (sideBySide ? insets.right : 0.0f);
    CGFloat contentWidth = MIN(availableWidth - TGThemeEditorSideInset * 2.0f, TGInterfacePreviewContentMaximumWidth);
    CGFloat contentLeft = CGFloor((availableWidth - contentWidth) / 2.0f);
    CGFloat spacing = compact ? 8.0f : 12.0f;
    CGFloat y = sideBySide ? insets.top + 8.0f : (compact ? 10.0f : 14.0f);

    if (_stepIndex == TGThemeEditorBaseStep)
    {
        _baseScrollView.frame = CGRectMake(0.0f, y, availableWidth, TGCloudThemeCardHeight);
        CGFloat cardsWidth = (TGCloudThemeCardWidth + TGThemeEditorSpacing) * (CGFloat)_baseCardViews.count - TGThemeEditorSpacing;
        [self layoutButtons:_baseCardViews inScrollView:_baseScrollView sizes:^CGSize(__unused UIButton *button)
        {
            return CGSizeMake(TGCloudThemeCardWidth, TGCloudThemeCardHeight);
        } inset:MAX(TGThemeEditorSideInset, CGFloor((availableWidth - cardsWidth) / 2.0f))];
        y += TGCloudThemeCardHeight + spacing;

        _hintLabel.hidden = compact;
        if (!compact)
        {
            CGFloat hintHeight = CGCeil([_hintLabel sizeThatFits:CGSizeMake(contentWidth, CGFLOAT_MAX)].height);
            _hintLabel.frame = CGRectMake(contentLeft, y, contentWidth, hintHeight);
            y += hintHeight + spacing;
        }
    }
    else
    {
        _hintLabel.hidden = true;
        _chipsScrollView.frame = CGRectMake(0.0f, y, availableWidth, TGThemeEditorChipHeight);
        [self layoutButtons:_chipButtons inScrollView:_chipsScrollView sizes:^CGSize(UIButton *button)
        {
            return CGSizeMake(CGCeil([[button titleForState:UIControlStateNormal] sizeWithFont:button.titleLabel.font].width) + TGThemeEditorChipPadding * 2.0f, TGThemeEditorChipHeight);
        } inset:contentLeft];
        y += TGThemeEditorChipHeight + spacing;

        if (_showsSliders)
        {
            for (UISlider *slider in _sliders)
            {
                CGRect frame = CGRectMake(contentLeft, y, contentWidth, TGThemeEditorSliderHeight);
                if (!CGRectEqualToRect(slider.frame, frame))
                {
                    slider.frame = frame;
                    [self updateTrackOfSlider:slider];
                }
                y += TGThemeEditorSliderHeight;
            }
        }
        else
        {
            _swatchesScrollView.frame = CGRectMake(0.0f, y, availableWidth, TGThemeEditorSwatchSide);
            [self layoutButtons:_swatchButtons inScrollView:_swatchesScrollView sizes:^CGSize(__unused UIButton *button)
            {
                return CGSizeMake(TGThemeEditorSwatchSide, TGThemeEditorSwatchSide);
            } inset:contentLeft];
            y += TGThemeEditorSwatchSide;
        }
        y += 4.0f;

        CGFloat modeWidth = [self widthOfTextButton:_modeButton];
        CGFloat resetWidth = [self widthOfTextButton:_resetButton];
        _modeButton.frame = CGRectMake(contentLeft, y, modeWidth, TGThemeEditorInfoHeight);
        _resetButton.frame = CGRectMake(contentLeft + contentWidth - resetWidth, y, resetWidth, TGThemeEditorInfoHeight);
        _hexButton.frame = CGRectMake(contentLeft + modeWidth, y, contentWidth - modeWidth - resetWidth, TGThemeEditorInfoHeight);
        y += TGThemeEditorInfoHeight + (compact ? 4.0f : 8.0f);
    }

    CGFloat bottomInset = MAX(insets.bottom, compact ? 10.0f : 16.0f);
    if (sideBySide)
        y = MAX(y, self.view.bounds.size.height - bottomInset - TGInterfacePreviewButtonHeight);
    CGFloat backWidth = _stepIndex == TGThemeEditorBaseStep ? 0.0f : CGFloor(contentWidth * 0.35f);
    _backButton.frame = CGRectMake(contentLeft, y, backWidth, TGInterfacePreviewButtonHeight);
    _nextButton.frame = CGRectMake(contentLeft + backWidth, y, contentWidth - backWidth, TGInterfacePreviewButtonHeight);
    return y + TGInterfacePreviewButtonHeight + bottomInset;
}

@end
