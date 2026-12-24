#import "TGMaterialDialogPickerController.h"

#import "TGDialogListController.h"
#import "TGMaterialFormRows.h"
#import "TGMaterialListView.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGTelegraph.h"
#import "TGGlobalMessageSearchSignals.h"
#import "TGCreateContactController.h"

static const NSTimeInterval TGMaterialDialogPickerUpdateDelay = 0.05;
static const int64_t TGMaterialDialogPickerServiceUserId = 777000;
static NSString *const TGMaterialDialogPickerPhoneKey = @"phone";

@interface TGMaterialDialogPickerController () <TGCreateContactControllerDelegate>
{
    TGDialogListController *_dialogListController;
    TGMaterialListView *_materialView;

    SMetaDisposable *_conversationsDisposable;
    SMetaDisposable *_searchDisposable;

    NSArray *_conversations;
    bool _updateScheduled;

    NSString *_query;
    NSArray *_searchSections;
    bool _searching;
    NSDictionary *_peersByKey;
}

@end

@implementation TGMaterialDialogPickerController

- (instancetype)initWithDialogListController:(TGDialogListController *)dialogListController
{
    self = [super init];
    if (self != nil)
    {
        _dialogListController = dialogListController;
        _dialogListController.externallyPresented = true;
        _dialogListController.externalHostController = self;
        _conversationsDisposable = [[SMetaDisposable alloc] init];
        _searchDisposable = [[SMetaDisposable alloc] init];
        self.automaticallyManageScrollViewInsets = false;
        self.ignoreKeyboardWhenAdjustingScrollViewInsets = true;
        __weak TGMaterialDialogPickerController *weakSelf = self;
        _dialogListController.searchResultsChanged = ^(NSArray *sections, NSString *query)
        {
            [weakSelf applySearchSections:sections query:query];
        };
    }
    return self;
}

- (void)dealloc
{
    _dialogListController.searchResultsChanged = nil;
    _dialogListController.externallyPresented = false;
    [_conversationsDisposable dispose];
    [_searchDisposable dispose];
}

- (void)loadView
{
    [super loadView];
    self.view.backgroundColor = [TGPresentation current].pallete.backgroundColor;

    _materialView = [[TGMaterialListView alloc] initWithController:self];
    _materialView.searchPlaceholder = TGLocalized(_dialogListController.customSearchPlaceholder ?: @"DialogList.SearchLabel");
    _materialView.loading = true;
    __weak TGMaterialDialogPickerController *weakSelf = self;
    _materialView.queryChanged = ^(NSString *query)
    {
        [weakSelf search:query];
    };
    _materialView.tabSelected = ^(NSInteger index)
    {
        [weakSelf selectTabAtIndex:index];
    };
    _materialView.loadMore = ^
    {
        [weakSelf loadMore];
    };
    _materialView.actionHandler = ^(NSString *action, NSString *key, __unused NSDictionary *payload)
    {
        if ([action isEqualToString:@"select"])
            [weakSelf selectRow:key];
    };

    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];

    [self updateTabs];
    [_conversationsDisposable setDisposable:[[[_dialogListController displayedConversationsSignal] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *conversations)
    {
        __strong TGMaterialDialogPickerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_conversations = conversations;
        [strongSelf scheduleUpdate];
    }]];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [_dialogListController ios6SynchronizeDialogState];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _materialView.contentInset = self.controllerInset;
}

- (void)scrollToTopRequested
{
    [_materialView scrollToTop];
}

- (void)setTrailingTabTitle:(NSString *)trailingTabTitle
{
    _trailingTabTitle = [trailingTabTitle copy];
    [self updateTabs];
}

- (void)updateTabs
{
    NSArray *folders = [_dialogListController dialogFolders];
    NSMutableArray *tabs = [[NSMutableArray alloc] init];
    if (folders.count > 1)
    {
        for (NSDictionary *folder in folders)
            [tabs addObject:folder[@"title"]];
    }
    else if (_trailingTabTitle.length != 0)
        [tabs addObject:TGLocalized(@"DialogList.TabTitle")];
    if (_trailingTabTitle.length != 0)
        [tabs addObject:_trailingTabTitle];

    _materialView.selectedTab = folders.count > 1 ? [_dialogListController selectedDialogFolderIndex] : 0;
    if (_tabs != nil && [_tabs isEqualToArray:tabs] && _materialView.tabs != nil)
        return;
    _tabs = tabs;
    _materialView.tabs = tabs;
    if (_tabsChanged != nil)
        _tabsChanged();
}

- (void)selectTabAtIndex:(NSInteger)index
{
    if (_trailingTabTitle.length != 0 && index == (NSInteger)_tabs.count - 1)
    {
        if (_trailingTabSelected != nil)
            _trailingTabSelected();
        return;
    }
    if ([_dialogListController dialogFolders].count <= 1 || index == [_dialogListController selectedDialogFolderIndex])
        return;
    [_dialogListController selectDialogFolderAtIndex:index];
    [_materialView scrollToTop];
    [self updateTabs];
}

- (void)loadMore
{
    if (_query.length == 0 && _dialogListController.canLoadMore)
        [_dialogListController.dialogListCompanion loadMoreItems];
}

- (void)scheduleUpdate
{
    if (_updateScheduled)
        return;
    _updateScheduled = true;
    __weak TGMaterialDialogPickerController *weakSelf = self;
    TGDispatchAfter(TGMaterialDialogPickerUpdateDelay, dispatch_get_main_queue(), ^
    {
        __strong TGMaterialDialogPickerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_updateScheduled = false;
        [strongSelf updateTabs];
        [strongSelf updateRows];
    });
}

- (void)applyStatusOfUserPresence:(TGUserPresence)presence row:(NSMutableDictionary *)row
{
    row[@"subtitle"] = presence.online ? TGLocalized(@"Presence.online") : ([TGDateUtils stringForRelativeLastSeen:presence.lastSeen] ?: @"");
    row[@"subtitleTone"] = presence.online ? @"accent" : @"";
}

- (void)applySavedMessagesToRow:(NSMutableDictionary *)row
{
    row[@"title"] = TGLocalized(@"DialogList.SavedMessages");
    row[@"subtitle"] = _dialogListController.dialogListCompanion.forwardMode ? TGLocalized(@"DialogList.SavedMessagesHelp") : @"";
    row[@"subtitleTone"] = @"";
    row[@"saved"] = @true;
}

- (NSMutableDictionary *)rowForUser:(TGUser *)user globalSearch:(bool)globalSearch
{
    NSMutableDictionary *row = [TGMaterialFormRows rowForPeer:user key:[[NSString alloc] initWithFormat:@"%lld", (int64_t)user.uid]];
    if (user.uid == TGTelegraphInstance.clientUserId)
    {
        [self applySavedMessagesToRow:row];
        return row;
    }
    row[@"verified"] = @(user.isVerified);
    if (user.userName.length != 0 && (globalSearch || [user.userName.lowercaseString hasPrefix:_query.lowercaseString]))
        row[@"subtitle"] = [@"@" stringByAppendingString:user.userName];
    else if (user.kind != TGUserKindGeneric)
        row[@"subtitle"] = TGLocalized(@"Bot.GenericBotStatus");
    else if (user.uid != TGMaterialDialogPickerServiceUserId)
        [self applyStatusOfUserPresence:user.presence row:row];
    return row;
}

- (NSMutableDictionary *)rowForConversation:(TGConversation *)conversation globalSearch:(bool)globalSearch
{
    NSDictionary *data = conversation.dialogListData;
    NSMutableDictionary *row = [TGMaterialFormRows rowForPeer:conversation key:[[NSString alloc] initWithFormat:@"%lld", conversation.conversationId]];
    if (conversation.conversationId == TGTelegraphInstance.clientUserId)
    {
        [self applySavedMessagesToRow:row];
        return row;
    }

    NSString *title = [data[@"title"] isKindOfClass:[NSString class]] ? data[@"title"] : conversation.chatTitle;
    row[@"title"] = TGOnegramDisplayText(title ?: @"") ?: @"";
    if ([data[@"avatarUrl"] isKindOfClass:[NSString class]])
        row[@"avatar"] = data[@"avatarUrl"];
    row[@"verified"] = @([data[@"isVerified"] boolValue]);

    bool isPrivate = !conversation.isChannel && ![data[@"isChat"] boolValue];
    if (isPrivate)
    {
        bool isEncrypted = [data[@"isEncrypted"] boolValue];
        int64_t userId = isEncrypted ? [data[@"encryptedUserId"] longLongValue] : conversation.conversationId;
        NSDictionary *appearance = [TGMaterialFormRows appearanceForPeerId:userId titleParts:data[@"titleLetters"]];
        [row addEntriesFromDictionary:appearance];
        row[@"locked"] = @(isEncrypted);
        if ([data[@"isBot"] boolValue])
            row[@"subtitle"] = TGLocalized(@"Bot.GenericBotStatus");
        else if (userId != TGMaterialDialogPickerServiceUserId && data[@"presenceLastSeen"] != nil)
        {
            TGUserPresence presence = {0};
            presence.online = [data[@"presenceOnline"] boolValue];
            presence.lastSeen = [data[@"presenceLastSeen"] intValue];
            [self applyStatusOfUserPresence:presence row:row];
        }
    }
    else if (globalSearch && conversation.username.length != 0)
        row[@"subtitle"] = [@"@" stringByAppendingString:conversation.username];
    else if (conversation.isChannel && !conversation.isChannelGroup)
        row[@"subtitle"] = TGLocalized(@"Channel.Status");
    else if (conversation.chatParticipantCount > 0)
        row[@"subtitle"] = [effectiveLocalization() getPluralized:@"Conversation.StatusMembers" count:(int32_t)conversation.chatParticipantCount] ?: @"";
    else
        row[@"subtitle"] = TGLocalized(@"Group.Status");
    return row;
}

- (NSMutableDictionary *)rowForPeer:(id)peer globalSearch:(bool)globalSearch
{
    if ([peer isKindOfClass:[TGConversation class]])
        return [self rowForConversation:peer globalSearch:globalSearch];
    if ([peer isKindOfClass:[TGUser class]])
        return [self rowForUser:peer globalSearch:globalSearch];
    return nil;
}

- (void)appendPeers:(NSArray *)peers title:(NSString *)title key:(NSString *)key rows:(NSMutableArray *)rows peersByKey:(NSMutableDictionary *)peersByKey
{
    bool hasHeader = title.length == 0;
    for (id peer in peers)
    {
        NSMutableDictionary *row = [self rowForPeer:peer globalSearch:[key isEqualToString:@"global"]];
        if (row == nil || peersByKey[row[TGMaterialFormRowKey]] != nil)
            continue;
        if (!hasHeader)
        {
            [rows addObject:[self headerWithTitle:title key:key first:rows.count == 0]];
            hasHeader = true;
        }
        peersByKey[row[TGMaterialFormRowKey]] = peer;
        [rows addObject:row];
    }
}

- (NSDictionary *)headerWithTitle:(NSString *)title key:(NSString *)key first:(bool)first
{
    return @{
        TGMaterialFormRowKey: key,
        TGMaterialFormRowKind: TGMaterialFormKindHeader,
        TGMaterialFormRowCard: @false,
        TGMaterialFormRowGap: first ? @0 : @8,
        @"title": title
    };
}

- (void)updateRows
{
    if (_materialView == nil)
        return;

    NSMutableArray *rows = [[NSMutableArray alloc] init];
    NSMutableDictionary *peersByKey = [[NSMutableDictionary alloc] init];
    bool searchActive = _query.length != 0;
    if (searchActive)
    {
        for (NSDictionary *section in _searchSections)
        {
            NSString *type = section[@"type"];
            NSString *title = section[@"title"];
            if ([type isEqualToString:@"phonenumber"])
            {
                [rows addObject:[self headerWithTitle:title key:type first:rows.count == 0]];
                [rows addObject:@{
                    TGMaterialFormRowKey: TGMaterialDialogPickerPhoneKey,
                    @"title": [[NSString alloc] initWithFormat:TGLocalized(@"Contacts.AddPhoneNumber"), [self formattedPhoneNumber]],
                    @"icon": @"person_add",
                    @"tone": @"accent"
                }];
            }
            else
                [self appendPeers:section[@"items"] title:title key:type rows:rows peersByKey:peersByKey];
        }
    }
    else
        [self appendPeers:_conversations title:nil key:nil rows:rows peersByKey:peersByKey];

    _peersByKey = peersByKey;
    _materialView.loading = searchActive ? _searching : (!_dialogListController.dialogsLoaded || _dialogListController.canLoadMore);
    _materialView.emptyIcon = searchActive ? @"search" : @"forum";
    _materialView.emptyText = searchActive || _materialView.selectedTab != 0 ? TGLocalized(@"Conversation.SearchNoResults") : TGLocalized(@"DialogList.NoMessagesTitle");
    _materialView.rows = rows;
    if (!searchActive && rows.count == 0 && _dialogListController.dialogsLoaded)
        [self loadMore];
}

- (NSString *)formattedPhoneNumber
{
    return [TGPhoneUtils formatPhone:[TGPhoneUtils cleanPhone:_query] forceInternational:true];
}

- (void)search:(NSString *)text
{
    NSString *query = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([query isEqualToString:_query])
        return;
    _query = query;
    _searching = query.length != 0;
    if (!_searching)
    {
        [_searchDisposable setDisposable:nil];
        _searchSections = nil;
        [self updateRows];
        return;
    }

    [self updateRows];
    __weak TGMaterialDialogPickerController *weakSelf = self;
    __weak TGDialogListController *weakDialogListController = _dialogListController;
    [_searchDisposable setDisposable:[[[TGGlobalMessageSearchSignals search:query includeMessages:false itemMapping:^id(id item)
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
    if (![query isEqualToString:_query])
        return;
    _searching = false;
    [self updateRows];
}

- (void)applySearchSections:(NSArray *)sections query:(NSString *)query
{
    if (query.length == 0 || ![query isEqualToString:_query])
        return;
    _searchSections = sections;
    [self updateRows];
}

- (void)selectRow:(NSString *)key
{
    if ([key isEqualToString:TGMaterialDialogPickerPhoneKey])
    {
        [self presentCreateContact];
        return;
    }

    id peer = _peersByKey[key];
    TGDialogListCompanion *companion = _dialogListController.dialogListCompanion;
    if ([peer isKindOfClass:[TGConversation class]])
    {
        TGConversation *conversation = peer;
        if (_query.length == 0)
            [companion conversationSelected:conversation];
        else
        {
            [TGGlobalMessageSearchSignals addRecentPeerResult:conversation.conversationId];
            [companion searchResultSelectedConversation:conversation];
        }
    }
    else if ([peer isKindOfClass:[TGUser class]])
    {
        TGUser *user = peer;
        [companion searchResultSelectedUser:user];
        [TGGlobalMessageSearchSignals addRecentPeerResult:user.uid];
    }
}

- (void)presentCreateContact
{
    TGCreateContactController *createContactController = [[TGCreateContactController alloc] initWithFirstName:@" " lastName:nil phoneNumber:[self formattedPhoneNumber] attachment:nil];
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
}

@end
