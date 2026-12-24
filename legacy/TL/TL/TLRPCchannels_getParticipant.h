#ifndef OG_TL_TLRPCCHANNELS_GETPARTICIPANT_DECLARED
#define OG_TL_TLRPCCHANNELS_GETPARTICIPANT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputPeer;
@class TLchannels_ChannelParticipant;

@interface TLRPCchannels_getParticipant : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputPeer *participant;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_getParticipant$channels_getParticipant : TLRPCchannels_getParticipant


@end

#endif
