#ifndef OG_TL_TLRPCCONTACTS_DECLINEREQUEST_DECLARED
#define OG_TL_TLRPCCONTACTS_DECLINEREQUEST_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLcontacts_Link;

@interface TLRPCcontacts_declineRequest : TLMetaRpc

@property (retain, nonatomic) TLInputUser *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_declineRequest$contacts_declineRequest : TLRPCcontacts_declineRequest


@end

#endif
