#import <Foundation/Foundation.h>

@class TLInputGroupCall;
@class TLGroupCall;
@class TLGroupCallParticipant;
@class TLGroupCallParticipantVideo;
@class TLPeer;

#ifdef __cplusplus
extern "C" {
#endif

int64_t TGGroupCallPeerIdFromTLPeer(TLPeer *peer);

#ifdef __cplusplus
}
#endif

@interface TGGroupCallReference : NSObject <NSCopying>

@property (nonatomic, readonly) int64_t callId;
@property (nonatomic, readonly) int64_t accessHash;

- (instancetype)initWithCallId:(int64_t)callId accessHash:(int64_t)accessHash;
+ (instancetype)referenceWithInputGroupCall:(TLInputGroupCall *)inputGroupCall;

- (TLInputGroupCall *)inputGroupCall;

@end

@interface TGGroupCallInfo : NSObject

@property (nonatomic, readonly) int64_t callId;
@property (nonatomic, readonly) int64_t accessHash;
@property (nonatomic, readonly) int32_t participantsCount;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, readonly) int32_t streamDcId;
@property (nonatomic, readonly) int32_t recordStartDate;
@property (nonatomic, readonly) int32_t scheduleDate;
@property (nonatomic, readonly) int32_t unmutedVideoCount;
@property (nonatomic, readonly) int32_t unmutedVideoLimit;
@property (nonatomic, readonly) int32_t version;
@property (nonatomic, strong, readonly) NSString *inviteLink;
@property (nonatomic, readonly) bool joinMuted;
@property (nonatomic, readonly) bool canChangeJoinMuted;
@property (nonatomic, readonly) bool joinDateAscending;
@property (nonatomic, readonly) bool scheduleStartSubscribed;
@property (nonatomic, readonly) bool canStartVideo;
@property (nonatomic, readonly) bool recordVideoActive;
@property (nonatomic, readonly) bool isStream;
@property (nonatomic, readonly) bool listenersHidden;
@property (nonatomic, readonly) bool canChangeMessagesEnabled;
@property (nonatomic, readonly) bool messagesEnabled;
@property (nonatomic, readonly) bool paidMessagesOnly;
@property (nonatomic, readonly) bool isCreator;
@property (nonatomic, readonly) bool isMin;

+ (instancetype)infoWithGroupCall:(TLGroupCall *)groupCall;

- (TGGroupCallReference *)reference;
- (instancetype)infoByMergingMinInfo:(TGGroupCallInfo *)previous;

@end

@interface TGGroupCallSourceGroup : NSObject

@property (nonatomic, strong, readonly) NSString *semantics;
@property (nonatomic, strong, readonly) NSArray *sources;

- (instancetype)initWithSemantics:(NSString *)semantics sources:(NSArray *)sources;

@end

@interface TGGroupCallVideoDescription : NSObject

@property (nonatomic, strong, readonly) NSString *endpointId;
@property (nonatomic, strong, readonly) NSArray *sourceGroups;
@property (nonatomic, readonly) bool isPaused;
@property (nonatomic, readonly) uint32_t audioSsrc;

+ (instancetype)descriptionWithVideo:(TLGroupCallParticipantVideo *)video;

@end

@interface TGGroupCallParticipant : NSObject <NSCopying>

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, readonly) uint32_t ssrc;
@property (nonatomic, readonly) int32_t joinDate;
@property (nonatomic, readonly) bool muted;
@property (nonatomic, readonly) bool canSelfUnmute;
@property (nonatomic, readonly) bool mutedByYou;
@property (nonatomic, readonly) int32_t volume;
@property (nonatomic, readonly) bool volumeByAdmin;
@property (nonatomic, readonly) bool isSelf;
@property (nonatomic, readonly) bool justJoined;
@property (nonatomic, readonly) bool left;
@property (nonatomic, readonly) bool versioned;
@property (nonatomic, readonly) bool isMin;
@property (nonatomic, readonly) bool videoJoined;
@property (nonatomic, strong, readonly) NSString *about;
@property (nonatomic, readonly) int64_t raiseHandRating;
@property (nonatomic, strong, readonly) TGGroupCallVideoDescription *video;
@property (nonatomic, strong, readonly) TGGroupCallVideoDescription *presentation;

@property (nonatomic) double activityTimestamp;
@property (nonatomic) int32_t activityRank;

+ (instancetype)participantWithGroupCallParticipant:(TLGroupCallParticipant *)participant;
+ (instancetype)localParticipantWithPeerId:(int64_t)peerId ssrc:(uint32_t)ssrc joinDate:(int32_t)joinDate muted:(bool)muted canSelfUnmute:(bool)canSelfUnmute raiseHandRating:(int64_t)raiseHandRating;

- (bool)hasRaisedHand;
- (bool)isMutedByAdmin;
- (bool)isMutedState;
- (double)effectiveVolume;

- (instancetype)participantByUpdatingMuted:(bool)muted canSelfUnmute:(bool)canSelfUnmute mutedByYou:(bool)mutedByYou;
- (instancetype)participantByUpdatingVolume:(int32_t)volume;
- (instancetype)participantByUpdatingRaiseHandRating:(int64_t)raiseHandRating;
- (instancetype)participantByMergingLocalStateFrom:(TGGroupCallParticipant *)previous;

@end
