#ifndef OG_TL_TLRPCACCOUNT_UPDATEDEVICELOCKED_DECLARED
#define OG_TL_TLRPCACCOUNT_UPDATEDEVICELOCKED_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_updateDeviceLocked : TLMetaRpc
@property (assign, nonatomic) int32_t period;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_updateDeviceLocked$account_updateDeviceLocked : TLRPCaccount_updateDeviceLocked
@end

#endif
