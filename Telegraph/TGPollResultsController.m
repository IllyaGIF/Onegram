#import "TGPollResultsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TL/TLMetaScheme.h"

#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGPollMediaAttachment.h"
#import "TGPollSignals.h"
#import "TGStatsSignals.h"
#import "TGStatsGraph.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGGroupInfoUserCollectionItem.h"
#import "TGStatsGraphCollectionItem.h"

#import "TGPresentation.h"

static const NSUInteger TGPollResultsCollapsedCount = 10;
static const int32_t TGPollResultsInitialLimit = 10;
static const int32_t TGPollResultsPageLimit = 50;

@interface TGPollResultsOptionState : NSObject

@property (nonatomic, strong) NSMutableArray *votes;
@property (nonatomic, strong) NSMutableSet *voterIds;
@property (nonatomic, strong) NSString *nextOffset;
@property (nonatomic) int32_t count;
@property (nonatomic) bool loaded;
@property (nonatomic) bool loading;
@property (nonatomic) bool expanded;
@property (nonatomic, strong) SMetaDisposable *disposable;

@end

@implementation TGPollResultsOptionState

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _votes = [[NSMutableArray alloc] init];
        _voterIds = [[NSMutableSet alloc] init];
        _disposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_disposable dispose];
}

@end

@interface TGPollResultsController ()
{
    int64_t _peerId;
    int64_t _accessHash;
    int32_t _messageId;
    TGPollMediaAttachment *_poll;
    NSData *_focusOption;
    bool _focused;

    NSMutableDictionary *_optionStates;
    TLStatsGraph *_votesGraph;
    TGStatsGraph *_loadedGraph;
    bool _graphFailed;
    int32_t _statsDatacenterId;

    NSMutableArray *_moreItems;

    SMetaDisposable *_refreshDisposable;
    SMetaDisposable *_statsDisposable;
    SMetaDisposable *_graphDisposable;
}

@end

@implementation TGPollResultsController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId poll:(TGPollMediaAttachment *)poll focusOption:(NSData *)focusOption
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _accessHash = accessHash;
        _messageId = messageId;
        _poll = poll;
        _focusOption = [focusOption copy];
        _optionStates = [[NSMutableDictionary alloc] init];
        _refreshDisposable = [[SMetaDisposable alloc] init];
        _statsDisposable = [[SMetaDisposable alloc] init];
        _graphDisposable = [[SMetaDisposable alloc] init];

        self.title = [poll quiz] ? TGLocalized(@"PollResults.QuizTitle") : TGLocalized(@"PollResults.Title");

        [self _rebuild];
        [self _loadInitialVotes];
        [self _refreshPoll];
        [self _loadStatsIfAvailable];
    }
    return self;
}

- (void)dealloc
{
    [_refreshDisposable dispose];
    [_statsDisposable dispose];
    [_graphDisposable dispose];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self _focusIfNeeded];
}

- (TGPollResultsOptionState *)_stateForOption:(NSData *)option
{
    TGPollResultsOptionState *state = _optionStates[option];
    if (state == nil)
    {
        state = [[TGPollResultsOptionState alloc] init];
        state.count = [_poll.results votersForOption:option].voters;
        _optionStates[option] = state;
    }
    return state;
}

- (void)_loadInitialVotes
{
    for (TGPollAnswer *answer in _poll.answers)
    {
        if ([_poll.results votersForOption:answer.option].voters > 0)
            [self _loadVotesForOption:answer.option];
    }
}

- (void)_loadVotesForOption:(NSData *)option
{
    TGPollResultsOptionState *state = [self _stateForOption:option];
    if (state.loading || (state.loaded && state.nextOffset == nil))
        return;
    state.loading = true;

    __weak TGPollResultsController *weakSelf = self;
    __weak TGPollResultsOptionState *weakState = state;
    [state.disposable setDisposable:[[[TGPollSignals pollVotesWithPeerId:_peerId accessHash:_accessHash messageId:_messageId option:option offset:state.nextOffset limit:state.loaded ? TGPollResultsPageLimit : TGPollResultsInitialLimit] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPollVotesPage *page)
    {
        __strong TGPollResultsController *strongSelf = weakSelf;
        __strong TGPollResultsOptionState *strongState = weakState;
        if (strongSelf == nil || strongState == nil)
            return;
        strongState.loading = false;
        strongState.loaded = true;
        for (TGPollVote *vote in page.votes)
        {
            NSNumber *voterId = @(vote.peerId);
            if ([strongState.voterIds containsObject:voterId])
                continue;
            [strongState.voterIds addObject:voterId];
            [strongState.votes addObject:vote];
        }
        strongState.count = MAX(page.count, (int32_t)strongState.votes.count);
        strongState.nextOffset = page.votes.count != 0 ? page.nextOffset : nil;
        [strongSelf _rebuild];
        [strongSelf _focusIfNeeded];
    } error:^(__unused id error)
    {
        __strong TGPollResultsController *strongSelf = weakSelf;
        __strong TGPollResultsOptionState *strongState = weakState;
        if (strongSelf == nil || strongState == nil)
            return;
        strongState.loading = false;
        strongState.loaded = true;
        strongState.nextOffset = nil;
        [strongSelf _rebuild];
    } completed:nil]];
}

- (void)_refreshPoll
{
    __weak TGPollResultsController *weakSelf = self;
    [_refreshDisposable setDisposable:[[[TGPollSignals pollResultsWithPeerId:_peerId accessHash:_accessHash messageId:_messageId pollHash:_poll.pollHash] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *messages)
    {
        __strong TGPollResultsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        for (TGMessage *message in messages)
        {
            if (message.mid != strongSelf->_messageId || message.cid != strongSelf->_peerId)
                continue;
            TGPollMediaAttachment *poll = [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments];
            if (poll == nil)
                continue;
            strongSelf->_poll = poll;
            for (TGPollAnswer *answer in poll.answers)
            {
                TGPollResultsOptionState *state = strongSelf->_optionStates[answer.option];
                int32_t voters = [poll.results votersForOption:answer.option].voters;
                if (state == nil && voters > 0)
                    [strongSelf _loadVotesForOption:answer.option];
                else if (state != nil)
                    state.count = MAX(voters, (int32_t)state.votes.count);
            }
            [strongSelf _rebuild];
            [strongSelf _loadStatsIfAvailable];
        }
    }]];
}

- (void)_loadStatsIfAvailable
{
    if (!_poll.results.canViewStats || _votesGraph != nil || _graphFailed || !TGPeerIdIsChannel(_peerId))
        return;

    __weak TGPollResultsController *weakSelf = self;
    int64_t peerId = _peerId;
    int64_t accessHash = _accessHash;
    int32_t messageId = _messageId;
    bool dark = TGPresentation.current.pallete.isDark;
    SSignal *signal = [[TGStatsSignals datacenterIdForPeerId:peerId] mapToSignal:^SSignal *(NSNumber *datacenterId)
    {
        return [[TGStatsSignals pollStatsForPeerId:peerId accessHash:accessHash messageId:messageId datacenterId:[datacenterId intValue] dark:dark] map:^id(TLStatsGraph *graph)
        {
            return @[datacenterId, graph];
        }];
    }];
    [_statsDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *result)
    {
        __strong TGPollResultsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_statsDatacenterId = [result[0] intValue];
        strongSelf->_votesGraph = result[1];
        [strongSelf _loadGraph];
        [strongSelf _rebuild];
    } error:^(__unused id error)
    {
        __strong TGPollResultsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_graphFailed = true;
    } completed:nil]];
}

- (void)_loadGraph
{
    if ([_votesGraph isKindOfClass:[TLStatsGraph$statsGraphError class]])
    {
        _votesGraph = nil;
        _graphFailed = true;
        return;
    }
    __weak TGPollResultsController *weakSelf = self;
    [_graphDisposable setDisposable:[[[TGStatsSignals graph:_votesGraph peerId:_peerId datacenterId:_statsDatacenterId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGStatsGraph *graph)
    {
        __strong TGPollResultsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loadedGraph = graph;
        [strongSelf _rebuild];
    } error:^(__unused id error)
    {
        __strong TGPollResultsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_votesGraph = nil;
        strongSelf->_graphFailed = true;
        [strongSelf _rebuild];
    } completed:nil]];
}

- (NSArray *)_percents
{
    int32_t total = [_poll.results effectiveTotalVoters];
    NSMutableArray *percents = [[NSMutableArray alloc] initWithCapacity:_poll.answers.count];
    for (TGPollAnswer *answer in _poll.answers)
    {
        int32_t voters = [_poll.results votersForOption:answer.option].voters;
        [percents addObject:@(total > 0 ? (int32_t)lround((double)voters * 100.0 / (double)total) : 0)];
    }
    return percents;
}

- (NSString *)_voteDateString:(int32_t)date
{
    if (date <= 0)
        return nil;
    return [TGDateUtils stringForMessageListDate:date];
}

- (TGCollectionItem *)_itemForVote:(TGPollVote *)vote
{
    TGGroupInfoUserCollectionItem *item = [[TGGroupInfoUserCollectionItem alloc] init];
    int64_t voterId = vote.peerId;
    if (TGPeerIdIsUser(voterId))
    {
        TGUser *user = [TGDatabaseInstance() loadUser:voterId];
        if (user == nil)
            return nil;
        item.user = user;
    }
    else
    {
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:voterId];
        if (conversation == nil)
            return nil;
        item.conversation = conversation;
    }
    item.customStatus = [self _voteDateString:vote.date];
    item.pressed = ^
    {
        if (TGPeerIdIsUser(voterId))
            [[TGInterfaceManager instance] navigateToProfileOfUser:voterId];
        else
            [[TGInterfaceManager instance] navigateToConversationWithId:voterId conversation:nil];
    };
    return item;
}

- (void)_rebuild
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    NSArray *percents = [self _percents];
    _moreItems = [[NSMutableArray alloc] init];
    bool first = true;

    TGCollectionMenuSection *questionSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithText:_poll.question]]];
    questionSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:questionSection];

    for (NSUInteger index = 0; index < _poll.answers.count; index++)
    {
        TGPollAnswer *answer = _poll.answers[index];
        TGPollAnswerVoters *voters = [_poll.results votersForOption:answer.option];
        TGPollResultsOptionState *state = _optionStates[answer.option];
        int32_t count = MAX(voters.voters, state.count);
        if (count <= 0)
            continue;

        NSMutableArray *items = [[NSMutableArray alloc] init];
        NSString *countText = [effectiveLocalization() getPluralized:[_poll quiz] ? @"MessagePoll.QuizCount" : @"MessagePoll.VotedCount" count:count];
        NSString *title = [[NSString alloc] initWithFormat:TGLocalized(@"PollResults.OptionHeader"), answer.text, [percents[index] intValue], countText];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:title]];

        NSUInteger loadedCount = state.votes.count;
        NSUInteger displayCount = loadedCount;
        if (!state.expanded && loadedCount > TGPollResultsCollapsedCount)
            displayCount = TGPollResultsCollapsedCount;
        for (NSUInteger voteIndex = 0; voteIndex < displayCount; voteIndex++)
        {
            TGCollectionItem *item = [self _itemForVote:state.votes[voteIndex]];
            if (item != nil)
                [items addObject:item];
        }

        NSInteger remaining = (NSInteger)count - (NSInteger)displayCount;
        if (state == nil || !state.loaded)
            [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"PeerStats.Loading")]];
        else if (remaining > 0 && (displayCount < loadedCount || state.nextOffset != nil))
        {
            NSData *option = answer.option;
            TGButtonCollectionItem *moreItem = [[TGButtonCollectionItem alloc] initWithTitle:[effectiveLocalization() getPluralized:@"PollResults.ShowMore" count:(int32_t)remaining] action:@selector(showMorePressed:)];
            moreItem.deselectAutomatically = true;
            moreItem.enabled = !state.loading;
            [_moreItems addObject:@[moreItem, option]];
            [items addObject:moreItem];
        }

        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(first ? 16.0f : 22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:section];
        first = false;
    }

    if (first)
    {
        TGCollectionMenuSection *emptySection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithText:[_poll quiz] ? TGLocalized(@"MessagePoll.QuizNoUsers") : TGLocalized(@"MessagePoll.NoVotes")]]];
        emptySection.insets = UIEdgeInsetsMake(16.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:emptySection];
    }

    if ([_poll quiz] && _poll.results.solution.length != 0)
    {
        TGCollectionMenuSection *solutionSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Solution")], [[TGCommentCollectionItem alloc] initWithText:_poll.results.solution]]];
        solutionSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:solutionSection];
    }

    if (_votesGraph != nil)
    {
        TGStatsGraphCollectionItem *graphItem = [[TGStatsGraphCollectionItem alloc] init];
        graphItem.placeholderText = TGLocalized(@"PeerStats.Loading");
        if (_loadedGraph != nil)
            graphItem.graph = _loadedGraph;
        TGCollectionMenuSection *graphSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PollResults.VotesGraph")], graphItem]];
        graphSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:graphSection];
    }

    TGCollectionMenuSection *lastSection = self.menuSections.sections.lastObject;
    lastSection.insets = UIEdgeInsetsMake(lastSection.insets.top, 0.0f, 32.0f, 0.0f);

    if ([self isViewLoaded])
        [self.collectionView reloadData];
}

- (void)showMorePressed:(TGButtonCollectionItem *)item
{
    NSData *option = nil;
    for (NSArray *pair in _moreItems)
    {
        if (pair[0] == item)
        {
            option = pair[1];
            break;
        }
    }
    if (option == nil)
        return;
    TGPollResultsOptionState *state = [self _stateForOption:option];
    if (!state.expanded && state.votes.count > TGPollResultsCollapsedCount)
    {
        state.expanded = true;
        [self _rebuild];
        return;
    }
    state.expanded = true;
    if (state.nextOffset != nil)
    {
        [self _loadVotesForOption:option];
        [self _rebuild];
    }
}

- (void)_focusIfNeeded
{
    if (_focused || _focusOption == nil || ![self isViewLoaded])
        return;
    NSUInteger sectionIndex = 1;
    for (TGPollAnswer *answer in _poll.answers)
    {
        TGPollResultsOptionState *state = _optionStates[answer.option];
        int32_t count = MAX([_poll.results votersForOption:answer.option].voters, state.count);
        if (count <= 0)
            continue;
        if ([answer.option isEqualToData:_focusOption])
        {
            if (sectionIndex < (NSUInteger)[self.collectionView numberOfSections] && [self.collectionView numberOfItemsInSection:(NSInteger)sectionIndex] > 0)
            {
                _focused = true;
                [self.collectionView scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:(NSInteger)sectionIndex] atScrollPosition:PSTCollectionViewScrollPositionTop animated:false];
            }
            return;
        }
        sectionIndex++;
    }
}

@end
