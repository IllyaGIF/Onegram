#ifndef OG_TL_TLRPCAUTH_SIGNIN_DECLARED
#define OG_TL_TLRPCAUTH_SIGNIN_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLauth_Authorization;

@interface TLRPCauth_signIn : TLMetaRpc

@property (retain, nonatomic) NSString *phone_number;
@property (retain, nonatomic) NSString *phone_code_hash;
@property (retain, nonatomic) NSString *phone_code;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_signIn$auth_signIn : TLRPCauth_signIn


@end

#endif
