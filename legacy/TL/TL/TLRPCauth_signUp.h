#ifndef OG_TL_TLRPCAUTH_SIGNUP_DECLARED
#define OG_TL_TLRPCAUTH_SIGNUP_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLauth_Authorization;

@interface TLRPCauth_signUp : TLMetaRpc

@property (retain, nonatomic) NSString *phone_number;
@property (retain, nonatomic) NSString *phone_code_hash;
@property (retain, nonatomic) NSString *phone_code;
@property (retain, nonatomic) NSString *first_name;
@property (retain, nonatomic) NSString *last_name;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_signUp$auth_signUp : TLRPCauth_signUp


@end

#endif
