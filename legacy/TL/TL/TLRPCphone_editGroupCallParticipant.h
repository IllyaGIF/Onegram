#ifndef OG_TL_TLRPCPHONE_EDITGROUPCALLPARTICIPANT_DECLARED
#define OG_TL_TLRPCPHONE_EDITGROUPCALLPARTICIPANT_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLInputPeer;
@class TLUpdates;

@interface TLRPCphone_editGroupCallParticipant : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputGroupCall *call;
@property (retain, nonatomic) TLInputPeer *participant;
@property (assign, nonatomic) bool muted;
@property (assign, nonatomic) int32_t volume;
@property (assign, nonatomic) bool raise_hand;
@property (assign, nonatomic) bool video_stopped;
@property (assign, nonatomic) bool video_paused;
@property (assign, nonatomic) bool presentation_paused;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_editGroupCallParticipant$phone_editGroupCallParticipant : TLRPCphone_editGroupCallParticipant
@end

#endif
