#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGGroupCallModels.h"
#import "TGGroupCallParticipantsContext.h"

@class TGCallVideoView;

typedef NS_ENUM(int32_t, TGGroupCallSessionNetworkState) {
    TGGroupCallSessionNetworkStateConnecting = 0,
    TGGroupCallSessionNetworkStateConnected = 1
};

typedef NS_ENUM(int32_t, TGGroupCallSessionEndReason) {
    TGGroupCallSessionEndReasonLeft = 0,
    TGGroupCallSessionEndReasonEnded = 1,
    TGGroupCallSessionEndReasonFailed = 2,
    TGGroupCallSessionEndReasonKicked = 3
};

typedef NS_ENUM(int32_t, TGGroupCallSessionJoinState) {
    TGGroupCallSessionJoinStateNone = 0,
    TGGroupCallSessionJoinStateJoining = 1,
    TGGroupCallSessionJoinStateJoined = 2
};

@interface TGGroupCallSessionState : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) TGGroupCallInfo *info;
@property (nonatomic, readonly) int64_t myPeerId;
@property (nonatomic, readonly) TGGroupCallSessionNetworkState networkState;
@property (nonatomic, readonly) bool isMuted;
@property (nonatomic, readonly) bool canUnmute;
@property (nonatomic, readonly) bool raisedHand;
@property (nonatomic, readonly) bool canManageCall;
@property (nonatomic, readonly) bool isBroadcast;
@property (nonatomic, readonly) bool speakerEnabled;
@property (nonatomic, readonly) TGGroupCallSessionJoinState joinState;
@property (nonatomic, readonly) bool isScheduled;
@property (nonatomic, strong, readonly) TGGroupCallParticipantsState *participants;
@property (nonatomic, strong, readonly) NSSet *speakingPeerIds;

@end

@interface TGGroupCallSession : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) TGGroupCallReference *reference;
@property (nonatomic, readonly) int64_t joinAsPeerId;
@property (nonatomic, strong, readonly) TGGroupCallSessionState *currentState;
@property (nonatomic, copy) void (^ended)(TGGroupCallSessionEndReason reason, NSString *errorType);

- (instancetype)initWithPeerId:(int64_t)peerId reference:(TGGroupCallReference *)reference joinAsPeerId:(int64_t)joinAsPeerId inviteHash:(NSString *)inviteHash;

- (SSignal *)state;
- (SSignal *)audioLevels;

- (void)start;
- (void)leave;
- (void)endForAll;

- (void)setMuted:(bool)muted;
- (void)toggleMute;
- (void)raiseHand;
- (void)lowerHand;
- (void)toggleSpeaker;

- (void)previewVolume:(int32_t)volume forPeerId:(int64_t)peerId;
- (void)setVolume:(int32_t)volume forPeerId:(int64_t)peerId;
- (void)setParticipantMuted:(bool)muted peerId:(int64_t)peerId;
- (void)setJoinMuted:(bool)joinMuted;
- (void)editTitle:(NSString *)title;
- (void)toggleScheduledSubscription;
- (void)startScheduledCall;
- (void)inviteUserIds:(NSArray *)userIds;
- (void)loadMoreParticipants;
- (void)rejoinAsPeerId:(int64_t)peerId;

@property (nonatomic, readonly) NSArray *liveMessages;
- (void)receiveMessage:(NSString *)text messageId:(int32_t)messageId fromPeerId:(int64_t)peerId date:(int32_t)date;
- (void)removeMessageIds:(NSArray *)ids;
- (void)handleGroupCallInfo:(TGGroupCallInfo *)info;
- (void)handleGroupCallDiscarded;
- (void)handleParticipants:(NSArray *)participants version:(int32_t)version;

- (void)setRequestedVideoEndpoints:(NSDictionary *)qualityByEndpointId;
- (void)setVideoView:(TGCallVideoView *)videoView forEndpointId:(NSString *)endpointId;

@end
