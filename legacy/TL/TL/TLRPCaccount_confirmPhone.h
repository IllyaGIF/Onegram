#ifndef OG_TL_TLRPCACCOUNT_CONFIRMPHONE_DECLARED
#define OG_TL_TLRPCACCOUNT_CONFIRMPHONE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_confirmPhone : TLMetaRpc
@property (retain, nonatomic) NSString *phone_code_hash;
@property (retain, nonatomic) NSString *phone_code;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_confirmPhone$account_confirmPhone : TLRPCaccount_confirmPhone
@end

#endif
