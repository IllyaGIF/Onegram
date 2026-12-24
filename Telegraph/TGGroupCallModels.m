#import "TGGroupCallModels.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGConversation+Telegraph.h"
#import "TL/TLMetaScheme.h"

int64_t TGGroupCallPeerIdFromTLPeer(TLPeer *peer)
{
    return TGPeerIdFromTelegraphPeer(peer);
}

@implementation TGGroupCallReference

- (instancetype)initWithCallId:(int64_t)callId accessHash:(int64_t)accessHash
{
    self = [super init];
    if (self != nil)
    {
        _callId = callId;
        _accessHash = accessHash;
    }
    return self;
}

+ (instancetype)referenceWithInputGroupCall:(TLInputGroupCall *)inputGroupCall
{
    if (![inputGroupCall isKindOfClass:[TLInputGroupCall$inputGroupCall class]])
        return nil;
    TLInputGroupCall$inputGroupCall *concreteCall = (TLInputGroupCall$inputGroupCall *)inputGroupCall;
    return [[TGGroupCallReference alloc] initWithCallId:concreteCall.n_id accessHash:concreteCall.access_hash];
}

- (TLInputGroupCall *)inputGroupCall
{
    TLInputGroupCall$inputGroupCall *inputGroupCall = [[TLInputGroupCall$inputGroupCall alloc] init];
    inputGroupCall.n_id = _callId;
    inputGroupCall.access_hash = _accessHash;
    return inputGroupCall;
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    return self;
}

- (BOOL)isEqual:(id)object
{
    return [object isKindOfClass:[TGGroupCallReference class]] && ((TGGroupCallReference *)object)->_callId == _callId;
}

- (NSUInteger)hash
{
    return (NSUInteger)(_callId ^ (_callId >> 32));
}

@end

@implementation TGGroupCallInfo

+ (instancetype)infoWithGroupCall:(TLGroupCall *)groupCall
{
    if (![groupCall isKindOfClass:[TLGroupCall$groupCall class]])
        return nil;
    TLGroupCall$groupCall *call = (TLGroupCall$groupCall *)groupCall;
    TGGroupCallInfo *info = [[TGGroupCallInfo alloc] init];
    int32_t flags = call.flags;
    info->_callId = call.n_id;
    info->_accessHash = call.access_hash;
    info->_participantsCount = call.participants_count;
    info->_title = (flags & (1 << 3)) ? call.title : nil;
    info->_streamDcId = (flags & (1 << 4)) ? call.stream_dc_id : 0;
    info->_recordStartDate = (flags & (1 << 5)) ? call.record_start_date : 0;
    info->_scheduleDate = (flags & (1 << 7)) ? call.schedule_date : 0;
    info->_unmutedVideoCount = (flags & (1 << 10)) ? call.unmuted_video_count : 0;
    info->_unmutedVideoLimit = call.unmuted_video_limit;
    info->_version = call.version;
    info->_inviteLink = (flags & (1 << 16)) ? call.invite_link : nil;
    info->_joinMuted = (flags & (1 << 1)) != 0;
    info->_canChangeJoinMuted = (flags & (1 << 2)) != 0;
    info->_joinDateAscending = (flags & (1 << 6)) != 0;
    info->_scheduleStartSubscribed = (flags & (1 << 8)) != 0;
    info->_canStartVideo = (flags & (1 << 9)) != 0;
    info->_recordVideoActive = (flags & (1 << 11)) != 0;
    info->_isStream = (flags & (1 << 12)) != 0;
    info->_listenersHidden = (flags & (1 << 13)) != 0;
    info->_canChangeMessagesEnabled = (flags & (1 << 18)) != 0 && (flags & (1 << 14)) == 0;
    info->_messagesEnabled = (flags & (1 << 17)) != 0 && (flags & (1 << 14)) == 0;
    info->_paidMessagesOnly = (flags & (1 << 20)) != 0 && call.send_paid_messages_stars > 0;
    info->_isCreator = (flags & (1 << 15)) != 0;
    info->_isMin = (flags & (1 << 19)) != 0;
    return info;
}

- (TGGroupCallReference *)reference
{
    return [[TGGroupCallReference alloc] initWithCallId:_callId accessHash:_accessHash];
}

- (instancetype)infoByMergingMinInfo:(TGGroupCallInfo *)previous
{
    if (!_isMin || previous == nil)
        return self;
    TGGroupCallInfo *info = [[TGGroupCallInfo alloc] init];
    info->_callId = _callId;
    info->_accessHash = _accessHash;
    info->_participantsCount = _participantsCount;
    info->_title = _title;
    info->_streamDcId = _streamDcId != 0 ? _streamDcId : previous->_streamDcId;
    info->_recordStartDate = _recordStartDate;
    info->_scheduleDate = _scheduleDate;
    info->_unmutedVideoCount = _unmutedVideoCount;
    info->_unmutedVideoLimit = _unmutedVideoLimit;
    info->_version = _version;
    info->_inviteLink = _inviteLink != nil ? _inviteLink : previous->_inviteLink;
    info->_joinMuted = _joinMuted;
    info->_canChangeJoinMuted = previous->_canChangeJoinMuted;
    info->_joinDateAscending = _joinDateAscending;
    info->_scheduleStartSubscribed = previous->_scheduleStartSubscribed;
    info->_canStartVideo = previous->_canStartVideo;
    info->_recordVideoActive = _recordVideoActive;
    info->_isStream = _isStream;
    info->_listenersHidden = _listenersHidden;
    info->_canChangeMessagesEnabled = previous->_canChangeMessagesEnabled;
    info->_messagesEnabled = _messagesEnabled;
    info->_paidMessagesOnly = _paidMessagesOnly;
    info->_isCreator = previous->_isCreator;
    info->_isMin = false;
    return info;
}

@end

@implementation TGGroupCallSourceGroup

- (instancetype)initWithSemantics:(NSString *)semantics sources:(NSArray *)sources
{
    self = [super init];
    if (self != nil)
    {
        _semantics = semantics ?: @"";
        _sources = sources ?: @[];
    }
    return self;
}

@end

@implementation TGGroupCallVideoDescription

+ (instancetype)descriptionWithVideo:(TLGroupCallParticipantVideo *)video
{
    if (video == nil || video.endpoint.length == 0)
        return nil;
    TGGroupCallVideoDescription *description = [[TGGroupCallVideoDescription alloc] init];
    description->_endpointId = video.endpoint;
    NSMutableArray *groups = [[NSMutableArray alloc] init];
    for (TLGroupCallParticipantVideoSourceGroup *group in video.source_groups)
    {
        if ([group isKindOfClass:[TLGroupCallParticipantVideoSourceGroup class]])
            [groups addObject:[[TGGroupCallSourceGroup alloc] initWithSemantics:group.semantics sources:group.sources]];
    }
    description->_sourceGroups = groups;
    description->_isPaused = (video.flags & (1 << 0)) != 0;
    description->_audioSsrc = (video.flags & (1 << 1)) ? (uint32_t)video.audio_source : 0;
    return description;
}

@end

@implementation TGGroupCallParticipant

+ (instancetype)participantWithGroupCallParticipant:(TLGroupCallParticipant *)participant
{
    int64_t peerId = TGGroupCallPeerIdFromTLPeer(participant.peer);
    if (peerId == 0)
        return nil;
    int32_t flags = participant.flags;
    TGGroupCallParticipant *result = [[TGGroupCallParticipant alloc] init];
    result->_peerId = peerId;
    result->_ssrc = (uint32_t)participant.source;
    result->_joinDate = participant.date;
    result->_muted = (flags & (1 << 0)) != 0;
    result->_left = (flags & (1 << 1)) != 0;
    result->_canSelfUnmute = (flags & (1 << 2)) != 0;
    result->_justJoined = (flags & (1 << 4)) != 0;
    result->_versioned = (flags & (1 << 5)) != 0;
    result->_isMin = (flags & (1 << 8)) != 0;
    result->_mutedByYou = (flags & (1 << 9)) != 0;
    result->_volumeByAdmin = (flags & (1 << 10)) != 0;
    result->_isSelf = (flags & (1 << 12)) != 0;
    result->_videoJoined = (flags & (1 << 15)) != 0;
    result->_volume = (flags & (1 << 7)) ? participant.volume : 10000;
    result->_about = (flags & (1 << 11)) ? participant.about : nil;
    result->_raiseHandRating = (flags & (1 << 13)) ? participant.raise_hand_rating : 0;
    result->_video = (flags & (1 << 6)) ? [TGGroupCallVideoDescription descriptionWithVideo:participant.video] : nil;
    result->_presentation = (flags & (1 << 14)) ? [TGGroupCallVideoDescription descriptionWithVideo:participant.presentation] : nil;
    result->_activityTimestamp = (flags & (1 << 3)) ? (double)participant.active_date : 0.0;
    result->_activityRank = -1;
    return result;
}

+ (instancetype)localParticipantWithPeerId:(int64_t)peerId ssrc:(uint32_t)ssrc joinDate:(int32_t)joinDate muted:(bool)muted canSelfUnmute:(bool)canSelfUnmute raiseHandRating:(int64_t)raiseHandRating
{
    TGGroupCallParticipant *result = [[TGGroupCallParticipant alloc] init];
    result->_peerId = peerId;
    result->_ssrc = ssrc;
    result->_joinDate = joinDate;
    result->_muted = muted;
    result->_canSelfUnmute = canSelfUnmute;
    result->_isSelf = true;
    result->_volume = 10000;
    result->_raiseHandRating = raiseHandRating;
    result->_activityRank = -1;
    return result;
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    TGGroupCallParticipant *result = [[TGGroupCallParticipant alloc] init];
    result->_peerId = _peerId;
    result->_ssrc = _ssrc;
    result->_joinDate = _joinDate;
    result->_muted = _muted;
    result->_canSelfUnmute = _canSelfUnmute;
    result->_mutedByYou = _mutedByYou;
    result->_volume = _volume;
    result->_volumeByAdmin = _volumeByAdmin;
    result->_isSelf = _isSelf;
    result->_justJoined = _justJoined;
    result->_left = _left;
    result->_versioned = _versioned;
    result->_isMin = _isMin;
    result->_videoJoined = _videoJoined;
    result->_about = _about;
    result->_raiseHandRating = _raiseHandRating;
    result->_video = _video;
    result->_presentation = _presentation;
    result->_activityTimestamp = _activityTimestamp;
    result->_activityRank = _activityRank;
    return result;
}

- (bool)hasRaisedHand
{
    return _raiseHandRating != 0;
}

- (bool)isMutedByAdmin
{
    return _muted && !_canSelfUnmute;
}

- (bool)isMutedState
{
    return _muted || _mutedByYou;
}

- (double)effectiveVolume
{
    if (_mutedByYou)
        return 0.0;
    return (double)_volume / 10000.0;
}

- (instancetype)participantByUpdatingMuted:(bool)muted canSelfUnmute:(bool)canSelfUnmute mutedByYou:(bool)mutedByYou
{
    TGGroupCallParticipant *result = [self copy];
    result->_muted = muted;
    result->_canSelfUnmute = canSelfUnmute;
    result->_mutedByYou = mutedByYou;
    return result;
}

- (instancetype)participantByUpdatingVolume:(int32_t)volume
{
    TGGroupCallParticipant *result = [self copy];
    result->_volume = volume;
    return result;
}

- (instancetype)participantByUpdatingRaiseHandRating:(int64_t)raiseHandRating
{
    TGGroupCallParticipant *result = [self copy];
    result->_raiseHandRating = raiseHandRating;
    return result;
}

- (instancetype)participantByMergingLocalStateFrom:(TGGroupCallParticipant *)previous
{
    if (previous == nil)
        return self;
    TGGroupCallParticipant *result = [self copy];
    if (previous->_joinDate != 0)
        result->_joinDate = previous->_joinDate;
    if (previous->_activityTimestamp > result->_activityTimestamp)
        result->_activityTimestamp = previous->_activityTimestamp;
    result->_activityRank = previous->_activityRank;
    if (_isMin)
    {
        if (previous->_mutedByYou)
        {
            result->_muted = previous->_muted;
            result->_canSelfUnmute = previous->_canSelfUnmute;
            result->_mutedByYou = previous->_mutedByYou;
        }
        result->_volume = previous->_volume;
    }
    if (result.isMutedByAdmin)
    {
        result->_activityRank = -1;
        result->_activityTimestamp = 0.0;
    }
    return result;
}

@end
