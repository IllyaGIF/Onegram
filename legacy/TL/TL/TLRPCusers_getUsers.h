#ifndef OG_TL_TLRPCUSERS_GETUSERS_DECLARED
#define OG_TL_TLRPCUSERS_GETUSERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCusers_getUsers : TLMetaRpc
@property (retain, nonatomic) NSArray *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCusers_getUsers$users_getUsers : TLRPCusers_getUsers
@end

#endif
