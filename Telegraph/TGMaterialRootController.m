#import "TGMaterialRootController.h"

#import "TGMaterialBundle.h"
#import "TGMaterialTheme.h"

#import "TGMaterialImageSource.h"
#import "TGMaterialChatController.h"

#import "TGAppDelegate.h"
#import "TGRootController.h"
#import "TGDialogListController.h"
#import "TGTelegraphDialogListCompanion.h"
#import "TGPresentation.h"
#import "TGInterfaceManager.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGUserSignal.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItem.h"
#import "TGMusicPlayerPlaylist.h"
#import "TGMusicPlayerController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDocumentMediaAttachment.h"
#import "TGOnegramSettings.h"
#import "TGOnegramLockedChats.h"
#import "TGGlobalMessageSearchSignals.h"
#import "TGOnegramSettingsPages.h"
#import "TGOnegramCoreController.h"
#import "TGNotificationSettingsController.h"
#import "TGPrivacySettingsController.h"
#import "TGChatSettingsController.h"
#import "TGAppearanceController.h"
#import "TGAuthSessionsController.h"
#import "TGSessionReviews.h"
#import "TGDialogFiltersController.h"
#import "TGSettingsSearchController.h"
#import "TGStickerPacksSettingsController.h"
#import "TGLocalizationSelectionController.h"
#import "TGProxySetupController.h"
#import "TGPeerQRCodeController.h"
#import "TGEditProfileController.h"
#import "TGTelegraphUserInfoController.h"
#import "TGMainTabsController.h"
#import "TGRecentCallsController.h"
#import "TGCreateContactController.h"

static const NSTimeInterval TGMaterialDialogsUpdateDelay = 0.05;
static const int TGMaterialPlaceholderColorCount = 7;
static const int TGMaterialSettingsTab = 2;
static const NSUInteger TGMaterialArchiveTitleLimit = 8;
static NSString *const TGMaterialArchiveKey = @"archive";

static NSString *TGMaterialInitials(NSArray *parts)
{
    NSMutableString *initials = [[NSMutableString alloc] init];
    for (id part in parts)
    {
        if (![part isKindOfClass:[NSString class]])
            continue;
        NSString *trimmed = [(NSString *)part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length == 0)
            continue;
        NSRange range = [trimmed rangeOfComposedCharacterSequenceAtIndex:0];
        [initials appendString:[[trimmed substringWithRange:range] uppercaseString]];
        if (initials.length >= 2)
            break;
    }
    return initials;
}

static NSArray *TGMaterialTitleParts(NSString *title)
{
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    for (NSString *word in [title componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]])
    {
        if (word.length != 0)
            [parts addObject:word];
        if (parts.count == 2)
            break;
    }
    return parts;
}

static int TGMaterialColorIndex(int64_t peerId)
{
    return (int)(llabs(peerId) % TGMaterialPlaceholderColorCount);
}

static NSString *TGMaterialSingleLine(NSString *text)
{
    if (text.length == 0)
        return @"";
    return [[text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];
}

static NSString *TGMaterialStringOrEmpty(id value)
{
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

@interface TGMaterialRootController () <OGMaterialShellDelegate, TGCreateContactControllerDelegate>
{
    TGDialogListController *_dialogListController;
    UIView<OGMaterialShell> *_shellView;

    SMetaDisposable *_conversationsDisposable;
    SMetaDisposable *_typingDisposable;
    SMetaDisposable *_titleDisposable;
    SMetaDisposable *_accountDisposable;
    SMetaDisposable *_contactsDisposable;
    SMetaDisposable *_profileMusicDisposable;
    NSArray *_profileMusicDocuments;

    NSArray *_conversations;
    NSDictionary *_typingStates;
    NSDictionary *_conversationsById;
    bool _dialogsUpdateScheduled;
    bool _archiveShown;

    SMetaDisposable *_searchDisposable;
    NSString *_searchQuery;
    NSArray *_searchSections;
    NSDictionary *_searchItemsByKey;

    TGTelegraphUserInfoController *_profileController;
    bool _profileVisible;
    CGFloat _navigationHeight;
    UIView *_playerHostView;
    __weak TGNavigationController *_playerNavigationController;
    bool _playerHostActive;
}

@end

@implementation TGMaterialRootController

- (instancetype)initWithDialogListController:(TGDialogListController *)dialogListController presentation:(TGPresentation *)presentation
{
    self = [super init];
    if (self != nil)
    {
        _dialogListController = dialogListController;
        _dialogListController.externallyPresented = true;
        _dialogListController.externalHostController = self;
        _presentation = presentation;
        _conversations = @[];
        _typingStates = @{};
        _conversationsById = @{};

        _conversationsDisposable = [[SMetaDisposable alloc] init];
        _typingDisposable = [[SMetaDisposable alloc] init];
        _titleDisposable = [[SMetaDisposable alloc] init];
        _accountDisposable = [[SMetaDisposable alloc] init];
        _contactsDisposable = [[SMetaDisposable alloc] init];
        _profileMusicDisposable = [[SMetaDisposable alloc] init];
        _searchDisposable = [[SMetaDisposable alloc] init];

        __weak TGMaterialRootController *weakSelf = self;
        _dialogListController.searchResultsChanged = ^(NSArray *sections, NSString *query)
        {
            [weakSelf applySearchSections:sections query:query];
        };

        self.navigationBarShouldBeHidden = true;
        self.automaticallyManageScrollViewInsets = false;

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onegramSettingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(sessionReviewsUpdated:) name:TGSessionReviewsUpdatedNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(lockedChatsChanged:) name:TGOnegramLockedChatsDidChangeNotification object:nil];

        [[TGMaterialBundle runtime] setImageSource:[TGMaterialImageSource sharedSource]];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _shellView.delegate = nil;
    [_conversationsDisposable dispose];
    [_typingDisposable dispose];
    [_titleDisposable dispose];
    [_accountDisposable dispose];
    [_contactsDisposable dispose];
    [_profileMusicDisposable dispose];
    [_searchDisposable dispose];
    _dialogListController.searchResultsChanged = nil;
    _dialogListController.externallyPresented = false;
}

- (void)loadView
{
    [super loadView];

    NSLog(@"MATERIAL shell.request");
    _shellView = [[TGMaterialBundle runtime] shellViewWithFrame:self.view.bounds];
    NSLog(@"MATERIAL shell.ready");
    _shellView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _shellView.delegate = self;
    [self.view addSubview:_shellView];
    _playerHostView = [[UIView alloc] init];
    _playerHostView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _playerHostView.clipsToBounds = true;
    [self.view addSubview:_playerHostView];

    [self applyPresentation];
    [self applyStrings];
    [self applyInsets];
    [self applyTabs];
    [_shellView setStateValue:[self settingsSections] forKey:OGMaterialStateSettings];
    [self subscribe];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    _playerHostActive = true;
    [self updatePlayerHost];
    if (_shellView != nil)
    {
        [self applyTabs];
        [self reloadProfileMusic];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [_shellView endEditing:true];
    _playerHostActive = false;
    [self updatePlayerHost];
}

- (void)updatePlayerHost
{
    if (_playerHostView == nil)
        return;
    CGFloat height = self.additionalNavigationBarHeight;
    _playerHostView.hidden = _profileVisible || height < FLT_EPSILON;
    if (!_profileVisible)
        _playerHostView.frame = CGRectMake(0.0f, self.controllerInset.top, self.view.bounds.size.width, height);

    bool attached = _playerHostActive && !_profileVisible;
    TGNavigationController *navigationController = [self.navigationController isKindOfClass:[TGNavigationController class]] ? (TGNavigationController *)self.navigationController : nil;
    if (_playerNavigationController != nil && (!attached || _playerNavigationController != navigationController))
    {
        [_playerNavigationController detachMusicPlayerFromHostView:_playerHostView];
        _playerNavigationController = nil;
    }
    if (attached && navigationController != nil)
    {
        _playerNavigationController = navigationController;
        [navigationController attachMusicPlayerToHostView:_playerHostView];
    }
}

- (void)setAdditionalNavigationBarHeight:(CGFloat)additionalNavigationBarHeight
{
    [super setAdditionalNavigationBarHeight:additionalNavigationBarHeight];
    if ([self isViewLoaded])
        [self applyInsets];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutProfile];
    [self updatePlayerHost];
}

- (void)onegramSettingsChanged:(NSNotification *)notification
{
    NSString *key = notification.userInfo[TGOnegramSettingsChangedKey];
    if ([key isEqual:TGOnegramSettingInterfaceModern] || [key isEqual:TGOnegramSettingInterfaceTabOrder] || [key isEqual:TGOnegramSettingInterfaceHideContactsTab])
        [self applyTabs];
    else
        [self scheduleDialogsUpdate];
}

- (void)lockedChatsChanged:(NSNotification *)__unused notification
{
    TGDispatchOnMainThread(^
    {
        [self scheduleDialogsUpdate];
    });
}

- (void)applyTabs
{
    if (_shellView == nil)
        return;
    bool modern = TGOnegramModernInterfaceEnabled() && TGTelegraphInstance.clientUserId != 0;
    bool contactsHidden = [TGOnegramSettings boolForKey:TGOnegramSettingInterfaceHideContactsTab];
    NSMutableArray *tabs = [[NSMutableArray alloc] init];
    for (NSNumber *logicalIndex in [TGMainTabsController tabDisplayOrderForModernLayout:modern])
    {
        switch ([logicalIndex integerValue])
        {
            case TGMainTabsChatsLogicalIndex:
                [tabs addObject:OGMaterialTabChats];
                break;
            case TGMainTabsContactsLogicalIndex:
                if (!contactsHidden)
                    [tabs addObject:OGMaterialTabContacts];
                break;
            case TGMainTabsSettingsLogicalIndex:
                [tabs addObject:OGMaterialTabSettings];
                break;
            case TGMainTabsProfileLogicalIndex:
                if (modern)
                    [tabs addObject:OGMaterialTabProfile];
                break;
            default:
                break;
        }
    }
    [_shellView setStateValue:tabs forKey:OGMaterialStateMainTabs];
}

- (TGTelegraphUserInfoController *)profileController
{
    int64_t uid = TGTelegraphInstance.clientUserId;
    if (uid == 0)
        return nil;
    if (_profileController == nil || _profileController.uid != uid)
    {
        _profileController = [[TGTelegraphUserInfoController alloc] initWithUid:uid];
        _profileController.presentation = _presentation;
        _profileController.ownProfileTab = true;
        _profileController.customParentViewController = self;
        __weak TGMaterialRootController *weakSelf = self;
        _profileController.settingsRequested = ^
        {
            [weakSelf selectSettingsTab];
        };
    }
    return _profileController;
}

- (void)selectSettingsTab
{
    [_shellView setStateValue:@(TGMaterialSettingsTab) forKey:OGMaterialStateCurrentTab];
}

- (void)setProfileVisible:(bool)profileVisible
{
    if (_profileVisible == profileVisible)
        return;
    TGTelegraphUserInfoController *controller = profileVisible ? [self profileController] : _profileController;
    if (controller == nil)
        return;
    _profileVisible = profileVisible;

    bool containment = [self respondsToSelector:@selector(addChildViewController:)];
    if (profileVisible)
    {
        [controller setTargetNavigationItem:self.navigationItem titleController:self];
        [self updatePlayerHost];
        [self updateNavigationBarHidden:false];
        if (containment)
            [self addChildViewController:controller];
        controller.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self layoutProfile];
        if (!containment)
            [controller viewWillAppear:false];
        [self.view addSubview:controller.view];
        if (containment)
            [controller didMoveToParentViewController:self];
        else
            [controller viewDidAppear:false];
    }
    else
    {
        if (containment)
            [controller willMoveToParentViewController:nil];
        else
            [controller viewWillDisappear:false];
        [controller.view removeFromSuperview];
        if (containment)
            [controller removeFromParentViewController];
        else
            [controller viewDidDisappear:false];
        [controller setTargetNavigationItem:nil titleController:nil];
        [self updateNavigationBarHidden:true];
        [self applyInsets];
    }
}

- (void)updateNavigationBarHidden:(bool)hidden
{
    if (self.navigationController.topViewController == self)
        [self setNavigationBarHidden:hidden animated:false];
    else
        self.navigationBarShouldBeHidden = hidden;
}

- (void)layoutProfile
{
    if (!_profileVisible)
        return;
    CGSize size = self.view.bounds.size;
    CGRect frame = CGRectMake(0.0f, 0.0f, size.width, MAX(0.0f, size.height - _navigationHeight));
    if (!CGRectEqualToRect(_profileController.view.frame, frame))
        _profileController.view.frame = frame;
    UIEdgeInsets parentInsets = UIEdgeInsetsMake(0.0f, 0.0f, -self.controllerSafeAreaInset.bottom, 0.0f);
    if (!UIEdgeInsetsEqualToEdgeInsets(_profileController.parentInsets, parentInsets))
        _profileController.parentInsets = parentInsets;
}

- (void)subscribe
{
    __weak TGMaterialRootController *weakSelf = self;

    [_conversationsDisposable setDisposable:[[[_dialogListController displayedConversationsSignal] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *conversations)
    {
        __strong TGMaterialRootController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_conversations = conversations;
        [strongSelf scheduleDialogsUpdate];
    }]];

    [_typingDisposable setDisposable:[[[_dialogListController typingStatesSignal] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *typingStates)
    {
        __strong TGMaterialRootController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_typingStates = typingStates;
        [strongSelf scheduleDialogsUpdate];
    }]];

    [_titleDisposable setDisposable:[[[_dialogListController titleStateSignal] deliverOn:[SQueue mainQueue]] startWithNext:^(NSString *title)
    {
        __strong TGMaterialRootController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf->_shellView setStateValue:title forKey:OGMaterialStateConnectionTitle];
    }]];

    int64_t clientUserId = TGTelegraphInstance.clientUserId;
    if (clientUserId != 0)
    {
        TGUser *cachedUser = [TGDatabaseInstance() loadUser:clientUserId];
        if (cachedUser != nil)
            [self applyAccountUser:cachedUser];
        [_accountDisposable setDisposable:[[[TGUserSignal userWithUserId:clientUserId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGUser *user)
        {
            __strong TGMaterialRootController *strongSelf = weakSelf;
            if (strongSelf != nil && [user isKindOfClass:[TGUser class]])
                [strongSelf applyAccountUser:user];
        }]];
    }

    [self reloadContacts];
    [self applySessionReview];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    if ([self isViewLoaded])
        [self applyPresentation];
    [_profileController setPresentation:presentation];
}

- (void)applyPresentation
{
    TGPresentationPallete *pallete = _presentation.pallete;
    if (pallete == nil)
        return;
    self.view.backgroundColor = pallete.backgroundColor;
    [_shellView setStateValue:[TGMaterialTheme themeForPallete:pallete] forKey:OGMaterialStateTheme];
}

- (void)sessionReviewsUpdated:(NSNotification *)__unused notification
{
    [self applySessionReview];
}

- (void)applySessionReview
{
    if (_shellView == nil)
        return;
    NSArray *reviews = [TGSessionReviews pendingReviews];
    NSDictionary *banner = @{};
    if (reviews.count != 0)
    {
        banner = @{
            @"title": [TGSessionReviews titleForReviews:reviews],
            @"text": [TGSessionReviews textForReview:reviews[0]],
            @"confirm": TGLocalized(@"ChatList.SessionReview.PanelConfirm"),
            @"reject": TGLocalized(@"ChatList.SessionReview.PanelReject")
        };
    }
    [_shellView setStateValue:banner forKey:OGMaterialStateSessionReview];
}

- (void)resolveSessionReview:(bool)confirmed
{
    NSArray *reviews = [TGSessionReviews pendingReviews];
    if (reviews.count == 0)
        return;
    if (confirmed)
        [TGSessionReviews confirmReview:reviews[0]];
    else
        [TGSessionReviews rejectReview:reviews[0]];
}

- (void)localizationUpdated
{
    if (![self isViewLoaded])
        return;
    [self applyStrings];
    [_shellView setStateValue:[self settingsSections] forKey:OGMaterialStateSettings];
    [self applySessionReview];
    [self scheduleDialogsUpdate];
}

- (void)applyStrings
{
    NSArray *keys = @[
        @"DialogList.TabTitle",
        @"Contacts.TabTitle",
        @"Settings.TabTitle",
        @"OnegramProfile.TabTitle",
        @"Common.Search",
        @"DialogList.Draft",
        @"DialogList.NoMessagesTitle",
        @"Compose.NewMessage",
        @"Common.Edit",
        @"Material.EmptyChatsText",
        @"ChatList.UnreadOnlyPanel.ShowAll",
        @"ChatList.UnreadOnlyPanel.Info",
        @"Material.EmptyContacts",
        @"Material.EmptyFolder",
        @"Conversation.SearchNoResults",
        @"OnegramChats.Archive"
    ];
    NSMutableDictionary *strings = [[NSMutableDictionary alloc] initWithCapacity:keys.count];
    for (NSString *key in keys)
    {
        NSString *value = TGLocalized(key);
        if (value.length != 0 && ![value isEqualToString:key])
            strings[key] = value;
    }
    [_shellView setStateValue:strings forKey:OGMaterialStateStrings];
}

- (void)applyInsets
{
    UIEdgeInsets inset = self.controllerInset;
    UIEdgeInsets safeArea = self.controllerSafeAreaInset;
    if (!_profileVisible)
        [_shellView setStateValue:@(inset.top + self.additionalNavigationBarHeight) forKey:OGMaterialStateInsetTop];
    [_shellView setStateValue:@(safeArea.bottom) forKey:OGMaterialStateInsetBottom];
    [_shellView setStateValue:@(safeArea.left) forKey:OGMaterialStateInsetLeft];
    [_shellView setStateValue:@(safeArea.right) forKey:OGMaterialStateInsetRight];
    [self updatePlayerHost];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    if ([self isViewLoaded])
        [self applyInsets];
}

- (void)scheduleDialogsUpdate
{
    if (_dialogsUpdateScheduled)
        return;
    _dialogsUpdateScheduled = true;
    __weak TGMaterialRootController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TGMaterialDialogsUpdateDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
    {
        __strong TGMaterialRootController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_dialogsUpdateScheduled = false;
        [strongSelf applyDialogs];
    });
}

- (void)applyDialogs
{
    NSArray *archivedConversations = [_dialogListController displaysArchive] ? [_dialogListController archivedConversations] : @[];
    if (archivedConversations.count == 0)
        _archiveShown = false;

    NSArray *conversations = _archiveShown ? archivedConversations : _conversations;
    NSMutableArray *rows = [[NSMutableArray alloc] initWithCapacity:conversations.count];
    NSMutableDictionary *conversationsById = [[NSMutableDictionary alloc] initWithCapacity:conversations.count];
    if (!_archiveShown && archivedConversations.count != 0)
        [rows addObject:[self archiveRowForConversations:archivedConversations]];
    for (TGConversation *conversation in conversations)
    {
        NSDictionary *row = [self rowForConversation:conversation];
        [rows addObject:row];
        conversationsById[row[@"key"]] = conversation;
    }
    _conversationsById = conversationsById;

    [_shellView setRows:rows forList:OGMaterialListDialogs];
    [_shellView setStateValue:@(_archiveShown) forKey:OGMaterialStateArchiveShown];
    [_shellView setStateValue:@(conversations.count == 0 && _dialogListController.canLoadMore) forKey:OGMaterialStateDialogsLoading];
    [_shellView setStateValue:@(MAX(0, _dialogListController.dialogListCompanion.unreadCount)) forKey:OGMaterialStateUnreadCount];
    [_shellView setStateValue:[_dialogListController dialogFolders] forKey:OGMaterialStateFolders];
    [_shellView setStateValue:@([_dialogListController showsOnlyUnreadChats]) forKey:OGMaterialStateUnreadOnly];
    [_shellView setStateValue:@([_dialogListController selectedDialogFolderIndex]) forKey:OGMaterialStateSelectedFolder];
    if (_searchSections != nil)
        [self applySearchRows];
}

- (NSDictionary *)archiveRowForConversations:(NSArray *)conversations
{
    NSMutableArray *titles = [[NSMutableArray alloc] init];
    int unreadCount = 0;
    for (TGConversation *conversation in conversations)
    {
        NSString *title = TGOnegramDisplayText(TGMaterialStringOrEmpty(conversation.dialogListData[@"title"]));
        if (titles.count < TGMaterialArchiveTitleLimit && title.length != 0)
            [titles addObject:title];
        if (![conversation.dialogListData[@"mute"] boolValue])
            unreadCount += [_dialogListController displayedUnreadCountForConversation:conversation];
    }
    return @{
        @"key": TGMaterialArchiveKey,
        @"peerId": @0,
        @"kind": @"archive",
        @"title": TGLocalized(@"OnegramChats.Archive"),
        @"preview": TGMaterialSingleLine([titles componentsJoinedByString:@", "]),
        @"author": @"",
        @"date": @"",
        @"unread": @(unreadCount),
        @"mentions": @0,
        @"unreadMark": @false,
        @"muted": @false,
        @"pinned": @false,
        @"verified": @false,
        @"delivery": @"",
        @"avatar": @"",
        @"initials": @"",
        @"colorIndex": @0,
        @"online": @false,
        @"typing": @"",
        @"draft": @"",
        @"secret": @false
    };
}

- (void)setArchiveShown:(bool)archiveShown
{
    if (_archiveShown == archiveShown)
        return;
    _archiveShown = archiveShown;
    if (archiveShown)
        [_dialogListController requestArchivedConversations];
    [self applyDialogs];
}

- (void)search:(NSString *)text
{
    NSString *query = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([query isEqualToString:_searchQuery ?: @""])
        return;
    _searchQuery = query;
    if (query.length == 0)
    {
        [_searchDisposable setDisposable:nil];
        _searchSections = nil;
        _searchItemsByKey = nil;
        [_shellView setRows:@[] forList:OGMaterialListSearch];
        [_shellView setStateValue:@false forKey:OGMaterialStateSearching];
        return;
    }

    [_shellView setStateValue:@true forKey:OGMaterialStateSearching];
    __weak TGMaterialRootController *weakSelf = self;
    __weak TGDialogListController *weakDialogListController = _dialogListController;
    [_searchDisposable setDisposable:[[[TGGlobalMessageSearchSignals search:query includeMessages:true itemMapping:^id(id item)
    {
        return [weakDialogListController.dialogListCompanion processSearchResultItem:item];
    }] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *result)
    {
        [weakDialogListController searchResultsReloaded:result searchString:query];
    } error:^(__unused id error)
    {
        [weakSelf searchFinished:query];
    } completed:^
    {
        [weakSelf searchFinished:query];
    }]];
}

- (void)searchFinished:(NSString *)query
{
    if ([query isEqualToString:_searchQuery])
        [_shellView setStateValue:@false forKey:OGMaterialStateSearching];
}

- (void)applySearchSections:(NSArray *)sections query:(NSString *)query
{
    if (query.length == 0 || ![query isEqualToString:_searchQuery])
        return;
    _searchSections = sections;
    [self applySearchRows];
}

- (void)applySearchRows
{
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    NSMutableDictionary *itemsByKey = [[NSMutableDictionary alloc] init];
    for (NSDictionary *section in _searchSections)
    {
        NSString *type = TGMaterialStringOrEmpty(section[@"type"]);
        bool messages = [type isEqualToString:@"messages"];
        for (id item in section[@"items"])
        {
            NSDictionary *itemRow = nil;
            int32_t messageId = 0;
            if ([item isKindOfClass:[TGConversation class]])
            {
                itemRow = [self rowForConversation:item];
                messageId = messages ? [self searchMessageIdOfConversation:item] : 0;
            }
            else if ([item isKindOfClass:[TGUser class]])
                itemRow = [self rowForUser:item];
            if (itemRow == nil)
                continue;
            NSString *key = [[NSString alloc] initWithFormat:@"%@:%@:%d", type, itemRow[@"key"], messageId];
            if (itemsByKey[key] != nil)
                continue;
            NSMutableDictionary *row = [itemRow mutableCopy];
            row[@"key"] = key;
            row[@"section"] = TGMaterialStringOrEmpty(section[@"title"]);
            row[@"pinned"] = @false;
            row[@"typing"] = @"";
            if (messages)
            {
                row[@"unread"] = @0;
                row[@"mentions"] = @0;
                row[@"unreadMark"] = @false;
                row[@"delivery"] = @"";
                row[@"draft"] = @"";
            }
            itemsByKey[key] = item;
            [rows addObject:row];
        }
    }
    _searchItemsByKey = itemsByKey;
    [_shellView setRows:rows forList:OGMaterialListSearch];
}

- (int32_t)searchMessageIdOfConversation:(TGConversation *)conversation
{
    id properties = conversation.additionalProperties;
    return [properties isKindOfClass:[NSDictionary class]] ? [properties[@"searchMessageId"] intValue] : 0;
}

- (void)openSearchItem:(id)item
{
    if ([item isKindOfClass:[TGUser class]])
    {
        TGUser *user = item;
        [TGGlobalMessageSearchSignals addRecentPeerResult:user.uid];
        [self openConversationWithId:user.uid conversation:nil];
        return;
    }
    if (![item isKindOfClass:[TGConversation class]])
        return;
    TGConversation *conversation = item;
    int32_t messageId = [self searchMessageIdOfConversation:conversation];
    if (messageId != 0)
    {
        [_dialogListController.dialogListCompanion searchResultSelectedConversation:conversation atMessageId:messageId];
        return;
    }
    [TGGlobalMessageSearchSignals addRecentPeerResult:conversation.conversationId];
    [self openConversationWithId:conversation.conversationId conversation:conversation];
}

- (NSString *)deliveryStateForConversation:(TGConversation *)conversation
{
    if (!conversation.outgoing)
        return @"";
    if (conversation.deliveryError || conversation.deliveryState == TGMessageDeliveryStateFailed)
        return @"failed";
    if (conversation.deliveryState == TGMessageDeliveryStatePending)
        return @"pending";
    return conversation.unread ? @"sent" : @"read";
}

- (NSArray *)rowsForConversations:(NSArray *)conversations
{
    NSMutableArray *rows = [[NSMutableArray alloc] initWithCapacity:conversations.count];
    for (TGConversation *conversation in conversations)
        [rows addObject:[self rowForConversation:conversation]];
    return rows;
}

- (NSDictionary *)rowForConversation:(TGConversation *)conversation
{
    NSDictionary *data = conversation.dialogListData;
    int64_t peerId = conversation.conversationId;
    bool savedMessages = [data[@"isSavedMessages"] intValue] != 0;
    bool encrypted = [data[@"isEncrypted"] boolValue];
    bool groupChat = [data[@"isChat"] boolValue];
    bool channel = conversation.isChannel && !conversation.isChannelGroup;

    NSString *kind = @"user";
    if (savedMessages)
        kind = @"saved";
    else if (channel)
        kind = @"channel";
    else if (groupChat || conversation.isChannelGroup)
        kind = @"group";
    else if ([data[@"isBot"] boolValue])
        kind = @"bot";

    NSString *title = nil;
    if (savedMessages)
        title = TGLocalized(@"DialogList.SavedMessages");
    else
        title = TGOnegramDisplayText(TGMaterialStringOrEmpty(data[@"title"]));
    if (title.length == 0)
        title = TGMaterialStringOrEmpty(conversation.chatTitle);

    NSDictionary *preparedPreview = [data[@"preparedPreview"] isKindOfClass:[NSDictionary class]] ? data[@"preparedPreview"] : nil;
    NSString *preview = TGMaterialStringOrEmpty(preparedPreview[@"text"]);
    if (preview.length == 0)
        preview = TGOnegramDisplayText(TGMaterialStringOrEmpty(conversation.text));

    NSString *author = @"";
    NSString *authorName = TGMaterialStringOrEmpty(data[@"authorName"]);
    if (authorName.length != 0 && ![preparedPreview[@"hideAuthor"] boolValue])
        author = [authorName isEqualToString:authorNameYou] ? TGLocalized(@"DialogList.You") : TGOnegramDisplayText(authorName);

    NSString *draft = TGMaterialStringOrEmpty(conversation.draft.text);
    NSString *hiddenPreview = [_dialogListController hiddenPreviewForConversation:conversation];
    if (hiddenPreview != nil)
    {
        preview = hiddenPreview;
        author = @"";
        draft = @"";
    }

    NSArray *titleLetters = [data[@"titleLetters"] isKindOfClass:[NSArray class]] ? data[@"titleLetters"] : TGMaterialTitleParts(title);
    int32_t date = conversation.unpinnedDate;
    bool showsOnline = [kind isEqualToString:@"user"] && [data[@"presenceOnline"] boolValue] && [TGOnegramSettings boolForKey:TGOnegramSettingChatListOnlineDot];
    int unread = [_dialogListController displayedUnreadCountForConversation:conversation];
    int64_t colorPeerId = encrypted ? [data[@"encryptedUserId"] longLongValue] : peerId;

    return @{
        @"key": [[NSString alloc] initWithFormat:@"%lld", peerId],
        @"peerId": @(peerId),
        @"kind": kind,
        @"title": title ?: @"",
        @"preview": TGMaterialSingleLine(preview),
        @"author": author ?: @"",
        @"date": date != 0 ? [TGDateUtils stringForMessageListDate:date] : @"",
        @"unread": @(unread),
        @"mentions": @(MAX(0, conversation.unreadMentionCount)),
        @"unreadMark": @(conversation.unreadMark && unread == 0),
        @"muted": @([data[@"mute"] boolValue]),
        @"pinned": @(conversation.pinnedToTop),
        @"verified": @([data[@"isVerified"] boolValue]),
        @"delivery": [self deliveryStateForConversation:conversation],
        @"avatar": savedMessages ? @"" : TGMaterialStringOrEmpty(data[@"avatarUrl"]),
        @"initials": TGMaterialInitials(titleLetters),
        @"colorIndex": @(TGMaterialColorIndex(colorPeerId)),
        @"online": @(showsOnline),
        @"typing": TGMaterialStringOrEmpty(_typingStates[@(peerId)]),
        @"draft": TGMaterialSingleLine(draft),
        @"secret": @(encrypted)
    };
}

- (NSDictionary *)rowForUser:(TGUser *)user
{
    bool savedMessages = user.uid == TGTelegraphInstance.clientUserId;
    bool bot = user.kind == TGUserKindBot || user.kind == TGUserKindSmartBot;
    NSString *subtitle = @"";
    if (!savedMessages)
    {
        if (user.userName.length != 0)
            subtitle = [@"@" stringByAppendingString:user.userName];
        else if (bot)
            subtitle = TGLocalized(@"Bot.GenericBotStatus");
        else if (user.presence.online)
            subtitle = TGLocalized(@"Presence.online");
        else if (user.presence.lastSeen != 0)
            subtitle = [TGDateUtils stringForRelativeLastSeen:user.presence.lastSeen] ?: @"";
    }
    return @{
        @"key": [[NSString alloc] initWithFormat:@"%lld", (int64_t)user.uid],
        @"peerId": @(user.uid),
        @"kind": savedMessages ? @"saved" : (bot ? @"bot" : @"user"),
        @"title": savedMessages ? TGLocalized(@"DialogList.SavedMessages") : (TGOnegramDisplayText(user.displayName) ?: @""),
        @"preview": subtitle,
        @"author": @"",
        @"date": @"",
        @"unread": @0,
        @"mentions": @0,
        @"unreadMark": @false,
        @"muted": @false,
        @"pinned": @false,
        @"verified": @(user.isVerified),
        @"delivery": @"",
        @"avatar": savedMessages ? @"" : TGMaterialStringOrEmpty(user.photoUrlSmall),
        @"initials": TGMaterialInitials(@[TGMaterialStringOrEmpty(user.firstName), TGMaterialStringOrEmpty(user.lastName)]),
        @"colorIndex": @(TGMaterialColorIndex(user.uid)),
        @"online": @(!savedMessages && !bot && user.presence.online && [TGOnegramSettings boolForKey:TGOnegramSettingChatListOnlineDot]),
        @"typing": @"",
        @"draft": @"",
        @"secret": @false
    };
}

- (void)applyAccountUser:(TGUser *)user
{
    NSString *title = TGOnegramDisplayText(user.displayName) ?: @"";
    NSString *phone = user.phoneNumber.length != 0 ? [TGPhoneUtils formatPhone:user.phoneNumber forceInternational:true] : @"";
    NSString *username = user.userName.length != 0 ? [@"@" stringByAppendingString:user.userName] : @"";
    [_shellView setStateValue:@{
        @"title": title,
        @"phone": phone ?: @"",
        @"username": username,
        @"avatar": TGMaterialStringOrEmpty(user.photoUrlSmall),
        @"initials": TGMaterialInitials(@[TGMaterialStringOrEmpty(user.firstName), TGMaterialStringOrEmpty(user.lastName)]),
        @"colorIndex": @(TGMaterialColorIndex(user.uid))
    } forKey:OGMaterialStateAccount];
}

- (void)reloadProfileMusic
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (userId == 0)
        return;
    __weak TGMaterialRootController *weakSelf = self;
    [_profileMusicDisposable setDisposable:[[[[TGUserSignal profileSavedMusicWithUserId:userId] deliverOn:[SQueue mainQueue]] take:1] startWithNext:^(id value)
    {
        __strong TGMaterialRootController *strongSelf = weakSelf;
        if (strongSelf == nil || ![value isKindOfClass:[NSArray class]] || TGTelegraphInstance.clientUserId != userId)
            return;
        NSArray *documents = (NSArray *)value;
        strongSelf->_profileMusicDocuments = documents;
        TGDocumentMediaAttachment *document = documents.count != 0 ? documents[0] : nil;
        TGMusicPlayerItem *item = document != nil ? [TGMusicPlayerItem itemWithInstantDocument:document] : nil;
        NSString *title = item.title;
        NSString *performer = item.performer;
        NSString *caption = @"";
        if (item != nil && !item.isVoice)
        {
            if (performer.length != 0 && title.length != 0)
                caption = [NSString stringWithFormat:@"%@ — %@", performer, title];
            else if (title.length != 0)
                caption = title;
            else if (performer.length != 0)
                caption = performer;
            else
                caption = document.fileName.length != 0 ? document.fileName : TGLocalized(@"Profile.Music");
        }
        [strongSelf->_shellView setStateValue:TGMaterialSingleLine(caption) forKey:@"profileMusic"];
    }]];
}

- (void)playProfileMusic
{
    TGDocumentMediaAttachment *document = _profileMusicDocuments.count != 0 ? _profileMusicDocuments[0] : nil;
    TGMusicPlayerItem *item = document != nil ? [TGMusicPlayerItem itemWithInstantDocument:document] : nil;
    if (item == nil || item.isVoice)
        return;
    __weak TGMaterialRootController *weakSelf = self;
    [[[[TGTelegraphInstance.musicPlayer playingStatus] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
    {
        __strong TGMaterialRootController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGMusicPlayer *player = TGTelegraphInstance.musicPlayer;
        if (status.item != nil && [status.item.key isEqual:item.key])
        {
            if (status.paused)
                [player controlPlay];
        }
        else
        {
            NSMutableArray *items = [[NSMutableArray alloc] init];
            for (TGDocumentMediaAttachment *track in strongSelf->_profileMusicDocuments)
            {
                TGMusicPlayerItem *trackItem = [TGMusicPlayerItem itemWithInstantDocument:track];
                if (trackItem != nil && !trackItem.isVoice)
                    [items addObject:trackItem];
            }
            if (items.count == 0)
                [items addObject:item];
            TGMusicPlayerPlaylist *playlist = [[TGMusicPlayerPlaylist alloc] initWithVoice:false items:items itemKeyAliases:@{} markItemAsViewed:nil];
            [player setPlaylist:[SSignal single:playlist] initialItemKey:item.key metadata:@{@"profileMusicPeerId": @(TGTelegraphInstance.clientUserId), @"profileSavedMusic": @true}];
        }
        [TGMusicPlayerController presentFromNavigationController:strongSelf.navigationController presentation:strongSelf.presentation];
    }];
}

- (void)reloadContacts
{
    __weak TGMaterialRootController *weakSelf = self;
    SSignal *contactsSignal = [[SSignal defer:^SSignal *
    {
        return [SSignal single:[TGDatabaseInstance() loadContactUsers] ?: @[]];
    }] startOn:[SQueue concurrentDefaultQueue]];
    [_contactsDisposable setDisposable:[[contactsSignal deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *users)
    {
        __strong TGMaterialRootController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyContacts:users];
    }]];
}

- (void)applyContacts:(NSArray *)users
{
    NSArray *sortedUsers = [users sortedArrayUsingComparator:^NSComparisonResult(TGUser *first, TGUser *second)
    {
        if (first.presence.online != second.presence.online)
            return first.presence.online ? NSOrderedAscending : NSOrderedDescending;
        if (first.presence.lastSeen != second.presence.lastSeen)
            return first.presence.lastSeen > second.presence.lastSeen ? NSOrderedAscending : NSOrderedDescending;
        return [first.displayName localizedCaseInsensitiveCompare:second.displayName];
    }];

    NSMutableArray *rows = [[NSMutableArray alloc] initWithCapacity:sortedUsers.count];
    for (TGUser *user in sortedUsers)
    {
        if (![user isKindOfClass:[TGUser class]] || user.uid == TGTelegraphInstance.clientUserId)
            continue;
        NSString *status = @"";
        if (user.presence.online)
            status = TGLocalized(@"Presence.online");
        else if (user.presence.lastSeen != 0)
            status = [TGDateUtils stringForRelativeLastSeen:user.presence.lastSeen] ?: @"";
        [rows addObject:@{
            @"key": [[NSString alloc] initWithFormat:@"%lld", user.uid],
            @"userId": @(user.uid),
            @"title": TGOnegramDisplayText(user.displayName) ?: @"",
            @"status": status,
            @"online": @(user.presence.online),
            @"avatar": TGMaterialStringOrEmpty(user.photoUrlSmall),
            @"initials": TGMaterialInitials(@[TGMaterialStringOrEmpty(user.firstName), TGMaterialStringOrEmpty(user.lastName)]),
            @"colorIndex": @(TGMaterialColorIndex(user.uid)),
            @"section": @""
        }];
    }
    [_shellView setRows:rows forList:OGMaterialListContacts];
    [_shellView setStateValue:@false forKey:OGMaterialStateContactsLoading];
}

- (NSDictionary *)settingsItemWithKey:(NSString *)key title:(NSString *)title icon:(NSString *)icon
{
    return @{@"key": key, @"title": title ?: @"", @"icon": icon};
}

- (NSArray *)settingsSections
{
    NSArray *primary = @[
        [self settingsItemWithKey:@"savedMessages" title:TGLocalized(@"Settings.SavedMessages") icon:@"bookmark"],
        [self settingsItemWithKey:@"qrCode" title:TGLocalized(@"PeerQRCode.Title") icon:@"qr_code_2"],
        [self settingsItemWithKey:@"recentCalls" title:TGLocalized(@"CallSettings.RecentCalls") icon:@"call"],
        [self settingsItemWithKey:@"devices" title:TGLocalized(@"Settings.Devices") icon:@"devices"],
        [self settingsItemWithKey:@"folders" title:TGLocalized(@"DialogFilters.Title") icon:@"folder"]
    ];
    NSArray *preferences = @[
        [self settingsItemWithKey:@"notifications" title:TGLocalized(@"Settings.NotificationsAndSounds") icon:@"notifications"],
        [self settingsItemWithKey:@"privacy" title:TGLocalized(@"Settings.PrivacySettings") icon:@"lock"],
        [self settingsItemWithKey:@"data" title:TGLocalized(@"Settings.ChatSettings") icon:@"data_usage"],
        [self settingsItemWithKey:@"appearance" title:TGLocalized(@"Settings.Appearance") icon:@"palette"],
        [self settingsItemWithKey:@"language" title:TGLocalized(@"Settings.AppLanguage") icon:@"translate"],
        [self settingsItemWithKey:@"stickers" title:TGLocalized(@"ChatSettings.Stickers") icon:@"emoji_emotions"]
    ];
    NSArray *onegram = @[
        [self settingsItemWithKey:@"onegram" title:TGLocalized(@"OnegramSettings.Title") icon:@"tune"],
        [self settingsItemWithKey:@"onegramCore" title:TGLocalized(@"OnegramCore.Title") icon:@"bolt"],
        [self settingsItemWithKey:@"proxy" title:TGLocalized(@"Settings.Proxy") icon:@"shield"]
    ];
    return @[
        @{@"title": @"", @"items": primary},
        @{@"title": @"", @"items": preferences},
        @{@"title": @"Onegram", @"items": onegram}
    ];
}

- (void)pushController:(UIViewController *)controller
{
    if (controller == nil)
        return;
    if ([controller respondsToSelector:@selector(setPresentation:)])
        [controller performSelector:@selector(setPresentation:) withObject:_presentation];
    [self.navigationController pushViewController:controller animated:true];
}

- (void)openSettingsItem:(NSString *)key
{
    if ([key isEqualToString:@"savedMessages"])
        [self openConversationWithId:TGTelegraphInstance.clientUserId conversation:nil];
    else if ([key isEqualToString:@"recentCalls"])
        [self pushController:[[TGRecentCallsController alloc] initWithController:TGAppDelegateInstance.rootController.callsController]];
    else if ([key isEqualToString:@"devices"])
        [self pushController:[[TGAuthSessionsController alloc] init]];
    else if ([key isEqualToString:@"folders"])
        [self pushController:[[TGDialogFiltersController alloc] init]];
    else if ([key isEqualToString:@"notifications"])
        [self pushController:[[TGNotificationSettingsController alloc] init]];
    else if ([key isEqualToString:@"privacy"])
        [self pushController:[[TGPrivacySettingsController alloc] init]];
    else if ([key isEqualToString:@"data"])
        [self pushController:[[TGChatSettingsController alloc] init]];
    else if ([key isEqualToString:@"appearance"])
        [self pushController:[[TGAppearanceController alloc] init]];
    else if ([key isEqualToString:@"language"])
        [self pushController:[[TGLocalizationSelectionController alloc] init]];
    else if ([key isEqualToString:@"stickers"])
        [self pushController:[[TGStickerPacksSettingsController alloc] initWithEditing:false masksMode:false]];
    else if ([key isEqualToString:@"onegram"])
        [self pushController:[[TGOnegramRootSettingsController alloc] init]];
    else if ([key isEqualToString:@"onegramCore"])
        [TGOnegramCoreController presentFromViewController:self];
    else if ([key isEqualToString:@"proxy"])
        [self pushController:[[TGProxySetupController alloc] init]];
    else if ([key isEqualToString:@"qrCode"])
    {
        TGUser *user = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
        if (user != nil)
            [self pushController:[[TGPeerQRCodeController alloc] initWithUser:user]];
    }
}

- (void)presentCreateContact
{
    TGCreateContactController *createContactController = [[TGCreateContactController alloc] init];
    createContactController.delegate = self;
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[createContactController]];
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)createContactControllerDidFinish:(TGCreateContactController *)__unused createContactController
{
    [self dismissViewControllerAnimated:true completion:nil];
    [self reloadContacts];
}

- (void)openConversationWithId:(int64_t)conversationId conversation:(TGConversation *)conversation
{
    if (conversationId == 0)
        return;
    if ([TGOnegramLockedChats requiresUnlockForPeerId:conversationId])
    {
        __weak TGMaterialRootController *weakSelf = self;
        [TGOnegramLockedChats unlockPeerId:conversationId fromController:self completion:^
        {
            [weakSelf openConversationWithId:conversationId conversation:conversation];
        }];
        return;
    }
    TGConversation *channel = TGPeerIdIsChannel(conversationId) ? (conversation ?: [TGDatabaseInstance() loadChannels:@[@(conversationId)]][@(conversationId)]) : nil;
    bool opensTopicList = channel.isChannelGroup && channel.isForum && !channel.isMonoforum;
    if (!opensTopicList && !channel.isMonoforum && !channel.hasExplicitContent && [TGMaterialChatController canOpenConversationWithId:conversationId])
    {
        [[TGInterfaceManager instance] dismissBannerForConversationId:conversationId];
        TGMaterialChatController *chatController = [[TGMaterialChatController alloc] initWithConversationId:conversationId conversation:conversation];
        if (TGAppDelegateInstance.rootController.currentSizeClass == UIUserInterfaceSizeClassRegular)
            [TGAppDelegateInstance.rootController replaceContentController:chatController];
        else
            [self pushController:chatController];
    }
    else
        [[TGInterfaceManager instance] navigateToConversationWithId:conversationId conversation:conversation];
}

- (CGRect)sourceRectFromPayload:(NSDictionary *)payload
{
    CGRect sourceRect = CGRectMake([payload[@"x"] floatValue], [payload[@"y"] floatValue], MAX(1.0f, [payload[@"width"] floatValue]), MAX(1.0f, [payload[@"height"] floatValue]));
    return [_shellView convertRect:sourceRect toView:self.view];
}

- (void)materialShell:(UIView<OGMaterialShell> *)__unused shell performAction:(NSString *)action payload:(NSDictionary *)payload
{
    if ([action isEqualToString:@"openChat"])
    {
        NSString *key = TGMaterialStringOrEmpty(payload[@"key"]);
        if ([key isEqualToString:TGMaterialArchiveKey])
        {
            [self setArchiveShown:true];
            return;
        }
        id searchItem = _searchItemsByKey[key];
        if (searchItem != nil)
        {
            [self openSearchItem:searchItem];
            return;
        }
        TGConversation *conversation = _conversationsById[key];
        int64_t conversationId = conversation != nil ? conversation.conversationId : [key longLongValue];
        [self openConversationWithId:conversationId conversation:conversation];
    }
    else if ([action isEqualToString:@"openContact"])
        [self openConversationWithId:[TGMaterialStringOrEmpty(payload[@"key"]) longLongValue] conversation:nil];
    else if ([action isEqualToString:@"chatActions"])
    {
        NSString *key = TGMaterialStringOrEmpty(payload[@"key"]);
        id conversation = _conversationsById[key] ?: _searchItemsByKey[key];
        if ([conversation isKindOfClass:[TGConversation class]])
        {
            [_shellView endEditing:true];
            [_dialogListController presentActionsForConversation:conversation fromRect:[self sourceRectFromPayload:payload]];
        }
    }
    else if ([action isEqualToString:@"search"])
        [self search:TGMaterialStringOrEmpty(payload[@"text"])];
    else if ([action isEqualToString:@"closeArchive"])
        [self setArchiveShown:false];
    else if ([action isEqualToString:@"compose"])
        [_dialogListController.dialogListCompanion composeMessageAndOpenSearch:false];
    else if ([action isEqualToString:@"confirmSession"])
        [self resolveSessionReview:true];
    else if ([action isEqualToString:@"rejectSession"])
        [self resolveSessionReview:false];
    else if ([action isEqualToString:@"loadMore"])
    {
        if (_dialogListController.canLoadMore)
            [_dialogListController.dialogListCompanion loadMoreItems];
    }
    else if ([action isEqualToString:@"selectFolder"])
    {
        NSInteger index = [payload[@"index"] integerValue];
        _archiveShown = false;
        [_dialogListController selectDialogFolderAtIndex:index];
        [_shellView setStateValue:@([_dialogListController selectedDialogFolderIndex]) forKey:OGMaterialStateSelectedFolder];
    }
    else if ([action isEqualToString:@"folderActions"])
        [_dialogListController presentActionsForDialogFolderAtIndex:[payload[@"index"] integerValue] fromRect:[self sourceRectFromPayload:payload]];
    else if ([action isEqualToString:@"allChatsActions"])
        [_dialogListController presentActionsForAllChatsFromRect:[self sourceRectFromPayload:payload]];
    else if ([action isEqualToString:@"showAllChats"])
        [_dialogListController setShowsOnlyUnreadChats:false];
    else if ([action isEqualToString:@"contactsVisible"])
        [self reloadContacts];
    else if ([action isEqualToString:@"addContact"])
        [self presentCreateContact];
    else if ([action isEqualToString:OGMaterialActionTabSelected])
    {
        _navigationHeight = [payload[@"navigationHeight"] floatValue];
        [self setProfileVisible:[payload[@"tab"] isEqual:OGMaterialTabProfile]];
    }
    else if ([action isEqualToString:OGMaterialActionNavigationHeight])
    {
        _navigationHeight = [payload[@"navigationHeight"] floatValue];
        [self layoutProfile];
    }
    else if ([action isEqualToString:@"settingsVisible"])
        [self reloadProfileMusic];
    else if ([action isEqualToString:@"playProfileMusic"])
        [self playProfileMusic];
    else if ([action isEqualToString:@"openProfile"])
        [self pushController:[[TGEditProfileController alloc] init]];
    else if ([action isEqualToString:@"openSettingsItem"])
        [self openSettingsItem:TGMaterialStringOrEmpty(payload[@"key"])];
    else if ([action isEqualToString:@"openSettingsSearch"])
        [self pushController:[[TGSettingsSearchController alloc] init]];
}

@end
