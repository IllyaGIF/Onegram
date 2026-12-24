#ifndef OG_TL_TLRPCCHANNELS_TOGGLESIGNATURES_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLESIGNATURES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleSignatures : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleSignatures$channels_toggleSignatures : TLRPCchannels_toggleSignatures
@end

#endif
