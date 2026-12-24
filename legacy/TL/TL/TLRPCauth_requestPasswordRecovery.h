#ifndef OG_TL_TLRPCAUTH_REQUESTPASSWORDRECOVERY_DECLARED
#define OG_TL_TLRPCAUTH_REQUESTPASSWORDRECOVERY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLauth_PasswordRecovery;

@interface TLRPCauth_requestPasswordRecovery : TLMetaRpc
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCauth_requestPasswordRecovery$auth_requestPasswordRecovery : TLRPCauth_requestPasswordRecovery
@end

#endif
