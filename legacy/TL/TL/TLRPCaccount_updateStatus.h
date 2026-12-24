#ifndef OG_TL_TLRPCACCOUNT_UPDATESTATUS_DECLARED
#define OG_TL_TLRPCACCOUNT_UPDATESTATUS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_updateStatus : TLMetaRpc
@property (assign, nonatomic) bool offline;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_updateStatus$account_updateStatus : TLRPCaccount_updateStatus
@end

#endif
