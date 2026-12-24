#ifndef OG_TL_TLRPCCHANNELS_LEAVECHANNEL_DECLARED
#define OG_TL_TLRPCCHANNELS_LEAVECHANNEL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_leaveChannel : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_leaveChannel$channels_leaveChannel : TLRPCchannels_leaveChannel
@end

#endif
