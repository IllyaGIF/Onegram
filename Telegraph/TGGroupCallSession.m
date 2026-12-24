#import "TGAppConfiguration.h"
#import "TGGroupCallSession.h"

#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGDatabase.h"
#import "TGAudioSessionManager.h"
#import "TGGroupCallContext.h"
#import "TGGroupCallSignals.h"

#import "TL/TLMetaScheme.h"

static const NSTimeInterval TGGroupCallSpeakingSilenceTimeout = 2.0;
static const NSTimeInterval TGGroupCallSpeakingCutoffTimeout = 3.0;
static const float TGGroupCallSpeakingLevelThreshold = 0.1f;
static const NSTimeInterval TGGroupCallCheckInterval = 5.0;
static const NSTimeInterval TGGroupCallSpeakingUpdateInterval = 0.5;
static const NSTimeInterval TGGroupCallCurrentTimeRetryDelay = 1.0;
static const int32_t TGGroupCallMaxJoinAttempts = 3;
static const int32_t TGGroupCallParticipantsLimit = 100;

typedef NS_ENUM(int32_t, TGGroupCallAudioOutput) {
    TGGroupCallAudioOutputReceiver = 0,
    TGGroupCallAudioOutputSpeaker = 1,
    TGGroupCallAudioOutputExternal = 2
};

@interface TGGroupCallSessionState ()

- (instancetype)initWithPeerId:(int64_t)peerId info:(TGGroupCallInfo *)info myPeerId:(int64_t)myPeerId networkState:(TGGroupCallSessionNetworkState)networkState joinState:(TGGroupCallSessionJoinState)joinState isMuted:(bool)isMuted canUnmute:(bool)canUnmute raisedHand:(bool)raisedHand canManageCall:(bool)canManageCall isBroadcast:(bool)isBroadcast speakerEnabled:(bool)speakerEnabled participants:(TGGroupCallParticipantsState *)participants speakingPeerIds:(NSSet *)speakingPeerIds;

@end

@implementation TGGroupCallSessionState

- (instancetype)initWithPeerId:(int64_t)peerId info:(TGGroupCallInfo *)info myPeerId:(int64_t)myPeerId networkState:(TGGroupCallSessionNetworkState)networkState joinState:(TGGroupCallSessionJoinState)joinState isMuted:(bool)isMuted canUnmute:(bool)canUnmute raisedHand:(bool)raisedHand canManageCall:(bool)canManageCall isBroadcast:(bool)isBroadcast speakerEnabled:(bool)speakerEnabled participants:(TGGroupCallParticipantsState *)participants speakingPeerIds:(NSSet *)speakingPeerIds
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _info = info;
        _myPeerId = myPeerId;
        _networkState = networkState;
        _joinState = joinState;
        _isMuted = isMuted;
        _canUnmute = canUnmute;
        _raisedHand = raisedHand;
        _canManageCall = canManageCall;
        _isBroadcast = isBroadcast;
        _speakerEnabled = speakerEnabled;
        _participants = participants;
        _speakingPeerIds = speakingPeerIds ?: [NSSet set];
    }
    return self;
}

- (bool)isScheduled
{
    return _info.scheduleDate != 0;
}

@end

@interface TGGroupCallSession ()
{
    NSString *_inviteHash;
    int64_t _myPeerId;

    TGGroupCallInfo *_info;
    TGGroupCallParticipantsContext *_participantsContext;
    TGGroupCallParticipantsState *_participantsState;

    TGGroupCallContext *_context;
    uint32_t _ssrc;
    int32_t _joinGeneration;
    int32_t _joinAttempts;
    TGGroupCallSessionJoinState _joinState;
    TGGroupCallSessionNetworkState _networkState;
    TGGroupCallJoinConnectionMode _connectionMode;
    bool _isExternalStream;

    bool _isMuted;
    bool _canUnmute;
    bool _raisedHand;
    bool _canManageCall;
    bool _speakerEnabled;
    bool _wantsSpeaker;

    bool _started;
    bool _finished;

    NSMutableDictionary *_lastVoiceTimestamps;
    NSMutableDictionary *_lastLevelTimestamps;
    NSSet *_speakingPeerIds;
    NSMutableDictionary *_appliedVolumes;
    NSDictionary *_requestedVideoQualities;
    NSMutableArray *_messages;
    NSMutableDictionary *_videoViews;

    SVariable *_stateVariable;
    SPipe *_audioLevelsPipe;

    SMetaDisposable *_loadDisposable;
    SMetaDisposable *_joinDisposable;
    SMetaDisposable *_checkDisposable;
    SMetaDisposable *_currentTimeDisposable;
    SMetaDisposable *_editSelfDisposable;
    SMetaDisposable *_routeChangeDisposable;
    SDisposableSet *_actionsDisposable;
    NSMutableDictionary *_broadcastPartDisposables;

    STimer *_checkTimer;
    STimer *_speakingTimer;

    SMetaDisposable *_audioSessionDisposable;
}

@end

@implementation TGGroupCallSession

+ (SQueue *)audioQueue
{
    static SQueue *queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = [[SQueue alloc] init];
    });
    return queue;
}

+ (TGGroupCallAudioOutput)currentAudioOutput
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (iosMajorVersion() >= 6)
    {
        AVAudioSession *audioSession = [AVAudioSession sharedInstance];
        NSArray *outputs = audioSession.currentRoute.outputs;
        bool hasSpeaker = false;
        for (AVAudioSessionPortDescription *output in outputs)
        {
            if ([output.portType isEqualToString:AVAudioSessionPortBuiltInSpeaker])
                hasSpeaker = true;
            else if (![output.portType isEqualToString:AVAudioSessionPortBuiltInReceiver])
                return TGGroupCallAudioOutputExternal;
        }
        return hasSpeaker ? TGGroupCallAudioOutputSpeaker : TGGroupCallAudioOutputReceiver;
    }
#endif
    CFStringRef route = NULL;
    UInt32 routeSize = sizeof(route);
    if (AudioSessionGetProperty(kAudioSessionProperty_AudioRoute, &routeSize, &route) != noErr || route == NULL)
        return TGGroupCallAudioOutputReceiver;
    TGGroupCallAudioOutput result = TGGroupCallAudioOutputExternal;
    if (CFStringHasPrefix(route, CFSTR("Speaker")))
        result = TGGroupCallAudioOutputSpeaker;
    else if (CFStringHasPrefix(route, CFSTR("Receiver")))
        result = TGGroupCallAudioOutputReceiver;
    CFRelease(route);
    return result;
}

- (instancetype)initWithPeerId:(int64_t)peerId reference:(TGGroupCallReference *)reference joinAsPeerId:(int64_t)joinAsPeerId inviteHash:(NSString *)inviteHash
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _reference = reference;
        _inviteHash = inviteHash;
        _myPeerId = joinAsPeerId != 0 ? joinAsPeerId : TGPeerIdFromUserId(TGTelegraphInstance.clientUserId);
        _joinAsPeerId = _myPeerId;

        _isMuted = true;
        _canUnmute = true;
        _wantsSpeaker = true;

        _lastVoiceTimestamps = [[NSMutableDictionary alloc] init];
        _lastLevelTimestamps = [[NSMutableDictionary alloc] init];
        _speakingPeerIds = [NSSet set];
        _appliedVolumes = [[NSMutableDictionary alloc] init];
        _messages = [[NSMutableArray alloc] init];
        _videoViews = [[NSMutableDictionary alloc] init];
        _broadcastPartDisposables = [[NSMutableDictionary alloc] init];

        _stateVariable = [[SVariable alloc] init];
        _audioLevelsPipe = [[SPipe alloc] init];

        _loadDisposable = [[SMetaDisposable alloc] init];
        _joinDisposable = [[SMetaDisposable alloc] init];
        _checkDisposable = [[SMetaDisposable alloc] init];
        _currentTimeDisposable = [[SMetaDisposable alloc] init];
        _editSelfDisposable = [[SMetaDisposable alloc] init];
        _routeChangeDisposable = [[SMetaDisposable alloc] init];
        _actionsDisposable = [[SDisposableSet alloc] init];

        _participantsContext = [[TGGroupCallParticipantsContext alloc] initWithReference:reference myPeerId:_myPeerId sortAscending:true];
        __weak TGGroupCallSession *weakSelf = self;
        _participantsContext.stateUpdated = ^(TGGroupCallParticipantsState *state)
        {
            __strong TGGroupCallSession *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf participantsStateUpdated:state];
        };
        _participantsState = _participantsContext.state;
        _canManageCall = [self computeCanManageCall];

        [self updateState];
    }
    return self;
}

- (void)dealloc
{
    [_loadDisposable dispose];
    [_joinDisposable dispose];
    [_checkDisposable dispose];
    [_currentTimeDisposable dispose];
    [_editSelfDisposable dispose];
    [_routeChangeDisposable dispose];
    [_actionsDisposable dispose];
    for (id<SDisposable> disposable in [_broadcastPartDisposables allValues])
        [disposable dispose];
    [_checkTimer invalidate];
    [_speakingTimer invalidate];
    [_context stop];
    [_audioSessionDisposable dispose];
}

- (SSignal *)state
{
    return [_stateVariable signal];
}

- (SSignal *)audioLevels
{
    return _audioLevelsPipe.signalProducer();
}

- (bool)computeCanManageCall
{
    if (_info.isCreator)
        return true;
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:_peerId];
    if (conversation == nil)
        return false;
    if (TGPeerIdIsChannel(_peerId))
        return conversation.channelRole == TGChannelRoleCreator || conversation.channelAdminRights.canManageCalls;
    return conversation.isCreator || conversation.isAdmin;
}

- (void)updateState
{
    if (!_info.messagesEnabled || _joinState != TGGroupCallSessionJoinStateJoined)
        [_messages removeAllObjects];
    bool isBroadcast = _joinState == TGGroupCallSessionJoinStateJoined && _connectionMode == TGGroupCallJoinConnectionModeBroadcast;
    _currentState = [[TGGroupCallSessionState alloc] initWithPeerId:_peerId info:_info myPeerId:_myPeerId networkState:_networkState joinState:_joinState isMuted:_isMuted canUnmute:_canUnmute raisedHand:_raisedHand canManageCall:_canManageCall isBroadcast:isBroadcast speakerEnabled:_speakerEnabled participants:_participantsState speakingPeerIds:_speakingPeerIds];
    [_stateVariable set:[SSignal single:_currentState]];
}

- (NSString *)errorTypeForError:(id)error
{
    if ([error isKindOfClass:[NSString class]])
        return error;
    return [[TGTelegramNetworking instance] extractNetworkErrorType:error];
}

#pragma mark - Lifecycle

- (void)start
{
    if (_started)
        return;
    _started = true;

    __weak TGGroupCallSession *weakSelf = self;
    [_loadDisposable setDisposable:[[[TGGroupCallSignals groupCallWithReference:_reference limit:TGGroupCallParticipantsLimit] deliverOn:[SQueue mainQueue]] startWithNext:^(TGGroupCallFullInfo *fullInfo)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_finished)
            return;
        strongSelf->_info = fullInfo.info;
        strongSelf->_canManageCall = [strongSelf computeCanManageCall];
        [strongSelf->_participantsContext setSortAscending:fullInfo.info.joinDateAscending];
        [strongSelf->_participantsContext resetWithParticipants:fullInfo.participants.participants nextOffset:fullInfo.participants.nextOffset totalCount:fullInfo.participants.totalCount version:fullInfo.participants.version];
        if (fullInfo.info.scheduleDate == 0)
            [strongSelf join];
        [strongSelf updateState];
    } error:^(id error)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSString *errorType = [strongSelf errorTypeForError:error];
        if ([errorType isEqualToString:@"GROUPCALL_DISCARDED"])
            [strongSelf finishWithReason:TGGroupCallSessionEndReasonEnded errorType:nil];
        else
            [strongSelf finishWithReason:TGGroupCallSessionEndReasonFailed errorType:errorType];
    } completed:nil]];

    [self updateState];
}

- (void)join
{
    if (_finished || _joinState != TGGroupCallSessionJoinStateNone)
        return;

    _joinState = TGGroupCallSessionJoinStateJoining;
    _networkState = TGGroupCallSessionNetworkStateConnecting;
    int32_t generation = ++_joinGeneration;

    [self acquireAudioSession];

    TGGroupCallContext *context = [[TGGroupCallContext alloc] init];
    _context = context;
    [_appliedVolumes removeAllObjects];
    [self attachContext:context generation:generation];
    [context setIsMuted:_isMuted];

    bool muted = _isMuted;
    __weak TGGroupCallSession *weakSelf = self;
    [context emitJoinPayload:^(NSString *payload, uint32_t ssrc)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_finished || strongSelf->_joinGeneration != generation)
            return;
        strongSelf->_ssrc = ssrc;
        [strongSelf->_joinDisposable setDisposable:[[[TGGroupCallSignals joinGroupCallWithReference:strongSelf->_reference joinAsPeerId:strongSelf->_myPeerId muted:muted inviteHash:strongSelf->_inviteHash payload:payload] deliverOn:[SQueue mainQueue]] startWithNext:^(TGGroupCallJoinResult *result)
        {
            __strong TGGroupCallSession *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_joinGeneration == generation)
                [strongSelf handleJoinResult:result];
        } error:^(id error)
        {
            __strong TGGroupCallSession *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_joinGeneration == generation)
                [strongSelf handleJoinError:error];
        } completed:nil]];
    }];

    [self updateState];
}

- (void)attachContext:(TGGroupCallContext *)context generation:(int32_t)generation
{
    __weak TGGroupCallSession *weakSelf = self;
    context.networkStateChanged = ^(bool isConnected, __unused bool isTransitioningFromBroadcastToRtc)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_joinGeneration != generation)
            return;
        TGGroupCallSessionNetworkState networkState = isConnected ? TGGroupCallSessionNetworkStateConnected : TGGroupCallSessionNetworkStateConnecting;
        if (strongSelf->_networkState != networkState)
        {
            strongSelf->_networkState = networkState;
            [strongSelf updateState];
        }
    };
    context.audioLevelsUpdated = ^(NSArray *levels)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_joinGeneration == generation)
            [strongSelf handleAudioLevels:levels];
    };
    context.broadcastPartRequested = ^(int64_t timestampMilliseconds, int64_t durationMilliseconds)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_joinGeneration == generation)
            [strongSelf requestBroadcastPartWithTimestamp:timestampMilliseconds duration:durationMilliseconds];
    };
    context.currentTimeRequested = ^
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_joinGeneration == generation)
            [strongSelf requestCurrentTime];
    };
    context.rejoinNeeded = ^
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_joinGeneration == generation)
            [strongSelf rejoin];
    };
}

- (void)handleJoinResult:(TGGroupCallJoinResult *)result
{
    if (_finished)
        return;

    _joinAttempts = 0;
    _info = result.info.isMin ? [result.info infoByMergingMinInfo:_info] : result.info;
    _canManageCall = [self computeCanManageCall];
    _connectionMode = result.connectionMode;
    _isExternalStream = result.isExternalStream;
    _joinState = TGGroupCallSessionJoinStateJoined;

    if (result.connectionMode == TGGroupCallJoinConnectionModeRtc)
    {
        [_context setConnectionMode:TGGroupCallConnectionModeRtc keepBroadcastConnectedIfWasEnabled:true];
        [_context setJoinResponsePayload:result.params];
    }
    else
        [_context setConnectionMode:TGGroupCallConnectionModeBroadcast keepBroadcastConnectedIfWasEnabled:false];

    if (_info.joinMuted && !_canManageCall && _isMuted)
        _canUnmute = false;

    if (!_info.isStream)
    {
        TGGroupCallParticipant *existing = [_participantsState participantWithPeerId:_myPeerId];
        int32_t joinDate = existing != nil && existing.ssrc == _ssrc ? existing.joinDate : (int32_t)[[TGTelegramNetworking instance] globalTime];
        TGGroupCallParticipant *localParticipant = [TGGroupCallParticipant localParticipantWithPeerId:_myPeerId ssrc:_ssrc joinDate:joinDate muted:_isMuted canSelfUnmute:_canUnmute raiseHandRating:existing.raiseHandRating];
        [_participantsContext updateLocalParticipant:existing != nil ? [localParticipant participantByMergingLocalStateFrom:existing] : localParticipant];
    }

    for (NSString *endpointId in [_videoViews allKeys])
        [_context setVideoView:_videoViews[endpointId] forEndpointId:endpointId];

    [self startTimers];
    [self updateVideoRequests];
    [self updateState];
}

- (void)handleJoinError:(id)error
{
    NSString *errorType = [self errorTypeForError:error];
    if ([errorType isEqualToString:@"GROUPCALL_SSRC_DUPLICATE_MUCH"] && _joinAttempts < TGGroupCallMaxJoinAttempts)
    {
        _joinAttempts++;
        [self stopContext];
        _joinState = TGGroupCallSessionJoinStateNone;
        [self join];
        return;
    }
    if ([errorType isEqualToString:@"GROUPCALL_INVALID"])
        [self finishWithReason:TGGroupCallSessionEndReasonEnded errorType:nil];
    else
        [self finishWithReason:TGGroupCallSessionEndReasonFailed errorType:errorType];
}

- (void)rejoin
{
    if (_finished || _joinState != TGGroupCallSessionJoinStateJoined)
        return;
    [self stopContext];
    _joinState = TGGroupCallSessionJoinStateNone;
    [self join];
}

- (void)rejoinAsPeerId:(int64_t)peerId
{
    if (_finished || peerId == 0 || peerId == _myPeerId)
        return;
    if (_joinState == TGGroupCallSessionJoinStateJoined)
        [_actionsDisposable add:[[TGGroupCallSignals leaveGroupCallWithReference:_reference source:_ssrc] startWithNext:nil]];
    [_participantsContext removeParticipantWithPeerId:_myPeerId];
    _myPeerId = peerId;
    _joinAsPeerId = peerId;
    _isMuted = true;
    _canUnmute = true;
    _raisedHand = false;
    [_participantsContext setMyPeerId:peerId];
    [self stopContext];
    _joinState = TGGroupCallSessionJoinStateNone;
    if (_info != nil && _info.scheduleDate == 0)
        [self join];
    [self updateState];
}

- (void)stopContext
{
    _joinGeneration++;
    [_joinDisposable setDisposable:nil];
    [_currentTimeDisposable setDisposable:nil];
    for (id<SDisposable> disposable in [_broadcastPartDisposables allValues])
        [disposable dispose];
    [_broadcastPartDisposables removeAllObjects];
    [_checkTimer invalidate];
    _checkTimer = nil;
    [_context stop];
    _context = nil;
    _networkState = TGGroupCallSessionNetworkStateConnecting;
}

- (void)leave
{
    if (_finished)
        return;
    if (_joinState == TGGroupCallSessionJoinStateJoined)
        [[TGGroupCallSignals leaveGroupCallWithReference:_reference source:_ssrc] startWithNext:nil];
    [self finishWithReason:TGGroupCallSessionEndReasonLeft errorType:nil];
}

- (void)endForAll
{
    if (_finished)
        return;
    [[TGGroupCallSignals discardGroupCallWithReference:_reference] startWithNext:nil];
    [self finishWithReason:TGGroupCallSessionEndReasonEnded errorType:nil];
}

- (void)finishWithReason:(TGGroupCallSessionEndReason)reason errorType:(NSString *)errorType
{
    if (_finished)
        return;
    _finished = true;

    [_loadDisposable dispose];
    [_editSelfDisposable dispose];
    [_routeChangeDisposable dispose];
    [_checkDisposable dispose];
    [self stopContext];
    [_speakingTimer invalidate];
    _speakingTimer = nil;
    [_audioSessionDisposable dispose];
    _audioSessionDisposable = nil;

    _joinState = TGGroupCallSessionJoinStateNone;
    _speakingPeerIds = [NSSet set];
    [self updateState];

    if (_ended != nil)
        _ended(reason, errorType);
}

#pragma mark - Timers

- (void)startTimers
{
    __weak TGGroupCallSession *weakSelf = self;

    [_checkTimer invalidate];
    _checkTimer = nil;
    if (_connectionMode == TGGroupCallJoinConnectionModeRtc)
    {
        _checkTimer = [[STimer alloc] initWithTimeout:TGGroupCallCheckInterval repeat:true completion:^
        {
            __strong TGGroupCallSession *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf checkCall];
        } queue:[SQueue mainQueue]];
        [_checkTimer start];
    }

    if (_speakingTimer == nil)
    {
        _speakingTimer = [[STimer alloc] initWithTimeout:TGGroupCallSpeakingUpdateInterval repeat:true completion:^
        {
            __strong TGGroupCallSession *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf updateSpeakingPeersWithTimestamp:CFAbsoluteTimeGetCurrent()];
        } queue:[SQueue mainQueue]];
        [_speakingTimer start];
    }
}

- (void)checkCall
{
    if (_finished || _joinState != TGGroupCallSessionJoinStateJoined || _ssrc == 0)
        return;
    uint32_t ssrc = _ssrc;
    int32_t generation = _joinGeneration;
    __weak TGGroupCallSession *weakSelf = self;
    [_checkDisposable setDisposable:[[[TGGroupCallSignals checkGroupCallWithReference:_reference sources:@[@(ssrc)]] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *validSources)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_joinGeneration != generation || strongSelf->_ssrc != ssrc)
            return;
        if (![validSources containsObject:@(ssrc)])
            [strongSelf rejoin];
    } error:^(id error)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_joinGeneration != generation)
            return;
        NSString *errorType = [strongSelf errorTypeForError:error];
        if ([errorType isEqualToString:@"GROUPCALL_JOIN_MISSING"])
            [strongSelf rejoin];
        else if ([errorType isEqualToString:@"GROUPCALL_INVALID"] || [errorType isEqualToString:@"GROUPCALL_FORBIDDEN"])
            [strongSelf finishWithReason:TGGroupCallSessionEndReasonEnded errorType:nil];
    } completed:nil]];
}

#pragma mark - Audio session

- (void)acquireAudioSession
{
    if (_audioSessionDisposable != nil)
        return;

    SMetaDisposable *audioSessionDisposable = [[SMetaDisposable alloc] init];
    _audioSessionDisposable = audioSessionDisposable;
    bool wantsSpeaker = _wantsSpeaker;
    __weak TGGroupCallSession *weakSelf = self;
    [[TGGroupCallSession audioQueue] dispatch:^
    {
        id<SDisposable> session = [[TGAudioSessionManager instance] requestSessionWithType:TGAudioSessionTypeCall interrupted:^{}];
        [audioSessionDisposable setDisposable:session];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
        if (iosMajorVersion() >= 6)
            [[AVAudioSession sharedInstance] setPreferredIOBufferDuration:[TGAudioSessionManager callPreferredIOBufferDuration] error:NULL];
        else
#endif
        {
            Float32 duration = (Float32)[TGAudioSessionManager callPreferredIOBufferDuration];
            AudioSessionSetProperty(kAudioSessionProperty_PreferredHardwareIOBufferDuration, sizeof(duration), &duration);
        }
        [TGGroupCallSession applyWantsSpeaker:wantsSpeaker session:weakSelf];
    }];

    [_routeChangeDisposable setDisposable:[[[TGAudioSessionManager routeChange] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_finished)
            return;
        bool currentWantsSpeaker = strongSelf->_wantsSpeaker;
        [[TGGroupCallSession audioQueue] dispatch:^
        {
            [TGGroupCallSession applyWantsSpeaker:currentWantsSpeaker session:weakSelf];
        }];
    }]];
}

+ (void)applyWantsSpeaker:(bool)wantsSpeaker session:(TGGroupCallSession *)session
{
    TGGroupCallAudioOutput output = [self currentAudioOutput];
    if (wantsSpeaker && output == TGGroupCallAudioOutputReceiver)
    {
        [[TGAudioSessionManager instance] applyRoute:[TGAudioRoute routeForSpeaker]];
        output = [self currentAudioOutput];
    }
    else if (!wantsSpeaker && output == TGGroupCallAudioOutputSpeaker)
    {
        [[TGAudioSessionManager instance] applyRoute:[TGAudioRoute routeForBuiltIn:false]];
        output = [self currentAudioOutput];
    }
    bool speakerEnabled = output == TGGroupCallAudioOutputSpeaker;
    __weak TGGroupCallSession *weakSession = session;
    TGDispatchOnMainThread(^
    {
        __strong TGGroupCallSession *strongSession = weakSession;
        if (strongSession != nil && strongSession->_speakerEnabled != speakerEnabled)
        {
            strongSession->_speakerEnabled = speakerEnabled;
            [strongSession updateState];
        }
    });
}

- (void)toggleSpeaker
{
    _wantsSpeaker = !_speakerEnabled;
    bool wantsSpeaker = _wantsSpeaker;
    __weak TGGroupCallSession *weakSelf = self;
    [[TGGroupCallSession audioQueue] dispatch:^
    {
        TGGroupCallAudioOutput output = [TGGroupCallSession currentAudioOutput];
        if (output == TGGroupCallAudioOutputExternal && wantsSpeaker)
            [[TGAudioSessionManager instance] applyRoute:[TGAudioRoute routeForSpeaker]];
        else if (output == TGGroupCallAudioOutputSpeaker && !wantsSpeaker)
            [[TGAudioSessionManager instance] applyRoute:[TGAudioRoute routeForBuiltIn:false]];
        [TGGroupCallSession applyWantsSpeaker:wantsSpeaker session:weakSelf];
    }];
}

#pragma mark - Media

- (void)handleAudioLevels:(NSArray *)levels
{
    CFAbsoluteTime timestamp = CFAbsoluteTimeGetCurrent();
    NSMutableDictionary *levelsByPeerId = [[NSMutableDictionary alloc] init];
    NSMutableSet *missingSsrcs = nil;
    for (TGGroupCallAudioLevel *level in levels)
    {
        int64_t peerId = 0;
        if (level.ssrc == 0)
        {
            if (_isMuted)
                continue;
            peerId = _myPeerId;
        }
        else
        {
            TGGroupCallParticipant *participant = [_participantsState participantWithSsrc:level.ssrc];
            if (participant == nil)
            {
                if (missingSsrcs == nil)
                    missingSsrcs = [[NSMutableSet alloc] init];
                [missingSsrcs addObject:@(level.ssrc)];
                continue;
            }
            peerId = participant.peerId;
        }
        NSNumber *key = @(peerId);
        levelsByPeerId[key] = @(level.level);
        _lastLevelTimestamps[key] = @(timestamp);
        if (level.level > TGGroupCallSpeakingLevelThreshold && level.hasVoice)
            _lastVoiceTimestamps[key] = @(timestamp);
    }
    if (missingSsrcs.count != 0)
        [_participantsContext ensureHaveParticipantsWithSsrcs:missingSsrcs];
    _audioLevelsPipe.sink(levelsByPeerId);
    [self updateSpeakingPeersWithTimestamp:timestamp];
}

- (void)updateSpeakingPeersWithTimestamp:(CFAbsoluteTime)timestamp
{
    NSMutableSet *speakingPeerIds = [[NSMutableSet alloc] init];
    for (NSNumber *peerId in [_lastVoiceTimestamps allKeys])
    {
        double lastVoice = [_lastVoiceTimestamps[peerId] doubleValue];
        double lastLevel = [_lastLevelTimestamps[peerId] doubleValue];
        bool isMuted = [peerId longLongValue] == _myPeerId ? _isMuted : [[_participantsState participantWithPeerId:[peerId longLongValue]] isMutedState];
        if (!isMuted && timestamp - lastVoice < TGGroupCallSpeakingSilenceTimeout && timestamp - lastLevel < TGGroupCallSpeakingCutoffTimeout)
            [speakingPeerIds addObject:peerId];
        else
        {
            [_lastVoiceTimestamps removeObjectForKey:peerId];
            [_lastLevelTimestamps removeObjectForKey:peerId];
        }
    }
    if (![speakingPeerIds isEqualToSet:_speakingPeerIds])
    {
        _speakingPeerIds = speakingPeerIds;
        [_participantsContext reportSpeakingPeerIds:speakingPeerIds];
        [self updateState];
    }
}

- (void)requestBroadcastPartWithTimestamp:(int64_t)timestampMilliseconds duration:(int64_t)durationMilliseconds
{
    NSNumber *key = @(timestampMilliseconds);
    if (_broadcastPartDisposables[key] != nil)
        return;
    int32_t datacenterId = _info.streamDcId != 0 ? _info.streamDcId : (int32_t)[[TGTelegramNetworking instance] masterDatacenterId];
    int32_t generation = _joinGeneration;
    __weak TGGroupCallSession *weakSelf = self;
    SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
    _broadcastPartDisposables[key] = disposable;
    [disposable setDisposable:[[[TGGroupCallSignals streamPartWithReference:_reference datacenterId:datacenterId timestampMilliseconds:timestampMilliseconds durationMilliseconds:durationMilliseconds] deliverOn:[SQueue mainQueue]] startWithNext:^(TGGroupCallStreamPart *part)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_joinGeneration != generation)
            return;
        [strongSelf->_broadcastPartDisposables removeObjectForKey:key];
        [strongSelf->_context handleBroadcastPartWithTimestamp:timestampMilliseconds status:part.status data:part.data];
        if (part.status == TGGroupCallBroadcastPartStatusRejoinNeeded)
            [strongSelf rejoin];
    } error:^(__unused id error)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_joinGeneration != generation)
            return;
        [strongSelf->_broadcastPartDisposables removeObjectForKey:key];
        [strongSelf->_context handleBroadcastPartWithTimestamp:timestampMilliseconds status:TGGroupCallBroadcastPartStatusResyncNeeded data:nil];
    } completed:nil]];
}

- (void)requestCurrentTime
{
    if (!_isExternalStream)
    {
        [_context handleCurrentTime:(int64_t)([[TGTelegramNetworking instance] globalTime] * 1000.0)];
        return;
    }

    int32_t generation = _joinGeneration;
    __weak TGGroupCallSession *weakSelf = self;
    [_currentTimeDisposable setDisposable:[[[TGGroupCallSignals streamChannelsWithReference:_reference] deliverOn:[SQueue mainQueue]] startWithNext:^(TLphone_GroupCallStreamChannels *result)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_joinGeneration != generation)
            return;
        int64_t timestamp = 0;
        if ([result isKindOfClass:[TLphone_GroupCallStreamChannels class]])
        {
            for (TLGroupCallStreamChannel *channel in result.channels)
            {
                if ([channel isKindOfClass:[TLGroupCallStreamChannel class]])
                    timestamp = MAX(timestamp, channel.last_timestamp_ms);
            }
        }
        if (timestamp != 0)
            [strongSelf->_context handleCurrentTime:timestamp];
        else
            [strongSelf scheduleCurrentTimeRetryWithGeneration:generation];
    } error:^(__unused id error)
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_joinGeneration == generation)
            [strongSelf scheduleCurrentTimeRetryWithGeneration:generation];
    } completed:nil]];
}

- (void)scheduleCurrentTimeRetryWithGeneration:(int32_t)generation
{
    __weak TGGroupCallSession *weakSelf = self;
    TGDispatchAfter(TGGroupCallCurrentTimeRetryDelay, dispatch_get_main_queue(), ^
    {
        __strong TGGroupCallSession *strongSelf = weakSelf;
        if (strongSelf != nil && !strongSelf->_finished && strongSelf->_joinGeneration == generation)
            [strongSelf requestCurrentTime];
    });
}

#pragma mark - Participants

- (void)participantsStateUpdated:(TGGroupCallParticipantsState *)state
{
    _participantsState = state;
    [self applyVolumes];
    [self updateVideoRequests];
    [self updateState];
}

- (void)applyVolumes
{
    if (_context == nil)
        return;
    for (TGGroupCallParticipant *participant in _participantsState.participants)
    {
        if (participant.ssrc == 0 || participant.peerId == _myPeerId)
            continue;
        NSNumber *key = @(participant.ssrc);
        double volume = [participant effectiveVolume];
        NSNumber *applied = _appliedVolumes[key];
        if (applied == nil && ABS(volume - 1.0) < DBL_EPSILON)
            continue;
        if (applied != nil && ABS([applied doubleValue] - volume) < DBL_EPSILON)
            continue;
        _appliedVolumes[key] = @(volume);
        [_context setVolume:volume forSsrc:participant.ssrc];
    }
}

- (void)applySelfParticipant:(TGGroupCallParticipant *)participant
{
    bool canUnmute = !participant.muted || participant.canSelfUnmute;
    if (!canUnmute && !_isMuted)
    {
        _isMuted = true;
        [_context setIsMuted:true];
    }
    _canUnmute = canUnmute;
    _raisedHand = [participant hasRaisedHand];
}

- (void)handleParticipants:(NSArray *)participants version:(int32_t)version
{
    if (_finished)
        return;
    for (TGGroupCallParticipant *participant in participants)
    {
        if (participant.peerId != _myPeerId)
            continue;
        if (participant.left)
        {
            if (_joinState == TGGroupCallSessionJoinStateJoined && participant.ssrc == _ssrc)
            {
                [self finishWithReason:TGGroupCallSessionEndReasonKicked errorType:nil];
                return;
            }
        }
        else if (_joinState != TGGroupCallSessionJoinStateNone && participant.ssrc == _ssrc)
            [self applySelfParticipant:participant];
    }
    [_participantsContext addParticipantsUpdate:participants version:version];
    [self updateState];
}

- (void)handleGroupCallInfo:(TGGroupCallInfo *)info
{
    if (_finished || info.callId != _reference.callId)
        return;
    bool wasScheduled = _info != nil && _info.scheduleDate != 0;
    _info = info.isMin ? [info infoByMergingMinInfo:_info] : info;
    _canManageCall = [self computeCanManageCall];
    [_participantsContext setSortAscending:_info.joinDateAscending];
    [_participantsContext setTotalCount:_info.participantsCount];
    if (wasScheduled && _info.scheduleDate == 0 && _joinState == TGGroupCallSessionJoinStateNone)
        [self join];
    [self updateState];
}

- (void)handleGroupCallDiscarded
{
    [self finishWithReason:TGGroupCallSessionEndReasonEnded errorType:nil];
}

- (void)loadMoreParticipants
{
    [_participantsContext loadMore];
}

#pragma mark - Actions

- (void)setMuted:(bool)muted
{
    if (_finished || _isMuted == muted)
        return;
    if (!muted && !_canUnmute)
        return;
    _isMuted = muted;
    [_context setIsMuted:muted];
    if (muted)
    {
        [_lastVoiceTimestamps removeObjectForKey:@(_myPeerId)];
        [self updateSpeakingPeersWithTimestamp:CFAbsoluteTimeGetCurrent()];
    }

    if (_joinState == TGGroupCallSessionJoinStateJoined)
    {
        TGGroupCallParticipant *participant = [_participantsState participantWithPeerId:_myPeerId];
        if (participant != nil)
            [_participantsContext updateLocalParticipant:[participant participantByUpdatingMuted:muted canSelfUnmute:true mutedByYou:false]];
        [_editSelfDisposable setDisposable:[[TGGroupCallSignals editParticipantWithReference:_reference peerId:_myPeerId muted:@(muted) volume:nil raiseHand:nil] startWithNext:nil]];
    }
    [self updateState];
}

- (void)toggleMute
{
    [self setMuted:!_isMuted];
}

- (void)raiseHand
{
    if (_finished || _canUnmute || _raisedHand || _joinState != TGGroupCallSessionJoinStateJoined)
        return;
    _raisedHand = true;
    [_actionsDisposable add:[[TGGroupCallSignals editParticipantWithReference:_reference peerId:_myPeerId muted:nil volume:nil raiseHand:@true] startWithNext:nil]];
    [self updateState];
}

- (void)lowerHand
{
    if (_finished || !_raisedHand || _joinState != TGGroupCallSessionJoinStateJoined)
        return;
    _raisedHand = false;
    TGGroupCallParticipant *participant = [_participantsState participantWithPeerId:_myPeerId];
    if (participant != nil)
        [_participantsContext updateLocalParticipant:[participant participantByUpdatingRaiseHandRating:0]];
    [_actionsDisposable add:[[TGGroupCallSignals editParticipantWithReference:_reference peerId:_myPeerId muted:nil volume:nil raiseHand:@false] startWithNext:nil]];
    [self updateState];
}

- (void)previewVolume:(int32_t)volume forPeerId:(int64_t)peerId
{
    TGGroupCallParticipant *participant = [_participantsState participantWithPeerId:peerId];
    if (!_context || !participant.ssrc || peerId == _myPeerId) return;
    double level = participant.mutedByYou ? 0.0 : MAX(0, MIN(volume, 20000)) / 10000.0;
    _appliedVolumes[@(participant.ssrc)] = @(level);
    [_context setVolume:level forSsrc:participant.ssrc];
}

- (void)setVolume:(int32_t)volume forPeerId:(int64_t)peerId
{
    TGGroupCallParticipant *participant = [_participantsState participantWithPeerId:peerId];
    if (participant == nil || peerId == _myPeerId)
        return;
    [_participantsContext updateLocalParticipant:[participant participantByUpdatingVolume:volume]];
    [_actionsDisposable add:[[TGGroupCallSignals editParticipantWithReference:_reference peerId:peerId muted:nil volume:@(volume) raiseHand:nil] startWithNext:nil]];
}

- (void)setParticipantMuted:(bool)muted peerId:(int64_t)peerId
{
    TGGroupCallParticipant *participant = [_participantsState participantWithPeerId:peerId];
    if (participant == nil || peerId == _myPeerId)
        return;
    TGGroupCallParticipant *updated = nil;
    if (_canManageCall)
        updated = [participant participantByUpdatingMuted:true canSelfUnmute:!muted mutedByYou:participant.mutedByYou];
    else
        updated = [participant participantByUpdatingMuted:participant.muted canSelfUnmute:participant.canSelfUnmute mutedByYou:muted];
    if (_canManageCall && !muted)
        updated = [updated participantByUpdatingRaiseHandRating:0];
    [_participantsContext updateLocalParticipant:updated];
    [_actionsDisposable add:[[TGGroupCallSignals editParticipantWithReference:_reference peerId:peerId muted:@(muted) volume:nil raiseHand:nil] startWithNext:nil]];
}

- (void)setJoinMuted:(bool)joinMuted
{
    if (!_canManageCall)
        return;
    [_actionsDisposable add:[[TGGroupCallSignals toggleJoinMutedWithReference:_reference joinMuted:joinMuted] startWithNext:nil]];
}

- (void)editTitle:(NSString *)title
{
    if (!_canManageCall)
        return;
    [_actionsDisposable add:[[TGGroupCallSignals editTitleWithReference:_reference title:title ?: @""] startWithNext:nil]];
}

- (void)toggleScheduledSubscription
{
    if (_info == nil || _info.scheduleDate == 0)
        return;
    [_actionsDisposable add:[[TGGroupCallSignals toggleStartSubscriptionWithReference:_reference subscribed:!_info.scheduleStartSubscribed] startWithNext:nil]];
}

- (void)startScheduledCall
{
    if (!_canManageCall || _info == nil || _info.scheduleDate == 0)
        return;
    [_actionsDisposable add:[[TGGroupCallSignals startScheduledGroupCallWithReference:_reference] startWithNext:nil]];
}

- (void)inviteUserIds:(NSArray *)userIds
{
    if (userIds.count == 0)
        return;
    [_actionsDisposable add:[[TGGroupCallSignals inviteUserIds:userIds reference:_reference] startWithNext:nil]];
}

- (NSArray *)liveMessages
{
    return [_messages copy];
}

- (void)removeMessageIds:(NSArray *)ids
{
    NSUInteger count = _messages.count;
    for (NSInteger i = (NSInteger)count - 1; i >= 0; i--)
        if ([ids containsObject:_messages[i][@"id"]])
            [_messages removeObjectAtIndex:i];
    if (count != _messages.count)
        [[NSNotificationCenter defaultCenter] postNotificationName:@"TGGroupCallMessagesChanged" object:self];
}

- (void)receiveMessage:(NSString *)text messageId:(int32_t)messageId fromPeerId:(int64_t)peerId date:(int32_t)date
{
    if (!_info.messagesEnabled || _joinState != TGGroupCallSessionJoinStateJoined || !peerId || !text.length) return;
    NSTimeInterval ttl = TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"group_call_message_ttl", 10);
    NSTimeInterval remaining = MIN(ttl, date + ttl - [[TGTelegramNetworking instance] approximateRemoteTime]);
    if (remaining <= 0.0) return;
    for (NSDictionary *entry in _messages)
        if ([entry[@"id"] intValue] == messageId) return;
    if (_messages.count >= 20) [_messages removeObjectAtIndex:0];
    [_messages addObject:@{@"id": @(messageId), @"peer": @(peerId), @"text": text}];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"TGGroupCallMessagesChanged" object:self];
    __weak TGGroupCallSession *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(remaining * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
    {
        [weakSelf removeMessageIds:@[@(messageId)]];
    });
}

#pragma mark - Video

- (void)setRequestedVideoEndpoints:(NSDictionary *)qualityByEndpointId
{
    _requestedVideoQualities = qualityByEndpointId;
    [self updateVideoRequests];
}

- (void)updateVideoRequests
{
    if (_context == nil || _joinState != TGGroupCallSessionJoinStateJoined || _connectionMode != TGGroupCallJoinConnectionModeRtc || ![TGGroupCallContext supportsVideo])
        return;
    NSMutableArray *requests = [[NSMutableArray alloc] init];
    for (TGGroupCallParticipant *participant in _participantsState.participants)
    {
        if (participant.peerId == _myPeerId)
            continue;
        for (TGGroupCallVideoDescription *description in @[participant.video ?: [NSNull null], participant.presentation ?: [NSNull null]])
        {
            if (![description isKindOfClass:[TGGroupCallVideoDescription class]] || description.isPaused || description.endpointId.length == 0)
                continue;
            NSNumber *quality = _requestedVideoQualities[description.endpointId];
            if (quality == nil)
                continue;
            TGGroupCallVideoQuality maxQuality = (TGGroupCallVideoQuality)[quality intValue];
            [requests addObject:[[TGGroupCallVideoChannelRequest alloc] initWithEndpointId:description.endpointId sourceGroups:description.sourceGroups minQuality:TGGroupCallVideoQualityThumbnail maxQuality:maxQuality]];
        }
    }
    [_context setRequestedVideoChannels:requests];
}

- (void)setVideoView:(TGCallVideoView *)videoView forEndpointId:(NSString *)endpointId
{
    if (endpointId.length == 0)
        return;
    if (videoView != nil)
        _videoViews[endpointId] = videoView;
    else
        [_videoViews removeObjectForKey:endpointId];
    [_context setVideoView:videoView forEndpointId:endpointId];
}

@end
