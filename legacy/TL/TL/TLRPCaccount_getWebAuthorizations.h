#ifndef OG_TL_TLRPCACCOUNT_GETWEBAUTHORIZATIONS_DECLARED
#define OG_TL_TLRPCACCOUNT_GETWEBAUTHORIZATIONS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLaccount_WebAuthorizations;

@interface TLRPCaccount_getWebAuthorizations : TLMetaRpc
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_getWebAuthorizations$account_getWebAuthorizations : TLRPCaccount_getWebAuthorizations
@end

#endif
