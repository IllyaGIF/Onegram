#ifndef OG_TL_TLRPCCONTACTS_GETTOPPEERS_DECLARED
#define OG_TL_TLRPCCONTACTS_GETTOPPEERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLcontacts_TopPeers;

@interface TLRPCcontacts_getTopPeers : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t limit;
@property (assign, nonatomic) int32_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_getTopPeers$contacts_getTopPeers : TLRPCcontacts_getTopPeers


@end

#endif
