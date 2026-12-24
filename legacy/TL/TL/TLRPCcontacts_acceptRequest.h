#ifndef OG_TL_TLRPCCONTACTS_ACCEPTREQUEST_DECLARED
#define OG_TL_TLRPCCONTACTS_ACCEPTREQUEST_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLcontacts_Link;

@interface TLRPCcontacts_acceptRequest : TLMetaRpc

@property (retain, nonatomic) TLInputUser *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_acceptRequest$contacts_acceptRequest : TLRPCcontacts_acceptRequest


@end

#endif
