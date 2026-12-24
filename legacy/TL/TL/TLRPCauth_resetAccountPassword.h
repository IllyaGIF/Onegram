#ifndef OG_TL_TLRPCAUTH_RESETACCOUNTPASSWORD_DECLARED
#define OG_TL_TLRPCAUTH_RESETACCOUNTPASSWORD_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLauth_Authorization;

@interface TLRPCauth_resetAccountPassword : TLMetaRpc

@property (retain, nonatomic) NSString *first_name;
@property (retain, nonatomic) NSString *last_name;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_resetAccountPassword$auth_resetAccountPassword : TLRPCauth_resetAccountPassword


@end

#endif
