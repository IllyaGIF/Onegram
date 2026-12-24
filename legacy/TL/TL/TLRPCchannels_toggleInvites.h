#ifndef OG_TL_TLRPCCHANNELS_TOGGLEINVITES_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEINVITES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleInvites : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_toggleInvites$channels_toggleInvites : TLRPCchannels_toggleInvites


@end

#endif
