#ifndef OG_TL_TLRPCAUTH_RESENDCODE_DECLARED
#define OG_TL_TLRPCAUTH_RESENDCODE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLauth_SentCode;

@interface TLRPCauth_resendCode : TLMetaRpc

@property (retain, nonatomic) NSString *phone_number;
@property (retain, nonatomic) NSString *phone_code_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_resendCode$auth_resendCode : TLRPCauth_resendCode


@end

#endif
