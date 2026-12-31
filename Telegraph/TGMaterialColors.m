#import "TGMaterialColors.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGColorWallpaperInfo.h"

#import "TGMaterialBundle.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"
#import "TGPresentationCustomColors.h"
#import "TGWallpaperManager.h"

static NSString *const TGMaterialColorsSeedDefaultsKey = @"Onegram.Appearance.TonalSeed";
static const NSUInteger TGMaterialColorsSeedCount = 4;
static const NSUInteger TGMaterialColorsPalleteLimit = 32;
static const CGFloat TGMaterialColorsHighlightShare = 0.12f;

enum {
    TGMaterialColorsMaximumSelectors = 40
};

typedef struct {
    __unsafe_unretained NSString *dayRole;
    __unsafe_unretained NSString *nightRole;
    CGFloat alpha;
    const char *selectors[TGMaterialColorsMaximumSelectors];
} TGMaterialColorsAssignment;

static const TGMaterialColorsAssignment TGMaterialColorsAssignments[] = {
    {@"surface", @"surface", 1.0f, {"backgroundColor"}},
    {@"surfaceContainer", @"surface", 1.0f, {"collectionMenuBackgroundColor"}},
    {@"surface", @"surfaceContainer", 1.0f, {"collectionMenuCellBackgroundColor", "chatIncomingButtonIconColor"}},
    {@"surface", @"surfaceHigh", 1.0f, {"menuBackgroundColor", "chatIncomingBubbleColor", "chatIncomingBubbleBorderColor", "chatInputBotKeyboardButtonColor"}},
    {@"surfaceContainer", @"surfaceContainer", 1.0f, {"barBackgroundColor", "navigationPanelBackgroundColor", "sectionHeaderBackgroundColor", "menuSectionHeaderBackgroundColor", "dialogPinnedBackgroundColor", "tabBadgeBorderColor", "navigationBadgeBorderColor", "chatInputBackgroundColor", "chatInputKeyboardBackgroundColor", "chatInputBotKeyboardBackgroundColor"}},
    {@"surfaceHigh", @"surfaceHigh", 1.0f, {"raisedSurfaceColor", "selectionColor", "searchBarBackgroundColor", "searchBarMergedBackgroundColor", "searchBarClearIconColor", "collectionMenuCellSelectionColor", "menuSelectionColor", "chatIncomingHighlightedBubbleColor", "chatIncomingHighlightedBubbleBorderColor", "chatInputKeyboardHeaderColor", "chatInputKeyboardSearchBarColor", "chatInputBotKeyboardButtonHighlightedColor", "chatBotResultPlaceholderColor"}},
    {@"onSurface", @"onSurface", 1.0f, {"textColor", "navigationTitleColor", "searchBarTextColor", "dialogTitleColor", "dialogNameColor", "collectionMenuTextColor", "menuTextColor", "chatIncomingTextColor", "chatInputTextColor", "chatInputKeyboardSearchBarTextColor", "chatInputBotKeyboardButtonTextColor"}},
    {@"onSurfaceVariant", @"onSurfaceVariant", 1.0f, {"secondaryTextColor", "sectionHeaderTextColor", "navigationSubtitleColor", "tabTextColor", "tabIconColor", "searchBarPlaceholderColor", "dialogTextColor", "dialogDateColor", "dialogPinnedIconColor", "chatIncomingSubtextColor", "chatIncomingDateColor", "chatInputPlaceholderColor", "chatInputButtonColor", "chatInputFieldButtonColor", "collectionMenuPlaceholderColor", "collectionMenuVariantColor", "collectionMenuCommentColor", "collectionMenuAccessoryColor", "menuSecondaryTextColor"}},
    {@"outline", @"outline", 1.0f, {"dialogBadgeMutedColor", "navigationDisabledButtonColor", "checkButtonBorderColor"}},
    {@"surface", @"surface", 1.0f, {"dialogBadgeMutedTextColor"}},
    {@"outlineVariant", @"outlineVariant", 1.0f, {"separatorColor", "padSeparatorColor", "barSeparatorColor", "collectionMenuSeparatorColor", "menuSeparatorColor", "chatInputBorderColor", "chatInputKeyboardBorderColor", "chatInputWaveformBackgroundColor", "volumeIndicatorBackgroundColor", "paymentsPayButtonDisabledColor"}},
    {@"primary", @"primary", 1.0f, {"accentColor", "maybeAccentColor", "linkColor", "navigationActiveSubtitleColor", "navigationButtonColor", "navigationBadgeColor", "navigationSpinnerColor", "tabActiveIconColor", "tabBadgeColor", "dialogChecksColor", "dialogBadgeColor", "chatChecksColor", "chatInputSendButtonColor", "chatInputWaveformForegroundColor", "chatStickersBadgeColor", "callsOutgoingIconColor", "paymentsPayButtonColor", "locationAccentColor", "musicControlsColor", "volumeIndicatorForegroundColor", "collectionMenuAccentColor", "collectionMenuLinkColor", "collectionMenuBadgeColor", "collectionMenuSwitchColor", "collectionMenuCheckColor", "collectionMenuSpinnerColor", "menuLinkColor", "menuAccentColor", "menuSpinnerColor", "checkButtonBackgroundColor", "checkButtonBlueColor"}},
    {@"primary", @"primary", 1.0f, {"chatIncomingAccentColor", "chatIncomingLinkColor", "chatIncomingButtonColor", "chatIncomingLineColor", "chatIncomingAudioForegroundColor", "chatIncomingAudioDotColor", "chatOutgoingAccentColor", "chatOutgoingLinkColor", "chatOutgoingButtonColor", "chatOutgoingLineColor", "chatOutgoingAudioForegroundColor", "chatOutgoingAudioDotColor"}},
    {@"onPrimary", @"onPrimary", 1.0f, {"accentContrastColor", "navigationBadgeTextColor", "tabBadgeTextColor", "dialogBadgeTextColor", "chatInputSendButtonIconColor", "collectionMenuBadgeTextColor", "checkButtonCheckColor"}},
    {@"primaryContainer", @"primaryContainer", 1.0f, {"accentContainerColor", "chatOutgoingBubbleColor", "chatOutgoingBubbleBorderColor", "chatOutgoingButtonIconColor"}},
    {@"onPrimaryContainer", @"onPrimaryContainer", 1.0f, {"accentContainerTextColor", "chatOutgoingTextColor"}},
    {@"onPrimaryContainer", @"onPrimaryContainer", 0.72f, {"chatOutgoingSubtextColor", "chatOutgoingDateColor"}},
    {@"onPrimaryContainer", @"onPrimaryContainer", 0.3f, {"chatOutgoingAudioBackgroundColor"}},
    {@"onSurfaceVariant", @"onSurfaceVariant", 0.3f, {"chatIncomingAudioBackgroundColor"}},
    {@"secondaryContainer", @"secondaryContainer", 1.0f, {"secondaryContainerColor", "chatUnreadBackgroundColor"}},
    {@"onSecondaryContainer", @"onSecondaryContainer", 1.0f, {"secondaryContainerTextColor", "chatUnreadTextColor"}}
};

static NSNumber *TGMaterialColorsStoredValue(UIColor *color, CGFloat alpha)
{
    return @(((uint32_t)lround(alpha * 255.0) << 24) | (TGColorHexCode(color) & 0xffffff));
}

static UIColor *TGMaterialColorsMixed(UIColor *base, UIColor *overlay, CGFloat share)
{
    uint32_t baseCode = TGColorHexCode(base);
    uint32_t overlayCode = TGColorHexCode(overlay);
    uint32_t result = 0;
    for (int shift = 0; shift <= 16; shift += 8)
    {
        CGFloat from = (baseCode >> shift) & 0xff;
        CGFloat to = (overlayCode >> shift) & 0xff;
        result |= ((uint32_t)lround(from + (to - from) * share) & 0xff) << shift;
    }
    return UIColorRGB(result);
}

@implementation TGMaterialColors

+ (bool)enabled
{
    return [TGPresentationCustomColors tonalColorsActive];
}

+ (UIColor *)seedColor
{
    NSNumber *value = [[NSUserDefaults standardUserDefaults] objectForKey:TGMaterialColorsSeedDefaultsKey];
    return [value isKindOfClass:[NSNumber class]] ? UIColorRGB([value unsignedIntValue]) : nil;
}

+ (void)loadSeedsForImage:(UIImage *)image completion:(void (^)(NSArray *))completion
{
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        NSArray *seeds = image == nil ? nil : [[TGMaterialBundle runtime] seedsForImage:image count:TGMaterialColorsSeedCount];
        dispatch_async(dispatch_get_main_queue(), ^
        {
            completion(seeds);
        });
    });
}

+ (NSArray *)swatchColorsForSeed:(UIColor *)seed dark:(bool)dark
{
    NSDictionary *roles = [[TGMaterialBundle loadedRuntime] playerPaletteWithSeed:seed dark:dark];
    NSMutableArray *colors = [[NSMutableArray alloc] init];
    for (NSString *role in @[OGMaterialPalettePrimary, OGMaterialPaletteTertiaryContainer, OGMaterialPaletteSecondaryContainer])
    {
        UIColor *color = roles[role];
        if (color != nil)
            [colors addObject:color];
    }
    return colors;
}

+ (NSDictionary *)storedColorsForSeed:(UIColor *)seed dark:(bool)dark
{
    NSDictionary *roles = [[TGMaterialBundle loadedRuntime] playerPaletteWithSeed:seed dark:dark];
    UIColor *primary = roles[OGMaterialPalettePrimary];
    UIColor *primaryContainer = roles[OGMaterialPalettePrimaryContainer];
    if (primary == nil || primaryContainer == nil)
        return nil;

    NSMutableDictionary *colors = [[NSMutableDictionary alloc] init];
    for (NSUInteger index = 0; index < sizeof(TGMaterialColorsAssignments) / sizeof(TGMaterialColorsAssignments[0]); index++)
    {
        const TGMaterialColorsAssignment *assignment = &TGMaterialColorsAssignments[index];
        UIColor *color = roles[dark ? assignment->nightRole : assignment->dayRole];
        if (color == nil)
            continue;
        NSNumber *value = TGMaterialColorsStoredValue(color, assignment->alpha);
        for (NSUInteger selector = 0; selector < TGMaterialColorsMaximumSelectors && assignment->selectors[selector] != NULL; selector++)
            colors[[NSString stringWithUTF8String:assignment->selectors[selector]]] = value;
    }
    NSNumber *highlighted = TGMaterialColorsStoredValue(TGMaterialColorsMixed(primaryContainer, primary, TGMaterialColorsHighlightShare), 1.0f);
    colors[@"chatOutgoingHighlightedBubbleColor"] = highlighted;
    colors[@"chatOutgoingHighlightedBubbleBorderColor"] = highlighted;
    return colors;
}

+ (void)enableWithSeedColor:(UIColor *)seedColor
{
    NSDictionary *dayColors = [self storedColorsForSeed:seedColor dark:false];
    NSDictionary *nightColors = [self storedColorsForSeed:seedColor dark:true];
    if (dayColors == nil || nightColors == nil)
        return;
    [[NSUserDefaults standardUserDefaults] setObject:@(TGColorHexCode(seedColor)) forKey:TGMaterialColorsSeedDefaultsKey];
    [TGPresentationCustomColors setTonalColorsForDayAppearance:dayColors nightAppearance:nightColors];
    [TGPresentation reloadCustomColors];
    [self updateSolidWallpaper];
}

+ (void)disable
{
    if (![self enabled])
        return;
    [TGPresentationCustomColors setTonalColorsForDayAppearance:nil nightAppearance:nil];
    [TGPresentation reloadCustomColors];
    [self updateSolidWallpaper];
}

+ (void)updateSolidWallpaper
{
    if (![[[TGWallpaperManager instance] currentWallpaperInfo] isKindOfClass:[TGColorWallpaperInfo class]])
        return;
    TGPresentationPallete *pallete = [TGPresentation current].pallete;
    uint32_t color = TGColorHexCode([self enabled] ? pallete.collectionMenuBackgroundColor : pallete.backgroundColor);
    [[TGWallpaperManager instance] setCurrentWallpaperWithInfo:[[TGColorWallpaperInfo alloc] initWithColor:color]];
}

+ (NSDictionary *)personalColorsForSeed:(UIColor *)seed dark:(bool)dark
{
    NSMutableDictionary *colors = [[self storedColorsForSeed:seed dark:dark] mutableCopy];
    NSDictionary *roles = [[TGMaterialBundle loadedRuntime] playerPaletteWithSeed:seed dark:dark];
    UIColor *primary = roles[OGMaterialPalettePrimary];
    UIColor *onPrimary = roles[OGMaterialPaletteOnPrimary];
    UIColor *surfaceHigh = roles[OGMaterialPaletteSurfaceHigh];
    if (colors == nil || onPrimary == nil || surfaceHigh == nil)
        return nil;

    for (NSString *selector in @[@"chatIncomingBubbleColor", @"chatIncomingBubbleBorderColor"])
        colors[selector] = TGMaterialColorsStoredValue(surfaceHigh, 1.0f);
    for (NSString *selector in @[@"chatOutgoingBubbleColor", @"chatOutgoingBubbleBorderColor", @"chatOutgoingButtonIconColor"])
        colors[selector] = TGMaterialColorsStoredValue(primary, 1.0f);
    for (NSString *selector in @[@"chatOutgoingTextColor", @"chatOutgoingAccentColor", @"chatOutgoingLinkColor", @"chatOutgoingLineColor", @"chatOutgoingButtonColor", @"chatOutgoingAudioForegroundColor", @"chatOutgoingAudioDotColor", @"chatChecksColor"])
        colors[selector] = TGMaterialColorsStoredValue(onPrimary, 1.0f);
    for (NSString *selector in @[@"chatOutgoingSubtextColor", @"chatOutgoingDateColor"])
        colors[selector] = TGMaterialColorsStoredValue(onPrimary, 0.76f);
    colors[@"chatOutgoingAudioBackgroundColor"] = TGMaterialColorsStoredValue(onPrimary, 0.35f);
    NSNumber *highlighted = TGMaterialColorsStoredValue(TGMaterialColorsMixed(primary, onPrimary, TGMaterialColorsHighlightShare), 1.0f);
    colors[@"chatOutgoingHighlightedBubbleColor"] = highlighted;
    colors[@"chatOutgoingHighlightedBubbleBorderColor"] = highlighted;
    UIColor *surfaceHighest = roles[OGMaterialPaletteSurfaceHighest];
    if (surfaceHighest != nil)
    {
        colors[@"chatIncomingHighlightedBubbleColor"] = TGMaterialColorsStoredValue(surfaceHighest, 1.0f);
        colors[@"chatIncomingHighlightedBubbleBorderColor"] = TGMaterialColorsStoredValue(surfaceHighest, 1.0f);
    }
    return colors;
}

+ (TGPresentationPallete *)palleteWithSeedColor:(UIColor *)seedColor basePallete:(TGPresentationPallete *)basePallete
{
    return [self palleteWithSeedColor:seedColor basePallete:basePallete personal:false];
}

+ (TGPresentationPallete *)personalPalleteWithSeedColor:(UIColor *)seedColor basePallete:(TGPresentationPallete *)basePallete
{
    return [self palleteWithSeedColor:seedColor basePallete:basePallete personal:true];
}

+ (TGPresentationPallete *)palleteWithSeedColor:(UIColor *)seedColor basePallete:(TGPresentationPallete *)basePallete personal:(bool)personal
{
    if (seedColor == nil || basePallete == nil)
        return basePallete;
    static NSMutableDictionary *palletes = nil;
    static NSMutableArray *recentKeys = nil;
    if (palletes == nil)
    {
        palletes = [[NSMutableDictionary alloc] init];
        recentKeys = [[NSMutableArray alloc] init];
    }
    NSString *key = [[NSString alloc] initWithFormat:@"%@:%u:%d", NSStringFromClass([basePallete class]), TGColorHexCode(seedColor), personal ? 1 : 0];
    TGPresentationPallete *pallete = palletes[key];
    if (pallete != nil)
    {
        [recentKeys removeObject:key];
        [recentKeys addObject:key];
        return pallete;
    }
    NSDictionary *colors = personal ? [self personalColorsForSeed:seedColor dark:basePallete.isDark] : [self storedColorsForSeed:seedColor dark:basePallete.isDark];
    if (colors == nil)
        return basePallete;
    TGPresentationPallete *retiredPallete = nil;
    if (recentKeys.count >= TGMaterialColorsPalleteLimit)
    {
        NSString *retiredKey = recentKeys[0];
        retiredPallete = palletes[retiredKey];
        [palletes removeObjectForKey:retiredKey];
        [recentKeys removeObjectAtIndex:0];
    }
    pallete = [TGPresentationCustomColors previewPalleteWithPallete:[[[basePallete class] alloc] init] themeColors:colors reusingPreviewPallete:retiredPallete];
    palletes[key] = pallete;
    [recentKeys addObject:key];
    return pallete;
}

@end
