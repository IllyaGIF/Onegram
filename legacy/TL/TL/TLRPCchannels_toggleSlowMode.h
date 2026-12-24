#ifndef OG_TL_TLRPCCHANNELS_TOGGLESLOWMODE_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLESLOWMODE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleSlowMode : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t seconds;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleSlowMode$channels_toggleSlowMode : TLRPCchannels_toggleSlowMode
@end

#endif
