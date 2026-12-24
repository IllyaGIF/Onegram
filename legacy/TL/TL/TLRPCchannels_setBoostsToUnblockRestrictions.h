#ifndef OG_TL_TLRPCCHANNELS_SETBOOSTSTOUNBLOCKRESTRICTIONS_DECLARED
#define OG_TL_TLRPCCHANNELS_SETBOOSTSTOUNBLOCKRESTRICTIONS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_setBoostsToUnblockRestrictions : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t boosts;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_setBoostsToUnblockRestrictions$channels_setBoostsToUnblockRestrictions : TLRPCchannels_setBoostsToUnblockRestrictions
@end

#endif
