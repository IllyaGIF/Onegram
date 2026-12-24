#ifndef OG_TL_TLRPCCHANNELS_TOGGLEANTISPAM_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEANTISPAM_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleAntiSpam : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleAntiSpam$channels_toggleAntiSpam : TLRPCchannels_toggleAntiSpam
@end

#endif
