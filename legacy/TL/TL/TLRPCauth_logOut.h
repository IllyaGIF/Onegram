#ifndef OG_TL_TLRPCAUTH_LOGOUT_DECLARED
#define OG_TL_TLRPCAUTH_LOGOUT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCauth_logOut : TLMetaRpc


- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_logOut$auth_logOut : TLRPCauth_logOut


@end

#endif
