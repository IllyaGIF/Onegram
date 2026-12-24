#ifndef OG_TL_TLRPCPREMIUM_GETBOOSTSSTATUS_DECLARED
#define OG_TL_TLRPCPREMIUM_GETBOOSTSSTATUS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLpremium_BoostsStatus;

@interface TLRPCpremium_getBoostsStatus : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCpremium_getBoostsStatus$premium_getBoostsStatus : TLRPCpremium_getBoostsStatus
@end

#endif
