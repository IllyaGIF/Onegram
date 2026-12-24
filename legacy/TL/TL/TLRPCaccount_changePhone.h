#ifndef OG_TL_TLRPCACCOUNT_CHANGEPHONE_DECLARED
#define OG_TL_TLRPCACCOUNT_CHANGEPHONE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUser;

@interface TLRPCaccount_changePhone : TLMetaRpc
@property (retain, nonatomic) NSString *phone_number;
@property (retain, nonatomic) NSString *phone_code_hash;
@property (retain, nonatomic) NSString *phone_code;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_changePhone$account_changePhone : TLRPCaccount_changePhone
@end

#endif
