#import "TGGroupCallParticipantsContext.h"

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGGroupCallSignals.h"

#import "../OnegramPlatform/OGPlatformDispatch.h"

@interface TGGroupCallParticipantsState ()
{
    NSArray *_participants;
    int32_t _totalCount;
    int32_t _version;
    bool _hasMore;
}

- (instancetype)initWithParticipants:(NSArray *)participants totalCount:(int32_t)totalCount version:(int32_t)version hasMore:(bool)hasMore;

@end

@implementation TGGroupCallParticipantsState

- (instancetype)initWithParticipants:(NSArray *)participants totalCount:(int32_t)totalCount version:(int32_t)version hasMore:(bool)hasMore
{
    self = [super init];
    if (self != nil)
    {
        _participants = participants;
        _totalCount = totalCount;
        _version = version;
        _hasMore = hasMore;
    }
    return self;
}

- (TGGroupCallParticipant *)participantWithPeerId:(int64_t)peerId
{
    for (TGGroupCallParticipant *participant in _participants)
    {
        if (participant.peerId == peerId)
            return participant;
    }
    return nil;
}

- (TGGroupCallParticipant *)participantWithSsrc:(uint32_t)ssrc
{
    for (TGGroupCallParticipant *participant in _participants)
    {
        if (participant.ssrc == ssrc || (participant.presentation != nil && participant.presentation.audioSsrc == ssrc))
            return participant;
    }
    return nil;
}

@end

@interface TGGroupCallParticipantsUpdate : NSObject

@property (nonatomic, strong) NSArray *participants;
@property (nonatomic) int32_t version;

@end

@implementation TGGroupCallParticipantsUpdate

@end

@interface TGGroupCallParticipantsContext ()
{
    TGGroupCallReference *_reference;
    int64_t _myPeerId;
    bool _sortAscending;

    NSMutableArray *_participants;
    int32_t _totalCount;
    int32_t _version;
    NSString *_nextOffset;

    NSMutableArray *_updateQueue;
    bool _isLoading;
    bool _shouldResetFromServer;
    NSMutableSet *_missingSsrcs;
    int32_t _nextActivityRank;

    SMetaDisposable *_loadDisposable;
    STimer *_activityRankTimer;
}

@end

@implementation TGGroupCallParticipantsContext

- (instancetype)initWithReference:(TGGroupCallReference *)reference myPeerId:(int64_t)myPeerId sortAscending:(bool)sortAscending
{
    self = [super init];
    if (self != nil)
    {
        _reference = reference;
        _myPeerId = myPeerId;
        _sortAscending = sortAscending;
        _participants = [[NSMutableArray alloc] init];
        _nextOffset = @"";
        _updateQueue = [[NSMutableArray alloc] init];
        _missingSsrcs = [[NSMutableSet alloc] init];
        _loadDisposable = [[SMetaDisposable alloc] init];

        __weak TGGroupCallParticipantsContext *weakSelf = self;
        _activityRankTimer = [[STimer alloc] initWithTimeout:10.0 repeat:true completion:^
        {
            __strong TGGroupCallParticipantsContext *strongSelf = weakSelf;
            [strongSelf resetStaleActivityRanks];
        } queue:[SQueue mainQueue]];
        [_activityRankTimer start];
    }
    return self;
}

- (void)dealloc
{
    [_loadDisposable dispose];
    [_activityRankTimer invalidate];
}

- (TGGroupCallParticipantsState *)state
{
    return [[TGGroupCallParticipantsState alloc] initWithParticipants:[_participants copy] totalCount:_totalCount version:_version hasMore:_nextOffset.length != 0];
}

- (void)notifyStateUpdated
{
    if (_stateUpdated != nil)
        _stateUpdated([self state]);
}

- (NSComparisonResult)compareParticipant:(TGGroupCallParticipant *)lhs with:(TGGroupCallParticipant *)rhs
{
    bool lhsCanUnmute = !lhs.isMutedByAdmin;
    bool rhsCanUnmute = !rhs.isMutedByAdmin;
    if (lhsCanUnmute != rhsCanUnmute)
        return lhsCanUnmute ? NSOrderedAscending : NSOrderedDescending;

    if (lhs.activityRank >= 0 && rhs.activityRank >= 0)
    {
        if (lhs.activityRank != rhs.activityRank)
            return lhs.activityRank < rhs.activityRank ? NSOrderedAscending : NSOrderedDescending;
    }
    else if (lhs.activityRank >= 0)
        return NSOrderedAscending;
    else if (rhs.activityRank >= 0)
        return NSOrderedDescending;

    if (lhs.activityTimestamp > 0.0 && rhs.activityTimestamp > 0.0)
    {
        if (lhs.activityTimestamp != rhs.activityTimestamp)
            return lhs.activityTimestamp > rhs.activityTimestamp ? NSOrderedAscending : NSOrderedDescending;
    }
    else if (lhs.activityTimestamp > 0.0)
        return NSOrderedAscending;
    else if (rhs.activityTimestamp > 0.0)
        return NSOrderedDescending;

    if (lhs.raiseHandRating != 0 && rhs.raiseHandRating != 0)
    {
        if (lhs.raiseHandRating != rhs.raiseHandRating)
            return lhs.raiseHandRating > rhs.raiseHandRating ? NSOrderedAscending : NSOrderedDescending;
    }
    else if (lhs.raiseHandRating != 0)
        return NSOrderedAscending;
    else if (rhs.raiseHandRating != 0)
        return NSOrderedDescending;

    if (lhs.joinDate != rhs.joinDate)
    {
        if (_sortAscending)
            return lhs.joinDate < rhs.joinDate ? NSOrderedAscending : NSOrderedDescending;
        return lhs.joinDate > rhs.joinDate ? NSOrderedAscending : NSOrderedDescending;
    }
    if (lhs.peerId != rhs.peerId)
        return lhs.peerId < rhs.peerId ? NSOrderedAscending : NSOrderedDescending;
    return NSOrderedSame;
}

- (void)sortParticipants
{
    __weak TGGroupCallParticipantsContext *weakSelf = self;
    [_participants sortUsingComparator:^NSComparisonResult(TGGroupCallParticipant *lhs, TGGroupCallParticipant *rhs)
    {
        __strong TGGroupCallParticipantsContext *strongSelf = weakSelf;
        return strongSelf == nil ? NSOrderedSame : [strongSelf compareParticipant:lhs with:rhs];
    }];
}

- (NSInteger)indexOfPeerId:(int64_t)peerId
{
    for (NSInteger i = 0; i < (NSInteger)_participants.count; i++)
    {
        if (((TGGroupCallParticipant *)_participants[i]).peerId == peerId)
            return i;
    }
    return NSNotFound;
}

- (void)mergeParticipants:(NSArray *)participants
{
    for (TGGroupCallParticipant *participant in participants)
    {
        NSInteger index = [self indexOfPeerId:participant.peerId];
        if (index == NSNotFound)
            [_participants addObject:participant];
        else
            _participants[index] = [participant participantByMergingLocalStateFrom:_participants[index]];
    }
    [self sortParticipants];
}

- (void)resetWithParticipants:(NSArray *)participants nextOffset:(NSString *)nextOffset totalCount:(int32_t)totalCount version:(int32_t)version
{
    NSArray *previous = [_participants copy];
    [_participants removeAllObjects];
    for (TGGroupCallParticipant *participant in participants)
    {
        TGGroupCallParticipant *previousParticipant = nil;
        for (TGGroupCallParticipant *item in previous)
        {
            if (item.peerId == participant.peerId)
            {
                previousParticipant = item;
                break;
            }
        }
        [_participants addObject:[participant participantByMergingLocalStateFrom:previousParticipant]];
    }
    [self sortParticipants];
    _nextOffset = nextOffset ?: @"";
    _totalCount = MAX(totalCount, (int32_t)_participants.count);
    _version = version;
    OGPlatformDiagnosticLog(@"GROUPCALL participants.reset version=%d count=%d queued=%d", version, (int)_participants.count, (int)_updateQueue.count);
    [self notifyStateUpdated];
    [self processUpdates];
}

- (void)setSortAscending:(bool)sortAscending
{
    if (_sortAscending == sortAscending)
        return;
    _sortAscending = sortAscending;
    [self sortParticipants];
    [self notifyStateUpdated];
}

- (void)setMyPeerId:(int64_t)myPeerId
{
    _myPeerId = myPeerId;
}

- (void)setTotalCount:(int32_t)totalCount
{
    int32_t updatedCount = MAX(totalCount, (int32_t)_participants.count);
    if (_totalCount == updatedCount)
        return;
    _totalCount = updatedCount;
    [self notifyStateUpdated];
}

- (void)addParticipantsUpdate:(NSArray *)participants version:(int32_t)version
{
    TGGroupCallParticipantsUpdate *update = [[TGGroupCallParticipantsUpdate alloc] init];
    update.participants = participants;
    update.version = version;
    [_updateQueue addObject:update];
    [self processUpdates];
}

- (void)processUpdates
{
    bool changed = false;
    while (_updateQueue.count != 0 && !_isLoading)
    {
        TGGroupCallParticipantsUpdate *update = _updateQueue[0];
        [_updateQueue removeObjectAtIndex:0];
        bool isVersionUpdate = false;
        for (TGGroupCallParticipant *participant in update.participants)
        {
            if (participant.versioned)
            {
                isVersionUpdate = true;
                break;
            }
        }
        if (update.version < _version)
        {
            OGPlatformDiagnosticLog(@"GROUPCALL participants.skip version=%d current=%d versioned=%d", update.version, _version, isVersionUpdate ? 1 : 0);
            continue;
        }
        if (isVersionUpdate && update.version > _version + 1)
        {
            OGPlatformDiagnosticLog(@"GROUPCALL participants.resync version=%d current=%d", update.version, _version);
            [self resetFromServer];
            return;
        }
        OGPlatformDiagnosticLog(@"GROUPCALL participants.apply version=%d current=%d versioned=%d", update.version, _version, isVersionUpdate ? 1 : 0);
        for (TGGroupCallParticipant *participant in update.participants)
        {
            NSInteger index = [self indexOfPeerId:participant.peerId];
            if (participant.left)
            {
                if (index != NSNotFound)
                {
                    [_participants removeObjectAtIndex:index];
                    _totalCount = MAX(0, _totalCount - 1);
                }
                else if (isVersionUpdate)
                    _totalCount = MAX(0, _totalCount - 1);
                continue;
            }
            if (index != NSNotFound)
                _participants[index] = [participant participantByMergingLocalStateFrom:_participants[index]];
            else
            {
                [_participants addObject:participant];
                if (participant.justJoined)
                {
                    _totalCount++;
                    if (_memberJoined != nil)
                        _memberJoined(participant.peerId);
                }
            }
        }
        _totalCount = MAX(_totalCount, (int32_t)_participants.count);
        if (isVersionUpdate)
            _version = update.version;
        changed = true;
    }
    if (changed)
    {
        [self sortParticipants];
        [self notifyStateUpdated];
    }
}

- (void)resetFromServer
{
    if (_isLoading)
    {
        _shouldResetFromServer = true;
        return;
    }
    _isLoading = true;
    _shouldResetFromServer = false;
    [_updateQueue removeAllObjects];
    __weak TGGroupCallParticipantsContext *weakSelf = self;
    [_loadDisposable setDisposable:[[[TGGroupCallSignals participantsWithReference:_reference sources:@[] offset:@"" limit:100] deliverOn:[SQueue mainQueue]] startWithNext:^(TGGroupCallParticipantsPage *page)
    {
        __strong TGGroupCallParticipantsContext *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_isLoading = false;
        [strongSelf resetWithParticipants:page.participants nextOffset:page.nextOffset totalCount:page.totalCount version:page.version];
        [strongSelf continueAfterLoading];
    } error:^(__unused id error)
    {
        __strong TGGroupCallParticipantsContext *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_isLoading = false;
        [strongSelf continueAfterLoading];
    } completed:nil]];
}

- (void)continueAfterLoading
{
    if (_shouldResetFromServer)
        [self resetFromServer];
    else if (_missingSsrcs.count != 0)
        [self loadMissingSsrcs];
    else
        [self processUpdates];
}

- (void)loadMore
{
    if (_isLoading || _nextOffset.length == 0)
        return;
    _isLoading = true;
    NSString *offset = _nextOffset;
    __weak TGGroupCallParticipantsContext *weakSelf = self;
    [_loadDisposable setDisposable:[[[TGGroupCallSignals participantsWithReference:_reference sources:@[] offset:offset limit:100] deliverOn:[SQueue mainQueue]] startWithNext:^(TGGroupCallParticipantsPage *page)
    {
        __strong TGGroupCallParticipantsContext *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_isLoading = false;
        strongSelf->_nextOffset = page.nextOffset;
        strongSelf->_totalCount = MAX(strongSelf->_totalCount, page.totalCount);
        [strongSelf mergeParticipants:page.participants];
        [strongSelf notifyStateUpdated];
        [strongSelf continueAfterLoading];
    } error:^(__unused id error)
    {
        __strong TGGroupCallParticipantsContext *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_isLoading = false;
        [strongSelf continueAfterLoading];
    } completed:nil]];
}

- (void)ensureHaveParticipantsWithSsrcs:(NSSet *)ssrcs
{
    bool added = false;
    for (NSNumber *ssrc in ssrcs)
    {
        uint32_t value = [ssrc unsignedIntValue];
        if (value == 0)
            continue;
        bool exists = false;
        for (TGGroupCallParticipant *participant in _participants)
        {
            if (participant.ssrc == value || (participant.presentation != nil && participant.presentation.audioSsrc == value))
            {
                exists = true;
                break;
            }
        }
        if (!exists && ![_missingSsrcs containsObject:ssrc])
        {
            [_missingSsrcs addObject:ssrc];
            added = true;
        }
    }
    if (added)
        [self loadMissingSsrcs];
}

- (void)loadMissingSsrcs
{
    if (_isLoading || _missingSsrcs.count == 0)
        return;
    _isLoading = true;
    NSSet *ssrcs = [_missingSsrcs copy];
    __weak TGGroupCallParticipantsContext *weakSelf = self;
    [_loadDisposable setDisposable:[[[TGGroupCallSignals participantsWithReference:_reference sources:[ssrcs allObjects] offset:@"" limit:100] deliverOn:[SQueue mainQueue]] startWithNext:^(TGGroupCallParticipantsPage *page)
    {
        __strong TGGroupCallParticipantsContext *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_isLoading = false;
        [strongSelf->_missingSsrcs minusSet:ssrcs];
        [strongSelf mergeParticipants:page.participants];
        strongSelf->_totalCount = MAX(strongSelf->_totalCount, MAX(page.totalCount, (int32_t)strongSelf->_participants.count));
        [strongSelf notifyStateUpdated];
        [strongSelf continueAfterLoading];
    } error:^(__unused id error)
    {
        __strong TGGroupCallParticipantsContext *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_isLoading = false;
        [strongSelf->_missingSsrcs minusSet:ssrcs];
        [strongSelf continueAfterLoading];
    } completed:nil]];
}

- (void)reportSpeakingPeerIds:(NSSet *)peerIds
{
    if (peerIds.count == 0)
        return;
    double timestamp = [[NSDate date] timeIntervalSince1970];
    bool updated = false;
    for (NSInteger i = 0; i < (NSInteger)_participants.count; i++)
    {
        TGGroupCallParticipant *participant = _participants[i];
        if (![peerIds containsObject:@(participant.peerId)])
            continue;
        if (participant.activityTimestamp < timestamp)
        {
            participant = [participant copy];
            participant.activityTimestamp = timestamp;
            if (participant.activityRank < 0)
                participant.activityRank = _nextActivityRank++;
            _participants[i] = participant;
            updated = true;
        }
    }
    if (updated)
    {
        [self sortParticipants];
        [self notifyStateUpdated];
    }
}

- (void)resetStaleActivityRanks
{
    double timestamp = [[NSDate date] timeIntervalSince1970];
    bool updated = false;
    for (NSInteger i = 0; i < (NSInteger)_participants.count; i++)
    {
        TGGroupCallParticipant *participant = _participants[i];
        if (participant.activityRank >= 0 && participant.activityTimestamp < timestamp - 60.0)
        {
            participant = [participant copy];
            participant.activityRank = -1;
            _participants[i] = participant;
            updated = true;
        }
    }
    if (updated)
    {
        [self sortParticipants];
        [self notifyStateUpdated];
    }
}

- (void)updateLocalParticipant:(TGGroupCallParticipant *)participant
{
    if (participant == nil)
        return;
    NSInteger index = [self indexOfPeerId:participant.peerId];
    if (index == NSNotFound)
    {
        [_participants addObject:participant];
        _totalCount = MAX(_totalCount, (int32_t)_participants.count);
    }
    else
        _participants[index] = participant;
    [self sortParticipants];
    [self notifyStateUpdated];
}

- (void)removeParticipantWithPeerId:(int64_t)peerId
{
    NSInteger index = [self indexOfPeerId:peerId];
    if (index == NSNotFound)
        return;
    [_participants removeObjectAtIndex:index];
    _totalCount = MAX(0, _totalCount - 1);
    [self notifyStateUpdated];
}

@end
