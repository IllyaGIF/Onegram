#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGGroupCallContext.h"
#import "TGGroupCallModels.h"

@class TLInputPeer;
@class TLUpdates;

typedef NS_ENUM(int32_t, TGGroupCallJoinConnectionMode) {
    TGGroupCallJoinConnectionModeRtc = 0,
    TGGroupCallJoinConnectionModeBroadcast = 1
};

@interface TGGroupCallParticipantsPage : NSObject

@property (nonatomic, strong, readonly) NSArray *participants;
@property (nonatomic, strong, readonly) NSString *nextOffset;
@property (nonatomic, readonly) int32_t totalCount;
@property (nonatomic, readonly) int32_t version;

- (instancetype)initWithParticipants:(NSArray *)participants nextOffset:(NSString *)nextOffset totalCount:(int32_t)totalCount version:(int32_t)version;

@end

@interface TGGroupCallFullInfo : NSObject

@property (nonatomic, strong, readonly) TGGroupCallInfo *info;
@property (nonatomic, strong, readonly) TGGroupCallParticipantsPage *participants;

- (instancetype)initWithInfo:(TGGroupCallInfo *)info participants:(TGGroupCallParticipantsPage *)participants;

@end

@interface TGGroupCallJoinResult : NSObject

@property (nonatomic, strong, readonly) TGGroupCallInfo *info;
@property (nonatomic, strong, readonly) NSString *params;
@property (nonatomic, readonly) TGGroupCallJoinConnectionMode connectionMode;
@property (nonatomic, readonly) bool isExternalStream;

- (instancetype)initWithInfo:(TGGroupCallInfo *)info params:(NSString *)params connectionMode:(TGGroupCallJoinConnectionMode)connectionMode isExternalStream:(bool)isExternalStream;

@end

@interface TGGroupCallStreamPart : NSObject

@property (nonatomic, readonly) int64_t timestampMilliseconds;
@property (nonatomic, readonly) TGGroupCallBroadcastPartStatus status;
@property (nonatomic, strong, readonly) NSData *data;

- (instancetype)initWithTimestamp:(int64_t)timestampMilliseconds status:(TGGroupCallBroadcastPartStatus)status data:(NSData *)data;

@end

@interface TGGroupCallSignals : NSObject
+ (SSignal *)setMessagesEnabled:(bool)enabled inCall:(TGGroupCallReference *)reference;
+ (SSignal *)sendMessage:(NSString *)text inCall:(TGGroupCallReference *)reference;

+ (TLInputPeer *)inputPeerForPeerId:(int64_t)peerId;
+ (void)processUsers:(NSArray *)users chats:(NSArray *)chats;
+ (NSArray *)updatesFromUpdates:(TLUpdates *)updates;

+ (SSignal *)createGroupCallForPeerId:(int64_t)peerId title:(NSString *)title scheduleDate:(int32_t)scheduleDate;
+ (SSignal *)groupCallWithReference:(TGGroupCallReference *)reference limit:(int32_t)limit;
+ (SSignal *)participantsWithReference:(TGGroupCallReference *)reference sources:(NSArray *)sources offset:(NSString *)offset limit:(int32_t)limit;
+ (SSignal *)joinGroupCallWithReference:(TGGroupCallReference *)reference joinAsPeerId:(int64_t)joinAsPeerId muted:(bool)muted inviteHash:(NSString *)inviteHash payload:(NSString *)payload;
+ (SSignal *)leaveGroupCallWithReference:(TGGroupCallReference *)reference source:(uint32_t)source;
+ (SSignal *)discardGroupCallWithReference:(TGGroupCallReference *)reference;
+ (SSignal *)editParticipantWithReference:(TGGroupCallReference *)reference peerId:(int64_t)peerId muted:(NSNumber *)muted volume:(NSNumber *)volume raiseHand:(NSNumber *)raiseHand;
+ (SSignal *)toggleJoinMutedWithReference:(TGGroupCallReference *)reference joinMuted:(bool)joinMuted;
+ (SSignal *)editTitleWithReference:(TGGroupCallReference *)reference title:(NSString *)title;
+ (SSignal *)joinAsPeerIdsForPeerId:(int64_t)peerId;
+ (SSignal *)checkGroupCallWithReference:(TGGroupCallReference *)reference sources:(NSArray *)sources;
+ (SSignal *)inviteUserIds:(NSArray *)userIds reference:(TGGroupCallReference *)reference;
+ (SSignal *)exportInviteLinkWithReference:(TGGroupCallReference *)reference canSelfUnmute:(bool)canSelfUnmute;
+ (SSignal *)toggleStartSubscriptionWithReference:(TGGroupCallReference *)reference subscribed:(bool)subscribed;
+ (SSignal *)startScheduledGroupCallWithReference:(TGGroupCallReference *)reference;
+ (SSignal *)streamChannelsWithReference:(TGGroupCallReference *)reference;
+ (SSignal *)streamPartWithReference:(TGGroupCallReference *)reference datacenterId:(int32_t)datacenterId timestampMilliseconds:(int64_t)timestampMilliseconds durationMilliseconds:(int64_t)durationMilliseconds;

@end
