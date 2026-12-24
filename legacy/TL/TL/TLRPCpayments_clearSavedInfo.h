#ifndef OG_TL_TLRPCPAYMENTS_CLEARSAVEDINFO_DECLARED
#define OG_TL_TLRPCPAYMENTS_CLEARSAVEDINFO_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCpayments_clearSavedInfo : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCpayments_clearSavedInfo$payments_clearSavedInfo : TLRPCpayments_clearSavedInfo
@end

#endif
