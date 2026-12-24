#ifndef OG_TL_TLRPCCHANNELS_DELETEPARTICIPANTHISTORY_DECLARED
#define OG_TL_TLRPCCHANNELS_DELETEPARTICIPANTHISTORY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputPeer;
@class TLmessages_AffectedHistory;

@interface TLRPCchannels_deleteParticipantHistory : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputPeer *participant;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_deleteParticipantHistory$channels_deleteParticipantHistory : TLRPCchannels_deleteParticipantHistory
@end

#endif
