#ifndef OG_TL_TLRPCCHANNELS_JOINCHANNEL_DECLARED
#define OG_TL_TLRPCCHANNELS_JOINCHANNEL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_joinChannel : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_joinChannel$channels_joinChannel : TLRPCchannels_joinChannel


@end

#endif
