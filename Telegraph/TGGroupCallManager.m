#import "TGGroupCallManager.h"

#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegramNetworking.h"
#import "TGGroupCallSignals.h"

#import "../OnegramPlatform/OGPlatformDispatch.h"

#import "TL/TLMetaScheme.h"

static const int32_t TGGroupCallSummaryParticipantsLimit = 3;
static const NSTimeInterval TGGroupCallSummaryRefreshInterval = 10.0;

@interface TGGroupCallSummary ()

- (instancetype)initWithPeerId:(int64_t)peerId info:(TGGroupCallInfo *)info topParticipantPeerIds:(NSArray *)topParticipantPeerIds;

@end

@implementation TGGroupCallSummary

- (instancetype)initWithPeerId:(int64_t)peerId info:(TGGroupCallInfo *)info topParticipantPeerIds:(NSArray *)topParticipantPeerIds
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _info = info;
        _topParticipantPeerIds = topParticipantPeerIds ?: @[];
    }
    return self;
}

@end

@interface TGGroupCallManager ()
{
    NSMutableDictionary *_references;
    NSMutableDictionary *_defaultJoinAsPeerIds;
    NSMutableDictionary *_summaries;
    NSMutableDictionary *_summaryVariables;
    NSMutableDictionary *_summaryDisposables;
    NSMutableDictionary *_summaryFetchTimestamps;
    NSMutableDictionary *_fullChatDisposables;
    NSMutableDictionary *_fullChatFetchTimestamps;

    SVariable *_currentSessionVariable;
}

@end

@implementation TGGroupCallManager

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _references = [[NSMutableDictionary alloc] init];
        _defaultJoinAsPeerIds = [[NSMutableDictionary alloc] init];
        _summaries = [[NSMutableDictionary alloc] init];
        _summaryVariables = [[NSMutableDictionary alloc] init];
        _summaryDisposables = [[NSMutableDictionary alloc] init];
        _summaryFetchTimestamps = [[NSMutableDictionary alloc] init];
        _fullChatDisposables = [[NSMutableDictionary alloc] init];
        _fullChatFetchTimestamps = [[NSMutableDictionary alloc] init];
        _currentSessionVariable = [[SVariable alloc] init];
        [_currentSessionVariable set:[SSignal single:[NSNull null]]];
    }
    return self;
}

- (void)dealloc
{
    for (id<SDisposable> disposable in [_summaryDisposables allValues])
        [disposable dispose];
    for (id<SDisposable> disposable in [_fullChatDisposables allValues])
        [disposable dispose];
}

- (SSignal *)currentSessionSignal
{
    return [_currentSessionVariable signal];
}

#pragma mark - Summaries

- (SVariable *)summaryVariableForPeerId:(int64_t)peerId
{
    NSNumber *key = @(peerId);
    SVariable *variable = _summaryVariables[key];
    if (variable == nil)
    {
        variable = [[SVariable alloc] init];
        [variable set:[SSignal single:_summaries[key] ?: [NSNull null]]];
        _summaryVariables[key] = variable;
    }
    return variable;
}

- (void)setSummary:(TGGroupCallSummary *)summary forPeerId:(int64_t)peerId
{
    NSNumber *key = @(peerId);
    if (summary != nil)
        _summaries[key] = summary;
    else
        [_summaries removeObjectForKey:key];
    SVariable *variable = _summaryVariables[key];
    if (variable != nil)
        [variable set:[SSignal single:summary ?: [NSNull null]]];
}

- (SSignal *)groupCallSummaryForPeerId:(int64_t)peerId
{
    if (peerId == 0)
        return [SSignal single:[NSNull null]];
    SVariable *variable = [self summaryVariableForPeerId:peerId];
    [self refreshGroupCallForPeerId:peerId];
    return [variable signal];
}

- (TGGroupCallReference *)activeGroupCallReferenceForPeerId:(int64_t)peerId
{
    return _references[@(peerId)];
}

- (int64_t)defaultJoinAsPeerIdForPeerId:(int64_t)peerId
{
    return [_defaultJoinAsPeerIds[@(peerId)] longLongValue];
}

- (void)removeGroupCallForPeerId:(int64_t)peerId
{
    NSNumber *key = @(peerId);
    [_references removeObjectForKey:key];
    [_summaryFetchTimestamps removeObjectForKey:key];
    [_summaryDisposables[key] dispose];
    [_summaryDisposables removeObjectForKey:key];
    [self setSummary:nil forPeerId:peerId];
}

- (void)updateGroupCallReference:(TGGroupCallReference *)reference defaultJoinAsPeerId:(int64_t)defaultJoinAsPeerId forPeerId:(int64_t)peerId
{
    TGDispatchOnMainThread(^
    {
        if (peerId == 0)
            return;
        NSNumber *key = @(peerId);
        if (defaultJoinAsPeerId != 0)
            _defaultJoinAsPeerIds[key] = @(defaultJoinAsPeerId);
        else
            [_defaultJoinAsPeerIds removeObjectForKey:key];

        TGGroupCallReference *previous = _references[key];
        if (reference == nil)
        {
            if (previous != nil)
                [self removeGroupCallForPeerId:peerId];
            return;
        }
        if (previous == nil || previous.callId != reference.callId)
        {
            _references[key] = reference;
            [_summaryFetchTimestamps removeObjectForKey:key];
            TGGroupCallSummary *summary = _summaries[key];
            if (summary != nil && summary.info.callId != reference.callId)
                [self setSummary:nil forPeerId:peerId];
        }
        if (_summaryVariables[key] != nil)
            [self fetchSummaryForPeerId:peerId force:false];
    });
}

- (void)refreshGroupCallForPeerId:(int64_t)peerId
{
    NSNumber *key = @(peerId);
    CFAbsoluteTime timestamp = CFAbsoluteTimeGetCurrent();
    NSNumber *lastFullChatFetch = _fullChatFetchTimestamps[key];
    if (TGPeerIdIsGroup(peerId) && _fullChatDisposables[key] == nil && (lastFullChatFetch == nil || timestamp - [lastFullChatFetch doubleValue] >= TGGroupCallSummaryRefreshInterval))
    {
        _fullChatFetchTimestamps[key] = @(timestamp);
        SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
        _fullChatDisposables[key] = disposable;
        TLRPCmessages_getFullChat$messages_getFullChat *getFullChat = [[TLRPCmessages_getFullChat$messages_getFullChat alloc] init];
        getFullChat.chat_id = TGGroupIdFromPeerId(peerId);
        __weak TGGroupCallManager *weakSelf = self;
        [disposable setDisposable:[[[[TGTelegramNetworking instance] requestSignal:getFullChat] deliverOn:[SQueue mainQueue]] startWithNext:^(TLmessages_ChatFull *result)
        {
            __strong TGGroupCallManager *strongSelf = weakSelf;
            if (strongSelf == nil || ![result isKindOfClass:[TLmessages_ChatFull class]] || result.full_chat == nil)
                return;
            TLInputGroupCall *call = objc_getAssociatedObject(result.full_chat, NSSelectorFromString(@"tg_ios6_groupCall"));
            TLPeer *joinAs = objc_getAssociatedObject(result.full_chat, NSSelectorFromString(@"tg_ios6_groupCallDefaultJoinAs"));
            [strongSelf updateGroupCallReference:[TGGroupCallReference referenceWithInputGroupCall:call] defaultJoinAsPeerId:[joinAs isKindOfClass:[TLPeer class]] ? TGGroupCallPeerIdFromTLPeer(joinAs) : 0 forPeerId:peerId];
        } error:^(__unused id error)
        {
            __strong TGGroupCallManager *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                [strongSelf->_fullChatDisposables removeObjectForKey:key];
                [strongSelf->_fullChatFetchTimestamps removeObjectForKey:key];
            }
        } completed:^
        {
            __strong TGGroupCallManager *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf->_fullChatDisposables removeObjectForKey:key];
        }]];
    }
    [self fetchSummaryForPeerId:peerId force:false];
}

- (void)fetchSummaryForPeerId:(int64_t)peerId force:(bool)force
{
    NSNumber *key = @(peerId);
    TGGroupCallReference *reference = _references[key];
    if (reference == nil)
        return;
    CFAbsoluteTime timestamp = CFAbsoluteTimeGetCurrent();
    NSNumber *lastFetch = _summaryFetchTimestamps[key];
    if (!force && lastFetch != nil && timestamp - [lastFetch doubleValue] < TGGroupCallSummaryRefreshInterval)
        return;
    _summaryFetchTimestamps[key] = @(timestamp);

    SMetaDisposable *disposable = _summaryDisposables[key];
    if (disposable == nil)
    {
        disposable = [[SMetaDisposable alloc] init];
        _summaryDisposables[key] = disposable;
    }
    __weak TGGroupCallManager *weakSelf = self;
    [disposable setDisposable:[[[TGGroupCallSignals groupCallWithReference:reference limit:TGGroupCallSummaryParticipantsLimit] deliverOn:[SQueue mainQueue]] startWithNext:^(TGGroupCallFullInfo *fullInfo)
    {
        __strong TGGroupCallManager *strongSelf = weakSelf;
        if (strongSelf == nil || ((TGGroupCallReference *)strongSelf->_references[key]).callId != reference.callId)
            return;
        NSMutableArray *peerIds = [[NSMutableArray alloc] init];
        for (TGGroupCallParticipant *participant in fullInfo.participants.participants)
        {
            if (peerIds.count >= (NSUInteger)TGGroupCallSummaryParticipantsLimit)
                break;
            [peerIds addObject:@(participant.peerId)];
        }
        [strongSelf setSummary:[[TGGroupCallSummary alloc] initWithPeerId:peerId info:fullInfo.info topParticipantPeerIds:peerIds] forPeerId:peerId];
    } error:^(id error)
    {
        __strong TGGroupCallManager *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSString *errorType = [error isKindOfClass:[NSString class]] ? error : [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        if ([errorType isEqualToString:@"GROUPCALL_DISCARDED"] || [errorType isEqualToString:@"GROUPCALL_INVALID"])
            [strongSelf removeGroupCallForPeerId:peerId];
        else
            [strongSelf->_summaryFetchTimestamps removeObjectForKey:key];
    } completed:nil]];
}

- (int64_t)peerIdForCallId:(int64_t)callId
{
    for (NSNumber *key in _references)
    {
        if (((TGGroupCallReference *)_references[key]).callId == callId)
            return [key longLongValue];
    }
    if (_currentSession != nil && _currentSession.reference.callId == callId)
        return _currentSession.peerId;
    return 0;
}

#pragma mark - Updates

- (void)handleGroupCallUpdate:(TLUpdate$updateGroupCall *)update
{
    int64_t updatePeerId = (update.flags & (1 << 1)) != 0 ? TGGroupCallPeerIdFromTLPeer(update.peer) : 0;
    TGGroupCallInfo *info = nil;
    int64_t callId = 0;
    if ([update.call isKindOfClass:[TLGroupCall$groupCallDiscarded class]])
        callId = ((TLGroupCall$groupCallDiscarded *)update.call).n_id;
    else
    {
        info = [TGGroupCallInfo infoWithGroupCall:update.call];
        callId = info.callId;
    }
    if (callId == 0)
        return;

    TGDispatchOnMainThread(^
    {
        int64_t peerId = updatePeerId != 0 ? updatePeerId : [self peerIdForCallId:callId];

        if (_currentSession != nil && _currentSession.reference.callId == callId)
        {
            if (info == nil)
                [_currentSession handleGroupCallDiscarded];
            else
                [_currentSession handleGroupCallInfo:info];
        }

        if (peerId == 0)
            return;
        NSNumber *key = @(peerId);
        if (info == nil)
        {
            if (((TGGroupCallReference *)_references[key]).callId == callId)
                [self removeGroupCallForPeerId:peerId];
            return;
        }

        TGGroupCallSummary *previous = _summaries[key];
        if (previous != nil && previous.info.callId != callId)
            previous = nil;
        TGGroupCallInfo *mergedInfo = info.isMin && previous != nil ? [info infoByMergingMinInfo:previous.info] : info;
        _references[key] = [mergedInfo reference];
        [self setSummary:[[TGGroupCallSummary alloc] initWithPeerId:peerId info:mergedInfo topParticipantPeerIds:previous.topParticipantPeerIds] forPeerId:peerId];
        if (previous == nil && _summaryVariables[key] != nil)
            [self fetchSummaryForPeerId:peerId force:true];
    });
}

- (void)handleCallMessage:(TLUpdate$updateGroupCallMessage *)update
{
    TGGroupCallReference *reference = [TGGroupCallReference referenceWithInputGroupCall:update.call];
    if (reference == nil) return;
    TGDispatchOnMainThread(^
    {
        if (_currentSession == nil || _currentSession.reference.callId != reference.callId) return;
        if (update.deletedIds != nil)
            [_currentSession removeMessageIds:update.deletedIds];
        else if (update.text.length && [update.sender isKindOfClass:[TLPeer class]])
            [_currentSession receiveMessage:update.text messageId:update.messageId fromPeerId:TGGroupCallPeerIdFromTLPeer(update.sender) date:update.date];
    });
}

- (void)handleGroupCallParticipantsUpdate:(TLUpdate$updateGroupCallParticipants *)update
{
    TGGroupCallReference *reference = [TGGroupCallReference referenceWithInputGroupCall:update.call];
    if (reference == nil)
        return;
    NSMutableArray *participants = [[NSMutableArray alloc] init];
    for (TLGroupCallParticipant *participant in update.participants)
    {
        if (![participant isKindOfClass:[TLGroupCallParticipant class]])
            continue;
        TGGroupCallParticipant *mapped = [TGGroupCallParticipant participantWithGroupCallParticipant:participant];
        if (mapped != nil)
            [participants addObject:mapped];
        OGPlatformDiagnosticLog(@"GROUPCALL participants.update call=%lld version=%d peer=%lld flags=0x%x source=%u", reference.callId, update.version, mapped.peerId, (unsigned int)participant.flags, (unsigned int)participant.source);
    }
    int32_t version = update.version;

    TGDispatchOnMainThread(^
    {
        if (_currentSession != nil && _currentSession.reference.callId == reference.callId)
            [_currentSession handleParticipants:participants version:version];

        int64_t peerId = [self peerIdForCallId:reference.callId];
        if (peerId == 0)
            return;
        TGGroupCallSummary *summary = _summaries[@(peerId)];
        if (summary == nil || summary.info.callId != reference.callId)
            return;
        NSMutableArray *peerIds = [[NSMutableArray alloc] initWithArray:summary.topParticipantPeerIds];
        for (TGGroupCallParticipant *participant in participants)
        {
            [peerIds removeObject:@(participant.peerId)];
            if (!participant.left)
                [peerIds insertObject:@(participant.peerId) atIndex:0];
        }
        while (peerIds.count > (NSUInteger)TGGroupCallSummaryParticipantsLimit)
            [peerIds removeLastObject];
        if (![peerIds isEqualToArray:summary.topParticipantPeerIds])
            [self setSummary:[[TGGroupCallSummary alloc] initWithPeerId:peerId info:summary.info topParticipantPeerIds:peerIds] forPeerId:peerId];
    });
}

#pragma mark - Sessions

- (SSignal *)createGroupCallForPeerId:(int64_t)peerId title:(NSString *)title scheduleDate:(int32_t)scheduleDate
{
    __weak TGGroupCallManager *weakSelf = self;
    return [[[TGGroupCallSignals createGroupCallForPeerId:peerId title:title scheduleDate:scheduleDate] deliverOn:[SQueue mainQueue]] onNext:^(TGGroupCallInfo *info)
    {
        __strong TGGroupCallManager *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_references[@(peerId)] = [info reference];
        TGGroupCallSummary *previous = strongSelf->_summaries[@(peerId)];
        [strongSelf setSummary:[[TGGroupCallSummary alloc] initWithPeerId:peerId info:info topParticipantPeerIds:previous.info.callId == info.callId ? previous.topParticipantPeerIds : nil] forPeerId:peerId];
    }];
}

- (TGGroupCallSession *)startSessionWithPeerId:(int64_t)peerId reference:(TGGroupCallReference *)reference joinAsPeerId:(int64_t)joinAsPeerId inviteHash:(NSString *)inviteHash
{
    if (reference == nil)
        return nil;
    if (_currentSession != nil)
    {
        if (_currentSession.reference.callId == reference.callId)
            return _currentSession;
        [_currentSession leave];
    }

    _references[@(peerId)] = reference;
    TGGroupCallSession *session = [[TGGroupCallSession alloc] initWithPeerId:peerId reference:reference joinAsPeerId:joinAsPeerId inviteHash:inviteHash];
    __weak TGGroupCallManager *weakSelf = self;
    __weak TGGroupCallSession *weakSession = session;
    session.ended = ^(TGGroupCallSessionEndReason reason, NSString *errorType)
    {
        __strong TGGroupCallManager *strongSelf = weakSelf;
        __strong TGGroupCallSession *strongSession = weakSession;
        if (strongSelf == nil || strongSelf->_currentSession != strongSession)
            return;
        strongSelf->_currentSession = nil;
        [strongSelf->_currentSessionVariable set:[SSignal single:[NSNull null]]];
        if (reason == TGGroupCallSessionEndReasonEnded)
            [strongSelf removeGroupCallForPeerId:strongSession.peerId];
        else
            [strongSelf fetchSummaryForPeerId:strongSession.peerId force:true];
        if (strongSelf->_sessionEnded != nil)
            strongSelf->_sessionEnded(strongSession, reason, errorType);
    };
    _currentSession = session;
    [_currentSessionVariable set:[SSignal single:session]];
    [session start];
    return session;
}

- (void)reset
{
    TGDispatchOnMainThread(^
    {
        TGGroupCallSession *session = _currentSession;
        _currentSession = nil;
        [session leave];
        [_currentSessionVariable set:[SSignal single:[NSNull null]]];
        for (id<SDisposable> disposable in [_summaryDisposables allValues])
            [disposable dispose];
        for (id<SDisposable> disposable in [_fullChatDisposables allValues])
            [disposable dispose];
        [_summaryDisposables removeAllObjects];
        [_fullChatDisposables removeAllObjects];
        [_summaryFetchTimestamps removeAllObjects];
        [_fullChatFetchTimestamps removeAllObjects];
        [_references removeAllObjects];
        [_defaultJoinAsPeerIds removeAllObjects];
        for (NSNumber *key in [_summaries allKeys])
            [self setSummary:nil forPeerId:[key longLongValue]];
    });
}

@end
