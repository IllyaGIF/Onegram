#ifndef OG_TL_TLRPCSTATS_GETMESSAGESTATS_DECLARED
#define OG_TL_TLRPCSTATS_GETMESSAGESTATS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLstats_MessageStats;

@interface TLRPCstats_getMessageStats : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t msg_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCstats_getMessageStats$stats_getMessageStats : TLRPCstats_getMessageStats
@end

#endif
