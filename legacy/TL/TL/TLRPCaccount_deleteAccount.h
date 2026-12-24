#ifndef OG_TL_TLRPCACCOUNT_DELETEACCOUNT_DECLARED
#define OG_TL_TLRPCACCOUNT_DELETEACCOUNT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_deleteAccount : TLMetaRpc

@property (retain, nonatomic) NSString *reason;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCaccount_deleteAccount$account_deleteAccount : TLRPCaccount_deleteAccount


@end

#endif
