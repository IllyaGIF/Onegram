#ifndef OG_TL_TLRPCCHANNELS_TOGGLEPARTICIPANTSHIDDEN_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEPARTICIPANTSHIDDEN_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleParticipantsHidden : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleParticipantsHidden$channels_toggleParticipantsHidden : TLRPCchannels_toggleParticipantsHidden
@end

#endif
