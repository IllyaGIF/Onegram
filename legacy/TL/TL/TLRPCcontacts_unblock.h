#ifndef OG_TL_TLRPCCONTACTS_UNBLOCK_DECLARED
#define OG_TL_TLRPCCONTACTS_UNBLOCK_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCcontacts_unblock : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCcontacts_unblock$contacts_unblock : TLRPCcontacts_unblock
@end

#endif
