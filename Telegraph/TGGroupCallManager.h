#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGGroupCallModels.h"
#import "TGGroupCallSession.h"

@class TLUpdate$updateGroupCall;
@class TLUpdate$updateGroupCallMessage;
@class TLUpdate$updateGroupCallParticipants;

@interface TGGroupCallSummary : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) TGGroupCallInfo *info;
@property (nonatomic, strong, readonly) NSArray *topParticipantPeerIds;

@end

@interface TGGroupCallManager : NSObject

@property (nonatomic, strong, readonly) TGGroupCallSession *currentSession;
@property (nonatomic, copy) void (^sessionEnded)(TGGroupCallSession *session, TGGroupCallSessionEndReason reason, NSString *errorType);

- (SSignal *)currentSessionSignal;
- (SSignal *)groupCallSummaryForPeerId:(int64_t)peerId;
- (TGGroupCallReference *)activeGroupCallReferenceForPeerId:(int64_t)peerId;
- (int64_t)defaultJoinAsPeerIdForPeerId:(int64_t)peerId;

- (void)updateGroupCallReference:(TGGroupCallReference *)reference defaultJoinAsPeerId:(int64_t)defaultJoinAsPeerId forPeerId:(int64_t)peerId;
- (void)refreshGroupCallForPeerId:(int64_t)peerId;

- (void)handleGroupCallUpdate:(TLUpdate$updateGroupCall *)update;
- (void)handleCallMessage:(TLUpdate$updateGroupCallMessage *)update;
- (void)handleGroupCallParticipantsUpdate:(TLUpdate$updateGroupCallParticipants *)update;

- (SSignal *)createGroupCallForPeerId:(int64_t)peerId title:(NSString *)title scheduleDate:(int32_t)scheduleDate;
- (TGGroupCallSession *)startSessionWithPeerId:(int64_t)peerId reference:(TGGroupCallReference *)reference joinAsPeerId:(int64_t)joinAsPeerId inviteHash:(NSString *)inviteHash;

- (void)reset;

@end
