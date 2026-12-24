#ifndef OG_TL_TLRPCCONTACTS_RESETTOPPEERRATING_DECLARED
#define OG_TL_TLRPCCONTACTS_RESETTOPPEERRATING_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLTopPeerCategory;

@interface TLRPCcontacts_resetTopPeerRating : TLMetaRpc
@property (retain, nonatomic) TLTopPeerCategory *category;
@property (retain, nonatomic) TLInputPeer *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCcontacts_resetTopPeerRating$contacts_resetTopPeerRating : TLRPCcontacts_resetTopPeerRating
@end

#endif
