#ifndef OG_TL_TLRPCAUTH_CHECKPASSWORD_DECLARED
#define OG_TL_TLRPCAUTH_CHECKPASSWORD_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputCheckPasswordSRP;
@class TLauth_Authorization;

@interface TLRPCauth_checkPassword : TLMetaRpc
@property (retain, nonatomic) TLInputCheckPasswordSRP *password;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCauth_checkPassword$auth_checkPassword : TLRPCauth_checkPassword
@end

#endif
