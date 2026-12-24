#ifndef OG_TL_TLRPCCONTACTS_GETBLOCKED_DECLARED
#define OG_TL_TLRPCCONTACTS_GETBLOCKED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLcontacts_Blocked;

@interface TLRPCcontacts_getBlocked : TLMetaRpc

@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_getBlocked$contacts_getBlocked : TLRPCcontacts_getBlocked


@end

#endif
