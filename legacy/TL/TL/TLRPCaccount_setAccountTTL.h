#ifndef OG_TL_TLRPCACCOUNT_SETACCOUNTTTL_DECLARED
#define OG_TL_TLRPCACCOUNT_SETACCOUNTTTL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLAccountDaysTTL;

@interface TLRPCaccount_setAccountTTL : TLMetaRpc
@property (retain, nonatomic) TLAccountDaysTTL *ttl;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_setAccountTTL$account_setAccountTTL : TLRPCaccount_setAccountTTL
@end

#endif
