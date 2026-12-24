#import "TGSearchChatMembersControllerView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGSearchBar.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGListsTableView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGSearchDisplayMixin.h"

#import "TGContactCell.h"

#import "TGChannelManagementSignals.h"
#import "TGGlobalMessageSearchSignals.h"

#import "TGTelegraph.h"

#import "TGCachedConversationData.h"

#import "TGPresentation.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialListView.h"
#import "TGMaterialFormRows.h"
#endif

static void adjustCellForSelectionEnabled(TGContactCell *contactCell, bool selectionEnabled, bool animated)
{
    UITableViewCellSelectionStyle selectionStyle = selectionEnabled ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleBlue;
    if (contactCell.isDisabled)
        selectionStyle = UITableViewCellSelectionStyleNone;
    
    if (contactCell.selectionStyle != selectionStyle)
        contactCell.selectionStyle = selectionStyle;
    
    [contactCell setSelectionEnabled:selectionEnabled animated:animated];
}

static inline NSString *subtitleStringForUser(TGUser *user, bool *subtitleActive)
{
    NSString *subtitleText = @"";
    bool localSubtitleActive = false;
    
    if (user.uid > 0)
    {
        int lastSeen = user.presence.lastSeen;
        if (user.presence.online)
        {
            localSubtitleActive = true;
            subtitleText = TGLocalized(@"Presence.online");
        }
        else
            subtitleText = [TGDateUtils stringForRelativeLastSeen:lastSeen];
    }
    else
    {
        subtitleText = [user.customProperties objectForKey:@"label"];
    }
    
    *subtitleActive = localSubtitleActive;
    
    return subtitleText;
}

static void adjustCellForUser(TGContactCell *contactCell, TGUser *user, bool animated, __unused bool isSearch, bool isGlobalSearch, NSString *searchString)
{
    contactCell.hideAvatar = user.uid <= 0;
    contactCell.itemId = user.uid;
    contactCell.user = user;
    
    contactCell.avatarUrl = user.photoFullUrlSmall;
    
    if (user.firstName.length == 0)
    {
        contactCell.titleTextFirst = user.lastName;
        contactCell.titleTextSecond = nil;
    }
    else
    {
        contactCell.titleTextFirst = user.firstName;
        contactCell.titleTextSecond = user.lastName;
    }
    
    [contactCell setBoldMode:2];
    
    bool subtitleActive = false;
    
    if (isGlobalSearch || (searchString.length != 0 && isGlobalSearch && [user.userName.lowercaseString hasPrefix:[searchString lowercaseString]]))
    {
        NSString *string = [[NSString alloc] initWithFormat:@"@%@", user.userName];
        NSMutableAttributedString *attributedString = [[NSMutableAttributedString alloc] initWithString:string attributes:@{NSFontAttributeName: TGSystemFontOfSize(14.0f)}];
        [attributedString addAttribute:NSForegroundColorAttributeName value:UIColorRGB(0x888888) range:NSMakeRange(0, string.length)];
        if (searchString.length != 0)
        {
            NSRange range = [[string lowercaseString] rangeOfString:[searchString lowercaseString]];
            if (range.location != NSNotFound)
            {
                if (range.location == 1)
                {
                    range.location = 0;
                    range.length++;
                }
                [attributedString addAttribute:NSForegroundColorAttributeName value:TGAccentColor() range:range];
            }
        }
        contactCell.subtitleAttributedText = attributedString;
    }
    else
        contactCell.subtitleText = subtitleStringForUser(user, &subtitleActive);
    
    contactCell.subtitleActive = subtitleActive;
    
    [contactCell updateFlags:false animated:false force:true];
    contactCell.isDisabled = false;
    [contactCell resetView:animated];
}

@interface TGSearchChatMembersControllerView () <UITableViewDataSource, UITableViewDelegate, TGSearchDisplayMixinDelegate> {
    void (^_updateNavigationBarHidden)(bool hidden, bool animated);
    
    int64_t _peerId;
    int64_t _accessHash;
    void (^_completion)(TGUser *, TGCachedConversationMember *);
    bool _includeContacts;
    
    TGSearchBar *_searchBar;
    TGSearchDisplayMixin *_searchMixin;
    
    NSArray *_roster;
    NSDictionary *_rosterDatas;
    NSArray *_foundUserSections;
    NSDictionary *_foundMemberDatas;
    
    NSString *_searchString;
    
    SMetaDisposable *_searchDisposable;
    
    NSArray *_reusableSectionHeaders;
    
    TGPresentation *_presentation;
#if ONEGRAM_MATERIAL
    TGMaterialListView *_materialView;
#endif
}

@end

@implementation TGSearchChatMembersControllerView

- (instancetype)initWithFrame:(CGRect)frame updateNavigationBarHidden:(void (^)(bool hidden, bool animated))updateNavigationBarHidden peerId:(int64_t)peerId accessHash:(int64_t)accessHash includeContacts:(bool)includeContacts completion:(void (^)(TGUser *, TGCachedConversationMember *))completion presentation:(TGPresentation *)presentation {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _presentation = presentation;
        _searchDisposable = [[SMetaDisposable alloc] init];
        _reusableSectionHeaders = [[NSArray alloc] initWithObjects:[[NSMutableArray alloc] init], [[NSMutableArray alloc] init], nil];
        
        _updateNavigationBarHidden = [updateNavigationBarHidden copy];
        _peerId = peerId;
        _accessHash = accessHash;
        _completion = [completion copy];
        _includeContacts = includeContacts;
        
        _tableView = [[UITableView alloc] init];
        if (iosMajorVersion() >= 11)
            _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        
        self.backgroundColor = presentation.pallete.backgroundColor;
        
        _tableView = [[TGListsTableView alloc] init];
        _tableView.backgroundColor = self.backgroundColor;
        if (iosMajorVersion() >= 11)
            _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _tableView.dataSource = self;
        _tableView.delegate = self;
        _tableView.rowHeight = OGInterfaceMetric(51.0f);
        _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        
        if (iosMajorVersion() >= 7) {
            _tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
            _tableView.separatorColor = presentation.pallete.separatorColor;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
            _tableView.separatorInset = UIEdgeInsetsMake(0.0f, 65.0f, 0.0f, 0.0f);
#endif
        }
        
        _searchBar = [[TGSearchBar alloc] initWithFrame:CGRectMake(0, 0, frame.size.width, [TGSearchBar searchBarBaseHeight]) style:TGSearchBarStyleLightPlain];
        [_searchBar setPallete:presentation.searchBarPallete];
        [(TGListsTableView *)_tableView adjustBehaviour];
        
        _searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _searchBar.placeholder = TGLocalized(@"Common.Search");
        
        for (UIView *subview in [_searchBar subviews]) {
            if ([subview conformsToProtocol:@protocol(UITextInputTraits)]) {
                @try {
                    [(id<UITextInputTraits>)subview setReturnKeyType:UIReturnKeyDone];
                    [(id<UITextInputTraits>)subview setEnablesReturnKeyAutomatically:true];
                } @catch (__unused NSException *e) {
                }
            }
        }
        
        _searchMixin = [[TGSearchDisplayMixin alloc] init];
        _searchMixin.delegate = self;
        _searchMixin.searchBar = _searchBar;
        
        _tableView.tableHeaderView = _searchBar;
        
        [self addSubview:_tableView];
        
#if ONEGRAM_MATERIAL
        if ([TGMaterialListView available])
            [self createMaterialView];
#endif
    }
    return self;
}

#if ONEGRAM_MATERIAL
- (void)createMaterialView {
    _tableView.hidden = true;
    _materialView = [[TGMaterialListView alloc] initWithContainer:self];
    _materialView.searchPlaceholder = TGLocalized(@"Common.Search");
    __weak TGSearchChatMembersControllerView *weakSelf = self;
    _materialView.queryChanged = ^(NSString *query) {
        [weakSelf updateSearchQuery:query];
    };
    _materialView.actionHandler = ^(__unused NSString *action, NSString *key, __unused NSDictionary *payload) {
        [weakSelf selectUserWithId:[key longLongValue]];
    };
    [self updateMaterialRows];
}

- (void)appendMaterialRowsForUsers:(NSArray *)users rows:(NSMutableArray *)rows {
    for (TGUser *user in users) {
        NSMutableDictionary *row = [TGMaterialFormRows rowForPeer:user key:[[NSString alloc] initWithFormat:@"%lld", (int64_t)user.uid]];
        row[@"subtitle"] = user.userName.length == 0 ? @"" : [@"@" stringByAppendingString:user.userName];
        [rows addObject:row];
    }
}

- (void)updateMaterialRows {
    if (_materialView == nil)
        return;
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    if (_searchString.length == 0) {
        [self appendMaterialRowsForUsers:_roster rows:rows];
    } else {
        NSArray *titles = @[TGLocalized(@"Contacts.MemberSearchSectionTitleGroup"), TGLocalized(@"Contacts.Title"), TGLocalized(@"Contacts.GlobalSearch")];
        for (NSUInteger index = 0; index < _foundUserSections.count && index < titles.count; index++) {
            NSArray *users = _foundUserSections[index];
            if (users.count == 0)
                continue;
            [rows addObject:@{
                TGMaterialFormRowKey: [[NSString alloc] initWithFormat:@"section%d", (int)index],
                TGMaterialFormRowKind: TGMaterialFormKindHeader,
                TGMaterialFormRowCard: @false,
                TGMaterialFormRowGap: rows.count == 0 ? @0 : @16,
                @"title": titles[index]
            }];
            [self appendMaterialRowsForUsers:users rows:rows];
        }
    }
    _materialView.rows = rows;
}

- (void)selectUserWithId:(int64_t)uid {
    NSArray *sections = _searchString.length == 0 ? (_roster == nil ? @[] : @[_roster]) : _foundUserSections;
    for (NSArray *users in sections) {
        for (TGUser *user in users) {
            if (user.uid == uid) {
                [self selectUser:user];
                return;
            }
        }
    }
}
#endif

- (void)selectUser:(TGUser *)user {
    if (_completion) {
        _completion(user, _rosterDatas[@(user.uid)] ?: _foundMemberDatas[@(user.uid)]);
    }
}

- (void)dealloc {
    [_searchDisposable dispose];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)__unused previousInset controllerInset:(UIEdgeInsets)controllerInset navigationBarShouldBeHidden:(bool)navigationBarShouldBeHidden {
    if (navigationBarShouldBeHidden) {
        [_tableView setContentOffset:CGPointMake(0, -_tableView.contentInset.top) animated:false];
    }
    
    if (_searchMixin != nil)
        [_searchMixin controllerInsetUpdated:controllerInset];
#if ONEGRAM_MATERIAL
    _materialView.contentInset = controllerInset;
#endif
}

- (void)layoutSubviews {
    [super layoutSubviews];
    
    _tableView.frame = self.bounds;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    TGUser *user = nil;
    if (tableView == _tableView) {
        user = _roster[indexPath.row];
    } else {
        user = _foundUserSections[indexPath.section][indexPath.row];
    }
    
    static NSString *contactCellIdentifier = @"ContactCell";
    TGContactCell *contactCell = [tableView dequeueReusableCellWithIdentifier:contactCellIdentifier];
    if (contactCell == nil)
    {
        contactCell = [[TGContactCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:contactCellIdentifier selectionControls:false editingControls:false];
        
    }
    contactCell.presentation = _presentation;
    contactCell.contactSelected = false;
    
    adjustCellForSelectionEnabled(contactCell, false, false);
    
    adjustCellForUser(contactCell, user, false, tableView != _tableView, indexPath.section == 2, _searchString);
    
    return contactCell;
}

-(NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (_tableView == tableView) {
        return 1;
    } else {
        return _foundUserSections.count;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (_tableView == tableView) {
        return _roster.count;
    } else {
        return [(NSArray *)_foundUserSections[section] count];
    }
}

- (UITableView *)createTableViewForSearchMixin:(TGSearchDisplayMixin *)__unused searchMixin {
    UITableView *tableView = [[UITableView alloc] init];
    
    tableView.backgroundColor = _tableView.backgroundColor;
    tableView.dataSource = self;
    tableView.delegate = self;
    
    tableView.tableFooterView = [[UIView alloc] init];
    tableView.separatorColor = _tableView.separatorColor;
    tableView.rowHeight = OGInterfaceMetric(51.0f);
    tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    
    return tableView;
}

- (UIView *)referenceViewForSearchResults {
    return _tableView;
}

- (void)searchMixinWillActivate:(bool)animated {
    _tableView.scrollEnabled = false;
    if (_updateNavigationBarHidden) {
        _updateNavigationBarHidden(true, animated);
    }
}

- (void)searchMixinWillDeactivate:(bool)animated
{
    _tableView.scrollEnabled = true;
    if (_updateNavigationBarHidden) {
        _updateNavigationBarHidden(false, animated);
    }
}

- (void)searchMixin:(TGSearchDisplayMixin *)__unused searchMixin hasChangedSearchQuery:(NSString *)searchQuery withScope:(int)__unused scope {
    [self updateSearchQuery:searchQuery];
}

- (void)reloadSearchResults {
#if ONEGRAM_MATERIAL
    if (_materialView != nil) {
        [self updateMaterialRows];
        return;
    }
#endif
    [_searchMixin reloadSearchResults];
    [_searchMixin setSearchResultsTableViewHidden:_searchString.length == 0];
}

- (void)updateSearchQuery:(NSString *)searchQuery {
    _searchString = searchQuery;
    if (_searchString.length == 0) {
        [_searchBar setShowActivity:false];
        _foundUserSections = @[];
        _foundMemberDatas = @{};
        [_searchDisposable setDisposable:nil];
        [self reloadSearchResults];
    } else {
        [_searchBar setShowActivity:true];
        __weak TGSearchChatMembersControllerView *weakSelf = self;
        [_searchDisposable setDisposable:[[[SSignal combineSignals:@[[TGGlobalMessageSearchSignals searchChannelMembers:searchQuery peerId:_peerId accessHash:_accessHash section:TGGlobalMessageSearchMembersSectionMembers], _includeContacts ? [TGGlobalMessageSearchSignals searchContacts:searchQuery] : [SSignal single:@[]], [TGGlobalMessageSearchSignals searchUsersAndChannels:searchQuery]]] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *values) {
            __strong TGSearchChatMembersControllerView *strongSelf = weakSelf;
            if (strongSelf != nil) {
                NSDictionary *memberData = values[0];
                NSArray *contactData = values[1];
                NSArray *myData = values[2][@"myPeers"];
                NSArray *globalData = values[2][@"peers"];
                
                NSMutableSet *processedUserIds = [[NSMutableSet alloc] init];
                
                NSMutableArray *members = [[NSMutableArray alloc] init];
                NSMutableArray *contacts = [[NSMutableArray alloc] init];
                NSMutableArray *global = [[NSMutableArray alloc] init];
                
                for (TGUser *user in memberData[@"users"]) {
                    if (![processedUserIds containsObject:@(user.uid)] && user.uid != TGTelegraphInstance.clientUserId) {
                        [processedUserIds addObject:@(user.uid)];
                        [members addObject:user];
                    }
                }
                
                for (TGUser *user in contactData) {
                    if ([user isKindOfClass:[TGUser class]] && ![processedUserIds containsObject:@(user.uid)] && user.uid != TGTelegraphInstance.clientUserId) {
                        [processedUserIds addObject:@(user.uid)];
                        [contacts addObject:user];
                    }
                }
                
                for (TGUser *user in myData) {
                    if ([user isKindOfClass:[TGUser class]] && ![processedUserIds containsObject:@(user.uid)] && user.uid != TGTelegraphInstance.clientUserId) {
                        [processedUserIds addObject:@(user.uid)];
                        [contacts addObject:user];
                    }
                }
                
                for (TGUser *user in globalData) {
                    if ([user isKindOfClass:[TGUser class]] && ![processedUserIds containsObject:@(user.uid)] && user.uid != TGTelegraphInstance.clientUserId) {
                        [processedUserIds addObject:@(user.uid)];
                        [global addObject:user];
                    }
                }
                
                strongSelf->_foundUserSections = @[members, contacts, global];
                strongSelf->_foundMemberDatas = memberData[@"memberDatas"];
                [strongSelf reloadSearchResults];
                [strongSelf->_searchBar setShowActivity:false];
            }
        }]];
    }
}

- (void)setUsers:(NSArray *)users memberDatas:(NSDictionary *)memberDatas {
    NSMutableArray *filteredUsers = [[NSMutableArray alloc] init];
    for (TGUser *user in users) {
        if (user.uid != TGTelegraphInstance.clientUserId) {
            [filteredUsers addObject:user];
        }
    }
    TGDispatchOnMainThread(^{
        if (!TGObjectCompare(_roster, filteredUsers)) {
            _roster = filteredUsers;
            _rosterDatas = memberDatas;
            [_tableView reloadData];
#if ONEGRAM_MATERIAL
            [self updateMaterialRows];
#endif
        }
    });
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:true];
    
    TGUser *user = nil;
    if (tableView == _tableView) {
        user = _roster[indexPath.row];
    } else {
        user = _foundUserSections[indexPath.section][indexPath.row];
    }
    
    [self selectUser:user];
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    NSArray *titleKeys = @[@"Contacts.MemberSearchSectionTitleGroup", @"Contacts.Title", @"Contacts.GlobalSearch"];
    if (tableView == _tableView || section < 0 || section >= (NSInteger)titleKeys.count)
        return nil;
    
    NSArray *sectionUsers = _foundUserSections[section];
    if (sectionUsers.count == 0)
        return nil;
    return [self generateSectionHeader:TGLocalized(titleKeys[section]) first:false wide:true];
}

- (UIView *)generateSectionHeader:(NSString *)title first:(bool)first wide:(bool)wide
{
    UIView *sectionContainer = nil;
    
    NSMutableArray *reusableList = [_reusableSectionHeaders objectAtIndex:first ? 0 : 1];
    
    for (UIView *view in reusableList)
    {
        if (view.superview == nil)
        {
            sectionContainer = view;
            break;
        }
    }
    
    if (sectionContainer == nil)
    {
        sectionContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
        
        sectionContainer.clipsToBounds = false;
        sectionContainer.opaque = false;
        
        UIView *sectionView = [[UIView alloc] initWithFrame:CGRectMake(0, first ? 0 : -1, 10, first ? 10 : 11)];
        sectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        sectionView.backgroundColor = _presentation.pallete.sectionHeaderBackgroundColor;
        [sectionContainer addSubview:sectionView];
        
        UILabel *sectionLabel = [[UILabel alloc] init];
        sectionLabel.tag = 100;
        sectionLabel.backgroundColor = sectionView.backgroundColor;
        sectionLabel.textColor = [UIColor blackColor];
        sectionLabel.numberOfLines = 1;
        
        [sectionContainer addSubview:sectionLabel];
        
        [reusableList addObject:sectionContainer];
    }
    
    UILabel *sectionLabel = (UILabel *)[sectionContainer viewWithTag:100];
    sectionLabel.font = TGBoldSystemFontOfSize(12.0f);
    sectionLabel.text = [title uppercaseString];
    sectionLabel.textColor = _presentation.pallete.sectionHeaderTextColor;
    [sectionLabel sizeToFit];
    if (wide)
    {
        sectionLabel.frame = CGRectMake(14.0f, 6.0f + TGScreenPixel, sectionLabel.frame.size.width, sectionLabel.frame.size.height);
    }
    else
    {
        sectionLabel.frame = CGRectMake(14.0f, 5.0 + TGScreenPixel, sectionLabel.frame.size.width, sectionLabel.frame.size.height);
    }
    
    return sectionContainer;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section
{
    if (tableView == _tableView) {
            return 0.0f;
    } else if (section < (NSInteger)_foundUserSections.count) {
        return [(NSArray *)_foundUserSections[section] count] == 0 ? 0.0f : 28.0f;
    }
    
    return 0.0f;
}

@end
