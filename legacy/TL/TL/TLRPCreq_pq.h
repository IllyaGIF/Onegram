#ifndef OG_TL_TLRPCREQ_PQ_DECLARED
#define OG_TL_TLRPCREQ_PQ_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLResPQ;

@interface TLRPCreq_pq : TLMetaRpc

@property (retain, nonatomic) NSData *nonce;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCreq_pq$req_pq : TLRPCreq_pq


@end

#endif
