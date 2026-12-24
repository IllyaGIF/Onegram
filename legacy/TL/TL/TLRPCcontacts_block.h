#ifndef OG_TL_TLRPCCONTACTS_BLOCK_DECLARED
#define OG_TL_TLRPCCONTACTS_BLOCK_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCcontacts_block : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCcontacts_block$contacts_block : TLRPCcontacts_block
@end

#endif
