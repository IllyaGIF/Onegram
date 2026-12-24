#ifndef OG_TL_TLRPCSTATS_GETBROADCASTSTATS_DECLARED
#define OG_TL_TLRPCSTATS_GETBROADCASTSTATS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLstats_BroadcastStats;

@interface TLRPCstats_getBroadcastStats : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCstats_getBroadcastStats$stats_getBroadcastStats : TLRPCstats_getBroadcastStats
@end

#endif
