#ifndef OG_TL_TLRPCACCOUNT_SETPASSWORD_DECLARED
#define OG_TL_TLRPCACCOUNT_SETPASSWORD_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_setPassword : TLMetaRpc

@property (retain, nonatomic) NSData *current_password_hash;
@property (retain, nonatomic) NSData *n_new_salt;
@property (retain, nonatomic) NSData *n_new_password_hash;
@property (retain, nonatomic) NSString *hint;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCaccount_setPassword$account_setPassword : TLRPCaccount_setPassword


@end

#endif
