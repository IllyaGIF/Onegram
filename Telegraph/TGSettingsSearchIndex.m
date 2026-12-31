#import "TGSettingsSearchIndex.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAccountSettingsController.h"
#import "TGAppDelegate.h"
#import "TGAppearanceController.h"
#import "TGAuthSessionsController.h"
#import "TGButtonCollectionItem.h"
#import "TGCacheController.h"
#import "TGChatSettingsController.h"
#import "TGCheckCollectionItem.h"
#import "TGCollectionMenuController.h"
#import "TGDialogFiltersController.h"
#import "TGDisclosureActionCollectionItem.h"
#import "TGEditProfileController.h"
#import "TGHeaderCollectionItem.h"
#import "TGInterfaceManager.h"
#import "TGLocalizationSelectionController.h"
#import "TGNotificationSettingsController.h"
#import "TGOnegramCoreController.h"
#import "TGOnegramSettingsPages.h"
#import "TGOnegramSliderCollectionItem.h"
#import "TGPeerQRCodeController.h"
#import "TGDatabase.h"
#import "TGPresentation.h"
#import "TGPrivacySettingsController.h"
#import "TGPrivateDataSettingsController.h"
#import "TGProxySetupController.h"
#import "TGRecentCallsController.h"
#import "TGStickerPacksSettingsController.h"
#import "TGSwitchCollectionItem.h"
#import "TGTelegraph.h"
#import "TGVariantCollectionItem.h"

static NSString *const TGSettingsSearchRecentDefaultsKey = @"TGSettingsSearchRecentEntries";
static const NSUInteger TGSettingsSearchRecentLimit = 20;

typedef void (^TGSettingsSearchOpenBlock)(UIViewController *controller);
typedef UIViewController *(^TGSettingsSearchControllerFactory)(void);

static NSArray *TGSettingsSearchWords(NSString *text)
{
    NSString *foldedText = [[text stringByFoldingWithOptions:NSDiacriticInsensitiveSearch | NSCaseInsensitiveSearch | NSWidthInsensitiveSearch locale:[NSLocale currentLocale]] lowercaseString];
    NSMutableArray *words = [[NSMutableArray alloc] init];
    for (NSString *word in [foldedText componentsSeparatedByCharactersInSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]])
    {
        if (word.length != 0)
            [words addObject:word];
    }
    return words;
}

static bool TGSettingsSearchWordsMatch(NSArray *queryWords, NSArray *words)
{
    for (NSString *queryWord in queryWords)
    {
        bool found = false;
        for (NSString *word in words)
        {
            if ([word hasPrefix:queryWord])
            {
                found = true;
                break;
            }
        }
        if (!found)
            return false;
    }
    return queryWords.count != 0;
}

static NSString *TGSettingsSearchItemTitle(TGCollectionItem *item)
{
    static NSArray *itemClasses = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        itemClasses = @[[TGButtonCollectionItem class], [TGVariantCollectionItem class], [TGSwitchCollectionItem class], [TGDisclosureActionCollectionItem class], [TGCheckCollectionItem class], [TGOnegramSliderCollectionItem class]];
    });
    for (Class itemClass in itemClasses)
    {
        if ([item isKindOfClass:itemClass])
            return [item valueForKey:@"title"];
    }
    return nil;
}

@interface TGSettingsSearchEntry ()
{
    NSArray *_titleWords;
    NSArray *_allWords;
    TGSettingsSearchOpenBlock _open;
}

@end

@implementation TGSettingsSearchEntry

- (instancetype)initWithIdentifier:(NSString *)identifier title:(NSString *)title path:(NSString *)path keywords:(NSString *)keywords open:(TGSettingsSearchOpenBlock)open
{
    self = [super init];
    if (self != nil)
    {
        _identifier = identifier;
        _title = title;
        _path = path;
        _titleWords = TGSettingsSearchWords(title);
        _allWords = [_titleWords arrayByAddingObjectsFromArray:TGSettingsSearchWords(keywords)];
        _open = [open copy];
    }
    return self;
}

- (bool)titleMatchesWords:(NSArray *)words
{
    return TGSettingsSearchWordsMatch(words, _titleWords);
}

- (bool)matchesWords:(NSArray *)words
{
    return TGSettingsSearchWordsMatch(words, _allWords);
}

- (void)openFromController:(UIViewController *)controller
{
    _open(controller);
}

@end

@interface TGSettingsSearchIndex ()
{
    NSMutableArray *_entries;
    NSMutableDictionary *_entriesByIdentifier;
    NSMutableArray *_pendingPages;
    NSDictionary *_keywordsByTitle;
    bool _started;
}

@end

@implementation TGSettingsSearchIndex

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _entries = [[NSMutableArray alloc] init];
        _entriesByIdentifier = [[NSMutableDictionary alloc] init];
        _pendingPages = [[NSMutableArray alloc] init];
        _keywordsByTitle = [TGSettingsSearchIndex keywordsByTitle];
    }
    return self;
}

+ (NSDictionary *)keywordsByTitle
{
    NSDictionary *keywordKeys = @{
        @"EditProfile.Title": @"EditProfile.Title",
        @"Settings.PhoneNumber": @"EditProfile.PhoneNumber",
        @"Settings.Username": @"EditProfile.Username",
        @"Settings.Logout": @"EditProfile.Logout",
        @"CallSettings.RecentCalls": @"Calls.Title",
        @"Appearance.CallsTabIcon": @"Calls.CallTab",
        @"ChatSettings.Stickers": @"Stickers.Title",
        @"Stickers.SuggestStickers": @"Stickers.SuggestStickers",
        @"StickerPacksSettings.FeaturedPacks": @"Stickers.FeaturedPacks",
        @"StickerPacksSettings.ArchivedPacks": @"Stickers.ArchivedPacks",
        @"MaskStickerSettings.Title": @"Stickers.Masks",
        @"Settings.NotificationsAndSounds": @"Notifications.Title",
        @"Notifications.MessageNotificationsAlert": @"Notifications.MessageNotificationsAlert",
        @"Notifications.MessageNotificationsPreview": @"Notifications.MessageNotificationsPreview",
        @"Notifications.MessageNotificationsSound": @"Notifications.MessageNotificationsSound",
        @"Notifications.MessageNotificationsExceptions": @"Notifications.MessageNotificationsExceptions",
        @"Notifications.InAppNotificationsSounds": @"Notifications.InAppNotificationsSound",
        @"Notifications.InAppNotificationsVibrate": @"Notifications.InAppNotificationsVibrate",
        @"Notifications.InAppNotificationsPreview": @"Notifications.InAppNotificationsPreview",
        @"Notifications.Badge.IncludeMutedChats": @"Notifications.BadgeIncludeMutedChats",
        @"Notifications.Badge.IncludeChannels": @"Notifications.BadgeIncludeMutedChannels",
        @"Notifications.Badge.CountUnreadMessages": @"Notifications.BadgeCountUnreadMessages",
        @"NotificationSettings.ContactJoined": @"Notifications.ContactJoined",
        @"Notifications.ResetAllNotifications": @"Notifications.ResetAllNotifications",
        @"Settings.PrivacySettings": @"Privacy.Title",
        @"Settings.BlockedUsers": @"Privacy.BlockedUsers",
        @"PrivacySettings.LastSeen": @"Privacy.LastSeen",
        @"Privacy.Calls": @"Privacy.Calls",
        @"PrivacySettings.InviteItem": @"Privacy.GroupsAndChannels",
        @"PrivacySettings.Passcode": @"Privacy.Passcode",
        @"PrivacySettings.PasscodeAndTouchId": @"Privacy.PasscodeAndTouchId",
        @"PrivacySettings.PasscodeAndFaceId": @"Privacy.PasscodeAndFaceId",
        @"PrivacySettings.TwoStepAuth": @"Privacy.TwoStepAuth",
        @"Settings.Devices": @"Privacy.AuthSessions",
        @"PrivacySettings.DeleteAccountIfAwayFor": @"Privacy.DeleteAccountIfAwayFor",
        @"PrivacySettings.DataSettings": @"Privacy.Data.Title",
        @"Privacy.ContactsReset": @"Privacy.Data.ContactsReset",
        @"Privacy.ContactsSync": @"Privacy.Data.ContactsSync",
        @"Privacy.TopPeers": @"Privacy.Data.TopPeers",
        @"Privacy.DeleteDrafts": @"Privacy.Data.DeleteDrafts",
        @"Privacy.PaymentsClearInfo": @"Privacy.Data.ClearPaymentsInfo",
        @"Privacy.SecretChatsLinkPreviews": @"Privacy.Data.SecretChatLinkPreview",
        @"ChatSettings.OpenLinksIn": @"ChatSettings.OpenLinksIn",
        @"Settings.ChatSettings": @"Data.Title",
        @"Cache.Title": @"Data.Storage.Title",
        @"Cache.KeepMedia": @"Data.Storage.KeepMedia",
        @"NetworkUsageSettings.Title": @"Data.NetworkUsage",
        @"ChatSettings.AutoDownloadReset": @"Data.AutoDownloadReset",
        @"ChatSettings.AutoPlayAnimations": @"Data.AutoplayGifs",
        @"CallSettings.UseLessData": @"Data.CallsUseLessData",
        @"Settings.SaveIncomingPhotos": @"Data.SaveIncomingPhotos",
        @"Settings.SaveEditedPhotos": @"Data.SaveEditedPhotos",
        @"Settings.Proxy": @"Proxy.Title",
        @"SocksProxySetup.AddProxy": @"Proxy.AddProxy",
        @"SocksProxySetup.UseForCalls": @"Proxy.UseForCalls",
        @"Settings.Appearance": @"Appearance.Title",
        @"Appearance.TextSize": @"Appearance.TextSize",
        @"Settings.ChatBackground": @"Appearance.ChatBackground",
        @"Appearance.AutoNightTheme": @"Appearance.AutoNightTheme",
        @"Appearance.ColorTheme": @"Appearance.ColorTheme",
        @"Settings.SavedMessages": @"SavedMessages",
        @"Settings.AppLanguage": @"AppLanguage",
        @"Devices.EndOtherSessions": @"Devices.TerminateOtherSessions",
        @"Devices.ScanQR": @"Devices.LinkDesktopDevice"
    };
    NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
    [keywordKeys enumerateKeysAndObjectsUsingBlock:^(NSString *titleKey, NSString *keywordKey, __unused BOOL *stop)
    {
        NSString *fullKey = [@"SettingsSearch.Synonyms." stringByAppendingString:keywordKey];
        NSString *keywords = TGLocalized(fullKey);
        if (![keywords isEqualToString:fullKey] && keywords.length > 1)
            result[TGLocalized(titleKey)] = keywords;
    }];
    return result;
}

+ (NSString *)pathWithComponents:(NSArray *)components
{
    return [components componentsJoinedByString:@" › "];
}

+ (void)pushController:(UIViewController *)target fromController:(UIViewController *)controller
{
    if ([target respondsToSelector:@selector(setPresentation:)])
        [(TGCollectionMenuController *)target setPresentation:[TGPresentation current]];
    [controller.navigationController pushViewController:target animated:true];
}

- (void)addEntry:(TGSettingsSearchEntry *)entry
{
    if (entry.title.length == 0 || _entriesByIdentifier[entry.identifier] != nil)
        return;
    _entriesByIdentifier[entry.identifier] = entry;
    [_entries addObject:entry];
}

- (void)addActionWithIdentifier:(NSString *)identifier title:(NSString *)title open:(TGSettingsSearchOpenBlock)open
{
    [self addEntry:[[TGSettingsSearchEntry alloc] initWithIdentifier:identifier title:title path:nil keywords:_keywordsByTitle[title ?: @""] open:open]];
}

- (void)addPageWithIdentifier:(NSString *)identifier title:(NSString *)title parentPath:(NSArray *)parentPath factory:(TGSettingsSearchControllerFactory)factory
{
    [self addEntry:[[TGSettingsSearchEntry alloc] initWithIdentifier:identifier title:title path:[TGSettingsSearchIndex pathWithComponents:parentPath] keywords:_keywordsByTitle[title ?: @""] open:^(UIViewController *controller)
    {
        UIViewController *target = factory();
        if (target != nil)
            [TGSettingsSearchIndex pushController:target fromController:controller];
    }]];
}

- (void)addItemWithTitle:(NSString *)title header:(NSString *)header alias:(NSString *)alias pageIdentifier:(NSString *)pageIdentifier path:(NSArray *)path factory:(TGSettingsSearchControllerFactory)factory
{
    NSString *itemIdentifier = alias.length != 0 ? alias : [[NSString alloc] initWithFormat:@"%@#%@", header ?: @"", title];
    NSString *identifier = [[NSString alloc] initWithFormat:@"%@/%@", pageIdentifier, itemIdentifier];
    [self addEntry:[[TGSettingsSearchEntry alloc] initWithIdentifier:identifier title:title path:[TGSettingsSearchIndex pathWithComponents:path] keywords:_keywordsByTitle[title ?: @""] open:^(UIViewController *controller)
    {
        UIViewController *target = factory();
        if (target == nil)
            return;
        bool focused = alias.length != 0 && [target isKindOfClass:[TGOnegramSettingsController class]] && [(TGOnegramSettingsController *)target focusItemWithLinkAlias:alias];
        if (!focused && [target isKindOfClass:[TGCollectionMenuController class]])
            [(TGCollectionMenuController *)target focusItemWithTitle:title header:header];
        [TGSettingsSearchIndex pushController:target fromController:controller];
    }]];
}

- (void)addItemsFromSections:(NSArray *)sections pageIdentifier:(NSString *)pageIdentifier path:(NSArray *)path factory:(TGSettingsSearchControllerFactory)factory
{
    NSCountedSet *titleCounts = [[NSCountedSet alloc] init];
    for (TGCollectionMenuSection *section in sections)
    {
        for (TGCollectionItem *item in section.items)
        {
            NSString *title = TGSettingsSearchItemTitle(item);
            if (title.length != 0)
                [titleCounts addObject:title];
        }
    }
    for (TGCollectionMenuSection *section in sections)
    {
        NSString *header = nil;
        for (TGCollectionItem *item in section.items)
        {
            if ([item isKindOfClass:[TGHeaderCollectionItem class]])
            {
                header = ((TGHeaderCollectionItem *)item).title;
                continue;
            }
            NSString *title = TGSettingsSearchItemTitle(item);
            if (title.length == 0)
                continue;
            bool ambiguous = [titleCounts countForObject:title] > 1;
            NSArray *itemPath = ambiguous && header.length != 0 ? [path arrayByAddingObject:header] : path;
            [self addItemWithTitle:title header:header alias:item.linkAlias pageIdentifier:pageIdentifier path:itemPath factory:factory];
        }
    }
}

- (void)addScannedPageWithIdentifier:(NSString *)identifier path:(NSArray *)path factory:(TGSettingsSearchControllerFactory)factory
{
    __weak TGSettingsSearchIndex *weakSelf = self;
    [_pendingPages addObject:[^
    {
        __strong TGSettingsSearchIndex *strongSelf = weakSelf;
        UIViewController *controller = factory();
        NSArray *sections = nil;
        if ([controller isKindOfClass:[TGOnegramSettingsController class]])
            sections = [(TGOnegramSettingsController *)controller searchableSections];
        else if ([controller isKindOfClass:[TGCollectionMenuController class]])
            sections = ((TGCollectionMenuController *)controller).menuSections.sections;
        [strongSelf addItemsFromSections:sections pageIdentifier:identifier path:path factory:factory];
    } copy]];
}

- (void)addItemsWithTitleKeys:(NSArray *)titleKeys pageIdentifier:(NSString *)pageIdentifier path:(NSArray *)path factory:(TGSettingsSearchControllerFactory)factory
{
    for (NSString *titleKey in titleKeys)
        [self addItemWithTitle:TGLocalized(titleKey) header:nil alias:titleKey pageIdentifier:pageIdentifier path:path factory:factory];
}

- (void)startLoading
{
    if (_started)
        return;
    _started = true;
    [self addAccountPages];
    [self addOnegramPages];
    [self loadNextPage];
}

- (void)addAccountPages
{
    [self addActionWithIdentifier:@"savedMessages" title:TGLocalized(@"Settings.SavedMessages") open:^(__unused UIViewController *controller)
    {
        [[TGInterfaceManager instance] navigateToConversationWithId:TGTelegraphInstance.clientUserId conversation:nil performActions:nil atMessage:nil clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false navigationController:nil selectChat:false animated:true];
    }];
    [self addPageWithIdentifier:@"recentCalls" title:TGLocalized(@"CallSettings.RecentCalls") parentPath:nil factory:^UIViewController *
    {
        return [[TGRecentCallsController alloc] initWithController:TGAppDelegateInstance.rootController.callsController];
    }];
    [self addPageWithIdentifier:@"qrCode" title:TGLocalized(@"PeerQRCode.Title") parentPath:nil factory:^UIViewController *
    {
        TGUser *user = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
        return user == nil ? nil : [[TGPeerQRCodeController alloc] initWithUser:user];
    }];
    [self addPageWithIdentifier:@"language" title:TGLocalized(@"Settings.AppLanguage") parentPath:nil factory:^UIViewController *
    {
        return [[TGLocalizationSelectionController alloc] init];
    }];

    TGSettingsSearchControllerFactory profileFactory = ^UIViewController *
    {
        return [[TGEditProfileController alloc] init];
    };
    NSString *profileTitle = TGLocalized(@"EditProfile.Title");
    [self addPageWithIdentifier:@"profile" title:profileTitle parentPath:nil factory:profileFactory];
    [self addScannedPageWithIdentifier:@"profile" path:@[profileTitle] factory:profileFactory];

    TGSettingsSearchControllerFactory notificationsFactory = ^UIViewController *
    {
        return [[TGNotificationSettingsController alloc] init];
    };
    NSString *notificationsTitle = TGLocalized(@"Settings.NotificationsAndSounds");
    [self addPageWithIdentifier:@"notifications" title:notificationsTitle parentPath:nil factory:notificationsFactory];
    [self addScannedPageWithIdentifier:@"notifications" path:@[notificationsTitle] factory:notificationsFactory];

    TGSettingsSearchControllerFactory privacyFactory = ^UIViewController *
    {
        return [[TGPrivacySettingsController alloc] init];
    };
    NSString *privacyTitle = TGLocalized(@"Settings.PrivacySettings");
    [self addPageWithIdentifier:@"privacy" title:privacyTitle parentPath:nil factory:privacyFactory];
    [self addScannedPageWithIdentifier:@"privacy" path:@[privacyTitle] factory:privacyFactory];
    [self addScannedPageWithIdentifier:@"privateData" path:@[privacyTitle, TGLocalized(@"PrivacySettings.DataSettings")] factory:^UIViewController *
    {
        return [[TGPrivateDataSettingsController alloc] init];
    }];

    TGSettingsSearchControllerFactory dataFactory = ^UIViewController *
    {
        return [[TGChatSettingsController alloc] init];
    };
    NSString *dataTitle = TGLocalized(@"Settings.ChatSettings");
    [self addPageWithIdentifier:@"data" title:dataTitle parentPath:nil factory:dataFactory];
    [self addScannedPageWithIdentifier:@"data" path:@[dataTitle] factory:dataFactory];
    [self addItemsWithTitleKeys:@[@"Cache.KeepMedia"] pageIdentifier:@"cache" path:@[dataTitle, TGLocalized(@"Cache.Title")] factory:^UIViewController *
    {
        return [[TGCacheController alloc] init];
    }];

    TGSettingsSearchControllerFactory appearanceFactory = ^UIViewController *
    {
        return [[TGAppearanceController alloc] init];
    };
    NSString *appearanceTitle = TGLocalized(@"Settings.Appearance");
    [self addPageWithIdentifier:@"appearance" title:appearanceTitle parentPath:nil factory:appearanceFactory];
    [self addScannedPageWithIdentifier:@"appearance" path:@[appearanceTitle] factory:appearanceFactory];

    TGSettingsSearchControllerFactory foldersFactory = ^UIViewController *
    {
        return [[TGDialogFiltersController alloc] init];
    };
    NSString *foldersTitle = TGLocalized(@"DialogFilters.Title");
    [self addPageWithIdentifier:@"folders" title:foldersTitle parentPath:nil factory:foldersFactory];
    [self addItemsWithTitleKeys:@[@"DialogFilters.Create", @"DialogFilters.ShowTags"] pageIdentifier:@"folders" path:@[foldersTitle] factory:foldersFactory];

    TGSettingsSearchControllerFactory devicesFactory = ^UIViewController *
    {
        return [[TGAuthSessionsController alloc] init];
    };
    NSString *devicesTitle = TGLocalized(@"Settings.Devices");
    [self addPageWithIdentifier:@"devices" title:devicesTitle parentPath:nil factory:devicesFactory];
    [self addItemsWithTitleKeys:@[@"Devices.ScanQR", @"AuthSessions.TerminateIfAwayFor"] pageIdentifier:@"devices" path:@[devicesTitle] factory:devicesFactory];

    TGSettingsSearchControllerFactory stickersFactory = ^UIViewController *
    {
        return [[TGStickerPacksSettingsController alloc] initWithEditing:false masksMode:false];
    };
    NSString *stickersTitle = TGLocalized(@"ChatSettings.Stickers");
    [self addPageWithIdentifier:@"stickers" title:stickersTitle parentPath:nil factory:stickersFactory];
    [self addItemsWithTitleKeys:@[@"Stickers.SuggestStickers", @"StickerPacksSettings.FeaturedPacks", @"StickerPacksSettings.ArchivedPacks", @"MaskStickerSettings.Title"] pageIdentifier:@"stickers" path:@[stickersTitle] factory:stickersFactory];

    TGSettingsSearchControllerFactory proxyFactory = ^UIViewController *
    {
        return [[TGProxySetupController alloc] init];
    };
    NSString *proxyTitle = TGLocalized(@"Settings.Proxy");
    [self addPageWithIdentifier:@"proxy" title:proxyTitle parentPath:nil factory:proxyFactory];
    [self addItemsWithTitleKeys:@[@"SocksProxySetup.AddProxy", @"OnegramProxy.AutoSwitch", @"OnegramProxy.DisableOnVPN", @"OnegramProxy.NetworkRule", @"OnegramProxy.ImportClipboard"] pageIdentifier:@"proxy" path:@[proxyTitle] factory:proxyFactory];

    [self addActionWithIdentifier:@"faq" title:TGLocalized(@"SettingsSearch.FAQ") open:^(__unused UIViewController *controller)
    {
        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"https://telegram.org/faq"]];
    }];
}

- (void)addOnegramPages
{
    NSString *rootTitle = TGLocalized(@"OnegramSettings.Title");
    [self addPageWithIdentifier:@"onegram" title:rootTitle parentPath:nil factory:^UIViewController *
    {
        return [[TGOnegramRootSettingsController alloc] init];
    }];
    [self addActionWithIdentifier:@"onegramCore" title:TGLocalized(@"OnegramCore.Title") open:^(UIViewController *controller)
    {
        [TGOnegramCoreController presentFromViewController:controller];
    }];

    __weak TGSettingsSearchIndex *weakSelf = self;
    for (NSString *pageName in TGOnegramSettingsSearchPageNames())
    {
        [_pendingPages addObject:[^
        {
            __strong TGSettingsSearchIndex *strongSelf = weakSelf;
            TGOnegramSettingsController *page = TGOnegramSettingsPageNamed(pageName);
            NSString *pageTitle = page.settingsTitle;
            if (page == nil || pageTitle.length == 0)
                return;
            NSString *pageIdentifier = [@"onegram." stringByAppendingString:pageName];
            TGSettingsSearchControllerFactory factory = ^UIViewController *
            {
                return TGOnegramSettingsPageNamed(pageName);
            };
            [strongSelf addPageWithIdentifier:pageIdentifier title:pageTitle parentPath:@[rootTitle] factory:factory];
            if (TGOnegramSettingsPageHasSearchableItems(pageName))
                [strongSelf addItemsFromSections:[page searchableSections] pageIdentifier:pageIdentifier path:@[rootTitle, pageTitle] factory:factory];
        } copy]];
    }
}

- (void)loadNextPage
{
    if (_pendingPages.count == 0)
    {
        _isComplete = true;
        if (_updated != nil)
            _updated();
        return;
    }
    void (^page)(void) = _pendingPages.firstObject;
    [_pendingPages removeObjectAtIndex:0];
    page();
    __weak TGSettingsSearchIndex *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGSettingsSearchIndex *strongSelf = weakSelf;
        [strongSelf loadNextPage];
    });
}

- (NSArray *)entriesMatchingQuery:(NSString *)query
{
    NSArray *words = TGSettingsSearchWords(query);
    NSMutableArray *titleMatches = [[NSMutableArray alloc] init];
    NSMutableArray *keywordMatches = [[NSMutableArray alloc] init];
    for (TGSettingsSearchEntry *entry in _entries)
    {
        if ([entry titleMatchesWords:words])
            [titleMatches addObject:entry];
        else if ([entry matchesWords:words])
            [keywordMatches addObject:entry];
    }
    return [titleMatches arrayByAddingObjectsFromArray:keywordMatches];
}

- (NSArray *)recentIdentifiers
{
    return [[NSUserDefaults standardUserDefaults] arrayForKey:TGSettingsSearchRecentDefaultsKey] ?: @[];
}

- (NSArray *)recentEntries
{
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (NSString *identifier in [self recentIdentifiers])
    {
        TGSettingsSearchEntry *entry = _entriesByIdentifier[identifier];
        if (entry != nil)
            [entries addObject:entry];
    }
    return entries;
}

- (void)addRecentEntry:(TGSettingsSearchEntry *)entry
{
    NSMutableArray *identifiers = [[NSMutableArray alloc] initWithArray:[self recentIdentifiers]];
    [identifiers removeObject:entry.identifier];
    [identifiers insertObject:entry.identifier atIndex:0];
    if (identifiers.count > TGSettingsSearchRecentLimit)
        [identifiers removeObjectsInRange:NSMakeRange(TGSettingsSearchRecentLimit, identifiers.count - TGSettingsSearchRecentLimit)];
    [[NSUserDefaults standardUserDefaults] setObject:identifiers forKey:TGSettingsSearchRecentDefaultsKey];
}

- (void)clearRecentEntries
{
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:TGSettingsSearchRecentDefaultsKey];
}

@end
