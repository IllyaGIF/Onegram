#ifndef OG_TL_TLRPCACCOUNT_GETTMPPASSWORD_DECLARED
#define OG_TL_TLRPCACCOUNT_GETTMPPASSWORD_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputCheckPasswordSRP;
@class TLaccount_TmpPassword;

@interface TLRPCaccount_getTmpPassword : TLMetaRpc
@property (retain, nonatomic) TLInputCheckPasswordSRP *password;
@property (assign, nonatomic) int32_t period;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_getTmpPassword$account_getTmpPassword : TLRPCaccount_getTmpPassword
@end

#endif
