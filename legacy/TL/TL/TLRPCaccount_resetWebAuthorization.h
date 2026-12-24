#ifndef OG_TL_TLRPCACCOUNT_RESETWEBAUTHORIZATION_DECLARED
#define OG_TL_TLRPCACCOUNT_RESETWEBAUTHORIZATION_DECLARED

#import "TLMetaRpc.h"

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_resetWebAuthorization : TLMetaRpc

@property (assign, nonatomic) int64_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCaccount_resetWebAuthorization$account_resetWebAuthorization : TLRPCaccount_resetWebAuthorization


@end

#endif
