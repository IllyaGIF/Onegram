#ifndef OG_TL_TLRPCAUTH_RESETAUTHORIZATIONS_DECLARED
#define OG_TL_TLRPCAUTH_RESETAUTHORIZATIONS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCauth_resetAuthorizations : TLMetaRpc
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCauth_resetAuthorizations$auth_resetAuthorizations : TLRPCauth_resetAuthorizations
@end

#endif
