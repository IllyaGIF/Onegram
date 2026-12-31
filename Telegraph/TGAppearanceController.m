#import "TGAppearanceController.h"

#import "TGAppDelegate.h"


#import "TGHeaderCollectionItem.h"
#import "TGDisclosureActionCollectionItem.h"
#import "TGFontSizeCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGAppearancePreviewCollectionItem.h"

#import "TGPresentation.h"
#import "TGDefaultPresentationPallete.h"
#import "TGClassicPresentationPallete.h"
#import "TGDayPresentationPallete.h"
#import "TGNightPresentationPallete.h"
#import "TGNightBluePresentationPallete.h"

#import "TGWallpaperManager.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGColorWallpaperInfo.h"
#import "TGMessageViewModel.h"
#import "TGMessagesBubbleView.h"

#import "TGWallpaperListController.h"
#import "TGAppearanceAutoNightController.h"
#import "TGOnegramColorsController.h"
#import "TGPresentationCustomColors.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialColors.h"
#import "TGMaterialColorsController.h"
#endif
#import "TGOnegramSettings.h"
#import "TGSnowflakesView.h"
#import "TGCloudTheme.h"
#import "TGButtonCollectionItem.h"
#import "TGCloudThemeCardsCollectionItem.h"
#import "TGCloudThemeEditorController.h"
#import "TGCustomActionSheet.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "TGCloudThemePreviewController.h"
#import "TGCustomAlertView.h"
#import <MobileCoreServices/MobileCoreServices.h>
#import "TGOnegramNightSurfaceController.h"
#import "TGVariantCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGOnegramSettingsPages.h"
#import "../OnegramPlatform/OGPlatformVersion.h"

@interface TGAppearanceController () <ASWatcher, TGInterfaceRebuildRestorable, UIDocumentPickerDelegate>
{
    TGDisclosureActionCollectionItem *_importThemeItem;
    TGFontSizeCollectionItem *_sizeItem;
    
    TGDisclosureActionCollectionItem *_colorsItem;
    TGDisclosureActionCollectionItem *_materialColorsItem;
    TGSwitchCollectionItem *_snowfallItem;
    TGSwitchCollectionItem *_separatorsItem;
    TGVariantCollectionItem *_nightSurfaceItem;
    TGAppearancePreviewCollectionItem *_previewItem;
    TGDisclosureActionCollectionItem *_backgroundItem;
    TGCollectionMenuSection *_themeSection;
    TGCheckCollectionItem *_dayClassicItem;
    TGCheckCollectionItem *_nightItem;
    TGCloudThemeCardsCollectionItem *_themeCardsItem;
    TGButtonCollectionItem *_createThemeItem;
    TGCollectionMenuSection *_themeOptionsSection;
    
    TGDisclosureActionCollectionItem *_autoNightItem;
    TGSwitchCollectionItem *_callsTabItem;
    TGCheckCollectionItem *_interfaceModernItem;
    TGCheckCollectionItem *_interfaceClassicItem;
    TGCheckCollectionItem *_interfaceFeklaItem;
    TGCheckCollectionItem *_interfaceMaterialItem;
    TGCheckCollectionItem *_interfaceCurrentItem;
    TGCheckCollectionItem *_interfaceMessagesItem;
    TGCheckCollectionItem *_interfaceGlossyMessagesItem;
    TGSwitchCollectionItem *_modernInterfaceItem;

}

@property (nonatomic, strong) ASHandle *actionHandle;

@end

@implementation TGAppearanceController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        
        self.title = TGLocalized(@"Appearance.Title");
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];
        
        __weak TGAppearanceController *weakSelf = self;

        _previewItem = [[TGAppearancePreviewCollectionItem alloc] init];
        _previewItem.heightChanged = ^ {
            __strong TGAppearanceController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf.collectionLayout invalidateLayout];
        };
        _previewItem.messages = [TGAppearanceController previewMessages];

        TGCollectionMenuSection *fontSection = [[TGCollectionMenuSection alloc] initWithItems:@
        [
         [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.TextSize")],
         _sizeItem = [[TGFontSizeCollectionItem alloc] init]
        ]];
        
        _sizeItem.valueChanged = ^(int32_t value)
        {
            __strong TGAppearanceController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                CGFloat size = [strongSelf fontSizeForPosition:value];
                [TGPresentation setFontSize:size];
                TGUpdateMessageViewModelLayoutConstants(size);
                [strongSelf->_previewItem refreshMetrics];
            }
        };
        
        [[[TGPresentation fontSizeSignal] take:1] startWithNext:^(NSNumber *next)
        {
            __strong TGAppearanceController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                int32_t position = [strongSelf positionForFontSize:next.floatValue];
                [strongSelf->_sizeItem setValue:position];
                
                TGUpdateMessageViewModelLayoutConstants(next.floatValue);
            }
        }];
        
        _autoNightItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.AutoNightTheme") action:@selector(autoNightPressed)];
        if (![TGPresentation brandedIOS6Style] && ![TGPresentation messagesStyle])
        {
            _nightSurfaceItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramAppearance.NightSurface") variant:nil action:@selector(nightSurfacePressed)];
            [self updateNightSurfaceItem];
        }

        _dayClassicItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.ThemeDayClassic") action:@selector(dayClassicPressed)];
        _nightItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.ThemeNight") action:@selector(nightPressed)];
        if (OGPlatformSupportsDocumentPicker())
            _importThemeItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramTheme.ImportFile") action:@selector(importThemePressed)];

        _themeCardsItem = [[TGCloudThemeCardsCollectionItem alloc] init];
        _themeCardsItem.pressed = ^(TGCloudTheme *theme)
        {
            __strong TGAppearanceController *strongSelf = weakSelf;
            [strongSelf themePressed:theme];
        };
        _themeCardsItem.menuRequested = ^(TGCloudTheme *theme, UIView *sourceView)
        {
            __strong TGAppearanceController *strongSelf = weakSelf;
            [strongSelf presentMenuForTheme:theme sourceView:sourceView];
        };
        _createThemeItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramThemeEditor.Create") action:@selector(createThemePressed)];
        _createThemeItem.deselectAutomatically = true;

        _themeSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.ColorTheme")],
            _previewItem
        ]];
        UIEdgeInsets topSectionInsets = _themeSection.insets;
        topSectionInsets.top = 12.0f;
        _themeSection.insets = topSectionInsets;
        [self.menuSections addSection:_themeSection];

        if (![TGPresentation brandedIOS6Style] && ![TGPresentation messagesStyle])
        {
            _colorsItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramColors.Title") action:@selector(colorsPressed)];
            _colorsItem.deselectAutomatically = true;
            _backgroundItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"Settings.ChatBackground") action:@selector(wallpapersPressed)];
#if ONEGRAM_MATERIAL
            if ([TGPresentation materialStyleAvailable] && ![TGPresentation classicThemeStyle])
            {
                _materialColorsItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramMaterialColors.Title") action:@selector(materialColorsPressed)];
                _materialColorsItem.deselectAutomatically = true;
            }
#endif
            _themeOptionsSection = [[TGCollectionMenuSection alloc] initWithItems:@[_backgroundItem, _colorsItem]];
            [self.menuSections addSection:_themeOptionsSection];
        }

        [self.menuSections addSection:fontSection];

        _interfaceModernItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.InterfaceStyleModern") action:@selector(interfaceModernPressed)];
        _interfaceClassicItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.InterfaceStyleClassic") action:@selector(interfaceClassicPressed)];
        _interfaceFeklaItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.InterfaceStyleFekla") action:@selector(interfaceFeklaPressed)];
        TGHeaderCollectionItem *styleHeader = [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.InterfaceStyle")];
        NSMutableArray *styleChoices = [@[styleHeader, _interfaceModernItem, _interfaceClassicItem, _interfaceFeklaItem] mutableCopy];
        if ([TGPresentation materialStyleAvailable])
        {
            _interfaceMaterialItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.InterfaceStyleMaterial") action:@selector(interfaceMaterialPressed)];
            [styleChoices addObject:_interfaceMaterialItem];
        }
        _interfaceCurrentItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.InterfaceStyleCurrent") action:@selector(interfaceCurrentPressed)];
        [styleChoices addObject:_interfaceCurrentItem];
        _interfaceMessagesItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.InterfaceStyleMessages") action:@selector(interfaceMessagesPressed)];
        [styleChoices addObject:_interfaceMessagesItem];
        _interfaceGlossyMessagesItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.InterfaceStyleGlossyMessages") action:@selector(interfaceGlossyMessagesPressed)];
        [styleChoices addObject:_interfaceGlossyMessagesItem];
        if (TGOnegramModernInterfaceAvailable())
        {
            _modernInterfaceItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramSettings.ModernInterface") isOn:[TGOnegramSettings boolForKey:TGOnegramSettingInterfaceModern]];
            _modernInterfaceItem.descriptionText = TGLocalized(@"OnegramSettings.ModernInterfaceInfo");
            _modernInterfaceItem.interfaceHandle = _actionHandle;
            [styleChoices addObject:_modernInterfaceItem];
        }
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:styleChoices]];

        TGDisclosureActionCollectionItem *bubblesItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramSettings.Bubbles") action:@selector(bubblesPressed)];
        bubblesItem.deselectAutomatically = true;
        TGDisclosureActionCollectionItem *avatarsItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramSettings.Avatars") action:@selector(avatarsPressed)];
        avatarsItem.deselectAutomatically = true;
        TGDisclosureActionCollectionItem *emojiAndStickersItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramSettings.EmojiAndStickers") action:@selector(emojiAndStickersPressed)];
        emojiAndStickersItem.deselectAutomatically = true;
        TGDisclosureActionCollectionItem *appIconItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramSettings.AppIcon") action:@selector(appIconPressed)];
        appIconItem.deselectAutomatically = true;
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[bubblesItem, avatarsItem, emojiAndStickersItem, appIconItem]]];

        _callsTabItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.CallsTabIcon") isOn:TGAppDelegateInstance.showCallsTab];
        _callsTabItem.interfaceHandle = _actionHandle;
        NSMutableArray *elementsItems = [[NSMutableArray alloc] initWithObjects:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramAppearance.Elements")], nil];
        if (![TGPresentation classicThemeStyle])
        {
            _separatorsItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramAppearance.Separators") isOn:[TGOnegramSettings boolForKey:TGOnegramSettingAppearanceSeparators]];
            _separatorsItem.interfaceHandle = _actionHandle;
            [elementsItems addObject:_separatorsItem];
        }
        [elementsItems addObject:_callsTabItem];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:elementsItems]];

        if (![TGPresentation brandedIOS6Style])
        {
            _snowfallItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramAppearance.Snowfall") isOn:TGSnowfallSettingEnabled()];
            _snowfallItem.interfaceHandle = _actionHandle;
            [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
                [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramAppearance.Effects")],
                _snowfallItem,
                [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramAppearance.SnowfallInfo")]
            ]]];
        }

        [self updateSelection];
        [self updateInterfaceStyleSelection];
        
        [ActionStageInstance() watchForPaths:@[@"/tg/assets/currentWallpaperInfo"] watcher:self];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [_callsTabItem setIsOn:TGAppDelegateInstance.showCallsTab animated:false];
    
    [self updateThemeItems];
    [self updateNightSurfaceItem];
    
    if (iosMajorVersion() < 8)
    {
        [_previewItem refreshMetrics];
        [self.collectionLayout invalidateLayout];
        [self.collectionView layoutSubviews];
    }
}

- (void)pushSettingsPage:(TGOnegramSettingsController *)controller
{
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

- (void)bubblesPressed
{
    [self pushSettingsPage:[[TGOnegramBubblesSettingsController alloc] init]];
}

- (void)avatarsPressed
{
    [self pushSettingsPage:[[TGOnegramAvatarsSettingsController alloc] init]];
}

- (void)emojiAndStickersPressed
{
    [self pushSettingsPage:[[TGOnegramEmojiAndStickersSettingsController alloc] init]];
}

- (void)appIconPressed
{
    [self pushSettingsPage:[[TGOnegramAppIconSettingsController alloc] init]];
}

- (void)wallpapersPressed
{
    if ([TGPresentation brandedIOS6Style])
        return;

    TGWallpaperListController *controller = [[TGWallpaperListController alloc] init];
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

- (void)colorsPressed
{
    TGOnegramColorsController *controller = [[TGOnegramColorsController alloc] init];
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

#if ONEGRAM_MATERIAL
- (void)materialColorsPressed
{
    TGMaterialColorsController *controller = [[TGMaterialColorsController alloc] init];
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}
#endif

- (void)autoNightPressed
{
    TGAppearanceAutoNightController *controller = [[TGAppearanceAutoNightController alloc] init];
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

- (void)dayClassicPressed
{
    if (_dayClassicItem.isChecked)
        return;
    
    [self setPallete:[TGDefaultPresentationPallete new]];
}

- (void)nightPressed
{
    if (_nightItem.isChecked)
        return;
    
    [self setPallete:[TGNightPresentationPallete new]];
}

- (void)importThemePressed
{
    if (!OGPlatformSupportsDocumentPicker())
        return;
    UIDocumentPickerViewController *documentPicker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[(__bridge NSString *)kUTTypeData] inMode:UIDocumentPickerModeImport];
    documentPicker.delegate = self;
    if (TGIsPad())
        documentPicker.modalPresentationStyle = UIModalPresentationFormSheet;
    TGPresentViewController(self, documentPicker, true, nil);
}

- (void)importThemeAtURL:(NSURL *)url
{
    NSString *fileName = url.lastPathComponent;
    if (url.path.length == 0 || ![TGCloudTheme isThemeFileName:fileName mimeType:nil])
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramTheme.Unsupported") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }
    NSString *copyPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"theme-%@.%@", [[NSProcessInfo processInfo] globallyUniqueString], fileName.pathExtension]];
    NSError *error = nil;
    if (![[NSFileManager defaultManager] copyItemAtPath:url.path toPath:copyPath error:&error])
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramTheme.LoadFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }
    [TGCloudThemePreviewController presentThemeWithSignal:[[TGCloudTheme themeWithFileAtPath:copyPath fileName:fileName] onDispose:^
    {
        [[NSFileManager defaultManager] removeItemAtPath:copyPath error:NULL];
    }]];
}

- (void)documentPicker:(UIDocumentPickerViewController *)__unused controller didPickDocumentAtURL:(NSURL *)url
{
    [self importThemeAtURL:url];
}

- (void)documentPicker:(UIDocumentPickerViewController *)__unused controller didPickDocumentsAtURLs:(NSArray *)urls
{
    if (iosMajorVersion() >= 11 && urls.count != 0)
        [self importThemeAtURL:urls[0]];
}

- (void)applyCloudTheme:(TGCloudTheme *)theme
{
    if ([[TGCloudTheme activeThemeIdentifier] isEqualToString:theme.identifier])
        return;
    [TGAppDelegateInstance rebuildInterfaceApplyingChange:^
    {
        [theme apply];
    }];
    [self updateThemeItems];
}

+ (NSArray *)builtinThemes
{
    return @[
        [TGCloudTheme builtinThemeWithBase:TGCloudThemeBaseClassic title:TGLocalized(@"Appearance.ThemeDayClassic")],
        [TGCloudTheme builtinThemeWithBase:TGCloudThemeBaseDay title:TGLocalized(@"Appearance.ThemeDay")],
        [TGCloudTheme builtinThemeWithBase:TGCloudThemeBaseNightTinted title:TGLocalized(@"Appearance.ThemeNightBlue")],
        [TGCloudTheme builtinThemeWithBase:TGCloudThemeBaseNight title:TGLocalized(@"Appearance.ThemeNight")]
    ];
}

- (bool)isActiveTheme:(TGCloudTheme *)theme
{
    if ([TGPresentationCustomColors tonalColorsActive])
        return false;
    NSString *activeIdentifier = [TGCloudTheme activeThemeIdentifier];
    if (theme.identifier != nil)
        return [theme.identifier isEqualToString:activeIdentifier];
    return activeIdentifier == nil && [TGPresentation.currentSavedPallete isMemberOfClass:[theme basePalleteClass]];
}

- (void)themePressed:(TGCloudTheme *)theme
{
    if ([self isActiveTheme:theme])
        [self presentMenuForTheme:theme sourceView:nil];
    else if (theme.identifier != nil)
        [self applyCloudTheme:theme];
    else
        [self setPallete:[[[theme basePalleteClass] alloc] init]];
}

- (void)createThemePressed
{
    [TGCloudThemeEditorController presentForNewTheme];
}

- (void)presentMenuForTheme:(TGCloudTheme *)theme sourceView:(UIView *)sourceView
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (theme.identifier == nil)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramThemeEditor.CreateFromTheme") action:@"create"]];
    else
    {
        bool canShare = NSClassFromString(@"UIActivityViewController") != nil;
        if (canShare && theme.slug.length != 0)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramThemeEditor.ShareLink") action:@"link"]];
        if (canShare)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramThemeEditor.ShareFile") action:@"file"]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(theme.slug.length != 0 ? @"OnegramThemeEditor.EditCopy" : @"OnegramThemeEditor.Edit") action:@"edit"]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramThemeEditor.Rename") action:@"rename"]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Delete") action:@"delete" type:TGActionSheetActionTypeDestructive]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    CGRect sourceRect = sourceView != nil ? [sourceView convertRect:sourceView.bounds toView:self.view] : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0f, 1.0f);
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:[self titleForTheme:theme] actions:actions actionBlock:^(TGAppearanceController *target, NSString *action)
    {
        [target performMenuAction:action theme:theme sourceRect:sourceRect];
    } target:self];
    [actionSheet showFromRect:sourceRect inView:self.view animated:true];
}

- (void)performMenuAction:(NSString *)action theme:(TGCloudTheme *)theme sourceRect:(CGRect)sourceRect
{
    if ([action isEqualToString:@"create"])
        [TGCloudThemeEditorController presentWithDraft:[TGCloudTheme draftWithBase:theme.base choices:nil]];
    else if ([action isEqualToString:@"edit"])
        [TGCloudThemeEditorController presentWithDraft:[theme draftForEditing]];
    else if ([action isEqualToString:@"link"])
        OGPlatformPresentActivityItems(self, @[[@"https://t.me/addtheme/" stringByAppendingString:theme.slug]], self.view, sourceRect, nil, UIPopoverArrowDirectionAny, nil);
    else if ([action isEqualToString:@"file"])
    {
        NSString *path = [theme exportToTemporaryFile];
        if (path == nil)
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramThemeEditor.ExportFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        else
            OGPlatformPresentActivityItems(self, @[[NSURL fileURLWithPath:path]], self.view, sourceRect, nil, UIPopoverArrowDirectionAny, nil);
    }
    else if ([action isEqualToString:@"rename"])
        [self renameTheme:theme];
    else if ([action isEqualToString:@"delete"])
        [self confirmRemovalOfTheme:theme];
}

- (void)renameTheme:(TGCloudTheme *)theme
{
    __weak TGAppearanceController *weakSelf = self;
    [TGCustomAlertView presentTextInputAlertWithTitle:TGLocalized(@"OnegramThemeEditor.NameTitle") message:nil placeholder:TGLocalized(@"OnegramThemeEditor.DefaultName") text:theme.title keyboardType:UIKeyboardTypeDefault cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(NSString *text)
    {
        NSString *title = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (title.length == 0)
            return;
        [theme renameTo:title];
        [weakSelf updateThemeItems];
    }];
}

- (void)confirmRemovalOfTheme:(TGCloudTheme *)theme
{
    __weak TGAppearanceController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:[self titleForTheme:theme] message:TGLocalized(@"OnegramThemeEditor.DeleteText") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.Delete") destructive:true completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [weakSelf removeCloudTheme:theme];
    } disableKeyboardWorkaround:false];
}

- (NSString *)titleForTheme:(TGCloudTheme *)theme
{
    return theme.title.length != 0 ? theme.title : TGLocalized(@"OnegramTheme.Installed");
}

- (void)removeCloudTheme:(TGCloudTheme *)theme
{
    bool wasActive = [TGCloudTheme removeStoredThemeWithIdentifier:theme.identifier];
    if (!wasActive)
    {
        [self updateThemeItems];
        return;
    }
    [self setPallete:[[[theme basePalleteClass] alloc] init]];
}

- (void)nightSurfacePressed
{
    [self.navigationController pushViewController:[[TGOnegramNightSurfaceController alloc] init] animated:true];
}

- (void)updateNightSurfaceItem
{
    if (_nightSurfaceItem == nil)
        return;
    NSInteger tone = [TGOnegramSettings integerForKey:TGOnegramSettingAppearanceNightSurface];
    _nightSurfaceItem.variant = TGLocalized([[NSString alloc] initWithFormat:@"OnegramAppearance.NightSurface.%d", (int)tone]);
}

+ (void)applyPallete:(TGPresentationPallete *)pallete
{
    if (![TGPresentation brandedIOS6Style])
    {
        TGWallpaperInfo *wallpaper = [TGClassicPresentationPallete isDefaultThemePallete:pallete] ? [[TGWallpaperManager instance] builtinWallpaperList].firstObject : [[TGColorWallpaperInfo alloc] initWithColor:TGColorHexCode(pallete.backgroundColor)];
        if (wallpaper != nil)
            [[TGWallpaperManager instance] setCurrentWallpaperWithInfo:wallpaper];
    }
    [TGCloudTheme resetInstalledTheme];
    [TGPresentation switchToPallete:pallete];
}

- (void)setPallete:(TGPresentationPallete *)pallete
{
    [TGAppDelegateInstance rebuildInterfaceApplyingChange:^
    {
        [TGPresentationCustomColors setTonalColorsForDayAppearance:nil nightAppearance:nil];
        [TGAppearanceController applyPallete:pallete];
    }];
    [self updateThemeItems];
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if ([action isEqualToString:@"switchItemChanged"] && options[@"item"] == _modernInterfaceItem)
    {
        [TGOnegramSettings setBool:_modernInterfaceItem.isOn forKey:TGOnegramSettingInterfaceModern];
    }
    else if ([action isEqualToString:@"switchItemChanged"] && options[@"item"] == _separatorsItem)
    {
        [TGOnegramSettings setBool:_separatorsItem.isOn forKey:TGOnegramSettingAppearanceSeparators];
    }
    else if ([action isEqualToString:@"switchItemChanged"] && options[@"item"] == _snowfallItem)
    {
        [TGOnegramSettings setInteger:_snowfallItem.isOn ? 1 : 0 forKey:TGOnegramSettingAppearanceSnowfall];
    }
    else if ([action isEqualToString:@"switchItemChanged"] && options[@"item"] == _callsTabItem)
    {
        TGAppDelegateInstance.showCallsTab = _callsTabItem.isOn;
    }
}

- (void)setInterfaceStyle:(TGInterfaceStyle)style
{
    if ([TGPresentation interfaceStyle] == style)
        return;

    [TGAppDelegateInstance rebuildInterfaceApplyingChange:^
    {
        [TGPresentation setInterfaceStyle:style];
    }];
}

- (UIViewController *)controllerForInterfaceRebuild
{
    return [[TGAppearanceController alloc] init];
}

- (void)interfaceModernPressed
{
    [self setInterfaceStyle:TGInterfaceStyleModern];
}

- (void)interfaceClassicPressed
{
    [self setInterfaceStyle:TGInterfaceStyleClassic];
}

- (void)interfaceFeklaPressed
{
    [self setInterfaceStyle:TGInterfaceStyleFekla];
}

- (void)interfaceMaterialPressed
{
    [self setInterfaceStyle:TGInterfaceStyleMaterial];
}

- (void)interfaceCurrentPressed
{
    [self setInterfaceStyle:TGInterfaceStyleCurrent];
}

- (void)interfaceMessagesPressed
{
    [self setInterfaceStyle:TGInterfaceStyleMessages];
}

- (void)interfaceGlossyMessagesPressed
{
    [self setInterfaceStyle:TGInterfaceStyleGlossyMessages];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    [super scrollViewDidScroll:scrollView];
    if ([TGPresentation messagesStyle])
        [TGMessagesBubbleView updateGradients];
}

- (void)updateInterfaceStyleSelection
{
    TGInterfaceStyle style = [TGPresentation interfaceStyle];
    _interfaceModernItem.isChecked = style == TGInterfaceStyleModern;
    _interfaceClassicItem.isChecked = style == TGInterfaceStyleClassic;
    _interfaceFeklaItem.isChecked = style == TGInterfaceStyleFekla;
    _interfaceMaterialItem.isChecked = style == TGInterfaceStyleMaterial;
    _interfaceCurrentItem.isChecked = style == TGInterfaceStyleCurrent;
    _interfaceMessagesItem.isChecked = style == TGInterfaceStyleMessages;
    _interfaceGlossyMessagesItem.isChecked = style == TGInterfaceStyleGlossyMessages;

    bool fekla = style == TGInterfaceStyleFekla;
    _dayClassicItem.title = TGLocalized(fekla ? @"Appearance.ThemeWhite" : @"Appearance.ThemeDayClassic");
    _nightItem.title = TGLocalized(fekla ? @"Appearance.ThemeBlack" : @"Appearance.ThemeNight");
    [self updateThemeItems];
}

- (void)updateThemeItems
{
    bool fekla = [TGPresentation interfaceStyle] == TGInterfaceStyleFekla;
    bool messages = [TGPresentation messagesStyle];
    bool autoNightAvailable = [TGPresentation.currentSavedPallete isKindOfClass:[TGDefaultPresentationPallete class]];
    NSMutableArray *items = [[NSMutableArray alloc] initWithObjects:_themeSection.items.firstObject, _previewItem, nil];
    if (fekla)
    {
        [items addObjectsFromArray:@[_dayClassicItem, _nightItem]];
        if (autoNightAvailable)
            [items addObject:_autoNightItem];
    }
    else if (!messages)
    {
        [items addObjectsFromArray:@[_themeCardsItem, _createThemeItem]];
        if (_importThemeItem != nil)
            [items addObject:_importThemeItem];
    }

    NSMutableArray *optionItems = [[NSMutableArray alloc] init];
    if (_themeOptionsSection != nil)
    {
        [optionItems addObjectsFromArray:@[_backgroundItem, _colorsItem]];
        if (_materialColorsItem != nil)
            [optionItems addObject:_materialColorsItem];
        [optionItems addObject:_nightSurfaceItem];
        if (autoNightAvailable && !fekla)
            [optionItems addObject:_autoNightItem];
    }

    bool itemsChanged = ![_themeSection.items isEqualToArray:items];
    bool optionsChanged = _themeOptionsSection != nil && ![_themeOptionsSection.items isEqualToArray:optionItems];
    if (itemsChanged)
        [_themeSection replaceItems:items];
    if (optionsChanged)
        [_themeOptionsSection replaceItems:optionItems];
    if ((itemsChanged || optionsChanged) && self.isViewLoaded)
        [self.collectionView reloadData];
    [self updateSelection];
}

- (void)updateSelection
{
    TGPresentationPallete *savedPallete = TGPresentation.currentSavedPallete;
    _dayClassicItem.isChecked = [TGClassicPresentationPallete isDefaultThemePallete:savedPallete];
    _nightItem.isChecked = [savedPallete isMemberOfClass:[TGNightPresentationPallete class]];
    if ([TGPresentation interfaceStyle] == TGInterfaceStyleFekla || [TGPresentation messagesStyle])
        return;

    NSMutableArray *cards = [[NSMutableArray alloc] init];
    for (TGCloudTheme *theme in [[TGAppearanceController builtinThemes] arrayByAddingObjectsFromArray:[TGCloudTheme storedThemes]])
        [cards addObject:[[TGCloudThemeCard alloc] initWithTheme:theme title:[self titleForTheme:theme] active:[self isActiveTheme:theme]]];
    _themeCardsItem.cards = cards;
}

+ (NSArray *)previewMessages
{
    TGUser *replyAuthor = [[TGUser alloc] init];
    replyAuthor.firstName = TGLocalized(@"Appearance.PreviewReplyAuthor");
    replyAuthor.uid = 2;
    
    TGMessage *replyMessage = [[TGMessage alloc] init];
    replyMessage.mid = 1;
    replyMessage.fromUid = 2;
    replyMessage.text = TGLocalized(@"Appearance.PreviewReplyText");
    replyMessage.date = 60 * (60 * 18 + 19);
    
    TGReplyMessageMediaAttachment *replyMessageAttachment = [[TGReplyMessageMediaAttachment alloc] init];
    replyMessageAttachment.replyMessageId = replyMessage.mid;
    replyMessageAttachment.replyMessage = replyMessage;
    
    TGMessage *firstMessage = [[TGMessage alloc] init];
    firstMessage.mid = 2;
    firstMessage.fromUid = 1;
    firstMessage.text = TGLocalized(@"Appearance.PreviewIncomingText");
    firstMessage.date = 60 * (60 * 18 + 20);
    firstMessage.mediaAttachments = @[replyMessageAttachment];
    
    TGMessage *secondMessage = [[TGMessage alloc] init];
    secondMessage.mid = 3;
    secondMessage.fromUid = 2;
    secondMessage.outgoing = true;
    secondMessage.text = TGLocalized(@"Appearance.PreviewOutgoingText");
    secondMessage.date = 60 * (60 * 18 + 20);
    
    return @[ secondMessage, firstMessage ];
}

- (void)actionStageResourceDispatched:(NSString *)path resource:(id)__unused resource arguments:(id)__unused arguments
{
    if ([path isEqualToString:@"/tg/assets/currentWallpaperInfo"])
    {
        TGDispatchOnMainThread(^
        {
            [_previewItem updateWallpaper];
            if ([self.presentation.pallete isKindOfClass:[TGDayPresentationPallete class]])
                [_previewItem reset];
        });
    }
}

+ (NSArray *)fontSizes
{
    return @[ @14.0f, @15.0f, @16.0f, @17.0f, @19.0f, @23.0f, @26.0f ];
}

- (CGFloat)fontSizeForPosition:(int32_t)position
{
    if (position < 0 || position > (int32_t)[TGAppearanceController fontSizes].count)
        return 17.0f;
    
    return [[TGAppearanceController fontSizes][position] floatValue];
}

- (int32_t)positionForFontSize:(CGFloat)fontSize
{
    int32_t bestIndex = 3;
    CGFloat bestDelta = FLT_MAX;
    
    NSArray *fontSizes = [TGAppearanceController fontSizes];
    for (int32_t i = 0; i < (int32_t)fontSizes.count; i++)
    {
        CGFloat size = [fontSizes[i] floatValue];
        CGFloat delta = (CGFloat)fabs(size - fontSize);
        if (delta < bestDelta)
        {
            bestDelta = delta;
            bestIndex = i;
        }
    }
    
    return bestIndex;
}

@end
