#ifndef OG_TL_TLRPCACCOUNT_RESETAUTHORIZATION_DECLARED
#define OG_TL_TLRPCACCOUNT_RESETAUTHORIZATION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_resetAuthorization : TLMetaRpc
@property (assign, nonatomic) int64_t n_hash;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_resetAuthorization$account_resetAuthorization : TLRPCaccount_resetAuthorization
@end

#endif
