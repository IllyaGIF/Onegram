#import "TGMessageReactionListController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGPresentation.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGInterfaceManager.h"
#import "TGCachedConversationData.h"
#import "TGCommentCollectionItem.h"
#import "TGMessageReactionsLayout.h"
#import "TGMessageReactionListSignals.h"
#import "TGMessageReactionAvatarsView.h"
#import "TGMessageReactionPeerCollectionItem.h"
#import "TGMessageReactionTabsCollectionItem.h"

static const int32_t TGMessageReactionListAllPageLimit = 100;
static const int32_t TGMessageReactionListFilteredPageLimit = 50;

@interface TGMessageReactionListState : NSObject
{
@public
    NSMutableArray *_entries;
    NSMutableSet *_entryKeys;
    NSString *_nextOffset;
    bool _loading;
    bool _loadedOnce;
    bool _failed;
    bool _seeded;
}

@end

@implementation TGMessageReactionListState

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _entries = [[NSMutableArray alloc] init];
        _entryKeys = [[NSMutableSet alloc] init];
    }
    return self;
}

- (void)removeAllEntries
{
    [_entries removeAllObjects];
    [_entryKeys removeAllObjects];
}

- (void)addEntries:(NSArray *)entries
{
    for (TGMessageReactionEntry *entry in entries)
    {
        NSString *entryKey = [[NSString alloc] initWithFormat:@"%lld|%@", (long long)entry.peerId, [TGMessageReactionItem keyForReaction:entry.reaction] ?: @""];
        if ([_entryKeys containsObject:entryKey])
            continue;
        [_entryKeys addObject:entryKey];
        [_entries addObject:entry];
    }
}

- (bool)isComplete
{
    return _loadedOnce && !_seeded && _nextOffset == nil;
}

@end

@interface TGMessageReactionListController ()
{
    int64_t _peerId;
    int32_t _messageId;
    NSString *_fixedReaction;
    bool _includesReactions;
    bool _includesReadParticipants;

    NSString *_summary;
    NSArray *_reactionItems;
    NSArray *_tabs;
    NSUInteger _selectedTabIndex;
    NSMutableDictionary *_states;
    NSUInteger _generation;
    bool _listRestricted;

    NSArray *_readEntries;
    bool _readLoading;
    bool _readFailed;

    TGCommentCollectionItem *_statusItem;
    TGMessageReactionTabsCollectionItem *_tabsItem;
    TGCommentCollectionItem *_footerItem;
    TGCollectionMenuSection *_tabsSection;
    TGCollectionMenuSection *_peersSection;
    TGCollectionMenuSection *_footerSection;

    SMetaDisposable *_listDisposable;
    SMetaDisposable *_readDisposable;
    SMetaDisposable *_detailsDisposable;
}

@end

@implementation TGMessageReactionListController

+ (bool)isRemoteMessage:(TGMessage *)message peerId:(int64_t)peerId
{
    return message != nil && message.mid > 0 && message.mid < TGMessageLocalMidBaseline && peerId != 0 && !TGPeerIdIsSecretChat(peerId);
}

+ (bool)canViewReactionListForMessage:(TGMessage *)message peerId:(int64_t)peerId
{
    if (![self isRemoteMessage:message peerId:peerId] || peerId == TGTelegraphInstance.clientUserId)
        return false;
    if ([TGMessageReactionListSignals itemsForMessage:message].count == 0)
        return false;
    if (TGPeerIdIsUser(peerId))
        return true;

    TGMessageReactionDetails *details = [TGMessageReactionListSignals cachedDetailsForPeerId:peerId messageId:message.mid];
    if (details != nil && [details matchesSummary:[TGMessageReactionsModel summaryForMessage:message]])
        return details.canSeeList;
    if (TGPeerIdIsGroup(peerId))
        return true;
    if (TGPeerIdIsChannel(peerId))
        return [TGDatabaseInstance() loadConversationWithId:peerId].isChannelGroup;
    return false;
}

+ (bool)canViewReadParticipantsForMessage:(TGMessage *)message peerId:(int64_t)peerId messageRead:(bool)messageRead
{
    if (![self isRemoteMessage:message peerId:peerId] || !message.outgoing || !messageRead || message.actionInfo != nil || message.deliveryState != TGMessageDeliveryStateDelivered)
        return false;
    if (!TGPeerIdIsGroup(peerId) && !TGPeerIdIsChannel(peerId))
        return false;
    if ([message hasUnreadContent])
        return false;

    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
    if (conversation == nil)
        return false;
    int32_t participantCount = (int32_t)conversation.chatParticipantCount;
    if (TGPeerIdIsChannel(peerId))
    {
        if (!conversation.isChannelGroup)
            return false;
        participantCount = MAX(participantCount, [TGDatabaseInstance() _channelCachedDataSync:peerId].memberCount);
    }
    if (participantCount <= 0 || participantCount > [TGMessageReactionListSignals readMarkSizeThreshold])
        return false;

    int32_t currentTime = (int32_t)[[TGTelegramNetworking instance] approximateRemoteTime];
    return currentTime - (int32_t)message.date < [TGMessageReactionListSignals readMarkExpirePeriod];
}

+ (void)presentForMessage:(TGMessage *)message peerId:(int64_t)peerId reaction:(NSString *)reaction messageRead:(bool)messageRead parentController:(UIViewController *)parentController
{
    if (parentController == nil)
        return;
    bool includesReactions = [self canViewReactionListForMessage:message peerId:peerId];
    bool includesReadParticipants = reaction.length == 0 && [self canViewReadParticipantsForMessage:message peerId:peerId messageRead:messageRead];
    if (!includesReactions && !includesReadParticipants)
        return;

    TGMessageReactionListController *controller = [[TGMessageReactionListController alloc] initWithPeerId:peerId message:message reaction:includesReactions ? reaction : nil includesReactions:includesReactions includesReadParticipants:includesReadParticipants];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [parentController presentViewController:navigationController animated:true completion:nil];
}

- (instancetype)initWithPeerId:(int64_t)peerId message:(TGMessage *)message reaction:(NSString *)reaction includesReactions:(bool)includesReactions includesReadParticipants:(bool)includesReadParticipants
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];

        _peerId = peerId;
        _messageId = message.mid;
        _fixedReaction = reaction.length != 0 ? [reaction copy] : nil;
        _includesReactions = includesReactions;
        _includesReadParticipants = includesReadParticipants;
        _summary = [[TGMessageReactionsModel summaryForMessage:message] copy];
        _reactionItems = [TGMessageReactionListSignals itemsForMessage:message];
        _tabs = @[];
        _states = [[NSMutableDictionary alloc] init];
        _listDisposable = [[SMetaDisposable alloc] init];
        _readDisposable = [[SMetaDisposable alloc] init];
        _detailsDisposable = [[SMetaDisposable alloc] init];

        self.title = TGLocalized(includesReactions ? @"MessageReactions.Title" : @"MessageReactions.SeenTitle");
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)] animated:false];

        __weak TGMessageReactionListController *weakSelf = self;

        _statusItem = [[TGCommentCollectionItem alloc] initWithText:@""];
        _statusItem.action = ^
        {
            __strong TGMessageReactionListController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf retryPressed];
        };
        TGCollectionMenuSection *statusSection = [[TGCollectionMenuSection alloc] initWithItems:@[_statusItem]];
        statusSection.insets = UIEdgeInsetsMake(16.0f, 0.0f, 8.0f, 0.0f);
        [self.menuSections addSection:statusSection];

        _tabsItem = [[TGMessageReactionTabsCollectionItem alloc] init];
        _tabsItem.selectionChanged = ^(NSUInteger index)
        {
            __strong TGMessageReactionListController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf selectTabAtIndex:index];
        };
        _tabsSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_tabsSection];

        _peersSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_peersSection];

        _footerItem = [[TGCommentCollectionItem alloc] initWithText:@""];
        _footerItem.action = ^
        {
            __strong TGMessageReactionListController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf retryPressed];
        };
        _footerSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_footerSection];

        TGMessageReactionDetails *details = [TGMessageReactionListSignals cachedDetailsForPeerId:_peerId messageId:_messageId];
        bool detailsAreCurrent = details != nil && [details matchesSummary:_summary];
        [self rebuildTabsSelectingReaction:nil];
        if (detailsAreCurrent)
            [self seedCurrentStateWithDetails:details];
        [self rebuildRows];

        [ActionStageInstance() watchForPath:[[NSString alloc] initWithFormat:@"/messagesEditedInConversation/(%lld)", (long long)_peerId] watcher:self];
        [ActionStageInstance() watchForPath:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messagesDeleted", (long long)_peerId] watcher:self];

        [self loadNextPage];
        if (_includesReadParticipants)
            [self loadReadParticipants];
        if (_includesReactions && !detailsAreCurrent)
            [self loadDetails];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
    [_listDisposable dispose];
    [_readDisposable dispose];
    [_detailsDisposable dispose];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self loadMoreIfContentIsShort];
}

- (void)donePressed
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)openPeerWithId:(int64_t)peerId
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:^
    {
        if (TGPeerIdIsUser(peerId))
            [[TGInterfaceManager instance] navigateToProfileOfUser:peerId];
        else
            [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:nil];
    }];
}

- (NSString *)currentReaction
{
    if (_fixedReaction != nil)
        return _fixedReaction;
    if (_selectedTabIndex < _tabs.count)
        return ((TGMessageReactionTab *)_tabs[_selectedTabIndex]).reaction;
    return nil;
}

- (NSString *)stateKeyForReaction:(NSString *)reaction
{
    return [TGMessageReactionItem keyForReaction:reaction] ?: @"";
}

- (TGMessageReactionListState *)stateForReaction:(NSString *)reaction
{
    NSString *stateKey = [self stateKeyForReaction:reaction];
    TGMessageReactionListState *state = _states[stateKey];
    if (state == nil)
    {
        state = [[TGMessageReactionListState alloc] init];
        _states[stateKey] = state;
    }
    return state;
}

- (TGMessageReactionListState *)currentState
{
    return [self stateForReaction:[self currentReaction]];
}

- (bool)showsReadEntries
{
    return _includesReadParticipants && [self currentReaction].length == 0;
}

- (NSInteger)reactionCountForReaction:(NSString *)reaction
{
    if (reaction.length == 0)
        return [TGMessageReactionListSignals totalCountOfItems:_reactionItems];
    NSString *reactionKey = [TGMessageReactionItem keyForReaction:reaction];
    for (TGMessageReactionItem *item in _reactionItems)
    {
        if ([[TGMessageReactionItem keyForReaction:item.reaction] isEqualToString:reactionKey])
            return item.count;
    }
    return 0;
}

- (void)rebuildTabsSelectingReaction:(NSString *)reaction
{
    NSMutableArray *tabs = [[NSMutableArray alloc] init];
    NSUInteger selectedIndex = 0;
    if (_includesReactions && _fixedReaction == nil && _reactionItems.count > 1)
    {
        NSString *selectedKey = [TGMessageReactionItem keyForReaction:reaction];
        [tabs addObject:[[TGMessageReactionTab alloc] initWithReaction:nil count:[TGMessageReactionListSignals totalCountOfItems:_reactionItems]]];
        for (TGMessageReactionItem *item in _reactionItems)
        {
            if (selectedKey.length != 0 && [[TGMessageReactionItem keyForReaction:item.reaction] isEqualToString:selectedKey])
                selectedIndex = tabs.count;
            [tabs addObject:[[TGMessageReactionTab alloc] initWithReaction:item.reaction count:item.count]];
        }
    }
    _tabs = tabs;
    _selectedTabIndex = selectedIndex;
    [_tabsItem setTabs:_tabs selectedIndex:_selectedTabIndex];
    [_tabsSection replaceItems:_tabs.count != 0 ? @[_tabsItem] : @[]];
}

- (void)seedCurrentStateWithDetails:(TGMessageReactionDetails *)details
{
    if (!_includesReactions)
        return;
    TGMessageReactionListState *state = [self currentState];
    if (state->_loadedOnce || state->_entries.count != 0)
        return;

    NSString *reactionKey = [TGMessageReactionItem keyForReaction:[self currentReaction]];
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (TGMessageReactionEntry *entry in details.recentEntries)
    {
        if (reactionKey.length == 0 || [[TGMessageReactionItem keyForReaction:entry.reaction] isEqualToString:reactionKey])
            [entries addObject:entry];
    }
    if (entries.count == 0)
        return;
    [state addEntries:entries];
    state->_seeded = true;
}

- (void)selectTabAtIndex:(NSUInteger)index
{
    if (index >= _tabs.count || index == _selectedTabIndex)
        return;
    [_listDisposable setDisposable:nil];
    [self currentState]->_loading = false;
    _selectedTabIndex = index;
    [_tabsItem setTabs:_tabs selectedIndex:_selectedTabIndex];

    TGMessageReactionDetails *details = [TGMessageReactionListSignals cachedDetailsForPeerId:_peerId messageId:_messageId];
    if (details != nil && [details matchesSummary:_summary])
        [self seedCurrentStateWithDetails:details];
    [self rebuildRows];
    [self.collectionView setContentOffset:CGPointMake(0.0f, -self.collectionView.contentInset.top) animated:false];
    [self loadNextPage];
}

- (void)retryPressed
{
    bool retried = false;
    TGMessageReactionListState *state = [self currentState];
    if (_includesReactions && state->_failed)
    {
        state->_failed = false;
        retried = true;
        [self loadNextPage];
    }
    if (_includesReadParticipants && _readFailed)
    {
        retried = true;
        [self loadReadParticipants];
    }
    if (retried)
    {
        [self updateStatus];
        [self.collectionView reloadData];
    }
}

- (void)loadMore
{
    [self loadNextPage];
}

- (void)loadNextPage
{
    if (!_includesReactions)
        return;
    TGMessageReactionListState *state = [self currentState];
    if (state->_loading || state->_failed || (state->_loadedOnce && state->_nextOffset == nil))
        return;
    if ([self reactionCountForReaction:[self currentReaction]] == 0)
        return;
    state->_loading = true;
    [self updateStatus];
    [self.collectionView reloadData];

    NSString *reaction = [self currentReaction];
    NSString *stateKey = [self stateKeyForReaction:reaction];
    NSUInteger generation = _generation;
    int32_t limit = reaction.length == 0 ? TGMessageReactionListAllPageLimit : TGMessageReactionListFilteredPageLimit;
    __weak TGMessageReactionListController *weakSelf = self;
    [_listDisposable setDisposable:[[[TGMessageReactionListSignals listPageForPeerId:_peerId messageId:_messageId reaction:reaction offset:state->_nextOffset limit:limit] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMessageReactionListPage *page)
    {
        __strong TGMessageReactionListController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyPage:page stateKey:stateKey generation:generation];
    } error:^(__unused id error)
    {
        __strong TGMessageReactionListController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf pageFailedForStateKey:stateKey generation:generation];
    } completed:nil]];
}

- (void)applyPage:(TGMessageReactionListPage *)page stateKey:(NSString *)stateKey generation:(NSUInteger)generation
{
    TGMessageReactionListState *state = _states[stateKey];
    if (generation != _generation || state == nil)
        return;
    state->_loading = false;
    state->_failed = false;
    if (!state->_loadedOnce || state->_seeded)
        [state removeAllEntries];
    state->_loadedOnce = true;
    state->_seeded = false;
    NSUInteger previousCount = state->_entries.count;
    [state addEntries:page.entries];
    state->_nextOffset = state->_entries.count != previousCount ? page.nextOffset : nil;

    if (![stateKey isEqualToString:[self stateKeyForReaction:[self currentReaction]]])
        return;
    [self rebuildRows];
    [self loadMoreIfContentIsShort];
}

- (void)pageFailedForStateKey:(NSString *)stateKey generation:(NSUInteger)generation
{
    TGMessageReactionListState *state = _states[stateKey];
    if (generation != _generation || state == nil)
        return;
    state->_loading = false;
    state->_failed = true;
    if (![stateKey isEqualToString:[self stateKeyForReaction:[self currentReaction]]])
        return;
    [self rebuildRows];
}

- (void)loadMoreIfContentIsShort
{
    if (![self isViewLoaded] || self.collectionView == nil)
        return;
    [self.collectionView layoutIfNeeded];
    if (self.collectionView.contentHost == nil && self.collectionView.contentSize.height <= self.collectionView.bounds.size.height * 2.0f)
        [self loadNextPage];
}

- (void)loadReadParticipants
{
    if (_readLoading)
        return;
    _readLoading = true;
    _readFailed = false;
    __weak TGMessageReactionListController *weakSelf = self;
    [_readDisposable setDisposable:[[[TGMessageReactionListSignals readParticipantsForPeerId:_peerId messageId:_messageId] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *entries)
    {
        __strong TGMessageReactionListController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_readLoading = false;
        strongSelf->_readEntries = entries;
        [strongSelf rebuildRows];
    } error:^(__unused id error)
    {
        __strong TGMessageReactionListController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_readLoading = false;
        strongSelf->_readFailed = true;
        [strongSelf rebuildRows];
    } completed:nil]];
}

- (void)loadDetails
{
    __weak TGMessageReactionListController *weakSelf = self;
    [_detailsDisposable setDisposable:[[[TGMessageReactionListSignals detailsForPeerId:_peerId messageId:_messageId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMessageReactionDetails *details)
    {
        __strong TGMessageReactionListController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyDetails:details];
    } error:^(__unused id error)
    {
    } completed:nil]];
}

- (void)applyDetails:(TGMessageReactionDetails *)details
{
    if (!_includesReactions)
        return;
    NSArray *detailItems = [details items];
    if (detailItems.count == 0)
        return;
    NSString *selectedReaction = [self currentReaction];
    _reactionItems = detailItems;
    _summary = [details.summary copy];
    _listRestricted = !details.canSeeList && !TGPeerIdIsUser(_peerId);

    [self rebuildTabsSelectingReaction:_fixedReaction == nil ? selectedReaction : nil];
    if (![[self stateKeyForReaction:selectedReaction] isEqualToString:[self stateKeyForReaction:[self currentReaction]]])
    {
        [_listDisposable setDisposable:nil];
        [self stateForReaction:selectedReaction]->_loading = false;
    }
    [self seedCurrentStateWithDetails:details];
    [self rebuildRows];
    [self loadNextPage];
}

- (void)messageUpdated:(TGMessage *)message
{
    NSString *summary = [TGMessageReactionsModel summaryForMessage:message];
    if (!_includesReactions || [TGMessageReactionListSignals summary:summary matchesSummary:_summary])
        return;

    NSString *selectedReaction = [self currentReaction];
    TGMessageReactionListState *displayedState = [self currentState];
    _summary = [summary copy];
    _reactionItems = [TGMessageReactionListSignals itemsForMessage:message];
    _generation++;
    [_listDisposable setDisposable:nil];

    [_states removeAllObjects];
    [self rebuildTabsSelectingReaction:_fixedReaction == nil ? selectedReaction : nil];
    if ([[self stateKeyForReaction:selectedReaction] isEqualToString:[self stateKeyForReaction:[self currentReaction]]] && displayedState->_entries.count != 0 && [self reactionCountForReaction:selectedReaction] != 0)
    {
        TGMessageReactionListState *state = [self currentState];
        [state addEntries:displayedState->_entries];
        state->_seeded = true;
    }
    [self rebuildRows];
    if (_reactionItems.count == 0)
        return;
    [self loadNextPage];
    [self loadDetails];
}

- (void)rebuildRows
{
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    NSMutableSet *listedPeerIds = [[NSMutableSet alloc] init];
    __weak TGMessageReactionListController *weakSelf = self;

    bool showsReactions = _includesReactions && [self reactionCountForReaction:[self currentReaction]] != 0;
    TGMessageReactionListState *state = [self currentState];
    if (showsReactions)
    {
        for (TGMessageReactionEntry *entry in state->_entries)
        {
            id peer = [TGMessageReactionAvatarsView peerWithId:entry.peerId];
            if (peer == nil)
                continue;
            int64_t entryPeerId = entry.peerId;
            [listedPeerIds addObject:@(entryPeerId)];
            TGMessageReactionPeerCollectionItem *item = [[TGMessageReactionPeerCollectionItem alloc] init];
            item.peer = peer;
            item.reaction = entry.reaction;
            item.date = entry.date;
            item.dateIsReaction = true;
            item.activated = ^
            {
                __strong TGMessageReactionListController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf openPeerWithId:entryPeerId];
            };
            [rows addObject:item];
        }
    }

    if ([self showsReadEntries] && (!showsReactions || [state isComplete] || state->_failed))
    {
        for (TGMessageReactionEntry *entry in _readEntries)
        {
            if ([listedPeerIds containsObject:@(entry.peerId)])
                continue;
            id peer = [TGMessageReactionAvatarsView peerWithId:entry.peerId];
            if (peer == nil)
                continue;
            int64_t entryPeerId = entry.peerId;
            [listedPeerIds addObject:@(entryPeerId)];
            TGMessageReactionPeerCollectionItem *item = [[TGMessageReactionPeerCollectionItem alloc] init];
            item.peer = peer;
            item.date = entry.date;
            item.dateIsReaction = false;
            item.activated = ^
            {
                __strong TGMessageReactionListController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf openPeerWithId:entryPeerId];
            };
            [rows addObject:item];
        }
    }

    [_peersSection replaceItems:rows];
    [self updateStatus];
    [self.collectionView reloadData];
}

- (void)updateStatus
{
    NSString *reaction = [self currentReaction];
    NSInteger reactionCount = _includesReactions ? [self reactionCountForReaction:reaction] : 0;
    bool showsReactions = reactionCount != 0;
    bool showsRead = [self showsReadEntries];
    TGMessageReactionListState *state = [self currentState];
    bool hasRows = _peersSection.items.count != 0;
    bool listLoading = showsReactions && state->_loading;
    bool listFailed = showsReactions && state->_failed;
    bool readLoading = showsRead && _readLoading;
    bool readFailed = showsRead && _readFailed;

    NSString *statusText = @"";
    bool statusProgress = false;
    if (!hasRows)
    {
        if (listLoading || readLoading)
            statusProgress = true;
        else if (_listRestricted && showsReactions && !showsRead)
            statusText = TGLocalized(@"MessageReactions.Unavailable");
        else if (listFailed || (readFailed && !showsReactions))
            statusText = TGLocalized(@"MessageReactions.LoadFailed");
        else if (showsRead && !showsReactions)
            statusText = TGLocalized(@"MessageReactions.NobodyViewed");
        else
            statusText = TGLocalized(@"MessageReactions.Empty");
    }
    else
    {
        NSMutableArray *parts = [[NSMutableArray alloc] init];
        if (showsReactions)
            [parts addObject:[effectiveLocalization() getPluralized:@"MessageReactions.ReactionCount" count:(int32_t)reactionCount]];
        if (showsRead && _readEntries != nil)
            [parts addObject:[effectiveLocalization() getPluralized:@"MessageReactions.SeenCount" count:(int32_t)_readEntries.count]];
        statusText = [parts componentsJoinedByString:@" · "];
    }
    _statusItem.text = statusText;
    _statusItem.showProgress = statusProgress;

    NSString *footerText = nil;
    bool footerProgress = false;
    if (hasRows && (listLoading || readLoading))
        footerProgress = true;
    else if (hasRows && (listFailed || readFailed))
        footerText = TGLocalized(@"MessageReactions.LoadMoreFailed");
    _footerItem.text = footerText ?: @"";
    _footerItem.showProgress = footerProgress;
    [_footerSection replaceItems:(footerProgress || footerText != nil) ? @[_footerItem] : @[]];
}

- (void)actionStageResourceDispatched:(NSString *)path resource:(id)resource arguments:(id)__unused arguments
{
    if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/messagesEditedInConversation/(%lld)", (long long)_peerId]])
    {
        if (![resource isKindOfClass:[NSArray class]])
            return;
        for (TGMessage *message in resource)
        {
            if (![message isKindOfClass:[TGMessage class]] || message.mid != _messageId)
                continue;
            __weak TGMessageReactionListController *weakSelf = self;
            TGDispatchOnMainThread(^
            {
                __strong TGMessageReactionListController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf messageUpdated:message];
            });
            break;
        }
    }
    else if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messagesDeleted", (long long)_peerId]])
    {
        id messageIds = [resource isKindOfClass:[SGraphObjectNode class]] ? ((SGraphObjectNode *)resource).object : nil;
        if (![messageIds isKindOfClass:[NSArray class]])
            return;
        for (NSNumber *messageId in messageIds)
        {
            if ([messageId intValue] != _messageId)
                continue;
            __weak TGMessageReactionListController *weakSelf = self;
            TGDispatchOnMainThread(^
            {
                __strong TGMessageReactionListController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf donePressed];
            });
            break;
        }
    }
}

@end
