#import "TGPrivacySettingsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGTelegramNetworking.h"
#import "TGPresentation.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocalization.h"
#import "TGTLDynamic.h"
#import "TGAppConfiguration.h"
#import "TGOnegramBrowser.h"
#import "TGOnegramSettings.h"

#import "TGVariantCollectionItem.h"
#import "TGDisclosureActionCollectionItem.h"
#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGSwitchCollectionItem.h"

#import "TGPrivacySignals.h"
#import "TGPrivacyInterface.h"
#import "TGPrivacyRuleController.h"
#import "TGMessagesPrivacyController.h"
#import "TGGlobalAutoDeleteController.h"
#import "TGLoginEmailController.h"
#import "TGBlockedController.h"
#import "TGDeleteAccountController.h"
#import "TGPasswordSettingsController.h"
#import "TGPasscodeSettingsController.h"
#import "TGPasswordConfirmationController.h"
#import "TGPrivateDataSettingsController.h"
#import "TGAuthSessionsController.h"
#import "TGAuthSessionListSignals.h"
#import "TGPasswordEntryController.h"

#import "TGCustomAlertView.h"
#import "TGCustomActionSheet.h"

#import "TGTwoStepConfigSignal.h"
#import "TGTwoStepSetPaswordSignal.h"

static NSString *const TGPrivacyArchiveField = @"archive_and_mute_new_noncontact_peers";
static const int32_t TGPrivacyDaysInMonth = 30;
static const NSTimeInterval TGPrivacyReviewDelay = 0.6;

static NSArray *TGPrivacyDisplayedKeys(void)
{
    return @[@(TGPrivacyRuleKeyPhoneNumber), @(TGPrivacyRuleKeyLastSeen), @(TGPrivacyRuleKeyProfilePhoto), @(TGPrivacyRuleKeyBio), @(TGPrivacyRuleKeyGifts), @(TGPrivacyRuleKeyBirthday), @(TGPrivacyRuleKeySavedMusic), @(TGPrivacyRuleKeyForwards), @(TGPrivacyRuleKeyCalls), @(TGPrivacyRuleKeyVoiceMessages), @(TGPrivacyRuleKeyInvites)];
}

static NSArray *TGPrivacyAuxiliaryKeys(void)
{
    return @[@(TGPrivacyRuleKeyAddedByPhone), @(TGPrivacyRuleKeyCallsP2P), @(TGPrivacyRuleKeyNoPaidMessages)];
}

@interface TGPrivacySettingsController () <ASWatcher>
{
    TGVariantCollectionItem *_blockedUsersItem;
    TGVariantCollectionItem *_websitesItem;
    TGVariantCollectionItem *_passcodeItem;
    TGVariantCollectionItem *_twoStepItem;
    TGVariantCollectionItem *_autoDeleteItem;
    TGVariantCollectionItem *_loginEmailItem;
    TGVariantCollectionItem *_messagesItem;
    TGVariantCollectionItem *_accountLifetimeItem;
    TGVariantCollectionItem *_browserItem;
    TGSwitchCollectionItem *_autoArchiveItem;
    NSMutableDictionary *_ruleItems;

    NSArray *_websites;
    NSDictionary *_configuration;
    NSString *_loginEmailPattern;
    bool _passwordStateLoaded;
    NSNumber *_autoDeletePeriod;
    NSNumber *_accountLifetimeDays;
    bool _reviewsCalls;
    bool _reviewsInvites;
    bool _isVisible;

    SMetaDisposable *_twoStepConfigDisposable;
    SMetaDisposable *_passwordStateDisposable;
    SMetaDisposable *_rulesDisposable;
    SMetaDisposable *_globalSettingsDisposable;
    SMetaDisposable *_archiveDisposable;
    SMetaDisposable *_lifetimeDisposable;
    SMetaDisposable *_autoDeleteDisposable;
    SMetaDisposable *_websitesDisposable;
    SMetaDisposable *_configurationDisposable;
    SMetaDisposable *_openedRuleDisposable;
}

@property (nonatomic, strong) ASHandle *actionHandle;

@end

@implementation TGPrivacySettingsController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];

        self.title = TGLocalized(@"PrivacySettings.Title");
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];

        _twoStepConfigDisposable = [[SMetaDisposable alloc] init];
        _passwordStateDisposable = [[SMetaDisposable alloc] init];
        _rulesDisposable = [[SMetaDisposable alloc] init];
        _globalSettingsDisposable = [[SMetaDisposable alloc] init];
        _archiveDisposable = [[SMetaDisposable alloc] init];
        _lifetimeDisposable = [[SMetaDisposable alloc] init];
        _autoDeleteDisposable = [[SMetaDisposable alloc] init];
        _websitesDisposable = [[SMetaDisposable alloc] init];
        _configurationDisposable = [[SMetaDisposable alloc] init];
        _openedRuleDisposable = [[SMetaDisposable alloc] init];
        _configuration = [TGAppConfiguration currentConfiguration];

        [self setupItems];
        [self rebuild];
        [self updateRuleItems];
        [self updateGlobalSettingsItems];

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rulesUpdated:) name:TGPrivacyRulesUpdatedNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsInvalidated:) name:TGPrivacySettingsInvalidatedNotification object:nil];
        [ActionStageInstance() watchForPath:@"/tg/blockedUsers" watcher:self];

        [self loadBlockedCount];
        [ActionStageInstance() requestActor:@"/tg/blockedUsers/(cached)" options:nil watcher:self];
        [self loadRules];
        [self loadGlobalSettings];
        [self loadAccountLifetime];
        [self loadAutoDeletePeriod];
        [self loadConfiguration];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];

    [_twoStepConfigDisposable dispose];
    [_passwordStateDisposable dispose];
    [_rulesDisposable dispose];
    [_globalSettingsDisposable dispose];
    [_lifetimeDisposable dispose];
    [_autoDeleteDisposable dispose];
    [_websitesDisposable dispose];
    [_configurationDisposable dispose];
    [_openedRuleDisposable dispose];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    _passcodeItem.variant = [TGDatabaseInstance() isPasswordSet:NULL] ? TGLocalized(@"PrivacySettings.PasscodeOn") : TGLocalized(@"PrivacySettings.PasscodeOff");
    _browserItem.variant = [TGOnegramBrowser titleOfBrowser:[TGOnegramBrowser selectedBrowser]];
    [self updateGlobalSettingsItems];
    [self loadPasswordState];
    [self loadWebsites];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    _isVisible = true;
    if (_reviewsCalls || _reviewsInvites)
        [self scheduleReview];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    _isVisible = false;
}

#pragma mark - Items

- (TGVariantCollectionItem *)itemWithTitle:(NSString *)title action:(SEL)action
{
    return [[TGVariantCollectionItem alloc] initWithTitle:title variant:TGLocalized(@"Channel.NotificationLoading") action:action];
}

+ (NSString *)passcodeTitle
{
    bool hasFaceId = false;
    bool hasBiometrics = [TGPasscodeSettingsController supportsBiometrics:&hasFaceId];
    if (hasFaceId)
        return TGLocalized(@"PrivacySettings.PasscodeAndFaceId");
    return hasBiometrics ? TGLocalized(@"PrivacySettings.PasscodeAndTouchId") : TGLocalized(@"PrivacySettings.Passcode");
}

+ (NSString *)rowTitleForKey:(TGPrivacyRuleKey)key
{
    if (key == TGPrivacyRuleKeyLastSeen)
        return TGLocalized(@"PrivacySettings.LastSeen");
    if (key == TGPrivacyRuleKeyCalls)
        return TGLocalized(@"Privacy.Calls");
    if (key == TGPrivacyRuleKeyInvites)
        return TGLocalized(@"PrivacySettings.InviteItem");
    return [TGPrivacyRuleController titleForKey:key];
}

+ (SEL)actionForKey:(TGPrivacyRuleKey)key
{
    switch (key)
    {
        case TGPrivacyRuleKeyPhoneNumber: return @selector(phoneNumberPressed);
        case TGPrivacyRuleKeyLastSeen: return @selector(lastSeenPressed);
        case TGPrivacyRuleKeyProfilePhoto: return @selector(profilePhotoPressed);
        case TGPrivacyRuleKeyBio: return @selector(bioPressed);
        case TGPrivacyRuleKeyGifts: return @selector(giftsPressed);
        case TGPrivacyRuleKeyBirthday: return @selector(birthdayPressed);
        case TGPrivacyRuleKeySavedMusic: return @selector(savedMusicPressed);
        case TGPrivacyRuleKeyForwards: return @selector(forwardsPressed);
        case TGPrivacyRuleKeyCalls: return @selector(callsPressed);
        case TGPrivacyRuleKeyVoiceMessages: return @selector(voiceMessagesPressed);
        case TGPrivacyRuleKeyInvites: return @selector(invitesPressed);
        default: return NULL;
    }
}

- (void)setupItems
{
    _blockedUsersItem = [self itemWithTitle:TGLocalized(@"Settings.BlockedUsers") action:@selector(blockedUsersPressed)];
    _blockedUsersItem.variant = @"";
    _websitesItem = [self itemWithTitle:TGLocalized(@"PrivacySettings.WebSessions") action:@selector(websitesPressed)];
    _passcodeItem = [self itemWithTitle:[TGPrivacySettingsController passcodeTitle] action:@selector(passcodePressed)];
    _twoStepItem = [self itemWithTitle:TGLocalized(@"PrivacySettings.TwoStepAuth") action:@selector(passwordPressed)];
    _autoDeleteItem = [self itemWithTitle:TGLocalized(@"Settings.AutoDeleteTitle") action:@selector(autoDeletePressed)];
    _loginEmailItem = [self itemWithTitle:TGLocalized(@"PrivacySettings.LoginEmail") action:@selector(loginEmailPressed)];
    _loginEmailItem.variant = @"";
    _loginEmailItem.deselectAutomatically = true;

    _ruleItems = [[NSMutableDictionary alloc] init];
    for (NSNumber *key in TGPrivacyDisplayedKeys())
    {
        TGPrivacyRuleKey ruleKey = (TGPrivacyRuleKey)key.intValue;
        _ruleItems[key] = [self itemWithTitle:[TGPrivacySettingsController rowTitleForKey:ruleKey] action:[TGPrivacySettingsController actionForKey:ruleKey]];
    }
    _messagesItem = [self itemWithTitle:TGLocalized(@"Settings.Privacy.Messages") action:@selector(messagesPressed)];

    __weak TGPrivacySettingsController *weakSelf = self;
    _autoArchiveItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacySettings.AutoArchive") isOn:false];
    _autoArchiveItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf setAutoArchive:value];
    };

    _accountLifetimeItem = [self itemWithTitle:TGLocalized(@"PrivacySettings.DeleteAccountIfAwayFor") action:@selector(accountLifetimePressed)];
    _accountLifetimeItem.deselectAutomatically = true;
    _browserItem = [self itemWithTitle:TGLocalized(@"ChatSettings.OpenLinksIn") action:@selector(browserPressed)];
    _browserItem.deselectAutomatically = true;
}

- (bool)showsLoginEmail
{
    if (!_passwordStateLoaded)
        return false;
    if (_loginEmailPattern.length != 0)
        return true;
    NSString *phoneNumber = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId].phoneNumber;
    if ([phoneNumber hasPrefix:@"+"])
        phoneNumber = [phoneNumber substringFromIndex:1];
    return [phoneNumber hasPrefix:@"7"] || [effectiveLocalization().code hasPrefix:@"ru"];
}

- (bool)loginEmailIsSet
{
    return _loginEmailPattern.length != 0 && [_loginEmailPattern rangeOfString:@" "].location == NSNotFound;
}

- (void)rebuild
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    NSMutableArray *securityItems = [[NSMutableArray alloc] initWithObjects:_blockedUsersItem, nil];
    if (_websites.count != 0)
        [securityItems addObject:_websitesItem];
    [securityItems addObjectsFromArray:@[_passcodeItem, _twoStepItem, _autoDeleteItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Settings.AutoDeleteInfo")]]];
    TGCollectionMenuSection *securitySection = [[TGCollectionMenuSection alloc] initWithItems:securityItems];
    UIEdgeInsets topSectionInsets = securitySection.insets;
    topSectionInsets.top = 32.0f;
    securitySection.insets = topSectionInsets;
    [self.menuSections addSection:securitySection];

    if ([self showsLoginEmail])
    {
        NSString *info = [self loginEmailIsSet] ? TGLocalized(@"PrivacySettings.LoginEmailInfo") : TGLocalized(@"PrivacySettings.LoginEmailSetupInfo");
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_loginEmailItem, [[TGCommentCollectionItem alloc] initWithText:info]]]];
    }

    NSMutableArray *privacyItems = [[NSMutableArray alloc] init];
    [privacyItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacySettings.PrivacyTitle")]];
    for (NSNumber *key in TGPrivacyDisplayedKeys())
    {
        if (key.intValue == TGPrivacyRuleKeyInvites)
            [privacyItems addObject:_messagesItem];
        [privacyItems addObject:_ruleItems[key]];
    }
    [privacyItems addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"PrivacySettings.InviteSectionFooter")]];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:privacyItems]];

    if ([self showsAutoArchive])
    {
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacySettings.AutoArchiveTitle")],
            _autoArchiveItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"PrivacySettings.AutoArchiveInfo")]
        ]]];
    }

    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacySettings.DeleteAccountTitle")],
        _accountLifetimeItem,
        [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"PrivacySettings.DeleteAccountHelp")]
    ]]];

    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
        [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacySettings.DataSettings") action:@selector(dataSettingsPressed)],
        [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"PrivacySettings.DataSettingsHelp")]
    ]]];

    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_browserItem]]];
    [self.collectionView reloadData];
}

- (bool)showsAutoArchive
{
    return TGAppConfigurationBool(_configuration, @"autoarchive_setting_available", false) && [TGPrivacySignals cachedGlobalSettings] != nil;
}

#pragma mark - Loading

- (void)loadBlockedCount
{
    __block NSUInteger count = 0;
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        [TGDatabaseInstance() loadBlockedList:^(NSArray *blockedList)
        {
            count = blockedList.count;
        }];
    } synchronous:true];
    [self setBlockedCount:count];
}

- (void)setBlockedCount:(NSUInteger)count
{
    _blockedUsersItem.variant = count == 0 ? TGLocalized(@"PrivacySettings.BlockedPeersEmpty") : [[NSString alloc] initWithFormat:@"%d", (int)count];
}

- (void)loadRules
{
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    for (NSNumber *key in [TGPrivacyDisplayedKeys() arrayByAddingObjectsFromArray:TGPrivacyAuxiliaryKeys()])
    {
        [signals addObject:[[TGPrivacySignals ruleForKey:(TGPrivacyRuleKey)key.intValue] catch:^SSignal *(__unused id error)
        {
            return [SSignal complete];
        }]];
    }
    [_rulesDisposable setDisposable:[[SSignal mergeSignals:signals] startWithNext:nil]];
}

- (void)updateRuleItems
{
    for (NSNumber *key in TGPrivacyDisplayedKeys())
    {
        TGPrivacyRuleKey ruleKey = (TGPrivacyRuleKey)key.intValue;
        TGPrivacyRule *rule = [TGPrivacySignals cachedRuleForKey:ruleKey];
        if (rule == nil)
            continue;
        TGVariantCollectionItem *item = _ruleItems[key];
        bool locked = ruleKey == TGPrivacyRuleKeyVoiceMessages && ![TGPrivacySignals hasPremium];
        item.variant = locked ? TGLocalized(@"PrivacySettings.LastSeenEverybody") : [rule summary];
        item.variantIcon = locked ? [TGPrivacyInterface lockIconWithColor:self.presentation.pallete.collectionMenuVariantColor] : nil;
    }
}

- (void)rulesUpdated:(NSNotification *)__unused notification
{
    [self updateRuleItems];
    [self updateGlobalSettingsItems];
}

- (void)settingsInvalidated:(NSNotification *)__unused notification
{
    [self loadRules];
    [self loadGlobalSettings];
}

- (void)loadGlobalSettings
{
    __weak TGPrivacySettingsController *weakSelf = self;
    [_globalSettingsDisposable setDisposable:[[[TGPrivacySignals globalSettings] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf updateGlobalSettingsItems];
        [strongSelf rebuild];
    }]];
}

- (void)updateGlobalSettingsItems
{
    TGTLDynamicObject *settings = [TGPrivacySignals cachedGlobalSettings];
    if (settings == nil)
        return;
    _messagesItem.variant = [TGMessagesPrivacyController summaryForGlobalSettings:settings];
    _messagesItem.variantIcon = [TGMessagesPrivacyController canRestrict] ? nil : [TGPrivacyInterface lockIconWithColor:self.presentation.pallete.collectionMenuVariantColor];
    [_autoArchiveItem setIsOn:[settings flag:TGPrivacyArchiveField] animated:false];
}

- (void)setAutoArchive:(bool)enabled
{
    __weak TGPrivacySettingsController *weakSelf = self;
    [_archiveDisposable setDisposable:[[[TGPrivacySignals updateGlobalSettings:^(NSMutableDictionary *fields)
    {
        [fields removeObjectForKey:TGPrivacyArchiveField];
        if (enabled)
            fields[TGPrivacyArchiveField] = @true;
    }] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf->_autoArchiveItem setIsOn:!enabled animated:true];
        [TGPrivacyInterface presentSaveError];
    } completed:nil]];
}

- (void)loadAccountLifetime
{
    __weak TGPrivacySettingsController *weakSelf = self;
    [_lifetimeDisposable setDisposable:[[[TGPrivacySignals accountLifetimeDays] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *days)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf displayAccountLifetimeDays:days];
    }]];
}

- (void)displayAccountLifetimeDays:(NSNumber *)days
{
    _accountLifetimeDays = days;
    _accountLifetimeItem.variant = [TGPrivacySettingsController lifetimeStringForDays:days.intValue];
}

+ (NSString *)lifetimeStringForDays:(int32_t)days
{
    return [effectiveLocalization() getPluralized:@"MessageTimer.Months" count:MAX(1, days / TGPrivacyDaysInMonth)];
}

- (void)loadAutoDeletePeriod
{
    __weak TGPrivacySettingsController *weakSelf = self;
    [_autoDeleteDisposable setDisposable:[[[TGPrivacySignals defaultAutoDeletePeriod] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *period)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf displayAutoDeletePeriod:period];
    }]];
}

- (void)displayAutoDeletePeriod:(NSNumber *)period
{
    _autoDeletePeriod = period;
    _autoDeleteItem.variant = [TGGlobalAutoDeleteController summaryForPeriod:period.intValue];
}

- (void)loadWebsites
{
    __weak TGPrivacySettingsController *weakSelf = self;
    [_websitesDisposable setDisposable:[[[TGAuthSessionListSignals loggedAppsSessionList] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *websites)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        bool showedWebsites = strongSelf->_websites.count != 0;
        strongSelf->_websites = websites;
        strongSelf->_websitesItem.variant = [[NSString alloc] initWithFormat:@"%d", (int)websites.count];
        if (showedWebsites != (websites.count != 0))
            [strongSelf rebuild];
    }]];
}

- (void)loadConfiguration
{
    __weak TGPrivacySettingsController *weakSelf = self;
    [_configurationDisposable setDisposable:[[[TGAppConfiguration configuration] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *configuration)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        bool showedAutoArchive = [strongSelf showsAutoArchive];
        strongSelf->_configuration = configuration;
        [strongSelf updateGlobalSettingsItems];
        if (showedAutoArchive != [strongSelf showsAutoArchive])
            [strongSelf rebuild];
    }]];
}

- (void)loadPasswordState
{
    __weak TGPrivacySettingsController *weakSelf = self;
    [_passwordStateDisposable setDisposable:[[[TGPrivacySignals passwordState] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *state)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_twoStepItem.variant = [state flag:@"has_password"] ? TGLocalized(@"PrivacySettings.PasscodeOn") : TGLocalized(@"PrivacySettings.PasscodeOff");
        NSString *pattern = [state stringField:@"login_email_pattern"] ?: @"";
        if (strongSelf->_passwordStateLoaded && [strongSelf->_loginEmailPattern isEqualToString:pattern])
            return;
        strongSelf->_passwordStateLoaded = true;
        strongSelf->_loginEmailPattern = pattern;
        [strongSelf rebuild];
    }]];
}

#pragma mark - Rules

- (void)openRuleForKey:(TGPrivacyRuleKey)key
{
    TGPrivacyRule *rule = [TGPrivacySignals cachedRuleForKey:key];
    if (rule != nil)
    {
        [self pushRule:rule forKey:key];
        return;
    }
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGPrivacySettingsController *weakSelf = self;
    [_openedRuleDisposable setDisposable:[[[[TGPrivacySignals ruleForKey:key] deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(TGPrivacyRule *loadedRule)
    {
        [weakSelf pushRule:loadedRule forKey:key];
    } error:^(__unused id error)
    {
        [weakSelf deselectRows];
        [TGPrivacyInterface presentSaveError];
    } completed:nil]];
}

- (void)pushRule:(TGPrivacyRule *)rule forKey:(TGPrivacyRuleKey)key
{
    [self.navigationController pushViewController:[[TGPrivacyRuleController alloc] initWithKey:key rule:rule] animated:true];
}

- (void)deselectRows
{
    for (NSIndexPath *indexPath in [self.collectionView indexPathsForSelectedItems])
        [self.collectionView deselectItemAtIndexPath:indexPath animated:true];
}

- (void)phoneNumberPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyPhoneNumber];
}

- (void)lastSeenPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyLastSeen];
}

- (void)profilePhotoPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyProfilePhoto];
}

- (void)bioPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyBio];
}

- (void)giftsPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyGifts];
}

- (void)birthdayPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyBirthday];
}

- (void)savedMusicPressed
{
    [self openRuleForKey:TGPrivacyRuleKeySavedMusic];
}

- (void)forwardsPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyForwards];
}

- (void)callsPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyCalls];
}

- (void)voiceMessagesPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyVoiceMessages];
}

- (void)invitesPressed
{
    [self openRuleForKey:TGPrivacyRuleKeyInvites];
}

- (void)messagesPressed
{
    TGTLDynamicObject *settings = [TGPrivacySignals cachedGlobalSettings];
    if (settings == nil)
        return;
    TGMessagesPrivacyController *controller = [[TGMessagesPrivacyController alloc] initWithGlobalSettings:settings];
    __weak TGPrivacySettingsController *weakSelf = self;
    controller.restrictedByUser = ^
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf suggestReview];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)suggestReview
{
    _reviewsCalls = [TGPrivacySignals cachedRuleForKey:TGPrivacyRuleKeyCalls].audience == TGPrivacyAudienceEverybody && [TGPrivacySignals cachedRuleForKey:TGPrivacyRuleKeyCalls] != nil;
    _reviewsInvites = [TGPrivacySignals cachedRuleForKey:TGPrivacyRuleKeyInvites].audience == TGPrivacyAudienceEverybody && [TGPrivacySignals cachedRuleForKey:TGPrivacyRuleKeyInvites] != nil;
    if (_isVisible)
        [self scheduleReview];
}

- (void)scheduleReview
{
    __weak TGPrivacySettingsController *weakSelf = self;
    TGDispatchAfter(TGPrivacyReviewDelay, dispatch_get_main_queue(), ^
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_isVisible)
            [strongSelf presentReview];
    });
}

- (void)presentReview
{
    bool calls = _reviewsCalls;
    if (!calls && !_reviewsInvites)
        return;
    if (calls)
        _reviewsCalls = false;
    else
        _reviewsInvites = false;
    __weak TGPrivacySettingsController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:calls ? TGLocalized(@"Privacy.Review.Calls.Title") : TGLocalized(@"Privacy.Review.Invite.Title") message:calls ? TGLocalized(@"Privacy.Review.Calls.Text") : TGLocalized(@"Privacy.Review.Invite.Text") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Privacy.Review.Review") completionBlock:^(bool okButtonPressed)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (okButtonPressed)
            [strongSelf openRuleForKey:calls ? TGPrivacyRuleKeyCalls : TGPrivacyRuleKeyInvites];
        else if (strongSelf->_reviewsInvites)
            [strongSelf scheduleReview];
    }];
}

#pragma mark - Security

- (void)blockedUsersPressed
{
    [self.navigationController pushViewController:[[TGBlockedController alloc] init] animated:true];
}

- (void)websitesPressed
{
    [self.navigationController pushViewController:[[TGAuthSessionsController alloc] initWithWebsites:_websites] animated:true];
}

- (void)passcodePressed
{
    [self.navigationController pushViewController:[[TGPasscodeSettingsController alloc] init] animated:true];
}

- (void)autoDeletePressed
{
    if (_autoDeletePeriod == nil)
        return;
    TGGlobalAutoDeleteController *controller = [[TGGlobalAutoDeleteController alloc] initWithPeriod:_autoDeletePeriod.intValue];
    __weak TGPrivacySettingsController *weakSelf = self;
    controller.periodChanged = ^(int32_t period)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf displayAutoDeletePeriod:@(period)];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)loginEmailPressed
{
    if (![self loginEmailIsSet])
    {
        [self openLoginEmailSetup];
        return;
    }
    __weak TGPrivacySettingsController *weakSelf = self;
    [TGPrivacyInterface confirmWithTitle:_loginEmailPattern text:TGLocalized(@"PrivacySettings.LoginEmailAlertText") action:TGLocalized(@"PrivacySettings.LoginEmailAlertChange") destructive:false completion:^
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf openLoginEmailSetup];
    }];
}

- (void)openLoginEmailSetup
{
    __weak TGPrivacySettingsController *weakSelf = self;
    TGLoginEmailController *controller = [[TGLoginEmailController alloc] initWithCompletion:^
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf loadPasswordState];
    }];
    [self.navigationController pushViewController:controller animated:true];
}

- (void)passwordPressed
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    
    __weak TGPrivacySettingsController *weakSelf = self;
    [_twoStepConfigDisposable setDisposable:[[[[TGTwoStepConfigSignal twoStepConfig] deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(TGTwoStepConfig *next)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            if (next.hasPassword)
            {
                [strongSelf displayPasswordEntryControllerWithConfig:next replaceController:false];
            }
            else if (next.unconfirmedEmailPattern.length != 0)
            {
                TGPasswordConfirmationController *confirmationController = [[TGPasswordConfirmationController alloc] initWithEmail:next.unconfirmedEmailPattern];
                confirmationController.completion = ^
                {
                    __strong TGPrivacySettingsController *strongSelf = weakSelf;
                    if (strongSelf != nil)
                    {
                        TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
                        [progressWindow show:true];
                        
                        [strongSelf->_twoStepConfigDisposable setDisposable:[[[[TGTwoStepConfigSignal twoStepConfig] deliverOn:[SQueue mainQueue]] onDispose:^
                        {
                            TGDispatchOnMainThread(^
                            {
                                [progressWindow dismiss:true];
                            });
                        }] startWithNext:^(TGTwoStepConfig *next)
                        {
                            __strong TGPrivacySettingsController *strongSelf = weakSelf;
                            if (strongSelf != nil)
                                [strongSelf displayPasswordEntryControllerWithConfig:next replaceController:true];
                        }]];
                    }
                };
                confirmationController.changeEmail = ^
                {
                };
                confirmationController.removePassword = ^
                {
                    __strong TGPrivacySettingsController *strongSelf = weakSelf;
                    if (strongSelf != nil)
                        [strongSelf removePasswordWhileWaitingForActivationWithConfig:next];
                };
                [strongSelf.navigationController pushViewController:confirmationController animated:true];
            }
            else
            {
                [strongSelf.navigationController pushViewController:[[TGPasswordSettingsController alloc] initWithConfig:next currentPassword:nil] animated:true];
            }
        }
    }]];
}

- (void)displayPasswordEntryControllerWithConfig:(TGTwoStepConfig *)config replaceController:(bool)replaceController
{
    __weak TGPrivacySettingsController *weakSelf = self;
    TGPasswordEntryController *controller = [[TGPasswordEntryController alloc] initWithConfig:config];
    controller.completion = ^(NSString *password)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
            [progressWindow show:true];
            
            [_twoStepConfigDisposable setDisposable:[[[[TGTwoStepConfigSignal twoStepConfig] deliverOn:[SQueue mainQueue]] onDispose:^
            {
                TGDispatchOnMainThread(^
                {
                    [progressWindow dismiss:true];
                });
            }] startWithNext:^(TGTwoStepConfig *next)
            {
                __strong TGPrivacySettingsController *strongSelf = weakSelf;
                if (strongSelf != nil)
                {
                    NSMutableArray *viewControllers = [[NSMutableArray alloc] initWithArray:strongSelf.navigationController.viewControllers];
                    [viewControllers replaceObjectAtIndex:viewControllers.count - 1 withObject:[[TGPasswordSettingsController alloc] initWithConfig:next currentPassword:password]];
                    [strongSelf.navigationController setViewControllers:viewControllers animated:true];
                }
            }]];
        }
    };
    
    if (replaceController)
    {
        NSMutableArray *viewControllers = [[NSMutableArray alloc] initWithArray:self.navigationController.viewControllers];
        [viewControllers replaceObjectAtIndex:viewControllers.count - 1 withObject:controller];
        [self.navigationController setViewControllers:viewControllers animated:true];
    }
    else
        [self.navigationController pushViewController:controller animated:true];
}

- (void)removePasswordWhileWaitingForActivationWithConfig:(TGTwoStepConfig *)config
{
    __weak TGPrivacySettingsController *weakSelf = self;
    
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    
    [_twoStepConfigDisposable setDisposable:[[[[TGTwoStepSetPaswordSignal setPasswordWithCurrentAlgo:nil currentPassword:nil currentSecret:nil nextAlgo:config.nextAlgo nextPassword:@"" nextHint:nil email:nil nextSecureAlgo:nil secureRandom:nil srpId:0 srpB:nil] deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(id error)
    {
        NSString *errorText = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        
        NSString *displayText = TGLocalized(@"Login.UnknownError");
        if ([errorText hasPrefix:@"FLOOD_WAIT"])
            displayText = TGLocalized(@"TwoStepAuth.FloodError");
        [TGCustomAlertView presentAlertWithTitle:nil message:displayText cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf.navigationController popToViewController:strongSelf animated:true];
    }]];
}

#pragma mark - Account

- (void)presentActionSheet:(TGCustomActionSheet *)actionSheet forItem:(TGCollectionItem *)item
{
    UIView *itemView = (UIView *)[item boundView];
    if (TGAppDelegateInstance.rootController.currentSizeClass == UIUserInterfaceSizeClassCompact || itemView == nil)
        [actionSheet showInView:self.view];
    else
        [actionSheet showFromRect:[itemView convertRect:itemView.bounds toView:self.view] inView:self.view animated:true];
}

- (void)accountLifetimePressed
{
    if (_accountLifetimeDays == nil)
        return;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSNumber *days in @[@30, @90, @180, @365, @548, @730])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[TGPrivacySettingsController lifetimeStringForDays:days.intValue] action:[days stringValue]]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"PrivacySettings.DeleteAccountNow") action:@"delete" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [self presentActionSheet:[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGPrivacySettingsController *target, NSString *action)
    {
        if ([action isEqualToString:@"delete"])
            [target.navigationController pushViewController:[[TGDeleteAccountController alloc] init] animated:true];
        else if (![action isEqualToString:@"cancel"])
            [target saveAccountLifetimeDays:@([action intValue])];
    } target:self] forItem:_accountLifetimeItem];
}

- (void)saveAccountLifetimeDays:(NSNumber *)days
{
    if ([_accountLifetimeDays isEqualToNumber:days])
        return;
    NSNumber *previousDays = _accountLifetimeDays;
    [self displayAccountLifetimeDays:days];
    __weak TGPrivacySettingsController *weakSelf = self;
    [_lifetimeDisposable setDisposable:nil];
    [[[TGPrivacySignals setAccountLifetimeDays:days.intValue] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        __strong TGPrivacySettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf displayAccountLifetimeDays:previousDays];
        [TGPrivacyInterface presentSaveError];
    } completed:nil];
}

- (void)dataSettingsPressed
{
    [self.navigationController pushViewController:[[TGPrivateDataSettingsController alloc] init] animated:true];
}

- (void)browserPressed
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSNumber *browser in [TGOnegramBrowser availableBrowsers])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[TGOnegramBrowser titleOfBrowser:[browser integerValue]] action:[browser stringValue]]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [self presentActionSheet:[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGPrivacySettingsController *target, NSString *action)
    {
        if ([action isEqualToString:@"cancel"])
            return;
        [TGOnegramSettings setInteger:[action integerValue] forKey:TGOnegramSettingGeneralBrowser];
        target->_browserItem.variant = [TGOnegramBrowser titleOfBrowser:[TGOnegramBrowser selectedBrowser]];
    } target:self] forItem:_browserItem];
}

- (void)actionStageResourceDispatched:(NSString *)path resource:(id)resource arguments:(id)__unused arguments
{
    if ([path isEqualToString:@"/tg/blockedUsers"])
    {
        NSArray *users = ((SGraphObjectNode *)resource).object;
        TGDispatchOnMainThread(^
        {
            [self setBlockedCount:users.count];
        });
    }
}

@end
