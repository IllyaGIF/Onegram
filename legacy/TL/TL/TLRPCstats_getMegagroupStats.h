#ifndef OG_TL_TLRPCSTATS_GETMEGAGROUPSTATS_DECLARED
#define OG_TL_TLRPCSTATS_GETMEGAGROUPSTATS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLstats_MegagroupStats;

@interface TLRPCstats_getMegagroupStats : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCstats_getMegagroupStats$stats_getMegagroupStats : TLRPCstats_getMegagroupStats
@end

#endif
