#ifndef OG_TL_TLRPCSTATS_LOADASYNCGRAPH_DECLARED
#define OG_TL_TLRPCSTATS_LOADASYNCGRAPH_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLStatsGraph;

@interface TLRPCstats_loadAsyncGraph : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *token;
@property (assign, nonatomic) int64_t x;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCstats_loadAsyncGraph$stats_loadAsyncGraph : TLRPCstats_loadAsyncGraph
@end

#endif
