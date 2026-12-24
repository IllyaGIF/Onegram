#ifndef OG_TL_TLRPCCHANNELS_DELETECHANNEL_DECLARED
#define OG_TL_TLRPCCHANNELS_DELETECHANNEL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_deleteChannel : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_deleteChannel$channels_deleteChannel : TLRPCchannels_deleteChannel
@end

#endif
