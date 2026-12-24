#ifndef OG_TL_TLRPCAUTH_CANCELCODE_DECLARED
#define OG_TL_TLRPCAUTH_CANCELCODE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCauth_cancelCode : TLMetaRpc
@property (retain, nonatomic) NSString *phone_number;
@property (retain, nonatomic) NSString *phone_code_hash;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCauth_cancelCode$auth_cancelCode : TLRPCauth_cancelCode
@end

#endif
