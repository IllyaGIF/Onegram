#ifndef OG_TL_TLRPCAUTH_RECOVERPASSWORD_DECLARED
#define OG_TL_TLRPCAUTH_RECOVERPASSWORD_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLauth_Authorization;

@interface TLRPCauth_recoverPassword : TLMetaRpc

@property (retain, nonatomic) NSString *code;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_recoverPassword$auth_recoverPassword : TLRPCauth_recoverPassword


@end

#endif
