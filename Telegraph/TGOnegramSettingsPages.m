#import "TGOnegramSettingsPages.h"
#import "TGOnegramSpeechRecognizer.h"
#import "TGOnegramOfflineSpeech.h"
#import "TGAppDelegate.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGSwitchCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGOnegramSettings.h"
#import "TGOnegramPitchShifter.h"
#import "TGCommentCollectionItem.h"
#import "TGOnegramGhostPolicy.h"
#import "TGOnegramPeerRules.h"
#import "TGOnegramBookmarks.h"
#import "TGCustomActionSheet.h"
#import "TGDownloadMessagesSignal.h"
#import "TGQueuedReadChannelMessages.h"
#import "TGDatabase.h"
#import "TGTelegramNetworking.h"
#import "TGCustomAlertView.h"
#import "TLRPCmessages_sendMessage_manual.h"
#import "TLBool.h"
#import "TGMessageContextMenu.h"
#import "TGOnegramSliderCollectionItem.h"
#import "TGOnegramTranslator.h"
#import "TGCrashReportCenter.h"
#import "TGOnegramAvatarPreviewCollectionItem.h"
#import "TGOnegramAppIcons.h"
#import "TGOnegramAppIconCollectionItem.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessage.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDocumentMediaAttachment.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGReplyMessageMediaAttachment.h"

#import "TGPresentation.h"
#import "TGCollectionItem.h"
#import "TGCollectionItemView.h"
#import <QuartzCore/QuartzCore.h>
#import "TGPresentationAssets.h"
#import "TGAppearancePreviewCollectionItem.h"
#import "TGAnimatedEmojiStore.h"
#import "TGOnegramUpdateController.h"
#import "TGMainTabsController.h"
#import "TGTabBarEditorView.h"
#import "TGTabBarChats.h"
#import "TGOnegramBrowser.h"
#import "TGCurrentStyle.h"
#import "../OnegramUI/Current/OGCurrentTabBarLayout.h"
#import "../OnegramPlatform/OGPlatformVersion.h"
#import "TGOnegramPowerSaving.h"
#import "TGAnimatedStickerFrames.h"
#import "TGOnegramMessageFilters.h"
#import "TGOnegramMessageHistory.h"
#import "TGInterfaceManager.h"
#import "TGOnegramBookmarksController.h"
#import "TGOnegramChannelFeedController.h"
#import "TGOnegramBirthdaysController.h"
#import "TGOnegramAI.h"
#import "TGOnegramAIChatController.h"
#import "TGOnegramDownloadsController.h"
#import "TGPluginsController.h"
#import "TGStickerPacksSettingsController.h"
#import "TGOnegramLastFM.h"
#import "TGOnegramSettingsCloudSync.h"
#import "TGOnegramTextPrompt.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGFont.h"
#import "TGVoiceTranscription.h"

NSArray *TGOnegramDoubleTapActions(bool outgoing)
{
    NSArray *actions = @[@"none", @"reply", @"reaction", @"forward", @"copy", @"translate"];
    return outgoing ? [actions arrayByAddingObject:@"edit"] : actions;
}

NSArray *TGOnegramMenuActionIdentifiers(void)
{
    return @[@"reply", @"copy", @"forward", @"pin", @"copyLink", @"reaction", @"select", @"report"];
}

NSArray *TGOnegramMenuExtraActionIdentifiers(void)
{
    return @[@"saveMessage", @"repeat", @"copyPhoto", @"bookmark", @"selectFromUser", @"details"];
}

static NSString *TGOnegramMenuActionTitle(NSString *identifier)
{
    return TGLocalized([@"OnegramSettings.Menu." stringByAppendingString:identifier]);
}

static NSString *TGOnegramDoubleTapTitle(NSString *identifier)
{
    return TGLocalized([@"OnegramSettings.DoubleTap." stringByAppendingString:identifier]);
}

static NSString *TGOnegramTimeZoneTitle(NSInteger minutes)
{
    NSInteger absolute = minutes < 0 ? -minutes : minutes;
    return [[NSString alloc] initWithFormat:@"UTC%@%02d:%02d", minutes < 0 ? @"−" : @"+", (int)(absolute / 60), (int)(absolute % 60)];
}

static const NSTimeInterval TGOnegramConsecutiveInputDelay = 0.5;

static NSString *(^const TGOnegramPercentFormatter)(NSInteger) = ^NSString *(NSInteger value)
{
    return [[NSString alloc] initWithFormat:@"%ld%%", (long)value];
};

static NSString *TGOnegramLocaleTitle(NSString *identifier)
{
    return [[NSLocale currentLocale] displayNameForKey:NSLocaleIdentifier value:identifier] ?: identifier;
}

static void TGOnegramShowMessage(NSString *message)
{
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

typedef enum
{
    TGOnegramEmptyTextIsStored,
    TGOnegramEmptyTextIsIgnored,
    TGOnegramEmptyTextRestoresDefault
} TGOnegramEmptyTextBehavior;

@interface TGOnegramSettingsController (TextItems)

- (TGOnegramActionCollectionItem *)textItemWithTitle:(NSString *)title key:(NSString *)key variant:(NSString *)variant description:(NSString *)description placeholder:(NSString *)placeholder footer:(NSString *)footer emptyText:(TGOnegramEmptyTextBehavior)emptyText;
- (TGOnegramActionCollectionItem *)secretItemWithTitle:(NSString *)title key:(NSString *)key storedVariant:(NSString *)storedVariant missingVariant:(NSString *)missingVariant description:(NSString *)description placeholder:(NSString *)placeholder footer:(NSString *)footer;

@end

@implementation TGOnegramSettingsController (TextItems)

- (TGOnegramActionCollectionItem *)textItemWithTitle:(NSString *)title key:(NSString *)key variant:(NSString *)variant description:(NSString *)description placeholder:(NSString *)placeholder footer:(NSString *)footer emptyText:(TGOnegramEmptyTextBehavior)emptyText
{
    __weak TGOnegramSettingsController *weakSelf = self;
    return [self actionWithTitle:title variant:variant description:description pressed:^
    {
        [weakSelf pushTextInputWithTitle:title text:[TGOnegramSettings stringForKey:key] placeholder:placeholder secure:false footer:footer completion:^(NSString *text)
        {
            if (text.length != 0 || emptyText == TGOnegramEmptyTextIsStored)
                [TGOnegramSettings setString:text forKey:key];
            else if (emptyText == TGOnegramEmptyTextRestoresDefault)
                [TGOnegramSettings resetValueForKey:key];
        }];
    }];
}

- (TGOnegramActionCollectionItem *)secretItemWithTitle:(NSString *)title key:(NSString *)key storedVariant:(NSString *)storedVariant missingVariant:(NSString *)missingVariant description:(NSString *)description placeholder:(NSString *)placeholder footer:(NSString *)footer
{
    bool stored = [TGOnegramSettings secretForKey:key].length != 0;
    __weak TGOnegramSettingsController *weakSelf = self;
    return [self actionWithTitle:title variant:stored ? storedVariant : missingVariant description:description pressed:^
    {
        [weakSelf pushTextInputWithTitle:title text:[TGOnegramSettings secretForKey:key] placeholder:placeholder secure:true footer:footer completion:^(NSString *text)
        {
            [TGOnegramSettings setSecret:text forKey:key];
        }];
    }];
}

@end

@interface TGOnegramPeerSetController : TGOnegramSettingsController
{
    NSString *_ruleKey;
    NSString *_footer;
    bool _usersOnly;
}

- (instancetype)initWithTitle:(NSString *)title ruleKey:(NSString *)ruleKey footer:(NSString *)footer usersOnly:(bool)usersOnly;

@end

@interface TGOnegramRootSettingsController () <TGInterfaceRebuildRestorable>

@end

@interface TGOnegramAccountScopesController : TGOnegramSettingsController
@end

@implementation TGOnegramAccountScopesController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramAccounts.ScopesTitle")];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key hasPrefix:@"Onegram.AccountScope."] || [key isEqualToString:TGOnegramSettingGhostPerAccount];
}

- (NSArray *)buildSections
{
    NSArray *scopes = @[
        @[TGOnegramSettingGhostPerAccount, @"OnegramAccounts.ScopeGhost"],
        @[TGOnegramSettingAccountScopeFilters, @"OnegramAccounts.ScopeFilters"],
        @[TGOnegramSettingAccountScopeNotifications, @"OnegramAccounts.ScopeNotifications"],
        @[TGOnegramSettingAccountScopeChatList, @"OnegramAccounts.ScopeChatList"],
        @[TGOnegramSettingAccountScopeTranslator, @"OnegramAccounts.ScopeTranslator"],
        @[TGOnegramSettingAccountScopeMessages, @"OnegramAccounts.ScopeMessages"]
    ];
    NSMutableArray *switches = [[NSMutableArray alloc] init];
    NSMutableArray *resets = [[NSMutableArray alloc] init];
    for (NSArray *scope in scopes)
    {
        NSString *toggleKey = scope[0];
        NSString *title = TGLocalized(scope[1]);
        [switches addObject:[self switchWithTitle:title key:toggleKey]];
        if ([TGOnegramSettings boolForKey:toggleKey])
        {
            [resets addObject:[self actionWithTitle:title variant:TGLocalized(@"OnegramAccounts.UseShared") pressed:^
            {
                [TGCustomAlertView presentAlertWithTitle:nil message:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramAccounts.UseSharedConfirm"), title] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramAccounts.UseSharedButton") completionBlock:^(bool okButtonPressed)
                {
                    if (okButtonPressed)
                        [TGOnegramSettings resetAccountValuesForScopeToggleKey:toggleKey];
                }];
            }]];
        }
    }
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramAccounts.ScopesHeader") items:switches footer:TGLocalized(@"OnegramAccounts.ScopesInfo")]];
    if (resets.count != 0)
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramAccounts.ResetHeader") items:resets footer:TGLocalized(@"OnegramAccounts.ResetInfo")]];
    return sections;
}

@end

@implementation TGOnegramRootSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramSettings.Title")];
}

- (UIViewController *)controllerForInterfaceRebuild
{
    TGOnegramRootSettingsController *controller = [[TGOnegramRootSettingsController alloc] init];
    controller.presentation = [TGPresentation current];
    return controller;
}

- (void)pushSettingsController:(TGOnegramSettingsController *)controller
{
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

- (NSArray *)buildSections
{
    __weak TGOnegramRootSettingsController *weakSelf = self;
    NSMutableArray *sections = [[NSMutableArray alloc] init];

    [sections addObject:[self sectionWithHeader:nil items:@[
        [self actionWithTitle:TGLocalized(@"OnegramSettings.General") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramGeneralSettingsController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.ChatList") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramChatListSettingsController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.Messages") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramMessagesSettingsController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.TranslateHeader") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramTranslatorSettingsController alloc] init]];
        }]
    ] footer:nil]];

    NSUInteger bookmarkCount = [TGOnegramBookmarks count];
    NSMutableArray *libraryItems = [@[
        [self actionWithTitle:TGLocalized(@"OnegramBookmarks.Title") variant:bookmarkCount == 0 ? nil : [[NSString alloc] initWithFormat:@"%lu", (unsigned long)bookmarkCount] pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramBookmarksController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramDownloads.Title") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramDownloadsController alloc] init]];
        }]
    ] mutableCopy];
    if (!TGOnegramModernInterfaceEnabled())
    {
        [libraryItems addObject:[self actionWithTitle:TGLocalized(@"OnegramFeed.Title") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramChannelFeedController alloc] init]];
        }]];
    }
    [libraryItems addObject:[self actionWithTitle:TGLocalized(@"OnegramBirthdays.Title") variant:nil pressed:^
    {
        [weakSelf pushSettingsController:[[TGOnegramBirthdaysController alloc] init]];
    }]];
    [sections addObject:[self sectionWithHeader:nil items:libraryItems footer:nil]];

    [sections addObject:[self sectionWithHeader:nil items:@[
        [self actionWithTitle:TGLocalized(@"OnegramGhost.Title") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramGhostSettingsController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramAccounts.ScopesTitle") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramAccountScopesController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramFilters.Title") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramFiltersSettingsController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramTabBar.Title") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramTabBarSettingsController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramPowerSaving.Title") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramPowerSavingSettingsController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.Confirmations") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramConfirmationsSettingsController alloc] init]];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramBackup.Title") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramBackupSettingsController alloc] init]];
        }]
    ] footer:nil]];

#if OG_PLUGINS_AVAILABLE
    [sections addObject:[self sectionWithHeader:nil items:@[
        [self actionWithTitle:TGLocalized(@"OnegramPlugins.Title") variant:nil pressed:^
        {
            [weakSelf pushSettingsController:[[TGPluginsController alloc] init]];
        }]
    ] footer:nil]];
#endif

    TGSwitchCollectionItem *crashReportsItem = [self switchWithTitle:TGLocalized(@"OnegramSettings.CrashReportsToggle") value:[TGCrashReportCenter reportsEnabled] toggled:^(bool value)
    {
        [TGCrashReportCenter setReportsEnabled:value];
    }];
    crashReportsItem.descriptionText = TGLocalized(@"OnegramSettings.CrashReportsInfo");

    [sections addObject:[self sectionWithHeader:nil items:@[
        [self actionWithTitle:TGLocalized(@"OnegramUpdate.Title") variant:[TGOnegramUpdateController statusVariant] pressed:^
        {
            [weakSelf pushSettingsController:[[TGOnegramUpdateController alloc] init]];
        }],
        crashReportsItem
    ] footer:nil]];

    return sections;
}

@end

@implementation TGOnegramGeneralSettingsController

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramSettings.General")];
    if (self != nil)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(automaticDownloadSettingsChanged:) name:TGAutoDownloadPreferencesDidChangeNotification object:nil];
    return self;
}

- (void)automaticDownloadSettingsChanged:(NSNotification *)notification
{
    __weak TGOnegramGeneralSettingsController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong TGOnegramGeneralSettingsController *strongSelf = weakSelf;
        if (strongSelf.isViewLoaded && strongSelf.view.window != nil)
            [strongSelf rebuild];
    });
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key isEqualToString:TGOnegramSettingGeneralBrowser] || [key isEqualToString:TGOnegramSettingGeneralTimeZoneManual] || [key isEqualToString:TGOnegramSettingGeneralTimeZoneOffset] || [key isEqualToString:TGOnegramSettingNotificationsMentionsAlways] || [key isEqualToString:TGOnegramSettingNotificationsMentionsNever] || [key isEqualToString:TGOnegramSettingNotificationsPinnedAlways] || [key isEqualToString:TGOnegramSettingNotificationsPinnedNever];
}

- (void)og_pushNotificationPeerSetWithTitle:(NSString *)title key:(NSString *)key footer:(NSString *)footer
{
    TGOnegramPeerSetController *controller = [[TGOnegramPeerSetController alloc] initWithTitle:title ruleKey:key footer:footer usersOnly:false];
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

- (TGOnegramActionCollectionItem *)browserItem
{
    NSArray *browsers = [TGOnegramBrowser availableBrowsers];
    NSMutableArray *titles = [[NSMutableArray alloc] init];
    for (NSNumber *browser in browsers)
        [titles addObject:[TGOnegramBrowser titleOfBrowser:[browser integerValue]]];
    NSString *title = TGLocalized(@"OnegramSettings.Browser");
    __weak TGOnegramGeneralSettingsController *weakSelf = self;
    return [self actionWithTitle:title variant:[TGOnegramBrowser titleOfBrowser:[TGOnegramBrowser selectedBrowser]] pressed:^
    {
        __strong TGOnegramGeneralSettingsController *strongSelf = weakSelf;
        NSUInteger selected = [browsers indexOfObject:@([TGOnegramBrowser selectedBrowser])];
        [strongSelf pushChoiceWithTitle:title options:titles selectedIndex:selected == NSNotFound ? 0 : (NSInteger)selected footer:TGLocalized(@"OnegramSettings.BrowserInfo") completion:^(NSInteger index)
        {
            if (index >= 0 && index < (NSInteger)browsers.count)
                [TGOnegramSettings setInteger:[browsers[(NSUInteger)index] integerValue] forKey:TGOnegramSettingGeneralBrowser];
        }];
    }];
}

- (NSArray *)buildSections
{
    __weak TGOnegramGeneralSettingsController *weakSelf = self;
    NSMutableArray *sections = [[NSMutableArray alloc] init];

    NSInteger storedScale = OGInterfaceScaleStoredPercent();
    TGOnegramSliderCollectionItem *scaleItem = [[TGOnegramSliderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramSettings.InterfaceScale") minimumValue:OGInterfaceScaleMinimumPercent() maximumValue:OGInterfaceScaleMaximumPercent() value:storedScale];
    scaleItem.step = 5;
    scaleItem.valueFormatter = TGOnegramPercentFormatter;
    scaleItem.valueCommitted = ^(NSInteger value)
    {
        OGInterfaceScaleSetStoredPercent(value);
        [weakSelf rebuild];
    };
    NSString *scaleFooter = TGLocalized(@"OnegramSettings.InterfaceScaleInfo");
    if (storedScale != OGInterfaceScalePercent())
        scaleFooter = [scaleFooter stringByAppendingFormat:@"\n\n%@", TGLocalized(@"OnegramSettings.InterfaceScaleRestart")];
    [sections addObject:[self sectionWithHeader:nil items:@[scaleItem] footer:scaleFooter]];

    [sections addObject:[self sectionWithHeader:nil items:@[
        [self switchWithTitle:TGLocalized(@"ChatSettings.AutoDownloadEnabled") value:!TGAppDelegateInstance.autoDownloadPreferences.disabled toggled:^(bool value)
        {
            TGAutoDownloadPreferences *preferences = TGAppDelegateInstance.autoDownloadPreferences;
            if (value && (preferences.photos | preferences.videos | preferences.documents | preferences.gifs | preferences.voiceMessages | preferences.videoMessages) == TGAutoDownloadModeNone)
                preferences = [TGAutoDownloadPreferences defaultPreferences];
            TGAppDelegateInstance.autoDownloadPreferences = [preferences updateDisabled:!value];
        }]
    ] footer:TGLocalized(@"OnegramSettings.AutoDownload.AutomaticInfo")]];

    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramSettings.Gestures") items:@[
        [self switchWithTitle:TGLocalized(@"Appearance.NewGestures") value:[[NSUserDefaults standardUserDefaults] boolForKey:@"TGIOS6NewChatListGestures"] toggled:^(bool value)
        {
            NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
            [defaults setBool:value forKey:@"TGIOS6NewChatListGestures"];
            [defaults synchronize];
            OGPlatformInvalidateCachedDefaults();
            [[NSNotificationCenter defaultCenter] postNotificationName:@"TGIOS6NewChatListGesturesChanged" object:nil];
        }]
    ] footer:nil]];

    bool manualZone = [TGOnegramSettings boolForKey:TGOnegramSettingGeneralTimeZoneManual];
    NSString *zoneVariant = manualZone ? TGOnegramTimeZoneTitle([TGOnegramSettings integerForKey:TGOnegramSettingGeneralTimeZoneOffset]) : TGLocalized(@"OnegramSettings.TimeZoneAutomatic");
    TGOnegramActionCollectionItem *zoneItem = [self actionWithTitle:TGLocalized(@"OnegramSettings.TimeZone") variant:zoneVariant description:TGLocalized(@"OnegramSettings.TimeZoneInfo") pressed:^
    {
        __strong TGOnegramGeneralSettingsController *strongSelf = weakSelf;
        NSMutableArray *offsets = [[NSMutableArray alloc] init];
        NSMutableArray *options = [[NSMutableArray alloc] initWithObjects:TGLocalized(@"OnegramSettings.TimeZoneAutomatic"), nil];
        for (NSInteger minutes = -12 * 60; minutes <= 14 * 60; minutes += 15)
        {
            [offsets addObject:@(minutes)];
            [options addObject:TGOnegramTimeZoneTitle(minutes)];
        }
        NSInteger selected = 0;
        if ([TGOnegramSettings boolForKey:TGOnegramSettingGeneralTimeZoneManual])
        {
            NSUInteger index = [offsets indexOfObject:@([TGOnegramSettings integerForKey:TGOnegramSettingGeneralTimeZoneOffset])];
            selected = index == NSNotFound ? 0 : (NSInteger)index + 1;
        }
        [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramSettings.TimeZone") options:options selectedIndex:selected footer:TGLocalized(@"OnegramSettings.TimeZoneInfo") completion:^(NSInteger index)
        {
            if (index > 0)
                [TGOnegramSettings setInteger:[offsets[(NSUInteger)index - 1] integerValue] forKey:TGOnegramSettingGeneralTimeZoneOffset];
            [TGOnegramSettings setBool:index > 0 forKey:TGOnegramSettingGeneralTimeZoneManual];
        }];
    }];

    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramSettings.Time") items:@[
        [self switchWithTitle:TGLocalized(@"OnegramSettings.ShowSeconds") key:TGOnegramSettingGeneralShowSeconds description:TGLocalized(@"OnegramSettings.ShowSecondsInfo")],
        zoneItem
    ] footer:nil]];

    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramSettings.TextAndNumbers") items:@[
        [self switchWithTitle:TGLocalized(@"OnegramSettings.ExactNumbers") key:TGOnegramSettingGeneralExactNumbers description:TGLocalized(@"OnegramSettings.ExactNumbersInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.ExactLastSeen") key:TGOnegramSettingGeneralExactLastSeen description:TGLocalized(@"OnegramSettings.ExactLastSeenInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.FilterZalgo") key:TGOnegramSettingGeneralFilterZalgo description:TGLocalized(@"OnegramSettings.FilterZalgoInfo")]
    ] footer:nil]];

    NSString *fontFamily = [TGFont customFontFamily];
    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramSettings.Font") items:@[
        [self actionWithTitle:TGLocalized(@"OnegramSettings.FontFamily") variant:fontFamily.length != 0 ? fontFamily : TGLocalized(@"OnegramSettings.FontSystem") pressed:^
        {
            __strong TGOnegramGeneralSettingsController *strongSelf = weakSelf;
            NSArray *families = [TGFont availableFontFamilies];
            NSMutableArray *options = [[NSMutableArray alloc] initWithObjects:TGLocalized(@"OnegramSettings.FontSystem"), nil];
            [options addObjectsFromArray:families];
            NSString *current = [TGFont customFontFamily];
            NSUInteger currentIndex = current.length != 0 ? [families indexOfObject:current] : NSNotFound;
            [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramSettings.FontFamily") options:options selectedIndex:currentIndex == NSNotFound ? 0 : (NSInteger)currentIndex + 1 footer:TGLocalized(@"OnegramSettings.FontInfo") completion:^(NSInteger index)
            {
                [TGFont setCustomFontFamily:index > 0 && index <= (NSInteger)families.count ? families[(NSUInteger)index - 1] : nil];
                [weakSelf rebuild];
                TGOnegramShowMessage(TGLocalized(@"OnegramSettings.FontRestart"));
            }];
        }]
    ] footer:TGLocalized(@"OnegramSettings.FontInfo")]];

    [sections addObject:[self sectionWithHeader:nil items:@[
        [self switchWithTitle:TGLocalized(@"OnegramSettings.LocalPremium") key:TGOnegramSettingGeneralLocalPremium]
    ] footer:TGLocalized(@"OnegramSettings.LocalPremiumInfo")]];

    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramSettings.Links") items:@[
        [self browserItem]
    ] footer:TGLocalized(@"OnegramSettings.BrowserInfo")]];

    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramSettings.Notifications") items:@[
        [self switchWithTitle:TGLocalized(@"OnegramSettings.NoMentionNotifications") key:TGOnegramSettingNotificationsNoMentions description:TGLocalized(@"OnegramSettings.NoMentionNotificationsInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.NoPinnedNotifications") key:TGOnegramSettingNotificationsNoPinned description:TGLocalized(@"OnegramSettings.NoPinnedNotificationsInfo")],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.MentionsAlways") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[TGOnegramPeerRules peerIdsForKey:TGOnegramSettingNotificationsMentionsAlways].count] pressed:^
        {
            [weakSelf og_pushNotificationPeerSetWithTitle:TGLocalized(@"OnegramSettings.MentionsAlways") key:TGOnegramSettingNotificationsMentionsAlways footer:TGLocalized(@"OnegramSettings.MentionsAlwaysInfo")];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.MentionsNever") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[TGOnegramPeerRules peerIdsForKey:TGOnegramSettingNotificationsMentionsNever].count] pressed:^
        {
            [weakSelf og_pushNotificationPeerSetWithTitle:TGLocalized(@"OnegramSettings.MentionsNever") key:TGOnegramSettingNotificationsMentionsNever footer:TGLocalized(@"OnegramSettings.MentionsNeverInfo")];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.PinnedAlways") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[TGOnegramPeerRules peerIdsForKey:TGOnegramSettingNotificationsPinnedAlways].count] pressed:^
        {
            [weakSelf og_pushNotificationPeerSetWithTitle:TGLocalized(@"OnegramSettings.PinnedAlways") key:TGOnegramSettingNotificationsPinnedAlways footer:TGLocalized(@"OnegramSettings.PinnedAlwaysInfo")];
        }],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.PinnedNever") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[TGOnegramPeerRules peerIdsForKey:TGOnegramSettingNotificationsPinnedNever].count] pressed:^
        {
            [weakSelf og_pushNotificationPeerSetWithTitle:TGLocalized(@"OnegramSettings.PinnedNever") key:TGOnegramSettingNotificationsPinnedNever footer:TGLocalized(@"OnegramSettings.PinnedNeverInfo")];
        }]
    ] footer:TGLocalized(@"OnegramSettings.NotificationsInfo")]];

    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramSettings.Profile") items:@[
        [self switchWithTitle:TGLocalized(@"OnegramStreamer.Title") key:TGOnegramSettingGeneralStreamerMode description:TGLocalized(@"OnegramStreamer.Info")],
        [self switchWithTitle:TGLocalized(@"OnegramStreamer.Auto") key:TGOnegramSettingGeneralStreamerAuto description:TGLocalized(@"OnegramStreamer.AutoInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.HidePhone") key:TGOnegramSettingGeneralHidePhone description:TGLocalized(@"OnegramSettings.HidePhoneInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.ShowPeerIds") key:TGOnegramSettingGeneralShowPeerIds description:TGLocalized(@"OnegramSettings.ShowPeerIdsInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.MutualBadge") key:TGOnegramSettingContactsMutualBadge description:TGLocalized(@"OnegramSettings.MutualBadgeInfo")]
    ] footer:nil]];

    return sections;
}

@end

@implementation TGOnegramTranslatorSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramSettings.TranslateHeader")];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key hasPrefix:@"Onegram.Translator."] || [key hasPrefix:@"Onegram.AI."];
}

- (TGOnegramActionCollectionItem *)targetLanguageItem
{
    __weak TGOnegramTranslatorSettingsController *weakSelf = self;
    NSString *target = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorTargetLanguage];
    return [self actionWithTitle:TGLocalized(@"OnegramSettings.TranslateTarget") variant:target.length == 0 ? TGLocalized(@"OnegramSettings.TranslateTargetApp") : [TGOnegramTranslator displayNameForLanguage:target] description:TGLocalized(@"OnegramSettings.TranslateTargetInfo") pressed:^
    {
        __strong TGOnegramTranslatorSettingsController *strongSelf = weakSelf;
        NSArray *codes = [TGOnegramTranslator languageCodes];
        NSMutableArray *options = [[NSMutableArray alloc] initWithObjects:TGLocalized(@"OnegramSettings.TranslateTargetApp"), nil];
        for (NSString *code in codes)
            [options addObject:[TGOnegramTranslator displayNameForLanguage:code]];
        NSString *current = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorTargetLanguage];
        NSUInteger index = [codes indexOfObject:current];
        [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramSettings.TranslateTarget") options:options selectedIndex:current.length == 0 || index == NSNotFound ? 0 : (NSInteger)index + 1 footer:nil completion:^(NSInteger selected)
        {
            [TGOnegramSettings setString:selected <= 0 ? @"" : codes[(NSUInteger)selected - 1] forKey:TGOnegramSettingTranslatorTargetLanguage];
        }];
    }];
}

- (TGOnegramActionCollectionItem *)outgoingLanguageItem
{
    __weak TGOnegramTranslatorSettingsController *weakSelf = self;
    NSString *outgoing = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorOutgoingLanguage];
    return [self actionWithTitle:TGLocalized(@"OnegramSettings.TranslateOutgoing") variant:[TGOnegramTranslator displayNameForLanguage:outgoing.length != 0 ? outgoing : @"en"] description:TGLocalized(@"OnegramSettings.TranslateOutgoingInfo") pressed:^
    {
        __strong TGOnegramTranslatorSettingsController *strongSelf = weakSelf;
        NSArray *codes = [TGOnegramTranslator languageCodes];
        NSMutableArray *options = [[NSMutableArray alloc] init];
        for (NSString *code in codes)
            [options addObject:[TGOnegramTranslator displayNameForLanguage:code]];
        NSUInteger index = [codes indexOfObject:[TGOnegramSettings stringForKey:TGOnegramSettingTranslatorOutgoingLanguage]];
        [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramSettings.TranslateOutgoing") options:options selectedIndex:index == NSNotFound ? -1 : (NSInteger)index footer:nil completion:^(NSInteger selected)
        {
            if (selected >= 0 && selected < (NSInteger)codes.count)
                [TGOnegramSettings setString:codes[(NSUInteger)selected] forKey:TGOnegramSettingTranslatorOutgoingLanguage];
        }];
    }];
}

- (TGOnegramActionCollectionItem *)skippedLanguagesItem
{
    __weak TGOnegramTranslatorSettingsController *weakSelf = self;
    NSArray *skipped = [TGOnegramSettings arrayForKey:TGOnegramSettingTranslatorSkipLanguages];
    return [self actionWithTitle:TGLocalized(@"OnegramSettings.TranslateSkip") variant:skipped.count == 0 ? TGLocalized(@"OnegramSettings.None") : [[NSString alloc] initWithFormat:@"%d", (int)skipped.count] description:TGLocalized(@"OnegramSettings.TranslateSkipInfo") pressed:^
    {
        __strong TGOnegramTranslatorSettingsController *strongSelf = weakSelf;
        NSArray *codes = [TGOnegramTranslator languageCodes];
        NSMutableArray *options = [[NSMutableArray alloc] init];
        NSMutableIndexSet *selected = [[NSMutableIndexSet alloc] init];
        NSArray *current = [TGOnegramSettings arrayForKey:TGOnegramSettingTranslatorSkipLanguages];
        [codes enumerateObjectsUsingBlock:^(NSString *code, NSUInteger index, __unused BOOL *stop)
        {
            [options addObject:[TGOnegramTranslator displayNameForLanguage:code]];
            if ([current containsObject:code])
                [selected addIndex:index];
        }];
        [strongSelf pushMultipleChoiceWithTitle:TGLocalized(@"OnegramSettings.TranslateSkip") options:options selectedIndices:selected footer:TGLocalized(@"OnegramSettings.TranslateSkipInfo") completion:^(NSIndexSet *indices)
        {
            NSMutableArray *values = [[NSMutableArray alloc] init];
            [indices enumerateIndexesUsingBlock:^(NSUInteger index, __unused BOOL *stop)
            {
                [values addObject:codes[index]];
            }];
            [TGOnegramSettings setArray:values forKey:TGOnegramSettingTranslatorSkipLanguages];
        }];
    }];
}

- (TGCollectionMenuSection *)translatorSection
{
    __weak TGOnegramTranslatorSettingsController *weakSelf = self;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.TranslateButton") key:TGOnegramSettingTranslatorShowButton description:TGLocalized(@"OnegramSettings.TranslateButtonInfo")]];
    [items addObject:[self choiceWithTitle:TGLocalized(@"OnegramSettings.TranslateProvider") key:TGOnegramSettingTranslatorProvider options:[TGOnegramTranslator providerTitles] description:TGLocalized(@"OnegramSettings.TranslateProviderInfo")]];
    [items addObject:[self targetLanguageItem]];
    [items addObject:[self outgoingLanguageItem]];
    [items addObject:[self skippedLanguagesItem]];

    NSUInteger cachedTranslations = [TGOnegramTranslator cachedTranslationsCount];
    [items addObject:[self actionWithTitle:TGLocalized(@"OnegramTranslator.ClearCache") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)cachedTranslations] description:TGLocalized(@"OnegramTranslator.ClearCacheInfo") pressed:^
    {
        [TGOnegramTranslator clearCache];
        [weakSelf rebuild];
    }]];

    TGOnegramTranslatorProvider provider = (TGOnegramTranslatorProvider)[TGOnegramSettings integerForKey:TGOnegramSettingTranslatorProvider];
    if (provider == TGOnegramTranslatorProviderDeepL)
        [items addObject:[self secretItemWithTitle:TGLocalized(@"OnegramSettings.TranslateKey") key:TGOnegramSecretTranslatorDeepLKey storedVariant:TGLocalized(@"OnegramSettings.KeySet") missingVariant:TGLocalized(@"OnegramSettings.KeyMissing") description:TGLocalized(@"OnegramSettings.TranslateKeyInfo") placeholder:TGLocalized(@"OnegramSettings.TranslateKeyPlaceholder") footer:TGLocalized(@"OnegramSettings.TranslateKeyDeepLInfo")]];
    return [self sectionWithHeader:nil items:items footer:nil];
}

- (TGCollectionMenuSection *)artificialIntelligenceSection
{
    __weak TGOnegramTranslatorSettingsController *weakSelf = self;
    NSString *endpoint = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorLLMEndpoint];
    NSString *model = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorLLMModel];
    NSString *prompt = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorLLMPrompt];

    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[self secretItemWithTitle:TGLocalized(@"OnegramSettings.TranslateKey") key:TGOnegramSecretTranslatorLLMKey storedVariant:TGLocalized(@"OnegramSettings.KeySet") missingVariant:TGLocalized(@"OnegramSettings.KeyMissing") description:TGLocalized(@"OnegramSettings.TranslateKeyInfo") placeholder:TGLocalized(@"OnegramSettings.TranslateKeyPlaceholder") footer:TGLocalized(@"OnegramSettings.TranslateKeyLLMInfo")]];
    [items addObject:[self textItemWithTitle:TGLocalized(@"OnegramSettings.TranslateEndpoint") key:TGOnegramSettingTranslatorLLMEndpoint variant:[[NSURL URLWithString:endpoint] host] ?: @"" description:TGLocalized(@"OnegramSettings.TranslateEndpointInfo") placeholder:@"https://api.openai.com/v1" footer:TGLocalized(@"OnegramSettings.TranslateEndpointInfo") emptyText:TGOnegramEmptyTextIsIgnored]];
    [items addObject:[self textItemWithTitle:TGLocalized(@"OnegramSettings.TranslateModel") key:TGOnegramSettingTranslatorLLMModel variant:model description:nil placeholder:@"gpt-4o-mini" footer:nil emptyText:TGOnegramEmptyTextIsIgnored]];
    [items addObject:[self textItemWithTitle:TGLocalized(@"OnegramAI.TranslationPrompt") key:TGOnegramSettingTranslatorLLMPrompt variant:prompt.length == 0 ? TGLocalized(@"OnegramAI.Default") : TGLocalized(@"OnegramAI.Custom") description:TGLocalized(@"OnegramAI.TranslationPromptInfo") placeholder:@"Translate into {language} as a native speaker would…" footer:TGLocalized(@"OnegramAI.TranslationPromptInfo") emptyText:TGOnegramEmptyTextIsStored]];
    [items addObject:[self actionWithTitle:TGLocalized(@"OnegramAI.Chat") variant:nil pressed:^
    {
        __strong TGOnegramTranslatorSettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (![TGOnegramAI isConfigured])
        {
            TGOnegramShowMessage(TGLocalized(@"OnegramAI.NotConfigured"));
            return;
        }
        TGOnegramAIChatController *controller = [[TGOnegramAIChatController alloc] init];
        controller.presentation = strongSelf.presentation;
        [strongSelf.navigationController pushViewController:controller animated:true];
    }]];
    [items addObject:[self actionWithTitle:TGLocalized(@"OnegramAI.Roles") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[TGOnegramAI roles].count] pressed:^
    {
        __strong TGOnegramTranslatorSettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGOnegramAIRolesController *controller = [[TGOnegramAIRolesController alloc] init];
        controller.presentation = strongSelf.presentation;
        [strongSelf.navigationController pushViewController:controller animated:true];
    }]];
    return [self sectionWithHeader:TGLocalized(@"OnegramAI.Header") items:items footer:TGLocalized(@"OnegramAI.Info")];
}

- (NSArray *)buildSections
{
    return @[[self translatorSection], [self artificialIntelligenceSection]];
}

@end

@implementation TGOnegramChatListSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramSettings.ChatList")];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key isEqualToString:TGOnegramSettingChatListTitleMode] || [key isEqualToString:TGOnegramSettingChatListCustomTitle];
}

- (NSArray *)buildSections
{
    __weak TGOnegramChatListSettingsController *weakSelf = self;
    NSArray *titleOptions = @[TGLocalized(@"OnegramSettings.ChatListTitleChats"), TGLocalized(@"OnegramSettings.ChatListTitleUsername"), TGLocalized(@"OnegramSettings.ChatListTitleName"), TGLocalized(@"OnegramSettings.ChatListTitleCustom")];
    NSInteger titleMode = [TGOnegramSettings integerForKey:TGOnegramSettingChatListTitleMode];
    NSString *custom = [TGOnegramSettings stringForKey:TGOnegramSettingChatListCustomTitle];
    TGOnegramActionCollectionItem *titleItem = [self choiceWithTitle:TGLocalized(@"OnegramSettings.ChatListTitle") key:TGOnegramSettingChatListTitleMode options:titleOptions description:TGLocalized(@"OnegramSettings.ChatListTitleInfo")];
    NSMutableArray *headerItems = [[NSMutableArray alloc] initWithObjects:titleItem, nil];
    if (titleMode == 3)
    {
        [headerItems addObject:[self actionWithTitle:TGLocalized(@"OnegramSettings.ChatListTitleText") variant:custom.length != 0 ? custom : TGLocalized(@"OnegramSettings.KeyMissing") pressed:^
        {
            __strong TGOnegramChatListSettingsController *strongSelf = weakSelf;
            [strongSelf pushTextInputWithTitle:TGLocalized(@"OnegramSettings.ChatListTitleText") text:[TGOnegramSettings stringForKey:TGOnegramSettingChatListCustomTitle] placeholder:TGLocalized(@"OnegramSettings.ChatListTitlePlaceholder") secure:false footer:nil completion:^(NSString *text)
            {
                [TGOnegramSettings setString:text forKey:TGOnegramSettingChatListCustomTitle];
            }];
        }]];
    }
    [headerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.ChatListHideSearch") key:TGOnegramSettingChatListHideSearch description:TGLocalized(@"OnegramSettings.ChatListHideSearchInfo")]];
    [headerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.ChatListHideAllChats") key:TGOnegramSettingChatListHideAllChatsTab description:TGLocalized(@"OnegramSettings.ChatListHideAllChatsInfo")]];
    [headerItems addObject:[self choiceWithTitle:TGLocalized(@"OnegramSettings.FolderTabStyle") key:TGOnegramSettingChatListFolderTabStyle options:@[TGLocalized(@"OnegramSettings.FolderTabStyleTitle"), TGLocalized(@"OnegramSettings.FolderTabStyleBoth"), TGLocalized(@"OnegramSettings.FolderTabStyleIcon")] description:TGLocalized(@"OnegramSettings.FolderTabStyleInfo")]];
    [headerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.FolderTabsBottom") key:TGOnegramSettingChatListFolderTabsBottom description:TGLocalized(@"OnegramSettings.FolderTabsBottomInfo")]];
    [headerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.ChatListFolderCounters") key:TGOnegramSettingChatListFolderCounters description:TGLocalized(@"OnegramSettings.ChatListFolderCountersInfo")]];
    [headerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.FolderExplicitCounters") key:TGOnegramSettingChatListFolderExplicitCounters description:TGLocalized(@"OnegramSettings.FolderExplicitCountersInfo")]];

    return @[
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.ChatListView") items:@[
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ChatListCompact") key:TGOnegramSettingChatListCompact description:TGLocalized(@"OnegramSettings.ChatListCompactInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ChatListThreeLines") key:TGOnegramSettingChatListThreeLines description:TGLocalized(@"OnegramSettings.ChatListThreeLinesInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ChatListHideStories") key:TGOnegramSettingChatListHideStories description:TGLocalized(@"OnegramSettings.ChatListHideStoriesInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ChatListOnlineDot") key:TGOnegramSettingChatListOnlineDot description:TGLocalized(@"OnegramSettings.ChatListOnlineDotInfo")]
        ] footer:nil],
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.ChatListHeader") items:headerItems footer:nil],
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.Archive") items:@[
            [self switchWithTitle:TGLocalized(@"OnegramSettings.HideArchive") key:TGOnegramSettingGeneralHideArchive description:TGLocalized(@"OnegramSettings.HideArchiveInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.DisableUnarchiveSwipe") key:TGOnegramSettingGeneralDisableUnarchiveSwipe description:TGLocalized(@"OnegramSettings.DisableUnarchiveSwipeInfo")]
        ] footer:nil],
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.SwipeActions") items:@[
            [self switchWithTitle:TGLocalized(@"DialogList.Pin") key:TGOnegramSettingSwipePin],
            [self switchWithTitle:TGLocalized(@"Conversation.Mute") key:TGOnegramSettingSwipeMute],
            [self switchWithTitle:TGLocalized(@"DialogList.Read") key:TGOnegramSettingSwipeRead],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.SwipeArchive") key:TGOnegramSettingSwipeArchive]
        ] footer:TGLocalized(@"OnegramSettings.SwipeActionsInfo")],
        [self sectionWithHeader:nil items:@[
            [self actionWithTitle:TGLocalized(@"OnegramSettings.ReadAllChats") variant:nil pressed:^
            {
                __strong TGOnegramChatListSettingsController *strongSelf = weakSelf;
                [strongSelf readAllChatsPressed];
            }]
        ] footer:TGLocalized(@"OnegramSettings.ReadAllChatsInfo")]
    ];
}

- (void)readAllChatsPressed
{
    [TGDatabaseInstance() loadUnreadConversationListFromDate:0 limit:100000 completion:^(NSArray *result)
    {
        NSMutableArray *conversations = [[NSMutableArray alloc] init];
        for (TGConversation *conversation in result)
        {
            if (conversation.unreadCount > 0 || conversation.unreadMark || conversation.unreadMentionCount > 0)
                [conversations addObject:conversation];
        }
        TGDispatchOnMainThread(^
        {
            if (conversations.count == 0)
            {
                TGOnegramShowMessage(TGLocalized(@"OnegramSettings.ReadAllChatsNothing"));
                return;
            }
            NSString *message = [effectiveLocalization() getPluralized:@"OnegramSettings.ReadAllChatsConfirmation" count:(int32_t)conversations.count];
            [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
            {
                if (!okButtonPressed)
                    return;
                NSMutableArray *requests = [[NSMutableArray alloc] initWithCapacity:conversations.count];
                for (TGConversation *conversation in conversations)
                {
                    [requests addObject:[TGReadPeerMessagesRequest interactiveRequestWithPeerId:conversation.conversationId]];
                    if (conversation.unreadMentionCount > 0)
                        [[TGDownloadMessagesSignal clearUnseenMentions:conversation.conversationId] startWithNext:nil];
                }
                [TGDatabaseInstance() transactionReadHistoryForPeerIds:requests];
            }];
        });
    }];
}

@end

static TGDocumentMediaAttachment *TGOnegramPreviewSticker(void)
{
    NSString *path = [[NSBundle mainBundle] pathForResource:@"OnegramPreviewSticker" ofType:@"tgs"];
    if (path.length == 0)
        return nil;
    TGDocumentMediaAttachment *document = [[TGDocumentMediaAttachment alloc] init];
    document.localDocumentId = 0x4f6e6567726d01LL;
    document.mimeType = @"application/x-tgsticker";
    document.documentUri = [[NSURL fileURLWithPath:path] absoluteString];
    document.attributes = @[
        [[TGDocumentAttributeFilename alloc] initWithFilename:@"OnegramPreviewSticker.tgs"],
        [[TGDocumentAttributeImageSize alloc] initWithSize:CGSizeMake(512.0f, 512.0f)],
        [[TGDocumentAttributeSticker alloc] initWithAlt:@"\U0001F44B" packReference:nil mask:nil]
    ];
    return document;
}

static TGMessage *TGOnegramPreviewMessage(int32_t mid, int32_t fromUid, bool outgoing, NSString *text, int32_t minutes)
{
    TGMessage *message = [[TGMessage alloc] init];
    message.mid = mid;
    message.fromUid = fromUid;
    message.outgoing = outgoing;
    message.text = text;
    message.date = 60 * minutes;
    message.deliveryState = TGMessageDeliveryStateDelivered;
    return message;
}

@implementation TGOnegramMessagesSettingsController

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramSettings.Messages")];
    if (self != nil)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(offlineSpeechModelChanged:) name:TGOnegramOfflineSpeechModelDidChangeNotification object:nil];
    return self;
}

- (void)offlineSpeechModelChanged:(NSNotification *)__unused notification
{
    if ([TGOnegramSettings integerForKey:TGOnegramSettingTranscriptionProvider] == TGVoiceTranscriptionProviderOffline)
        [self rebuild];
}

- (NSString *)offlineSpeechModelVariant
{
    TGOnegramOfflineSpeech *engine = [TGOnegramOfflineSpeech sharedInstance];
    switch ([engine modelState])
    {
        case TGOnegramOfflineSpeechModelStateInstalled:
            return TGLocalized(@"OnegramSettings.TranscriptionOfflineModelInstalled");
        case TGOnegramOfflineSpeechModelStateDownloading:
            return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramSettings.TranscriptionOfflineModelDownloading"), (int)lrintf([engine downloadProgress] * 100.0f)];
        case TGOnegramOfflineSpeechModelStateNotInstalled:
            break;
    }
    return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramSettings.TranscriptionOfflineModelDownload"), (int)(([engine modelDownloadSize] + 512 * 1024) / (1024 * 1024))];
}

- (void)offlineSpeechModelPressed
{
    TGOnegramOfflineSpeech *engine = [TGOnegramOfflineSpeech sharedInstance];
    switch ([engine modelState])
    {
        case TGOnegramOfflineSpeechModelStateNotInstalled:
            [engine downloadModel];
            break;
        case TGOnegramOfflineSpeechModelStateDownloading:
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramSettings.TranscriptionOfflineModelCancelConfirm") cancelButtonTitle:TGLocalized(@"Common.No") okButtonTitle:TGLocalized(@"Common.Yes") completionBlock:^(bool okButtonPressed)
            {
                if (okButtonPressed)
                    [[TGOnegramOfflineSpeech sharedInstance] cancelDownload];
            }];
            break;
        case TGOnegramOfflineSpeechModelStateInstalled:
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramSettings.TranscriptionOfflineModelDeleteConfirm") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.Delete") completionBlock:^(bool okButtonPressed)
            {
                if (okButtonPressed)
                    [[TGOnegramOfflineSpeech sharedInstance] removeModel];
            }];
            break;
    }
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key isEqualToString:TGOnegramSettingMessagesDoubleTapIncoming] || [key isEqualToString:TGOnegramSettingMessagesDoubleTapOutgoing] || [key isEqualToString:TGOnegramSettingMessagesQuickReaction] || [key isEqualToString:TGOnegramSettingGeneralNewChats] || [key isEqualToString:TGOnegramSettingGeneralMessageMenuStyle] || [key isEqualToString:TGOnegramSettingGeneralMessageMenuTelegramDesign] || [key isEqualToString:TGOnegramSettingPlayerMaterial] || [key isEqualToString:TGOnegramSettingMediaRoundCameraRemember] || [key isEqualToString:TGOnegramSettingMessagesTranscribeButton] || [key hasPrefix:@"Onegram.Transcription."];
}

- (void)chooseQuickReaction
{
    TLRPCmessages_fetchReactionCatalog_manual *request = [[TLRPCmessages_fetchReactionCatalog_manual alloc] init];
    request.hashValue = 0;
    __weak TGOnegramMessagesSettingsController *weakSelf = self;
    [[[[TGTelegramNetworking instance] requestSignal:request] deliverOn:[SQueue mainQueue]] startWithNext:^(TLReactionCatalog_manual *result)
    {
        TGOnegramMessagesSettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSArray *emojis = [result isKindOfClass:[TLReactionCatalog_manual class]] ? result.activeEmojis : nil;
        if (emojis.count == 0)
        {
            TGOnegramShowMessage(TGLocalized(@"OnegramSettings.ReactionsLoadFailed"));
            return;
        }
        NSString *preferred = [TGOnegramSettings stringForKey:TGOnegramSettingMessagesQuickReaction];
        NSUInteger selected = [emojis indexOfObject:preferred];
        [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramSettings.QuickReaction") options:emojis selectedIndex:selected == NSNotFound ? -1 : (NSInteger)selected footer:TGLocalized(@"OnegramSettings.QuickReactionInfo") completion:^(NSInteger index)
        {
            if (index < 0 || index >= (NSInteger)emojis.count)
                return;
            NSString *reaction = emojis[(NSUInteger)index];
            TLRPCmessages_setDefaultReaction_manual *setRequest = [[TLRPCmessages_setDefaultReaction_manual alloc] init];
            setRequest.reaction = reaction;
            [[[[TGTelegramNetworking instance] requestSignal:setRequest] deliverOn:[SQueue mainQueue]] startWithNext:^(TLBool *result)
            {
                if ([result boolValue])
                    [TGOnegramSettings setString:reaction forKey:TGOnegramSettingMessagesQuickReaction];
                else
                    TGOnegramShowMessage(TGLocalized(@"OnegramSettings.QuickReactionSaveFailed"));
            } error:^(__unused id error)
            {
                TGOnegramShowMessage(TGLocalized(@"OnegramSettings.QuickReactionSaveFailed"));
            } completed:nil];
        }];
    } error:^(__unused id error)
    {
        if (weakSelf != nil)
            TGOnegramShowMessage(TGLocalized(@"OnegramSettings.ReactionsLoadFailed"));
    } completed:nil];
}

- (NSArray *)doubleTapTitlesForOutgoing:(bool)outgoing
{
    bool newChats = [TGOnegramSettings boolForKey:TGOnegramSettingGeneralNewChats];
    NSMutableArray *titles = [[NSMutableArray alloc] init];
    for (NSString *action in TGOnegramDoubleTapActions(outgoing))
        [titles addObject:newChats && [action isEqualToString:@"none"] ? TGLocalized(@"OnegramSettings.QuickReaction") : TGOnegramDoubleTapTitle(action)];
    return titles;
}

- (TGCollectionMenuSection *)menuBehaviorSection
{
    bool newChats = [TGOnegramSettings boolForKey:TGOnegramSettingGeneralNewChats];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.NewChats") key:TGOnegramSettingGeneralNewChats description:TGLocalized(@"OnegramSettings.NewChatsInfo")]];
    if (newChats && ![TGPresentation materialStyle])
        [items addObject:[self choiceWithTitle:TGLocalized(@"OnegramSettings.MessageMenuStyle") key:TGOnegramSettingGeneralMessageMenuStyle options:@[TGLocalized(@"OnegramSettings.MessageMenuStyleIOS"), TGLocalized(@"OnegramSettings.MessageMenuStyleAndroid")] description:TGLocalized(@"OnegramSettings.MessageMenuStyleInfo")]];
    if (newChats && [TGMessageContextMenu currentStyle] == TGMessageContextMenuStyleIOS)
        [items addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.MessageMenuTelegramDesign") key:TGOnegramSettingGeneralMessageMenuTelegramDesign description:TGLocalized(@"OnegramSettings.MessageMenuTelegramDesignInfo")]];

    TGMessageMenuPreviewCollectionItem *menuPreview = [[TGMessageMenuPreviewCollectionItem alloc] init];
    menuPreview.menuScale = (CGFloat)[TGOnegramSettings integerForKey:TGOnegramSettingMessagesMenuScale] / 100.0f;
    __weak TGMessageMenuPreviewCollectionItem *weakMenuPreview = menuPreview;
    TGOnegramSliderCollectionItem *menuSize = [self sliderWithTitle:TGLocalized(@"OnegramSettings.MenuSize") key:TGOnegramSettingMessagesMenuScale minimumValue:70 maximumValue:130 formatter:TGOnegramPercentFormatter];
    menuSize.step = 5;
    menuSize.valueChanged = ^(NSInteger value)
    {
        weakMenuPreview.menuScale = (CGFloat)value / 100.0f;
    };
    [items addObjectsFromArray:@[menuPreview, menuSize]];
    return [self sectionWithHeader:TGLocalized(@"OnegramSettings.MessageMenu") items:items footer:TGLocalized(@"OnegramSettings.MenuSizeInfo")];
}

- (NSArray *)menuItemsWithIdentifiers:(NSArray *)identifiers key:(NSString *)key listedWhenEnabled:(bool)listedWhenEnabled
{
    NSArray *listedIdentifiers = [TGOnegramSettings arrayForKey:key];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (NSString *identifier in identifiers)
    {
        bool listed = [listedIdentifiers containsObject:identifier];
        [items addObject:[self switchWithTitle:TGOnegramMenuActionTitle(identifier) value:listed == listedWhenEnabled toggled:^(bool value)
        {
            NSMutableArray *updated = [[TGOnegramSettings arrayForKey:key] mutableCopy];
            [updated removeObject:identifier];
            if (value == listedWhenEnabled)
                [updated addObject:identifier];
            [TGOnegramSettings setArray:updated forKey:key];
        }]];
    }
    return items;
}

- (TGCollectionMenuSection *)behaviorSection
{
    return [self sectionWithHeader:nil items:@[
        [self choiceWithTitle:TGLocalized(@"OnegramSettings.SwipeAction") key:TGOnegramSettingMessagesSwipeAction options:@[TGLocalized(@"OnegramSettings.SwipeActionReply"), TGLocalized(@"OnegramSettings.SwipeActionForward"), TGLocalized(@"OnegramSettings.SwipeActionBookmark"), TGLocalized(@"OnegramSettings.SwipeActionCopy")] description:TGLocalized(@"OnegramSettings.SwipeActionInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.EmojiHints") key:TGOnegramSettingMessagesEmojiHints description:TGLocalized(@"OnegramSettings.EmojiHintsInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.RememberPressedButtons") key:TGOnegramSettingMessagesRememberPressedButtons description:TGLocalized(@"OnegramSettings.RememberPressedButtonsInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.SlowmodeAutoSend") key:TGOnegramSettingMessagesSlowmodeAutoSend description:TGLocalized(@"OnegramSettings.SlowmodeAutoSendInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.FactCheckInline") key:TGOnegramSettingMessagesFactCheckInline description:TGLocalized(@"OnegramSettings.FactCheckInlineInfo")],
        [self choiceWithTitle:TGLocalized(@"OnegramChannel.BottomButton") key:TGOnegramSettingChannelBottomButton options:@[TGLocalized(@"OnegramChannel.BottomMute"), TGLocalized(@"OnegramChannel.BottomDiscuss"), TGLocalized(@"OnegramChannel.BottomSearch"), TGLocalized(@"OnegramChannel.BottomShare")] description:TGLocalized(@"OnegramChannel.BottomButtonInfo")]
    ] footer:nil];
}

- (TGCollectionMenuSection *)doubleTapSection
{
    __weak TGOnegramMessagesSettingsController *weakSelf = self;
    return [self sectionWithHeader:TGLocalized(@"OnegramSettings.DoubleTap") items:@[
        [self choiceWithTitle:TGLocalized(@"OnegramSettings.DoubleTapIncoming") key:TGOnegramSettingMessagesDoubleTapIncoming options:[self doubleTapTitlesForOutgoing:false]],
        [self choiceWithTitle:TGLocalized(@"OnegramSettings.DoubleTapOutgoing") key:TGOnegramSettingMessagesDoubleTapOutgoing options:[self doubleTapTitlesForOutgoing:true]],
        [self actionWithTitle:TGLocalized(@"OnegramSettings.QuickReaction") variant:[TGOnegramSettings stringForKey:TGOnegramSettingMessagesQuickReaction] description:TGLocalized(@"OnegramSettings.QuickReactionInfo") pressed:^
        {
            [weakSelf chooseQuickReaction];
        }]
    ] footer:TGLocalized(@"OnegramSettings.DoubleTapInfo")];
}

- (TGCollectionMenuSection *)hiddenReactionsSection
{
    return [self sectionWithHeader:TGLocalized(@"OnegramSettings.HideReactions") items:@[
        [self switchWithTitle:TGLocalized(@"OnegramSettings.HideReactionsPrivate") key:TGOnegramSettingMessagesHideReactionsPrivate],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.HideReactionsGroups") key:TGOnegramSettingMessagesHideReactionsGroups],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.HideReactionsChannels") key:TGOnegramSettingMessagesHideReactionsChannels]
    ] footer:TGLocalized(@"OnegramSettings.HideReactionsInfo")];
}

- (TGCollectionMenuSection *)sendingSection
{
    return [self sectionWithHeader:TGLocalized(@"OnegramSettings.Sending") items:@[
        [self switchWithTitle:TGLocalized(@"OnegramSettings.NoLinkPreview") key:TGOnegramSettingMessagesNoLinkPreview description:TGLocalized(@"OnegramSettings.NoLinkPreviewInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.HDPhotos") key:TGOnegramSettingMessagesHDPhotos description:TGLocalized(@"OnegramSettings.HDPhotosInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.HideKeyboardOnScroll") key:TGOnegramSettingMessagesHideKeyboardOnScroll],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.DeleteForMe") key:TGOnegramSettingMessagesDeleteForMe description:TGLocalized(@"OnegramSettings.DeleteForMeInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.ForwardNoAuthor") key:TGOnegramSettingMessagesForwardNoAuthor description:TGLocalized(@"OnegramSettings.ForwardNoAuthorInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.ForwardNoCaption") key:TGOnegramSettingMessagesForwardNoCaption description:TGLocalized(@"OnegramSettings.ForwardNoCaptionInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.CleanLinks") key:TGOnegramSettingMessagesCleanLinks description:TGLocalized(@"OnegramSettings.CleanLinksInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.CommaAfterMention") key:TGOnegramSettingMessagesCommaAfterMention description:TGLocalized(@"OnegramSettings.CommaAfterMentionInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.DustDelete") key:TGOnegramSettingMessagesDustDelete description:TGLocalized(@"OnegramSettings.DustDeleteInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.SendWithReturn") key:TGOnegramSettingInputSendWithReturn description:TGLocalized(@"OnegramSettings.SendWithReturnInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.HideSendAs") key:TGOnegramSettingInputHideSendAs description:TGLocalized(@"OnegramSettings.HideSendAsInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.InlineCalculator") key:TGOnegramSettingInputCalculator description:TGLocalized(@"OnegramSettings.InlineCalculatorInfo")]
    ] footer:nil];
}

- (TGCollectionMenuSection *)playbackSection
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    if ([TGPresentation materialStyleAvailable])
    {
        [items addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.MaterialPlayer") key:TGOnegramSettingPlayerMaterial description:TGLocalized(@"OnegramSettings.MaterialPlayerInfo")]];
        if ([TGOnegramSettings boolForKey:TGOnegramSettingPlayerMaterial])
            [items addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.MaterialMiniPlayer") key:TGOnegramSettingPlayerMaterialMini description:TGLocalized(@"OnegramSettings.MaterialMiniPlayerInfo")]];
    }
    TGOnegramActionCollectionItem *roundCameraItem = [self choiceWithTitle:TGLocalized(@"OnegramSettings.RoundCamera") key:TGOnegramSettingMediaRoundCamera options:@[TGLocalized(@"OnegramSettings.RoundCameraFront"), TGLocalized(@"OnegramSettings.RoundCameraBack")] description:TGLocalized(@"OnegramSettings.RoundCameraInfo")];
    roundCameraItem.enabled = ![TGOnegramSettings boolForKey:TGOnegramSettingMediaRoundCameraRemember];
    [items addObjectsFromArray:@[
        [self switchWithTitle:TGLocalized(@"OnegramSettings.PauseVoiceOnMinimize") key:TGOnegramSettingMessagesPauseVoiceOnMinimize description:TGLocalized(@"OnegramSettings.PauseVoiceOnMinimizeInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.PauseRoundOnMinimize") key:TGOnegramSettingMessagesPauseRoundOnMinimize description:TGLocalized(@"OnegramSettings.PauseRoundOnMinimizeInfo")],
        roundCameraItem,
        [self switchWithTitle:TGLocalized(@"OnegramSettings.RoundCameraRemember") key:TGOnegramSettingMediaRoundCameraRemember description:TGLocalized(@"OnegramSettings.RoundCameraRememberInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.PauseVideoOnMinimize") key:TGOnegramSettingMediaPauseVideoOnMinimize description:TGLocalized(@"OnegramSettings.PauseVideoOnMinimizeInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.VideoStartMuted") key:TGOnegramSettingMediaVideoStartMuted description:TGLocalized(@"OnegramSettings.VideoStartMutedInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.VideoAutoPiP") key:TGOnegramSettingMediaVideoAutoPiP description:TGLocalized(@"OnegramSettings.VideoAutoPiPInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.PiPSwipe") key:TGOnegramSettingMediaPiPSwipe description:TGLocalized(@"OnegramSettings.PiPSwipeInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.FasterTransfers") key:TGOnegramSettingMediaFasterTransfers description:TGLocalized(@"OnegramSettings.FasterTransfersInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.PreservePitch") key:TGOnegramSettingPlayerPreservePitch description:TGLocalized(@"OnegramSettings.PreservePitchInfo")],
        [self choiceWithTitle:TGLocalized(@"OnegramSettings.SeekInterval") key:TGOnegramSettingMediaSeekInterval options:@[@"5 s", @"10 s", @"15 s", @"30 s"] description:TGLocalized(@"OnegramSettings.SeekIntervalInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.NoAutoNextVoice") key:TGOnegramSettingMessagesNoAutoNextVoice description:TGLocalized(@"OnegramSettings.NoAutoNextVoiceInfo")],
        [self switchWithTitle:TGLocalized(@"OnegramSettings.TranscribeButton") key:TGOnegramSettingMessagesTranscribeButton description:TGLocalized(@"OnegramSettings.TranscribeButtonInfo")]
    ]];
    TGOnegramSliderCollectionItem *crossfadeItem = [self sliderWithTitle:TGLocalized(@"OnegramSettings.Crossfade") key:TGOnegramSettingPlayerCrossfade minimumValue:0 maximumValue:12 formatter:^NSString *(NSInteger value)
    {
        return value == 0 ? TGLocalized(@"OnegramSettings.CrossfadeOff") : [NSString stringWithFormat:TGLocalized(@"OnegramSettings.CrossfadeSeconds"), (int)value];
    }];
    crossfadeItem.step = 1;
    [items addObject:crossfadeItem];
    [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"OnegramSettings.CrossfadeInfo")]];
    if ([TGOnegramPitchShifter isAvailable])
    {
        TGOnegramSliderCollectionItem *pitchItem = [self sliderWithTitle:TGLocalized(@"OnegramSettings.PlayerPitch") key:TGOnegramSettingPlayerPitch minimumValue:-12 maximumValue:12 formatter:^NSString *(NSInteger value)
        {
            return value == 0 ? @"0" : [NSString stringWithFormat:@"%+ld", (long)value];
        }];
        pitchItem.step = 1;
        [items addObject:pitchItem];
        [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"OnegramSettings.PlayerPitchInfo")]];
    }
    if ([TGOnegramSettings boolForKey:TGOnegramSettingMessagesTranscribeButton])
        [items addObjectsFromArray:[self transcriptionItems]];
    return [self sectionWithHeader:TGLocalized(@"OnegramSettings.Playback") items:items footer:nil];
}

- (NSArray *)transcriptionItems
{
    NSMutableArray *items = [[NSMutableArray alloc] initWithObjects:[self transcriptionProviderItem], nil];
    NSInteger provider = [TGOnegramSettings integerForKey:TGOnegramSettingTranscriptionProvider];
    if (provider == TGVoiceTranscriptionProviderOffline)
        [items addObject:[self offlineSpeechModelItem]];
    else if (provider == TGVoiceTranscriptionProviderDevice && [TGOnegramSpeechRecognizer deviceRecognitionAvailable])
        [items addObjectsFromArray:[self deviceTranscriptionItems]];
    else if (provider == TGVoiceTranscriptionProviderService)
        [items addObjectsFromArray:[self serviceTranscriptionItems]];
    return items;
}

- (TGOnegramActionCollectionItem *)transcriptionProviderItem
{
    NSMutableArray *providerValues = [[NSMutableArray alloc] initWithObjects:@(TGVoiceTranscriptionProviderTelegram), @(TGVoiceTranscriptionProviderService), nil];
    NSMutableArray *providerTitles = [[NSMutableArray alloc] initWithObjects:@"Telegram", TGLocalized(@"OnegramSettings.TranscriptionProviderService"), nil];
    if ([TGOnegramSpeechRecognizer deviceRecognitionAvailable])
    {
        [providerValues addObject:@(TGVoiceTranscriptionProviderDevice)];
        [providerTitles addObject:TGLocalized(@"OnegramSettings.TranscriptionProviderDevice")];
    }
    [providerValues addObject:@(TGVoiceTranscriptionProviderOffline)];
    [providerTitles addObject:TGLocalized(@"OnegramSettings.TranscriptionProviderOffline")];
    NSInteger currentProvider = [TGOnegramSettings integerForKey:TGOnegramSettingTranscriptionProvider];
    NSUInteger currentProviderIndex = [providerValues indexOfObject:@(currentProvider)];
    __weak TGOnegramMessagesSettingsController *weakSelf = self;
    return [self actionWithTitle:TGLocalized(@"OnegramSettings.TranscriptionProvider") variant:currentProviderIndex == NSNotFound ? providerTitles[0] : providerTitles[currentProviderIndex] description:TGLocalized(@"OnegramSettings.TranscriptionProviderInfo") pressed:^
    {
        [weakSelf pushChoiceWithTitle:TGLocalized(@"OnegramSettings.TranscriptionProvider") options:providerTitles selectedIndex:currentProviderIndex == NSNotFound ? 0 : (NSInteger)currentProviderIndex footer:TGLocalized(@"OnegramSettings.TranscriptionProviderInfo") completion:^(NSInteger index)
        {
            if (index >= 0 && index < (NSInteger)providerValues.count)
                [TGOnegramSettings setInteger:[providerValues[(NSUInteger)index] integerValue] forKey:TGOnegramSettingTranscriptionProvider];
        }];
    }];
}

- (TGOnegramActionCollectionItem *)offlineSpeechModelItem
{
    __weak TGOnegramMessagesSettingsController *weakSelf = self;
    TGOnegramOfflineSpeech *engine = [TGOnegramOfflineSpeech sharedInstance];
    NSString *offlineInfo = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramSettings.TranscriptionOfflineModelInfo"), TGOnegramLocaleTitle([engine modelLocaleIdentifier])];
    if (![engine deviceSupported])
        offlineInfo = [offlineInfo stringByAppendingFormat:@"\n\n%@", TGLocalized(@"OnegramSettings.TranscriptionOfflineModelMemory")];
    NSString *downloadError = [engine lastDownloadErrorType];
    if (downloadError.length != 0)
        offlineInfo = [offlineInfo stringByAppendingFormat:@"\n\n%@", TGLocalized([@"OnegramSettings.TranscriptionOfflineModelError." stringByAppendingString:downloadError])];
    return [self actionWithTitle:TGLocalized(@"OnegramSettings.TranscriptionOfflineModel") variant:[self offlineSpeechModelVariant] description:offlineInfo pressed:^
    {
        [weakSelf offlineSpeechModelPressed];
    }];
}

- (NSArray *)deviceTranscriptionItems
{
    __weak TGOnegramMessagesSettingsController *weakSelf = self;
    NSString *languageIdentifier = [TGOnegramSettings stringForKey:TGOnegramSettingTranscriptionLanguage];
    NSString *languageTitle = languageIdentifier.length != 0 ? TGOnegramLocaleTitle(languageIdentifier) : TGLocalized(@"OnegramSettings.TranscriptionLanguageAuto");
    TGOnegramActionCollectionItem *languageItem = [self actionWithTitle:TGLocalized(@"OnegramSettings.TranscriptionLanguage") variant:languageTitle pressed:^
    {
        NSArray *identifiers = [TGOnegramSpeechRecognizer supportedLocaleIdentifiers];
        NSMutableArray *options = [[NSMutableArray alloc] initWithObjects:TGLocalized(@"OnegramSettings.TranscriptionLanguageAuto"), nil];
        for (NSString *identifier in identifiers)
            [options addObject:TGOnegramLocaleTitle(identifier)];
        NSUInteger selected = [identifiers indexOfObject:[TGOnegramSettings stringForKey:TGOnegramSettingTranscriptionLanguage]];
        [weakSelf pushChoiceWithTitle:TGLocalized(@"OnegramSettings.TranscriptionLanguage") options:options selectedIndex:selected == NSNotFound ? 0 : (NSInteger)selected + 1 footer:TGLocalized(@"OnegramSettings.TranscriptionDeviceInfo") completion:^(NSInteger index)
        {
            if (index <= 0 || index > (NSInteger)identifiers.count)
                [TGOnegramSettings resetValueForKey:TGOnegramSettingTranscriptionLanguage];
            else
                [TGOnegramSettings setString:identifiers[(NSUInteger)index - 1] forKey:TGOnegramSettingTranscriptionLanguage];
        }];
    }];
    NSString *offlineInfo = TGLocalized(@"OnegramSettings.TranscriptionOfflineOnlyInfo");
    if (![TGOnegramSpeechRecognizer onDeviceRecognitionSupportedForLocaleIdentifier:languageIdentifier])
        offlineInfo = [offlineInfo stringByAppendingFormat:@"\n\n%@", TGLocalized(@"OnegramSettings.TranscriptionOfflineUnavailable")];
    TGSwitchCollectionItem *offlineOnlyItem = [self switchWithTitle:TGLocalized(@"OnegramSettings.TranscriptionOfflineOnly") key:TGOnegramSettingTranscriptionOfflineOnly description:offlineInfo];
    return @[languageItem, offlineOnlyItem];
}

- (NSArray *)serviceTranscriptionItems
{
    NSString *endpoint = [TGOnegramSettings stringForKey:TGOnegramSettingTranscriptionEndpoint];
    NSString *model = [TGOnegramSettings stringForKey:TGOnegramSettingTranscriptionModel];
    return @[
        [self textItemWithTitle:TGLocalized(@"OnegramSettings.TranscriptionEndpoint") key:TGOnegramSettingTranscriptionEndpoint variant:endpoint description:nil placeholder:@"https://api.openai.com/v1" footer:TGLocalized(@"OnegramSettings.TranscriptionEndpointInfo") emptyText:TGOnegramEmptyTextRestoresDefault],
        [self textItemWithTitle:TGLocalized(@"OnegramSettings.TranscriptionModel") key:TGOnegramSettingTranscriptionModel variant:model description:nil placeholder:@"whisper-1" footer:nil emptyText:TGOnegramEmptyTextRestoresDefault],
        [self secretItemWithTitle:TGLocalized(@"OnegramSettings.TranscriptionKey") key:TGOnegramSecretTranscriptionKey storedVariant:TGLocalized(@"OnegramSettings.TranscriptionKeySet") missingVariant:TGLocalized(@"OnegramSettings.None") description:nil placeholder:@"sk-…" footer:TGLocalized(@"OnegramSettings.TranscriptionKeyInfo")]
    ];
}

- (TGCollectionMenuSection *)lastFMSection
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    __weak TGOnegramMessagesSettingsController *weakSelf = self;
    [items addObject:[self actionWithTitle:TGLocalized(@"OnegramLastFM.ApiKey") variant:[TGOnegramLastFM apiKey].length != 0 ? TGLocalized(@"OnegramSettings.TranscriptionKeySet") : TGLocalized(@"OnegramSettings.None") pressed:^
    {
        [weakSelf pushTextInputWithTitle:TGLocalized(@"OnegramLastFM.ApiKey") text:[TGOnegramLastFM apiKey] placeholder:@"API key" secure:false footer:TGLocalized(@"OnegramLastFM.ApiKeyInfo") completion:^(NSString *apiKey)
        {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TGOnegramConsecutiveInputDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
            {
                [weakSelf pushTextInputWithTitle:TGLocalized(@"OnegramLastFM.ApiSecret") text:[TGOnegramLastFM apiSecret] placeholder:@"Shared secret" secure:true footer:TGLocalized(@"OnegramLastFM.ApiKeyInfo") completion:^(NSString *secret)
                {
                    [TGOnegramLastFM setApiKey:apiKey secret:secret];
                    [weakSelf rebuild];
                }];
            });
        }];
    }]];
    if ([TGOnegramLastFM apiKey].length != 0 && [TGOnegramLastFM apiSecret].length != 0)
    {
        if ([TGOnegramLastFM isLoggedIn])
        {
            [items addObject:[self switchWithTitle:TGLocalized(@"OnegramLastFM.Scrobble") key:TGOnegramSettingPlayerLastFMScrobble description:TGLocalized(@"OnegramLastFM.ScrobbleInfo")]];
            [items addObject:[self actionWithTitle:TGLocalized(@"OnegramLastFM.Logout") variant:[TGOnegramLastFM username] pressed:^
            {
                [TGOnegramLastFM logout];
                [weakSelf rebuild];
            }]];
        }
        else if ([TGOnegramTextPrompt available])
        {
            [items addObject:[self actionWithTitle:TGLocalized(@"OnegramLastFM.Login") variant:nil pressed:^
            {
                [weakSelf presentLastFMLogin];
            }]];
        }
    }
    return [self sectionWithHeader:@"LAST.FM" items:items footer:[TGOnegramLastFM isLoggedIn] ? TGLocalized(@"OnegramLastFM.LoggedInInfo") : TGLocalized(@"OnegramLastFM.Info")];
}

- (void)presentLastFMLogin
{
    __weak TGOnegramMessagesSettingsController *weakSelf = self;
    [TGOnegramTextPrompt presentLoginWithTitle:TGLocalized(@"OnegramLastFM.Login") login:[TGOnegramLastFM username] completion:^(NSString *login, NSString *password)
    {
        if (login.length == 0 || password.length == 0)
            return;
        TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
        [progressWindow show:true];
        [[[TGOnegramLastFM loginWithUsername:login password:password] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
        {
            [progressWindow dismiss:true];
            [TGOnegramSettings setBool:true forKey:TGOnegramSettingPlayerLastFMScrobble];
            [(TGOnegramLastFM *)[TGOnegramLastFM instance] start];
            [weakSelf rebuild];
        } error:^(id error)
        {
            [progressWindow dismiss:true];
            TGOnegramShowMessage([error isKindOfClass:[NSString class]] ? error : TGLocalized(@"OnegramLastFM.Failed"));
        } completed:nil];
    }];
}

- (NSArray *)buildSections
{
    return @[
        [self menuBehaviorSection],
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.MessageMenuItems") items:[self menuItemsWithIdentifiers:TGOnegramMenuActionIdentifiers() key:TGOnegramSettingMessagesMenuHiddenActions listedWhenEnabled:false] footer:TGLocalized(@"OnegramSettings.MessageMenuInfo")],
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.MessageMenuExtraItems") items:[self menuItemsWithIdentifiers:TGOnegramMenuExtraActionIdentifiers() key:TGOnegramSettingMessagesMenuExtraActions listedWhenEnabled:true] footer:TGLocalized(@"OnegramSettings.MessageMenuExtraInfo")],
        [self behaviorSection],
        [self doubleTapSection],
        [self hiddenReactionsSection],
        [self sendingSection],
        [self playbackSection],
        [self lastFMSection],
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.Polls") items:@[
            [self switchWithTitle:TGLocalized(@"OnegramSettings.PollResultsFirst") key:TGOnegramSettingMessagesPollResultsFirst description:TGLocalized(@"OnegramSettings.PollResultsFirstInfo")]
        ] footer:nil]
    ];
}

@end

@implementation TGOnegramBackupSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramBackup.Title")];
}

+ (NSString *)backupPath
{
    return [[NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, true) lastObject] stringByAppendingPathComponent:@"onegram-settings.plist"];
}

- (void)showMessage:(NSString *)message
{
    TGOnegramShowMessage(message);
}

- (void)exportSettings
{
    NSString *exported = [TGOnegramSettings exportedSettings];
    if (exported.length == 0)
    {
        [self showMessage:TGLocalized(@"OnegramBackup.ExportFailed")];
        return;
    }
    [UIPasteboard generalPasteboard].string = exported;
    NSError *error = nil;
    bool written = [exported writeToFile:[TGOnegramBackupSettingsController backupPath] atomically:true encoding:NSUTF8StringEncoding error:&error];
    if (!written)
        TGLog(@"[Onegram] settings export to file failed: %@", error);
    [self showMessage:written ? TGLocalized(@"OnegramBackup.Exported") : TGLocalized(@"OnegramBackup.ExportedClipboardOnly")];
}

- (void)importSettingsFromString:(NSString *)string
{
    NSInteger applied = [TGOnegramSettings importSettingsFromString:string];
    if (applied < 0)
        [self showMessage:TGLocalized(@"OnegramBackup.ImportInvalid")];
    else
        [self showMessage:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramBackup.Imported"), (long)applied]];
}

- (void)uploadToCloud
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    __weak TGOnegramBackupSettingsController *weakSelf = self;
    [[[TGOnegramSettingsCloudSync uploadSettings] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *parts)
    {
        [progressWindow dismiss:true];
        [weakSelf showMessage:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramBackup.CloudSaved"), [parts intValue]]];
    } error:^(id error)
    {
        [progressWindow dismiss:true];
        TGLog(@"[Onegram] cloud settings upload failed: %@", error);
        [weakSelf showMessage:TGLocalized(@"OnegramBackup.CloudFailed")];
    } completed:nil];
}

- (void)restoreFromCloud
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    __weak TGOnegramBackupSettingsController *weakSelf = self;
    [[[TGOnegramSettingsCloudSync latestCloudSettings] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *backup)
    {
        [progressWindow dismiss:true];
        if (![backup isKindOfClass:[NSDictionary class]])
        {
            [weakSelf showMessage:TGLocalized(@"OnegramBackup.CloudEmpty")];
            return;
        }
        NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
        formatter.dateStyle = NSDateFormatterMediumStyle;
        formatter.timeStyle = NSDateFormatterShortStyle;
        NSString *date = [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:[backup[@"date"] intValue]]];
        [TGCustomAlertView presentAlertWithTitle:nil message:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramBackup.CloudRestoreConfirmation"), date] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramBackup.CloudRestore") completionBlock:^(bool okButtonPressed)
        {
            if (okButtonPressed)
                [weakSelf importSettingsFromString:backup[@"settings"]];
        }];
    } error:^(id error)
    {
        [progressWindow dismiss:true];
        TGLog(@"[Onegram] cloud settings restore failed: %@", error);
        [weakSelf showMessage:TGLocalized(@"OnegramBackup.CloudFailed")];
    } completed:nil];
}

- (NSArray *)buildSections
{
    __weak TGOnegramBackupSettingsController *weakSelf = self;
    NSString *path = [TGOnegramBackupSettingsController backupPath];
    NSMutableArray *importItems = [[NSMutableArray alloc] init];
    [importItems addObject:[self actionWithTitle:TGLocalized(@"OnegramBackup.ImportClipboard") variant:nil pressed:^
    {
        [weakSelf importSettingsFromString:[UIPasteboard generalPasteboard].string];
    }]];
    if ([[NSFileManager defaultManager] fileExistsAtPath:path])
    {
        [importItems addObject:[self actionWithTitle:TGLocalized(@"OnegramBackup.ImportFile") variant:nil pressed:^
        {
            NSError *error = nil;
            NSString *contents = [[NSString alloc] initWithContentsOfFile:path encoding:NSUTF8StringEncoding error:&error];
            if (contents == nil)
                TGLog(@"[Onegram] settings import from file failed: %@", error);
            [weakSelf importSettingsFromString:contents];
        }]];
    }
    return @[
        [self sectionWithHeader:nil items:@[
            [self actionWithTitle:TGLocalized(@"OnegramBackup.Export") variant:nil pressed:^
            {
                [weakSelf exportSettings];
            }]
        ] footer:TGLocalized(@"OnegramBackup.ExportInfo")],
        [self sectionWithHeader:nil items:importItems footer:TGLocalized(@"OnegramBackup.ImportInfo")],
        [self sectionWithHeader:TGLocalized(@"OnegramBackup.CloudHeader") items:@[
            [self actionWithTitle:TGLocalized(@"OnegramBackup.CloudSave") variant:nil pressed:^
            {
                [weakSelf uploadToCloud];
            }],
            [self actionWithTitle:TGLocalized(@"OnegramBackup.CloudRestore") variant:nil pressed:^
            {
                [weakSelf restoreFromCloud];
            }]
        ] footer:TGLocalized(@"OnegramBackup.CloudInfo")],
        [self sectionWithHeader:nil items:@[
            [self actionWithTitle:TGLocalized(@"OnegramBackup.Reset") variant:nil pressed:^
            {
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramBackup.ResetConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramBackup.Reset") completionBlock:^(bool okButtonPressed)
                {
                    if (okButtonPressed)
                        [TGOnegramSettings resetAllSettings];
                }];
            }]
        ] footer:TGLocalized(@"OnegramBackup.ResetInfo")]
    ];
}

@end

@implementation TGOnegramConfirmationsSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramSettings.Confirmations")];
}

- (NSArray *)buildSections
{
    NSArray *linkOptions = @[TGLocalized(@"OnegramSettings.ConfirmLinksNever"), TGLocalized(@"OnegramSettings.ConfirmLinksHidden"), TGLocalized(@"OnegramSettings.ConfirmLinksAlways")];
    return @[
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.Confirmations") items:@[
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmCalls") key:TGOnegramSettingConfirmCalls description:TGLocalized(@"OnegramSettings.ConfirmCallsInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmPayments") key:TGOnegramSettingConfirmPayments description:TGLocalized(@"OnegramSettings.ConfirmPaymentsInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmVoice") key:TGOnegramSettingConfirmVoiceMessages description:TGLocalized(@"OnegramSettings.ConfirmVoiceInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmRepeat") key:TGOnegramSettingConfirmRepeat],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmStickers") key:TGOnegramSettingConfirmStickers],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmGifs") key:TGOnegramSettingConfirmGifs],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmMedia") key:TGOnegramSettingConfirmMedia description:TGLocalized(@"OnegramSettings.ConfirmMediaInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmVotes") key:TGOnegramSettingConfirmVotes description:TGLocalized(@"OnegramSettings.ConfirmVotesInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmForward") key:TGOnegramSettingConfirmForward description:TGLocalized(@"OnegramSettings.ConfirmForwardInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmInlineResults") key:TGOnegramSettingConfirmInlineResults description:TGLocalized(@"OnegramSettings.ConfirmInlineResultsInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmReactions") key:TGOnegramSettingConfirmReactions description:TGLocalized(@"OnegramSettings.ConfirmReactionsInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmJoin") key:TGOnegramSettingConfirmJoin description:TGLocalized(@"OnegramSettings.ConfirmJoinInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmVideoMessages") key:TGOnegramSettingConfirmVideoMessages description:TGLocalized(@"OnegramSettings.ConfirmVideoMessagesInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmLocation") key:TGOnegramSettingConfirmLocation description:TGLocalized(@"OnegramSettings.ConfirmLocationInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmContacts") key:TGOnegramSettingConfirmContacts description:TGLocalized(@"OnegramSettings.ConfirmContactsInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramSettings.ConfirmBotCommands") key:TGOnegramSettingConfirmBotCommands description:TGLocalized(@"OnegramSettings.ConfirmBotCommandsInfo")],
            [self choiceWithTitle:TGLocalized(@"OnegramSettings.ConfirmLinks") key:TGOnegramSettingConfirmLinks options:linkOptions description:TGLocalized(@"OnegramSettings.ConfirmLinksInfo")]
        ] footer:nil]
    ];
}

@end

@interface TGTabOrderItem : TGCollectionItem
@end

@interface TGTabOrderView : TGCollectionItemView
{
    TGTabBarEditorView *_editor;
}
- (void)configure:(TGTabOrderItem *)item;
@end

@implementation TGTabOrderView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _editor = [[TGTabBarEditorView alloc] initWithFrame:self.bounds];
        _editor.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_editor];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _editor.presentation = presentation;
}

- (void)configure:(TGTabOrderItem *)item
{
    if (item == nil)
        return;
    _editor.presentation = self.presentation;
    [_editor reload];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat left = self.safeAreaInset.left;
    _editor.frame = CGRectMake(left, 0, self.bounds.size.width - left - self.safeAreaInset.right, self.bounds.size.height);
}

@end

@implementation TGTabOrderItem

- (Class)itemViewClass
{
    return [TGTabOrderView class];
}

- (bool)scalesWithInterface
{
    return false;
}

- (CGSize)itemSizeForContainerSize:(CGSize)size
{
    return CGSizeMake(size.width, [TGTabBarEditorView height] + 6);
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    [(TGTabOrderView *)view configure:self];
}

@end

@implementation TGOnegramTabBarSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramTabBar.Title")];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key isEqualToString:TGOnegramSettingInterfaceTabOrder] || [key isEqualToString:TGOnegramSettingInterfaceTabChats] || [key isEqualToString:TGOnegramSettingInterfaceModern];
}

- (NSArray *)buildSections
{
    TGTabOrderItem *item = [[TGTabOrderItem alloc] init];
    item.selectable = false;
    item.highlightable = false;
    bool modern = [TGAppDelegateInstance.rootController.mainTabsController modernTabsEnabled];
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramTabBar.Order") items:@[item] footer:TGLocalized(@"OnegramTabBar.EditorInfo")]];
    if (![[TGMainTabsController tabDisplayOrderForModernLayout:modern] isEqualToArray:[TGMainTabsController defaultTabOrderForModernLayout:modern]])
    {
        [sections addObject:[self sectionWithHeader:nil items:@[[self actionWithTitle:TGLocalized(@"OnegramTabBar.Reset") variant:nil pressed:^
        {
            [TGOnegramSettings setArray:@[] forKey:TGOnegramSettingInterfaceTabOrder];
        }]] footer:nil]];
    }
    if (![TGPresentation materialStyle])
        [sections addObject:[self chatsSection]];
    return sections;
}

- (TGCollectionMenuSection *)chatsSection
{
    NSArray *chats = [TGTabBarChats chats];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    __weak TGOnegramTabBarSettingsController *weakSelf = self;
    for (TGTabBarChat *chat in chats)
    {
        [items addObject:[self actionWithTitle:chat.title variant:nil pressed:^
        {
            [weakSelf presentActionsForChat:chat];
        }]];
    }
    if (chats.count < [TGTabBarChats maximumCount])
    {
        TGOnegramActionCollectionItem *addItem = [self actionWithTitle:TGLocalized(@"OnegramTabBar.AddChat") variant:nil pressed:^
        {
            [weakSelf presentPeerPickerWithCompletion:^(int64_t peerId)
            {
                [TGTabBarChats addPeerId:peerId];
            }];
        }];
        addItem.hideArrow = true;
        [items addObject:addItem];
    }
    return [self sectionWithHeader:TGLocalized(@"OnegramTabBar.Chats") items:items footer:TGLocalized(@"OnegramTabBar.ChatsInfo")];
}

- (void)presentActionsForChat:(TGTabBarChat *)chat
{
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramTabBar.RemoveChat") action:@"remove" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:chat.title actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"remove"])
            [TGTabBarChats removePeerId:chat.peerId];
    } target:self] showInView:self.view];
}

@end

@implementation TGOnegramPowerSavingSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramPowerSaving.Title")];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key isEqualToString:TGOnegramSettingPowerSavingMode] || [key isEqualToString:TGOnegramSettingPowerSavingThreshold] || [key isEqualToString:TGOnegramSettingPowerSavingPerformanceClass];
}

- (void)settingDidChange:(NSString *)key
{
    if ([key hasPrefix:@"Onegram.PowerSaving."])
        [TGOnegramPowerSaving invalidate];
    [super settingDidChange:key];
}

- (NSArray *)buildSections
{
    [TGOnegramPowerSaving invalidate];
    NSInteger mode = [TGOnegramSettings integerForKey:TGOnegramSettingPowerSavingMode];
    NSArray *classNames = @[@"", TGLocalized(@"OnegramPowerSaving.ClassHigh"), TGLocalized(@"OnegramPowerSaving.ClassAverage"), TGLocalized(@"OnegramPowerSaving.ClassLow")];
    NSMutableArray *modeItems = [[NSMutableArray alloc] init];
    [modeItems addObject:[self choiceWithTitle:TGLocalized(@"OnegramPowerSaving.Mode") key:TGOnegramSettingPowerSavingMode options:@[TGLocalized(@"OnegramPowerSaving.ModeOff"), TGLocalized(@"OnegramPowerSaving.ModeAuto"), TGLocalized(@"OnegramPowerSaving.ModeAlways")]]];
    if (mode == TGOnegramPowerSavingModeAutomatic)
    {
        TGOnegramSliderCollectionItem *thresholdItem = [self sliderWithTitle:TGLocalized(@"OnegramPowerSaving.Threshold") key:TGOnegramSettingPowerSavingThreshold minimumValue:5 maximumValue:80 formatter:TGOnegramPercentFormatter];
        thresholdItem.step = 5;
        [modeItems addObject:thresholdItem];
    }

    NSInteger percent = [TGOnegramPowerSaving batteryPercent];
    NSString *battery = percent < 0 ? @"" : [NSString stringWithFormat:TGLocalized(@"OnegramPowerSaving.Battery"), (int)percent];
    NSString *status = [TGOnegramPowerSaving isActive] ? TGLocalized(@"OnegramPowerSaving.StatusOn") : TGLocalized(@"OnegramPowerSaving.StatusOff");
    NSString *footer = battery.length != 0 ? [NSString stringWithFormat:@"%@ %@", status, battery] : status;
    if (mode == TGOnegramPowerSavingModeAutomatic)
        footer = [footer stringByAppendingFormat:@"\n\n%@", TGLocalized(@"OnegramPowerSaving.AutoInfo")];

    return @[
        [self sectionWithHeader:nil items:modeItems footer:footer],
        [self sectionWithHeader:TGLocalized(@"OnegramPowerSaving.Options") items:@[
            [self switchWithTitle:TGLocalized(@"OnegramPowerSaving.Stickers") key:TGOnegramSettingPowerSavingStickers],
            [self switchWithTitle:TGLocalized(@"OnegramPowerSaving.Emoji") key:TGOnegramSettingPowerSavingEmoji],
            [self switchWithTitle:TGLocalized(@"OnegramPowerSaving.Gifs") key:TGOnegramSettingPowerSavingGifs],
            [self switchWithTitle:TGLocalized(@"OnegramPowerSaving.Effects") key:TGOnegramSettingPowerSavingEffects description:TGLocalized(@"OnegramPowerSaving.EffectsInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramPowerSaving.FrameRate") key:TGOnegramSettingPowerSavingFrameRate description:TGLocalized(@"OnegramPowerSaving.FrameRateInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramPowerSaving.AutoDownload") key:TGOnegramSettingPowerSavingAutoDownload description:TGLocalized(@"OnegramPowerSaving.AutoDownloadInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramPowerSaving.Calls") key:TGOnegramSettingPowerSavingCalls]
        ] footer:TGLocalized(@"OnegramPowerSaving.OptionsInfo")],
        [self sectionWithHeader:nil items:@[
            [self choiceWithTitle:TGLocalized(@"OnegramPowerSaving.Class") key:TGOnegramSettingPowerSavingPerformanceClass options:@[[NSString stringWithFormat:@"%@ (%@)", TGLocalized(@"OnegramPowerSaving.ClassAuto"), classNames[(NSUInteger)TGAnimatedStickerMeasuredPerformanceClass()]], classNames[1], classNames[2], classNames[3]]]
        ] footer:TGLocalized(@"OnegramPowerSaving.ClassInfo")]
    ];
}

@end

@implementation TGOnegramPeerSetController

- (instancetype)initWithTitle:(NSString *)title ruleKey:(NSString *)ruleKey footer:(NSString *)footer usersOnly:(bool)usersOnly
{
    self = [super initWithTitle:title];
    if (self != nil)
    {
        _ruleKey = ruleKey;
        _footer = footer;
        _usersOnly = usersOnly;
    }
    return self;
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key isEqualToString:_ruleKey];
}

- (NSArray *)buildSections
{
    __weak TGOnegramPeerSetController *weakSelf = self;
    NSString *ruleKey = _ruleKey;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (NSNumber *nPeerId in [TGOnegramPeerRules peerIdsForKey:ruleKey])
    {
        int64_t peerId = [nPeerId longLongValue];
        [items addObject:[self actionWithTitle:[self titleForPeerId:peerId] variant:TGLocalized(@"OnegramFilters.Remove") pressed:^
        {
            [TGOnegramPeerRules setValue:0 forPeerId:peerId key:ruleKey];
        }]];
    }
    [items addObject:[self actionWithTitle:TGLocalized(@"OnegramFilters.AddPeer") variant:nil pressed:^
    {
        __strong TGOnegramPeerSetController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        bool usersOnly = strongSelf->_usersOnly;
        [strongSelf presentPeerPickerWithCompletion:^(int64_t peerId)
        {
            if (usersOnly && !TGPeerIdIsUser(peerId))
            {
                TGOnegramShowMessage(TGLocalized(@"OnegramFilters.UsersOnly"));
                return;
            }
            [TGOnegramPeerRules setValue:1 forPeerId:peerId key:ruleKey];
        }];
    }]];
    return @[[self sectionWithHeader:nil items:items footer:_footer]];
}

@end

@interface TGOnegramFiltersSettingsController ()
{
    int64_t _peerId;
}

- (instancetype)initWithPeerId:(int64_t)peerId;

@end

@implementation TGOnegramFiltersSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramFilters.Title")];
}

- (instancetype)initWithPeerId:(int64_t)peerId
{
    self = [super initWithTitle:TGLocalized(@"OnegramFilters.ChatRulesTitle")];
    if (self != nil)
        _peerId = peerId;
    return self;
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key hasPrefix:@"Onegram.Filters."];
}

- (NSArray *)scopeTitles
{
    return @[TGLocalized(@"OnegramFilters.ScopeAny"), TGLocalized(@"OnegramFilters.ScopeText"), TGLocalized(@"OnegramFilters.ScopeSender"), TGLocalized(@"OnegramFilters.ScopeForward"), TGLocalized(@"OnegramFilters.ScopeButtons"), TGLocalized(@"OnegramFilters.ScopeLinks")];
}

- (NSArray *)kindTitles
{
    return @[TGLocalized(@"OnegramFilters.KindBlock"), TGLocalized(@"OnegramFilters.KindException"), TGLocalized(@"OnegramFilters.KindOnly")];
}

- (NSArray *)actionTitles
{
    return @[TGLocalized(@"OnegramFilters.ActionHide"), TGLocalized(@"OnegramFilters.ActionDim"), TGLocalized(@"OnegramFilters.ActionSpoiler"), TGLocalized(@"OnegramFilters.ActionCollapse")];
}

- (void)replaceEntryAtIndex:(NSInteger)index withEntry:(id)entry
{
    NSMutableArray *updated = [[NSMutableArray alloc] initWithArray:[TGOnegramMessageFilters patterns]];
    if (index >= 0 && index < (NSInteger)updated.count)
    {
        if (entry == nil)
            [updated removeObjectAtIndex:(NSUInteger)index];
        else
            updated[(NSUInteger)index] = entry;
    }
    else if (entry != nil && ![updated containsObject:entry])
        [updated addObject:entry];
    [TGOnegramMessageFilters setPatterns:updated];
}

- (void)editPatternAtIndex:(NSInteger)index peerId:(int64_t)newPeerId kind:(TGOnegramFilterKind)newKind
{
    NSArray *patterns = [TGOnegramMessageFilters patterns];
    id currentEntry = index >= 0 && index < (NSInteger)patterns.count ? patterns[(NSUInteger)index] : nil;
    NSString *current = [TGOnegramMessageFilters patternOfEntry:currentEntry] ?: @"";
    int64_t peerId = currentEntry != nil ? [TGOnegramMessageFilters peerIdOfEntry:currentEntry] : newPeerId;
    TGOnegramFilterKind kind = currentEntry != nil ? [TGOnegramMessageFilters kindOfEntry:currentEntry] : newKind;
    TGOnegramFilterScope currentScope = [TGOnegramMessageFilters scopeOfEntry:currentEntry];
    NSString *footer = [TGOnegramMessageFilters regularExpressionsAvailable] ? TGLocalized(@"OnegramFilters.PatternInfo") : TGLocalized(@"OnegramFilters.PatternInfoPlain");
    __weak TGOnegramFiltersSettingsController *weakSelf = self;
    [self pushTextInputWithTitle:[self kindTitles][kind] text:current placeholder:@"crypto|casino" secure:false footer:footer completion:^(NSString *text)
    {
        __strong TGOnegramFiltersSettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSString *pattern = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (pattern.length != 0 && ![TGOnegramMessageFilters isValidPattern:pattern])
        {
            TGOnegramShowMessage(TGLocalized(@"OnegramFilters.Invalid"));
            return;
        }
        if (currentEntry != nil || pattern.length == 0)
        {
            [strongSelf replaceEntryAtIndex:index withEntry:[TGOnegramMessageFilters entryWithPattern:pattern peerId:peerId kind:kind scope:currentScope]];
            return;
        }
        TGDispatchAfter(0.45, dispatch_get_main_queue(), ^
        {
            __strong TGOnegramFiltersSettingsController *scopeSelf = weakSelf;
            [scopeSelf pushChoiceWithTitle:TGLocalized(@"OnegramFilters.Scope") options:[scopeSelf scopeTitles] selectedIndex:0 footer:TGLocalized(@"OnegramFilters.ScopeInfo") completion:^(NSInteger scopeIndex)
            {
                [TGOnegramMessageFilters addEntry:[TGOnegramMessageFilters entryWithPattern:pattern peerId:peerId kind:kind scope:(TGOnegramFilterScope)scopeIndex]];
            }];
        });
    }];
}

- (void)editPatternAtIndex:(NSInteger)index
{
    [self editPatternAtIndex:index peerId:_peerId kind:TGOnegramFilterKindBlock];
}

- (void)presentOptionsForEntryAtIndex:(NSInteger)index
{
    NSArray *patterns = [TGOnegramMessageFilters patterns];
    if (index < 0 || index >= (NSInteger)patterns.count)
        return;
    id entry = patterns[(NSUInteger)index];
    NSString *pattern = [TGOnegramMessageFilters patternOfEntry:entry];
    int64_t peerId = [TGOnegramMessageFilters peerIdOfEntry:entry];
    __weak TGOnegramFiltersSettingsController *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:pattern actions:@[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramFilters.EditPattern") action:@"edit"],
        [[TGActionSheetAction alloc] initWithTitle:[[NSString alloc] initWithFormat:@"%@: %@", TGLocalized(@"OnegramFilters.Kind"), [self kindTitles][[TGOnegramMessageFilters kindOfEntry:entry]]] action:@"kind"],
        [[TGActionSheetAction alloc] initWithTitle:[[NSString alloc] initWithFormat:@"%@: %@", TGLocalized(@"OnegramFilters.Scope"), [self scopeTitles][[TGOnegramMessageFilters scopeOfEntry:entry]]] action:@"scope"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramFilters.Delete") action:@"delete" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ] actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGOnegramFiltersSettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"edit"])
            [strongSelf editPatternAtIndex:index];
        else if ([action isEqualToString:@"kind"])
        {
            [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramFilters.Kind") options:[strongSelf kindTitles] selectedIndex:[TGOnegramMessageFilters kindOfEntry:entry] footer:TGLocalized(@"OnegramFilters.KindInfo") completion:^(NSInteger kindIndex)
            {
                [weakSelf replaceEntryAtIndex:index withEntry:[TGOnegramMessageFilters entryWithPattern:pattern peerId:peerId kind:(TGOnegramFilterKind)kindIndex scope:[TGOnegramMessageFilters scopeOfEntry:entry]]];
            }];
        }
        else if ([action isEqualToString:@"scope"])
        {
            [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramFilters.Scope") options:[strongSelf scopeTitles] selectedIndex:[TGOnegramMessageFilters scopeOfEntry:entry] footer:TGLocalized(@"OnegramFilters.ScopeInfo") completion:^(NSInteger scopeIndex)
            {
                [weakSelf replaceEntryAtIndex:index withEntry:[TGOnegramMessageFilters entryWithPattern:pattern peerId:peerId kind:[TGOnegramMessageFilters kindOfEntry:entry] scope:(TGOnegramFilterScope)scopeIndex]];
            }];
        }
        else if ([action isEqualToString:@"delete"])
            [strongSelf replaceEntryAtIndex:index withEntry:nil];
    } target:self] showInView:self.view];
}

- (NSString *)variantForEntry:(id)entry
{
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    TGOnegramFilterKind kind = [TGOnegramMessageFilters kindOfEntry:entry];
    if (kind == TGOnegramFilterKindException)
        [parts addObject:TGLocalized(@"OnegramFilters.ExclusionShort")];
    else if (kind == TGOnegramFilterKindOnly)
        [parts addObject:TGLocalized(@"OnegramFilters.OnlyShort")];
    TGOnegramFilterScope scope = [TGOnegramMessageFilters scopeOfEntry:entry];
    if (scope != TGOnegramFilterScopeAny)
        [parts addObject:[self scopeTitles][scope]];
    return parts.count == 0 ? nil : [parts componentsJoinedByString:@" · "];
}

- (NSMutableArray *)patternItems
{
    __weak TGOnegramFiltersSettingsController *weakSelf = self;
    int64_t ownerPeerId = _peerId;
    NSMutableArray *patternItems = [[NSMutableArray alloc] init];
    NSArray *patterns = [TGOnegramMessageFilters patterns];
    for (NSUInteger index = 0; index < patterns.count; index++)
    {
        NSString *pattern = [TGOnegramMessageFilters patternOfEntry:patterns[index]];
        if (pattern == nil || [TGOnegramMessageFilters peerIdOfEntry:patterns[index]] != ownerPeerId)
            continue;
        [patternItems addObject:[self actionWithTitle:pattern variant:[self variantForEntry:patterns[index]] pressed:^
        {
            [weakSelf presentOptionsForEntryAtIndex:(NSInteger)index];
        }]];
    }
    [patternItems addObject:[self actionWithTitle:TGLocalized(@"OnegramFilters.Add") variant:nil pressed:^
    {
        [weakSelf editPatternAtIndex:-1 peerId:ownerPeerId kind:TGOnegramFilterKindBlock];
    }]];
    [patternItems addObject:[self actionWithTitle:TGLocalized(@"OnegramFilters.AddExclusion") variant:nil pressed:^
    {
        [weakSelf editPatternAtIndex:-1 peerId:ownerPeerId kind:TGOnegramFilterKindException];
    }]];
    [patternItems addObject:[self actionWithTitle:TGLocalized(@"OnegramFilters.AddOnly") variant:nil pressed:^
    {
        [weakSelf editPatternAtIndex:-1 peerId:ownerPeerId kind:TGOnegramFilterKindOnly];
    }]];
    return patternItems;
}

- (void)pushRulesForPeerId:(int64_t)peerId
{
    TGOnegramFiltersSettingsController *controller = [[TGOnegramFiltersSettingsController alloc] initWithPeerId:peerId];
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

- (NSArray *)chatSections
{
    int64_t peerId = _peerId;
    NSInteger override = [TGOnegramMessageFilters actionOverrideForPeerId:peerId];
    NSMutableArray *actionOptions = [[NSMutableArray alloc] initWithObjects:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramFilters.ActionDefault"), [self actionTitles][MAX(0, MIN(3, [TGOnegramSettings integerForKey:TGOnegramSettingFiltersAction]))]], nil];
    [actionOptions addObjectsFromArray:[self actionTitles]];
    __weak TGOnegramFiltersSettingsController *weakSelf = self;
    NSMutableArray *chatItems = [[NSMutableArray alloc] initWithArray:@[
            [self switchWithTitle:TGLocalized(@"OnegramFilters.ChatEnabled") value:![TGOnegramMessageFilters isDisabledInPeerId:peerId] toggled:^(bool value)
            {
                [TGOnegramMessageFilters setDisabled:!value inPeerId:peerId];
            }],
            [self actionWithTitle:TGLocalized(@"OnegramFilters.Action") variant:actionOptions[MAX(0, MIN((NSInteger)actionOptions.count - 1, override))] pressed:^
            {
                [weakSelf pushChoiceWithTitle:TGLocalized(@"OnegramFilters.Action") options:actionOptions selectedIndex:override footer:TGLocalized(@"OnegramFilters.ChatActionInfo") completion:^(NSInteger index)
                {
                    [TGOnegramMessageFilters setActionOverride:index forPeerId:peerId];
                }];
            }]
    ]];
    if (TGPeerIdIsUser(peerId))
    {
        [chatItems addObject:[self actionWithTitle:TGLocalized(@"OnegramFilters.HideUser") variant:[TGOnegramMessageFilters isUserHidden:peerId] ? TGLocalized(@"OnegramFilters.Remove") : nil pressed:^
        {
            [TGOnegramMessageFilters setUserHidden:peerId hidden:![TGOnegramMessageFilters isUserHidden:peerId]];
        }]];
    }
    return @[
        [self sectionWithHeader:[self titleForPeerId:peerId] items:chatItems footer:TGLocalized(@"OnegramFilters.ChatRulesInfo")],
        [self sectionWithHeader:TGLocalized(@"OnegramFilters.Patterns") items:[self patternItems] footer:TGLocalized(@"OnegramFilters.KindInfo")]
    ];
}

- (NSArray *)buildSections
{
    if (_peerId != 0)
        return [self chatSections];
    __weak TGOnegramFiltersSettingsController *weakSelf = self;
    NSMutableArray *patternItems = [self patternItems];
    [patternItems addObject:[self actionWithTitle:TGLocalized(@"OnegramFilters.Import") variant:nil pressed:^
    {
        NSString *text = [UIPasteboard generalPasteboard].string;
        NSUInteger added = text.length == 0 ? 0 : [TGOnegramMessageFilters importPatternsFromString:text];
        NSString *message = added == 0 ? TGLocalized(@"OnegramFilters.ImportEmpty") : [[NSString alloc] initWithFormat:TGLocalized(@"OnegramFilters.Imported"), (unsigned long)added];
        TGOnegramShowMessage(message);
    }]];
    if ([TGOnegramMessageFilters patterns].count != 0)
    {
        [patternItems addObject:[self actionWithTitle:TGLocalized(@"OnegramFilters.Export") variant:nil pressed:^
        {
            [UIPasteboard generalPasteboard].string = [TGOnegramMessageFilters exportedPatterns];
            TGOnegramShowMessage(TGLocalized(@"OnegramFilters.Exported"));
        }]];
    }
    NSMutableArray *chatItems = [[NSMutableArray alloc] init];
    for (NSNumber *nPeerId in [TGOnegramMessageFilters peerIdsWithRules])
    {
        int64_t peerId = [nPeerId longLongValue];
        NSUInteger count = 0;
        for (id entry in [TGOnegramMessageFilters patterns])
        {
            if ([TGOnegramMessageFilters peerIdOfEntry:entry] == peerId)
                count++;
        }
        NSString *variant = [TGOnegramMessageFilters isDisabledInPeerId:peerId] ? TGLocalized(@"OnegramFilters.ChatOff") : [[NSString alloc] initWithFormat:@"%lu", (unsigned long)count];
        [chatItems addObject:[self actionWithTitle:[self titleForPeerId:peerId] ?: @"" variant:variant pressed:^
        {
            [weakSelf pushRulesForPeerId:peerId];
        }]];
    }
    [chatItems addObject:[self actionWithTitle:TGLocalized(@"OnegramFilters.AddForChat") variant:nil pressed:^
    {
        [weakSelf presentPeerPickerWithCompletion:^(int64_t peerId)
        {
            if (peerId != 0)
                [weakSelf pushRulesForPeerId:peerId];
        }];
    }]];
    return @[
        [self sectionWithHeader:nil items:@[
            [self switchWithTitle:TGLocalized(@"OnegramFilters.Enabled") key:TGOnegramSettingFiltersEnabled],
            [self switchWithTitle:TGLocalized(@"OnegramFilters.Notifications") key:TGOnegramSettingFiltersNotifications description:TGLocalized(@"OnegramFilters.NotificationsInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramFilters.HideBlocked") key:TGOnegramSettingFiltersHideBlocked description:TGLocalized(@"OnegramFilters.HideBlockedInfo")]
        ] footer:TGLocalized(@"OnegramFilters.Info")],
        [self sectionWithHeader:TGLocalized(@"OnegramFilters.Matching") items:@[
            [self choiceWithTitle:TGLocalized(@"OnegramFilters.Action") key:TGOnegramSettingFiltersAction options:[self actionTitles] description:TGLocalized(@"OnegramFilters.ActionInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramFilters.WholeWord") key:TGOnegramSettingFiltersWholeWord description:TGLocalized(@"OnegramFilters.WholeWordInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramFilters.Translit") key:TGOnegramSettingFiltersTranslit description:TGLocalized(@"OnegramFilters.TranslitInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramFilters.Metadata") key:TGOnegramSettingFiltersMetadata description:TGLocalized(@"OnegramFilters.MetadataInfo")]
        ] footer:nil],
        [self sectionWithHeader:TGLocalized(@"OnegramFilters.Patterns") items:patternItems footer:[TGOnegramMessageFilters regularExpressionsAvailable] ? TGLocalized(@"OnegramFilters.PatternsInfo") : TGLocalized(@"OnegramFilters.PatternInfoPlain")],
        [self sectionWithHeader:TGLocalized(@"OnegramFilters.ChatRules") items:chatItems footer:TGLocalized(@"OnegramFilters.ChatRulesListInfo")],
        [self sectionWithHeader:nil items:@[
            [self actionWithTitle:TGLocalized(@"OnegramFilters.HiddenUsers") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[TGOnegramMessageFilters hiddenUserIds].count] pressed:^
            {
                [weakSelf pushPeerSetWithTitle:TGLocalized(@"OnegramFilters.HiddenUsers") key:TGOnegramSettingFiltersHiddenUsers footer:TGLocalized(@"OnegramFilters.HiddenUsersInfo") usersOnly:true];
            }],
            [self actionWithTitle:TGLocalized(@"OnegramFilters.DisabledChats") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[TGOnegramMessageFilters disabledPeerIds].count] pressed:^
            {
                [weakSelf pushPeerSetWithTitle:TGLocalized(@"OnegramFilters.DisabledChats") key:TGOnegramSettingFiltersChatRules footer:TGLocalized(@"OnegramFilters.DisabledChatsInfo") usersOnly:false];
            }]
        ] footer:nil]
    ];
}

- (void)pushPeerSetWithTitle:(NSString *)title key:(NSString *)key footer:(NSString *)footer usersOnly:(bool)usersOnly
{
    TGOnegramPeerSetController *controller = [[TGOnegramPeerSetController alloc] initWithTitle:title ruleKey:key footer:footer usersOnly:usersOnly];
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

@end

@interface TGOnegramGhostExceptionsController : TGOnegramSettingsController

@end

@implementation TGOnegramGhostExceptionsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramGhost.Exceptions")];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key isEqualToString:TGOnegramSettingGhostReadRules] || [key isEqualToString:TGOnegramSettingGhostTypingRules];
}

- (NSArray *)ruleTitles
{
    return @[TGLocalized(@"OnegramGhost.RuleDefault"), TGLocalized(@"OnegramGhost.RuleAllow"), TGLocalized(@"OnegramGhost.RuleForbid")];
}

- (NSString *)summaryForPeerId:(int64_t)peerId
{
    NSArray *titles = [self ruleTitles];
    TGOnegramGhostPeerRule readRule = [TGOnegramGhostPolicy readRuleForPeerId:peerId];
    TGOnegramGhostPeerRule typingRule = [TGOnegramGhostPolicy typingRuleForPeerId:peerId];
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    if (readRule != TGOnegramGhostPeerRuleDefault)
        [parts addObject:[[NSString alloc] initWithFormat:@"%@: %@", TGLocalized(@"OnegramGhost.RuleRead"), titles[readRule]]];
    if (typingRule != TGOnegramGhostPeerRuleDefault)
        [parts addObject:[[NSString alloc] initWithFormat:@"%@: %@", TGLocalized(@"OnegramGhost.RuleTyping"), titles[typingRule]]];
    return [parts componentsJoinedByString:@", "];
}

- (NSArray *)buildSections
{
    __weak TGOnegramGhostExceptionsController *weakSelf = self;
    NSMutableArray *peerIds = [[NSMutableArray alloc] init];
    NSMutableSet *seenPeerIds = [[NSMutableSet alloc] init];
    for (NSNumber *nPeerId in [[TGOnegramPeerRules peerIdsForKey:TGOnegramSettingGhostReadRules] arrayByAddingObjectsFromArray:[TGOnegramPeerRules peerIdsForKey:TGOnegramSettingGhostTypingRules]])
    {
        if ([seenPeerIds containsObject:nPeerId])
            continue;
        [seenPeerIds addObject:nPeerId];
        [peerIds addObject:nPeerId];
    }

    NSMutableArray *peerItems = [[NSMutableArray alloc] init];
    for (NSNumber *nPeerId in peerIds)
    {
        int64_t peerId = [nPeerId longLongValue];
        NSString *title = [self titleForPeerId:peerId];
        [peerItems addObject:[self actionWithTitle:title variant:nil description:[self summaryForPeerId:peerId] pressed:^
        {
            [weakSelf editPeerId:peerId];
        }]];
    }

    NSMutableArray *sections = [[NSMutableArray alloc] init];
    [sections addObject:[self sectionWithHeader:nil items:@[
        [self actionWithTitle:TGLocalized(@"OnegramGhost.AddException") variant:nil pressed:^
        {
            [weakSelf presentPeerPicker];
        }]
    ] footer:TGLocalized(@"OnegramGhost.ExceptionsInfo")]];
    if (peerItems.count != 0)
    {
        [peerItems addObject:[self actionWithTitle:TGLocalized(@"OnegramGhost.RemoveAllExceptions") variant:nil pressed:^
        {
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramGhost.RemoveAllExceptionsConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
            {
                if (!okButtonPressed)
                    return;
                [TGOnegramPeerRules removeAllForKey:TGOnegramSettingGhostReadRules];
                [TGOnegramPeerRules removeAllForKey:TGOnegramSettingGhostTypingRules];
            }];
        }]];
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramGhost.ExceptionsList") items:peerItems footer:nil]];
    }
    return sections;
}

- (void)presentPeerPicker
{
    __weak TGOnegramGhostExceptionsController *weakSelf = self;
    [self presentPeerPickerWithCompletion:^(int64_t peerId)
    {
        [weakSelf addPeerId:peerId];
    }];
}

- (void)editPeerId:(int64_t)peerId
{
    __weak TGOnegramGhostExceptionsController *weakSelf = self;
    NSArray *titles = [self ruleTitles];
    NSString *title = [self titleForPeerId:peerId];
    [[[TGCustomActionSheet alloc] initWithTitle:title actions:@[
        [[TGActionSheetAction alloc] initWithTitle:[[NSString alloc] initWithFormat:@"%@: %@", TGLocalized(@"OnegramGhost.RuleRead"), titles[[TGOnegramGhostPolicy readRuleForPeerId:peerId]]] action:@"read"],
        [[TGActionSheetAction alloc] initWithTitle:[[NSString alloc] initWithFormat:@"%@: %@", TGLocalized(@"OnegramGhost.RuleTyping"), titles[[TGOnegramGhostPolicy typingRuleForPeerId:peerId]]] action:@"typing"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramGhost.RemoveException") action:@"remove" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ] actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGOnegramGhostExceptionsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"read"])
        {
            [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramGhost.RuleRead") options:titles selectedIndex:[TGOnegramGhostPolicy readRuleForPeerId:peerId] footer:nil completion:^(NSInteger index)
            {
                [TGOnegramGhostPolicy setReadRule:(TGOnegramGhostPeerRule)index forPeerId:peerId];
            }];
        }
        else if ([action isEqualToString:@"typing"])
        {
            [strongSelf pushChoiceWithTitle:TGLocalized(@"OnegramGhost.RuleTyping") options:titles selectedIndex:[TGOnegramGhostPolicy typingRuleForPeerId:peerId] footer:nil completion:^(NSInteger index)
            {
                [TGOnegramGhostPolicy setTypingRule:(TGOnegramGhostPeerRule)index forPeerId:peerId];
            }];
        }
        else if ([action isEqualToString:@"remove"])
        {
            [TGOnegramGhostPolicy setReadRule:TGOnegramGhostPeerRuleDefault forPeerId:peerId];
            [TGOnegramGhostPolicy setTypingRule:TGOnegramGhostPeerRuleDefault forPeerId:peerId];
        }
    } target:self] showInView:self.view];
}

- (void)addPeerId:(int64_t)peerId
{
    if ([TGOnegramGhostPolicy readRuleForPeerId:peerId] == TGOnegramGhostPeerRuleDefault && [TGOnegramGhostPolicy typingRuleForPeerId:peerId] == TGOnegramGhostPeerRuleDefault)
        [TGOnegramGhostPolicy setReadRule:TGOnegramGhostPeerRuleAllow forPeerId:peerId];
    [self editPeerId:peerId];
}

@end

@interface TGOnegramDeletedChatController : TGOnegramSettingsController
{
    int64_t _peerId;
}

@end

@implementation TGOnegramDeletedChatController

- (instancetype)initWithPeerId:(int64_t)peerId
{
    self = [super initWithTitle:@""];
    if (self != nil)
    {
        _peerId = peerId;
        [self setTitleText:[self titleForPeerId:peerId]];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(historyChanged:) name:TGOnegramMessageHistoryDidChangeNotification object:nil];
    }
    return self;
}

- (void)historyChanged:(NSNotification *)notification
{
    if ([notification.userInfo[TGOnegramMessageHistoryPeerIdKey] longLongValue] == _peerId || [notification.userInfo[TGOnegramMessageHistoryPeerIdKey] longLongValue] == 0)
        [self rebuild];
}

- (NSArray *)buildSections
{
    __weak TGOnegramDeletedChatController *weakSelf = self;
    int64_t peerId = _peerId;
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    [formatter setDateStyle:NSDateFormatterShortStyle];
    [formatter setTimeStyle:NSDateFormatterShortStyle];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGOnegramDeletedMessage *message in [TGOnegramMessageHistory deletedMessagesForPeerId:peerId])
    {
        NSString *title = message.text.length != 0 ? message.text : TGLocalized(@"OnegramHistory.EmptyMessage");
        if (title.length > 80)
            title = [[title substringToIndex:80] stringByAppendingString:@"…"];
        NSString *description = [[NSString alloc] initWithFormat:@"%@ · %@", message.authorName.length != 0 ? message.authorName : @"?", [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:message.date]]];
        [items addObject:[self actionWithTitle:title variant:nil description:description pressed:^
        {
            [weakSelf presentActionsForMessage:message];
        }]];
    }
    if (items.count == 0)
        return @[[self sectionWithHeader:nil items:@[] footer:TGLocalized(@"OnegramHistory.NoDeleted")]];
    return @[
        [self sectionWithHeader:nil items:items footer:nil],
        [self sectionWithHeader:nil items:@[
            [self actionWithTitle:TGLocalized(@"OnegramHistory.CopyAll") variant:nil pressed:^
            {
                [UIPasteboard generalPasteboard].string = [TGOnegramMessageHistory exportedTextForPeerId:peerId];
                TGOnegramShowMessage(TGLocalized(@"OnegramHistory.Copied"));
            }],
            [self actionWithTitle:TGLocalized(@"OnegramHistory.ClearChat") variant:nil pressed:^
            {
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramHistory.ClearChatConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramHistory.ClearChat") completionBlock:^(bool okButtonPressed)
                {
                    if (okButtonPressed)
                        [TGOnegramMessageHistory removeDeletedMessagesForPeerId:peerId];
                }];
            }]
        ] footer:TGLocalized(@"OnegramHistory.ClearChatInfo")]
    ];
}

- (void)presentActionsForMessage:(TGOnegramDeletedMessage *)message
{
    NSString *text = message.text;
    int64_t peerId = message.peerId;
    int32_t messageId = message.messageId;
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:@[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramHistory.OpenInChat") action:@"open"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuCopy") action:@"copy"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ] actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"copy"])
            [UIPasteboard generalPasteboard].string = text ?: @"";
        else if ([action isEqualToString:@"open"])
            [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:nil performActions:nil atMessage:@{@"mid": @(messageId)} clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
    } target:self] showInView:self.view];
}

@end

@interface TGOnegramDeletedMessagesController : TGOnegramSettingsController

@end

@implementation TGOnegramDeletedMessagesController

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramHistory.Deleted")];
    if (self != nil)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(historyChanged:) name:TGOnegramMessageHistoryDidChangeNotification object:nil];
    return self;
}

- (void)historyChanged:(NSNotification *)__unused notification
{
    [self rebuild];
}

- (NSArray *)buildSections
{
    __weak TGOnegramDeletedMessagesController *weakSelf = self;
    NSMutableArray *peerIds = [[NSMutableArray alloc] init];
    NSMutableDictionary *counts = [[NSMutableDictionary alloc] init];
    for (TGOnegramDeletedMessage *message in [TGOnegramMessageHistory deletedMessages])
    {
        NSNumber *key = @(message.peerId);
        if (counts[key] == nil)
            [peerIds addObject:key];
        counts[key] = @([counts[key] integerValue] + 1);
    }
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (NSNumber *nPeerId in peerIds)
    {
        int64_t peerId = [nPeerId longLongValue];
        [items addObject:[self actionWithTitle:[self titleForPeerId:peerId] variant:[counts[nPeerId] stringValue] pressed:^
        {
            __strong TGOnegramDeletedMessagesController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            TGOnegramDeletedChatController *controller = [[TGOnegramDeletedChatController alloc] initWithPeerId:peerId];
            controller.presentation = strongSelf.presentation;
            [strongSelf.navigationController pushViewController:controller animated:true];
        }]];
    }
    return @[[self sectionWithHeader:nil items:items footer:items.count == 0 ? TGLocalized(@"OnegramHistory.NoDeleted") : TGLocalized(@"OnegramHistory.DeletedInfo")]];
}

@end

@implementation TGOnegramGhostSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramGhost.Title")];
}

- (NSArray *)ghostKeys
{
    return [TGOnegramGhostPolicy ghostSettingKeys];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key hasPrefix:@"Onegram.Ghost."];
}

- (NSArray *)buildSections
{
    __weak TGOnegramGhostSettingsController *weakSelf = self;
    NSArray *keys = [self ghostKeys];
    bool allEnabled = true;
    for (NSString *key in keys)
    {
        if (![TGOnegramSettings boolForKey:key])
            allEnabled = false;
    }
    return @[
        [self sectionWithHeader:nil items:@[
            [self switchWithTitle:TGLocalized(@"OnegramGhost.Title") value:allEnabled toggled:^(bool value)
            {
                for (NSString *key in keys)
                    [TGOnegramSettings setBool:value forKey:key];
            }]
        ] footer:TGLocalized(@"OnegramGhost.Info")],
        [self sectionWithHeader:TGLocalized(@"OnegramGhost.Options") items:@[
            [self switchWithTitle:TGLocalized(@"OnegramGhost.NoRead") key:TGOnegramSettingGhostNoRead description:TGLocalized(@"OnegramGhost.NoReadInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.ReadOnSend") key:TGOnegramSettingGhostReadOnSend description:TGLocalized(@"OnegramGhost.ReadOnSendInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.NoContentRead") key:TGOnegramSettingGhostNoContentRead description:TGLocalized(@"OnegramGhost.NoContentReadInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.NoTyping") key:TGOnegramSettingGhostNoTyping description:TGLocalized(@"OnegramGhost.NoTypingInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.Offline") key:TGOnegramSettingGhostOffline description:TGLocalized(@"OnegramGhost.OfflineInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.NoStories") key:TGOnegramSettingGhostNoStories description:TGLocalized(@"OnegramGhost.NoStoriesInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.StoryPrompt") key:TGOnegramSettingGhostStoryPrompt description:TGLocalized(@"OnegramGhost.StoryPromptInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.ReadOnInteract") key:TGOnegramSettingGhostReadOnInteract description:TGLocalized(@"OnegramGhost.ReadOnInteractInfo")],
            [self choiceWithTitle:TGLocalized(@"OnegramGhost.SilentSend") key:TGOnegramSettingGhostSilentSend options:@[TGLocalized(@"OnegramGhost.SilentSendNever"), TGLocalized(@"OnegramGhost.SilentSendGhost"), TGLocalized(@"OnegramGhost.SilentSendAlways")] description:TGLocalized(@"OnegramGhost.SilentSendInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.ChatListToggle") key:TGOnegramSettingGhostChatListToggle description:TGLocalized(@"OnegramGhost.ChatListToggleInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.Indicator") key:TGOnegramSettingGhostIndicator description:TGLocalized(@"OnegramGhost.IndicatorInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramGhost.PerAccount") key:TGOnegramSettingGhostPerAccount description:TGLocalized(@"OnegramGhost.PerAccountInfo")]
        ] footer:nil],
        [self sectionWithHeader:nil items:@[
            [self actionWithTitle:TGLocalized(@"OnegramGhost.Exceptions") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[[NSSet setWithArray:[[TGOnegramPeerRules peerIdsForKey:TGOnegramSettingGhostReadRules] arrayByAddingObjectsFromArray:[TGOnegramPeerRules peerIdsForKey:TGOnegramSettingGhostTypingRules]]] count]] pressed:^
            {
                TGOnegramGhostExceptionsController *controller = [[TGOnegramGhostExceptionsController alloc] init];
                controller.presentation = weakSelf.presentation;
                [weakSelf.navigationController pushViewController:controller animated:true];
            }]
        ] footer:TGLocalized(@"OnegramGhost.ExceptionsInfo")],
        [self sectionWithHeader:TGLocalized(@"OnegramHistory.Header") items:@[
            [self switchWithTitle:TGLocalized(@"OnegramHistory.SaveDeleted") key:TGOnegramSettingHistorySaveDeleted description:TGLocalized(@"OnegramHistory.SaveDeletedInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramHistory.DeletedPrivate") key:TGOnegramSettingHistoryDeletedPrivate],
            [self switchWithTitle:TGLocalized(@"OnegramHistory.DeletedGroups") key:TGOnegramSettingHistoryDeletedGroups],
            [self switchWithTitle:TGLocalized(@"OnegramHistory.DeletedChannels") key:TGOnegramSettingHistoryDeletedChannels],
            [self switchWithTitle:TGLocalized(@"OnegramHistory.DeletedBots") key:TGOnegramSettingHistoryDeletedBots],
            [self switchWithTitle:TGLocalized(@"OnegramHistory.DeletedOutgoing") key:TGOnegramSettingHistoryDeletedOutgoing description:TGLocalized(@"OnegramHistory.DeletedOutgoingInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramHistory.FadeDeleted") key:TGOnegramSettingHistoryFadeDeleted],
            [self switchWithTitle:TGLocalized(@"OnegramHistory.SaveEdits") key:TGOnegramSettingHistorySaveEdits description:TGLocalized(@"OnegramHistory.SaveEditsInfo")],
            [self switchWithTitle:TGLocalized(@"OnegramHistory.CopyProtected") key:TGOnegramSettingHistoryCopyProtected description:TGLocalized(@"OnegramHistory.CopyProtectedInfo")],
            [self choiceWithTitle:TGLocalized(@"OnegramHistory.Limit") key:TGOnegramSettingHistoryLimit options:@[@"10 000", @"50 000", @"200 000", TGLocalized(@"OnegramHistory.LimitNone")] description:TGLocalized(@"OnegramHistory.LimitInfo")],
            [self textItemWithTitle:TGLocalized(@"OnegramHistory.DeletedMarkText") key:TGOnegramSettingHistoryDeletedMarkText variant:[TGOnegramMessageHistory deletedMarkText] description:nil placeholder:TGLocalized(@"OnegramHistory.DeletedMark") footer:TGLocalized(@"OnegramHistory.MarkTextInfo") emptyText:TGOnegramEmptyTextIsStored],
            [self textItemWithTitle:TGLocalized(@"OnegramHistory.EditedMarkText") key:TGOnegramSettingHistoryEditedMarkText variant:TGOnegramEditedLabel() description:nil placeholder:TGLocalized(@"Conversation.MessageEditedLabel") footer:TGLocalized(@"OnegramHistory.MarkTextInfo") emptyText:TGOnegramEmptyTextIsStored],
            [self actionWithTitle:TGLocalized(@"OnegramHistory.ExportDatabase") variant:nil pressed:^
            {
                NSError *error = nil;
                bool exported = [TGOnegramMessageHistory exportBackup:&error];
                NSString *message = exported ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramHistory.ExportedDatabase"), [[TGOnegramMessageHistory backupPath] lastPathComponent]] : [[NSString alloc] initWithFormat:TGLocalized(@"OnegramHistory.ExportFailed"), error.localizedDescription ?: @""];
                TGOnegramShowMessage(message);
            }],
            [self actionWithTitle:TGLocalized(@"OnegramHistory.ImportDatabase") variant:nil pressed:^
            {
                NSInteger added = [TGOnegramMessageHistory importBackup];
                NSString *message = added < 0 ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramHistory.ImportMissing"), [[TGOnegramMessageHistory backupPath] lastPathComponent]] : [[NSString alloc] initWithFormat:TGLocalized(@"OnegramHistory.Imported"), (long)added];
                TGOnegramShowMessage(message);
                [weakSelf rebuild];
            }],
            [self actionWithTitle:TGLocalized(@"OnegramHistory.Deleted") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)[TGOnegramMessageHistory deletedMessages].count] pressed:^
            {
                __strong TGOnegramGhostSettingsController *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;
                TGOnegramDeletedMessagesController *controller = [[TGOnegramDeletedMessagesController alloc] init];
                controller.presentation = strongSelf.presentation;
                [strongSelf.navigationController pushViewController:controller animated:true];
            }],
            [self actionWithTitle:TGLocalized(@"OnegramHistory.Clear") variant:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)([TGOnegramMessageHistory savedDeletedCount] + [TGOnegramMessageHistory savedEditsCount])] pressed:^
            {
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramHistory.ClearConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramHistory.Clear") completionBlock:^(bool okButtonPressed)
                {
                    if (okButtonPressed)
                    {
                        [TGOnegramMessageHistory clear];
                        [weakSelf rebuild];
                    }
                }];
            }]
        ] footer:TGLocalized(@"OnegramHistory.Info")]
    ];
}

@end

@interface TGOnegramBubblesSettingsController ()
{
    TGAppearancePreviewCollectionItem *_bubblePreviewItem;
}

@end

@implementation TGOnegramBubblesSettingsController

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramSettings.Bubbles")];
    if (self != nil)
    {
        __weak TGOnegramBubblesSettingsController *weakSelf = self;
        _bubblePreviewItem = [[TGAppearancePreviewCollectionItem alloc] init];
        _bubblePreviewItem.heightChanged = ^
        {
            __strong TGOnegramBubblesSettingsController *strongSelf = weakSelf;
            [strongSelf.collectionLayout invalidateLayout];
        };
        _bubblePreviewItem.messages = [self bubblePreviewMessages];
    }
    return self;
}

- (NSArray *)bubblePreviewMessages
{
    TGMessage *replyMessage = TGOnegramPreviewMessage(1, 2, false, TGLocalized(@"OnegramSettings.PreviewReply"), 18 * 60 + 19);

    TGReplyMessageMediaAttachment *replyAttachment = [[TGReplyMessageMediaAttachment alloc] init];
    replyAttachment.replyMessageId = replyMessage.mid;
    replyAttachment.replyMessage = replyMessage;

    TGMessage *incomingMessage = TGOnegramPreviewMessage(2, 1, false, TGLocalized(@"OnegramSettings.PreviewIncoming"), 18 * 60 + 20);
    incomingMessage.mediaAttachments = @[replyAttachment];

    TGMessage *outgoingMessage = TGOnegramPreviewMessage(3, 2, true, TGLocalized(@"OnegramSettings.PreviewOutgoing"), 18 * 60 + 21);
    outgoingMessage.isEdited = true;
    outgoingMessage.editDate = outgoingMessage.date + 60;

    return @[outgoingMessage, incomingMessage];
}

- (void)settingDidChange:(NSString *)key
{
    if ([key isEqualToString:TGOnegramSettingMessagesReplyAuthorColor] || [key isEqualToString:TGOnegramSettingMessagesEditedPencil])
        _bubblePreviewItem.messages = [self bubblePreviewMessages];
}

- (NSArray *)buildSections
{
    __weak TGOnegramBubblesSettingsController *weakSelf = self;

    NSMutableArray *bubbleItems = [[NSMutableArray alloc] initWithObjects:_bubblePreviewItem, nil];
    if (TGCurrentInterfaceStyle() == 0)
    {
        TGPresentationPallete *pallete = (self.presentation ?: [TGPresentation current]).pallete;
        NSInteger themeRadius = (NSInteger)lroundf((float)[TGPresentationAssets defaultChatBubbleRadius]);
        NSInteger maximumRadius = MAX((NSInteger)15, themeRadius);
        NSInteger storedRadius = [TGOnegramSettings integerForKey:TGOnegramSettingMessagesBubbleRadius];
        TGOnegramSliderCollectionItem *radiusItem = [[TGOnegramSliderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramSettings.BubbleRadius") minimumValue:0 maximumValue:maximumRadius value:storedRadius < 0 ? themeRadius : MIN(storedRadius, maximumRadius)];
        radiusItem.reversed = true;
        radiusItem.valueFormatter = ^NSString *(NSInteger value)
        {
            return value == themeRadius ? TGLocalized(@"OnegramSettings.Default") : [[NSString alloc] initWithFormat:@"%d", (int)value];
        };
        radiusItem.valueChanged = ^(NSInteger value)
        {
            __strong TGOnegramBubblesSettingsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                strongSelf->_bubblePreviewItem.messagePresentation = [TGPresentation presentationWithPallete:pallete bubbleRadius:value == themeRadius ? -1 : value];
        };
        radiusItem.valueCommitted = ^(NSInteger value)
        {
            [TGOnegramSettings setInteger:value == themeRadius ? -1 : value forKey:TGOnegramSettingMessagesBubbleRadius];
        };
        [bubbleItems addObject:radiusItem];
    }
    [bubbleItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.WidePosts") key:TGOnegramSettingMessagesWidePosts description:TGLocalized(@"OnegramSettings.WidePostsInfo")]];
    [bubbleItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.BubbleTails") key:TGOnegramSettingMessagesBubbleTails description:TGLocalized(@"OnegramSettings.BubbleTailsInfo")]];
    [bubbleItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.ReplyAuthorColor") key:TGOnegramSettingMessagesReplyAuthorColor description:TGLocalized(@"OnegramSettings.ReplyAuthorColorInfo")]];
    [bubbleItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.EditedPencil") key:TGOnegramSettingMessagesEditedPencil description:TGLocalized(@"OnegramSettings.EditedPencilInfo")]];

    return @[[self sectionWithHeader:nil items:bubbleItems footer:TGLocalized(@"OnegramSettings.BubblesInfo")]];
}

@end

@implementation TGOnegramAvatarsSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramSettings.Avatars")];
}

- (NSArray *)buildSections
{
    NSMutableArray *sections = [[NSMutableArray alloc] init];

    if (TGCurrentInterfaceStyle() != 0)
    {
        TGOnegramAvatarPreviewCollectionItem *previewItem = [[TGOnegramAvatarPreviewCollectionItem alloc] init];
        TGOnegramSliderCollectionItem *roundnessItem = [self sliderWithTitle:TGLocalized(@"OnegramSettings.AvatarRoundness") key:TGOnegramSettingAppearanceAvatarRoundness minimumValue:-1 maximumValue:100 formatter:^NSString *(NSInteger value)
        {
            return value < 0 ? TGLocalized(@"OnegramSettings.Default") : [[NSString alloc] initWithFormat:@"%d%%", (int)value];
        }];
        __weak TGOnegramAvatarPreviewCollectionItem *weakPreviewItem = previewItem;
        roundnessItem.valueChanged = ^(NSInteger value)
        {
            [TGLetteredAvatarView setCornerRoundness:value < 0 ? -1.0f : (CGFloat)value / 100.0f];
            [weakPreviewItem refresh];
        };
        [sections addObject:[self sectionWithHeader:nil items:@[previewItem, roundnessItem] footer:TGLocalized(@"OnegramSettings.AvatarsInfo")]];
    }

    if (![TGPresentation brandedIOS6Style])
        [sections addObject:[self sectionWithHeader:nil items:@[
            [self switchWithTitle:TGLocalized(@"OnegramAppearance.RoundChatAvatar") key:TGOnegramSettingAppearanceRoundChatAvatar]
        ] footer:nil]];

    return sections;
}

@end

@interface TGOnegramEmojiAndStickersSettingsController ()
{
    TGAppearancePreviewCollectionItem *_stickerPreviewItem;
    TGDocumentMediaAttachment *_previewSticker;
}

@end

@implementation TGOnegramEmojiAndStickersSettingsController

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGAnimatedEmojiStoreDidUpdateNotification object:nil];
}

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramSettings.EmojiAndStickers")];
    if (self != nil)
    {
        __weak TGOnegramEmojiAndStickersSettingsController *weakSelf = self;
        _previewSticker = TGOnegramPreviewSticker();
        _stickerPreviewItem = [[TGAppearancePreviewCollectionItem alloc] init];
        _stickerPreviewItem.heightChanged = ^
        {
            __strong TGOnegramEmojiAndStickersSettingsController *strongSelf = weakSelf;
            [strongSelf.collectionLayout invalidateLayout];
        };
        _stickerPreviewItem.messages = [self stickerPreviewMessages];

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(animatedEmojiStoreUpdated:) name:TGAnimatedEmojiStoreDidUpdateNotification object:nil];
    }
    return self;
}

- (void)animatedEmojiStoreUpdated:(NSNotification *)__unused notification
{
    if ([TGOnegramSettings boolForKey:TGOnegramSettingMessagesAnimatedEmoji])
        _stickerPreviewItem.messages = [self stickerPreviewMessages];
}

- (NSArray *)stickerPreviewMessages
{
    TGMessage *emojiMessage = TGOnegramPreviewMessage(4, 1, false, @"\U0001F44D", 18 * 60 + 21);
    if (_previewSticker == nil)
        return @[emojiMessage];
    TGMessage *stickerMessage = TGOnegramPreviewMessage(5, 2, true, @"", 18 * 60 + 22);
    stickerMessage.mediaAttachments = @[_previewSticker];
    return @[stickerMessage, emojiMessage];
}

- (void)settingDidChange:(NSString *)key
{
    if ([key isEqualToString:TGOnegramSettingMessagesStickerScale])
        _stickerPreviewItem.stickerScale = 0.0f;
    else if ([key isEqualToString:TGOnegramSettingMessagesHideStickerTime] || [key isEqualToString:TGOnegramSettingMessagesAnimatedEmoji] || [key isEqualToString:TGOnegramSettingMessagesAnimatedStickers])
        _stickerPreviewItem.messages = [self stickerPreviewMessages];
}

- (void)setEmojiRenderMode:(TGEmojiRenderMode)mode
{
    if (TGCurrentEmojiRenderMode() == mode)
        return;

    TGSetEmojiRenderMode(mode);
    [_stickerPreviewItem refreshMetrics];
    [self rebuild];
}

- (void)emojiStockPressed
{
    [self setEmojiRenderMode:TGEmojiRenderModeStockOnly];
}

- (void)emojiNewPressed
{
    [self setEmojiRenderMode:TGEmojiRenderModeNewOnly];
}

- (void)emojiCombinedPressed
{
    [self setEmojiRenderMode:TGEmojiRenderModeCombined];
}

- (void)stickerPacksPressed
{
    TGStickerPacksSettingsController *controller = [[TGStickerPacksSettingsController alloc] initWithEditing:false masksMode:false];
    [self.navigationController pushViewController:controller animated:true];
}

- (NSArray *)buildSections
{
    __weak TGOnegramEmojiAndStickersSettingsController *weakSelf = self;

    TGEmojiRenderMode emojiMode = TGCurrentEmojiRenderMode();
    TGCheckCollectionItem *emojiStockItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.EmojiStockOnly") action:@selector(emojiStockPressed)];
    emojiStockItem.isChecked = emojiMode == TGEmojiRenderModeStockOnly;
    TGCheckCollectionItem *emojiNewItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.EmojiNewOnly") action:@selector(emojiNewPressed)];
    emojiNewItem.isChecked = emojiMode == TGEmojiRenderModeNewOnly;
    TGCheckCollectionItem *emojiCombinedItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.EmojiCombined") action:@selector(emojiCombinedPressed)];
    emojiCombinedItem.isChecked = emojiMode == TGEmojiRenderModeCombined;

    NSMutableArray *stickerItems = [[NSMutableArray alloc] init];
    [stickerItems addObject:_stickerPreviewItem];
    TGOnegramSliderCollectionItem *stickerItem = [self sliderWithTitle:TGLocalized(@"OnegramSettings.StickerSize") key:TGOnegramSettingMessagesStickerScale minimumValue:50 maximumValue:130 formatter:TGOnegramPercentFormatter];
    stickerItem.step = 5;
    stickerItem.valueChanged = ^(NSInteger value)
    {
        __strong TGOnegramEmojiAndStickersSettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_stickerPreviewItem.stickerScale = (CGFloat)value / 100.0f;
    };
    [stickerItems addObject:stickerItem];
    if (![TGPresentation brandedIOS6Style])
        [stickerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.HideStickerTime") key:TGOnegramSettingMessagesHideStickerTime description:TGLocalized(@"OnegramSettings.HideStickerTimeInfo")]];
    [stickerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.AnimatedStickers") key:TGOnegramSettingMessagesAnimatedStickers description:TGLocalized(@"OnegramSettings.AnimatedStickersInfo")]];
    [stickerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.AnimatedEmoji") key:TGOnegramSettingMessagesAnimatedEmoji description:TGLocalized(@"OnegramSettings.AnimatedEmojiInfo")]];
    [stickerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.ExtendedRecentStickers") key:TGOnegramSettingStickersExtendedRecent description:TGLocalized(@"OnegramSettings.ExtendedRecentStickersInfo")]];
    [stickerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.ExtendedFavedStickers") key:TGOnegramSettingStickersExtendedFaved description:TGLocalized(@"OnegramSettings.ExtendedFavedStickersInfo")]];
    [stickerItems addObject:[self switchWithTitle:TGLocalized(@"OnegramSettings.StandardEmojiFirst") key:TGOnegramSettingStickersStandardEmojiFirst description:TGLocalized(@"OnegramSettings.StandardEmojiFirstInfo")]];

    return @[
        [self sectionWithHeader:TGLocalized(@"Appearance.Emoji") items:@[emojiStockItem, emojiNewItem, emojiCombinedItem] footer:nil],
        [self sectionWithHeader:TGLocalized(@"OnegramSettings.Stickers") items:stickerItems footer:TGLocalized(@"OnegramSettings.StickersInfo")],
        [self sectionWithHeader:nil items:@[
            [self actionWithTitle:TGLocalized(@"OnegramSettings.StickerPacks") variant:nil pressed:^
            {
                [weakSelf stickerPacksPressed];
            }]
        ] footer:nil]
    ];
}

@end

@interface TGOnegramAppIconSettingsController ()
{
    NSArray *_iconItems;
    bool _applying;
}

@end

@implementation TGOnegramAppIconSettingsController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramSettings.AppIcon")];
}

- (NSArray *)buildSections
{
    __weak TGOnegramAppIconSettingsController *weakSelf = self;
    TGOnegramAppIcon *currentIcon = [TGOnegramAppIcons currentIcon];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (NSArray *icons in [TGOnegramAppIcons iconGroups])
    {
        TGOnegramAppIconCollectionItem *item = [[TGOnegramAppIconCollectionItem alloc] initWithIcons:icons];
        item.selectedIdentifier = currentIcon.identifier;
        item.pressed = ^(TGOnegramAppIcon *icon)
        {
            [weakSelf iconPressed:icon];
        };
        [items addObject:item];
    }
    _iconItems = items;

    NSString *footer = nil;
    switch ([TGOnegramAppIcons switching])
    {
        case TGOnegramAppIconSwitchingRewrite:
            footer = TGLocalized(@"OnegramSettings.AppIconRewriteInfo");
            break;
        case TGOnegramAppIconSwitchingUnavailable:
            footer = TGLocalized(@"OnegramSettings.AppIconUnavailableInfo");
            break;
        default:
            break;
    }
    return @[[self sectionWithHeader:nil items:items footer:footer]];
}

- (void)iconPressed:(TGOnegramAppIcon *)icon
{
    if (_applying || [icon.identifier isEqualToString:[TGOnegramAppIcons currentIcon].identifier])
        return;

    TGOnegramAppIconSwitching switching = [TGOnegramAppIcons switching];
    if (switching == TGOnegramAppIconSwitchingUnavailable)
    {
        TGOnegramShowMessage(TGLocalized(@"OnegramSettings.AppIconUnavailableInfo"));
        return;
    }

    _applying = true;
    TGProgressWindow *progressWindow = nil;
    if (switching == TGOnegramAppIconSwitchingRewrite)
    {
        progressWindow = [[TGProgressWindow alloc] init];
        [progressWindow showWithDelay:0.1];
    }

    __weak TGOnegramAppIconSettingsController *weakSelf = self;
    [TGOnegramAppIcons selectIcon:icon completion:^(bool succeeded)
    {
        [progressWindow dismiss:true];
        __strong TGOnegramAppIconSettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_applying = false;
            if (succeeded)
            {
                for (TGOnegramAppIconCollectionItem *iconItem in strongSelf->_iconItems)
                    iconItem.selectedIdentifier = icon.identifier;
            }
        }

        if (!succeeded)
        {
            TGOnegramShowMessage(TGLocalized(@"OnegramSettings.AppIconFailed"));
            return;
        }

        if (switching != TGOnegramAppIconSwitchingRewrite)
            return;

        if ([TGOnegramAppIcons canRestartHomeScreen])
        {
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramSettings.AppIconRestartInfo") cancelButtonTitle:TGLocalized(@"OnegramSettings.AppIconRestartLater") okButtonTitle:TGLocalized(@"OnegramSettings.AppIconRestartNow") completionBlock:^(bool okButtonPressed)
            {
                if (okButtonPressed)
                {
                    [TGCrashReportCenter prepareForExpectedTermination];
                    [TGOnegramAppIcons restartHomeScreen];
                }
            }];
        }
        else
            TGOnegramShowMessage(TGLocalized(@"OnegramSettings.AppIconRebootInfo"));
    }];
}

@end
