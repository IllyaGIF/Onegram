#import "TGPrivacyPeersPickerController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "TGAppDelegate.h"
#import "TGRootController.h"
#import "TGDialogListController.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGDialogFilter.h"
#import "TGDialogFilterIcons.h"
#import "TGDialogFilterPeersController.h"
#import "TGDialogFilterCategoryCollectionItem.h"
#import "TGGroupInfoUserCollectionItem.h"
#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCollectionMultilineInputItem.h"

static const CGFloat TGPrivacyCategoryIconSide = 30.0f;
static const NSUInteger TGPrivacyPeersSearchLengthLimit = 64;

@interface TGPrivacyPeersPickerController ()
{
    int32_t _selectedCategories;
    NSMutableArray *_selectedPeerIds;
    NSString *_query;

    NSDictionary *_conversations;
    NSArray *_allPeerIds;
    bool _peersLoaded;

    TGCollectionMenuSection *_searchSection;
    TGCollectionMenuSection *_categorySection;
    TGCollectionMenuSection *_peersSection;
    NSMutableDictionary *_categoryItems;
    NSMutableDictionary *_peerItems;
}

@end

@implementation TGPrivacyPeersPickerController

+ (NSArray *)categoryListFromMask:(int32_t)categories
{
    NSMutableArray *list = [[NSMutableArray alloc] init];
    for (NSNumber *category in @[@(TGPrivacyPeersCategoryPremium), @(TGPrivacyPeersCategoryBots), @(TGPrivacyPeersCategoryExistingChats), @(TGPrivacyPeersCategoryNewChats), @(TGPrivacyPeersCategoryContacts), @(TGPrivacyPeersCategoryNonContacts)])
    {
        if ((categories & category.intValue) != 0)
            [list addObject:category];
    }
    return list;
}

+ (TGDialogFilterCategoryCollectionItem *)itemForCategory:(TGPrivacyPeersCategory)category
{
    switch (category)
    {
        case TGPrivacyPeersCategoryPremium:
            return [[TGDialogFilterCategoryCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacySettings.CategoryPremiumUsers") icon:[TGPresentationAssets premiumBadgeIcon:TGPrivacyCategoryIconSide] iconName:@"star"];
        case TGPrivacyPeersCategoryExistingChats:
            return [[TGDialogFilterCategoryCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessMessageSetup.Recipients.CategoryExistingChats") icon:TGDialogFilterCategoryIcon(TGDialogFilterIncludeGroups) iconName:@"chat"];
        case TGPrivacyPeersCategoryNewChats:
            return [[TGDialogFilterCategoryCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessMessageSetup.Recipients.CategoryNewChats") icon:TGDialogFilterCategoryIcon(TGDialogFilterIncludeGroups) iconName:@"chat"];
        case TGPrivacyPeersCategoryContacts:
            return [[TGDialogFilterCategoryCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessMessageSetup.Recipients.CategoryContacts") icon:TGDialogFilterCategoryIcon(TGDialogFilterIncludeContacts) iconName:@"person"];
        case TGPrivacyPeersCategoryNonContacts:
            return [[TGDialogFilterCategoryCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessMessageSetup.Recipients.CategoryNonContacts") icon:TGDialogFilterCategoryIcon(TGDialogFilterIncludeNonContacts) iconName:@"person"];
        default:
            return [[TGDialogFilterCategoryCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacySettings.CategoryBots") icon:TGDialogFilterCategoryIcon(TGDialogFilterIncludeBots) iconName:@"smart_toy"];
    }
}

- (instancetype)initWithTitle:(NSString *)title placeholder:(NSString *)placeholder peerIds:(NSArray *)peerIds categories:(int32_t)categories selectedCategories:(int32_t)selectedCategories
{
    self = [super init];
    if (self != nil)
    {
        _selectedCategories = selectedCategories & categories;
        _categoryItems = [[NSMutableDictionary alloc] init];
        _selectedPeerIds = [[NSMutableArray alloc] initWithArray:peerIds ?: @[]];
        _peerItems = [[NSMutableDictionary alloc] init];

        self.title = title;
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)] animated:false];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)] animated:false];

        __weak TGPrivacyPeersPickerController *weakSelf = self;
        TGCollectionMultilineInputItem *searchItem = [[TGCollectionMultilineInputItem alloc] init];
        searchItem.placeholder = placeholder;
        searchItem.disallowNewLines = true;
        searchItem.maxLength = TGPrivacyPeersSearchLengthLimit;
        searchItem.returnKeyType = UIReturnKeySearch;
        searchItem.textChanged = ^(NSString *text)
        {
            __strong TGPrivacyPeersPickerController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setQuery:text];
        };
        _searchSection = [[TGCollectionMenuSection alloc] initWithItems:@[searchItem]];
        _searchSection.insets = UIEdgeInsetsMake(16.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:_searchSection];

        if (categories != TGPrivacyPeersCategoryNone)
        {
            NSMutableArray *categoryItems = [[NSMutableArray alloc] init];
            [categoryItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacySettings.SearchUserTypesHeader")]];
            for (NSNumber *category in [TGPrivacyPeersPickerController categoryListFromMask:categories])
            {
                TGDialogFilterCategoryCollectionItem *categoryItem = [TGPrivacyPeersPickerController itemForCategory:(TGPrivacyPeersCategory)category.intValue];
                categoryItem.displayCheck = true;
                categoryItem.checkIsOn = (_selectedCategories & category.intValue) != 0;
                categoryItem.pressed = ^
                {
                    __strong TGPrivacyPeersPickerController *strongSelf = weakSelf;
                    if (strongSelf != nil)
                        [strongSelf toggleCategory:category];
                };
                _categoryItems[category] = categoryItem;
                [categoryItems addObject:categoryItem];
            }
            _categorySection = [[TGCollectionMenuSection alloc] initWithItems:categoryItems];
            [self.menuSections addSection:_categorySection];
        }

        _peersSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_peersSection];
    }
    return self;
}

- (void)viewWillAppear:(BOOL)animated
{
    if (!_peersLoaded)
    {
        _peersLoaded = true;
        [self loadPeers];
        [self updateDoneButton];
    }
    [super viewWillAppear:animated];
}

- (bool)acceptsConversation:(TGConversation *)conversation
{
    if (![conversation isKindOfClass:[TGConversation class]] || conversation.isEncrypted || conversation.isBroadcast || conversation.conversationId == 0 || TGPeerIdIsAd(conversation.conversationId))
        return false;
    if (_peerFilter != nil)
        return _peerFilter(conversation.conversationId);
    if (conversation.conversationId == TGTelegraphInstance.clientUserId)
        return false;
    if (_showsOnlyPeople)
        return TGPeerIdIsUser(conversation.conversationId) && ![TGDatabaseInstance() loadUser:conversation.conversationId].isBot;
    return !conversation.isChannel || conversation.isChannelGroup;
}

- (void)loadPeers
{
    _conversations = [TGDialogFilterPeersController conversationsById];
    NSMutableArray *peerIds = [[NSMutableArray alloc] initWithArray:_selectedPeerIds];
    NSMutableSet *seenPeerIds = [[NSMutableSet alloc] initWithArray:_selectedPeerIds];
    void (^addPeerId)(int64_t) = ^(int64_t peerId)
    {
        if ([seenPeerIds containsObject:@(peerId)])
            return;
        [seenPeerIds addObject:@(peerId)];
        [peerIds addObject:@(peerId)];
    };
    for (TGConversation *conversation in [TGAppDelegateInstance.rootController.dialogListController dialogFilterConversations])
    {
        if ([self acceptsConversation:conversation])
            addPeerId(conversation.conversationId);
    }
    if (_peerFilter == nil)
    {
        NSArray *contacts = [[TGDatabaseInstance() loadContactUsers] sortedArrayUsingComparator:^NSComparisonResult(TGUser *first, TGUser *second)
        {
            return [first.displayName ?: @"" localizedCaseInsensitiveCompare:second.displayName ?: @""];
        }];
        for (TGUser *user in contacts)
        {
            if (user.uid > 0 && user.uid != TGTelegraphInstance.clientUserId && !(_showsOnlyPeople && user.isBot))
                addPeerId(user.uid);
        }
    }
    _allPeerIds = peerIds;
    [self rebuildPeers];
}

- (void)setQuery:(NSString *)query
{
    NSString *trimmed = [[query ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([trimmed isEqualToString:_query ?: @""])
        return;
    _query = trimmed;
    [self rebuildPeers];
}

- (TGGroupInfoUserCollectionItem *)itemForPeerId:(NSNumber *)peerId
{
    TGGroupInfoUserCollectionItem *item = _peerItems[peerId];
    if (item != nil)
        return item;
    item = [TGDialogFilterPeersController itemForPeerId:peerId.longLongValue conversations:_conversations];
    if (item == nil)
        return nil;
    item.displayCheck = true;
    __weak TGPrivacyPeersPickerController *weakSelf = self;
    item.pressed = ^
    {
        __strong TGPrivacyPeersPickerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf togglePeerId:peerId];
    };
    _peerItems[peerId] = item;
    return item;
}

- (bool)peerIdMatchesQuery:(NSNumber *)peerId
{
    if (_query.length == 0)
        return true;
    NSString *title = [[TGDialogFilterPeersController titleForPeerId:peerId.longLongValue conversations:_conversations] lowercaseString];
    if ([title rangeOfString:_query].location != NSNotFound)
        return true;
    if (!TGPeerIdIsUser(peerId.longLongValue))
        return false;
    NSString *username = [[TGDatabaseInstance() loadUser:peerId.longLongValue].userName lowercaseString];
    return username.length != 0 && [username rangeOfString:_query].location != NSNotFound;
}

- (void)rebuildPeers
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"DialogFilters.Chats")]];
    for (NSNumber *peerId in _allPeerIds)
    {
        if (![self peerIdMatchesQuery:peerId])
            continue;
        TGGroupInfoUserCollectionItem *item = [self itemForPeerId:peerId];
        if (item == nil)
            continue;
        item.checkIsOn = [_selectedPeerIds containsObject:peerId];
        [items addObject:item];
    }
    if (items.count == 1)
        [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"DialogFilters.NoChatsFound")]];
    [_peersSection replaceItems:items];

    if (_categorySection != nil)
    {
        bool visible = [self indexForSection:_categorySection] != NSNotFound;
        if (_query.length != 0 && visible)
            [self.menuSections deleteSectionByReference:_categorySection];
        else if (_query.length == 0 && !visible)
            [self.menuSections insertSection:_categorySection atIndex:[self indexForSection:_searchSection] + 1];
    }
    [self.collectionView reloadData];
}

- (void)toggleCategory:(NSNumber *)category
{
    _selectedCategories ^= category.intValue;
    ((TGDialogFilterCategoryCollectionItem *)_categoryItems[category]).checkIsOn = (_selectedCategories & category.intValue) != 0;
    [self updateDoneButton];
}

- (void)togglePeerId:(NSNumber *)peerId
{
    if ([_selectedPeerIds containsObject:peerId])
        [_selectedPeerIds removeObject:peerId];
    else if (_maximumPeerCount == 0 || _selectedPeerIds.count < _maximumPeerCount)
        [_selectedPeerIds addObject:peerId];
    ((TGGroupInfoUserCollectionItem *)_peerItems[peerId]).checkIsOn = [_selectedPeerIds containsObject:peerId];
    [self updateDoneButton];
}

- (void)updateDoneButton
{
    self.navigationItem.rightBarButtonItem.enabled = !_requiresSelection || _selectedPeerIds.count != 0;
}

- (void)cancelPressed
{
    [self.view endEditing:true];
    [self.navigationController popViewControllerAnimated:true];
}

- (void)donePressed
{
    [self.view endEditing:true];
    if (_completion != nil)
        _completion([_selectedPeerIds copy], _selectedCategories);
    [self.navigationController popViewControllerAnimated:true];
}

@end
