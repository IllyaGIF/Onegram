#ifndef OG_TL_TLRPCACCOUNT_CHECKUSERNAME_DECLARED
#define OG_TL_TLRPCACCOUNT_CHECKUSERNAME_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_checkUsername : TLMetaRpc
@property (retain, nonatomic) NSString *username;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_checkUsername$account_checkUsername : TLRPCaccount_checkUsername
@end

#endif
