#ifndef OG_TL_TLRPCCONTACTS_SENDREQUEST_DECLARED
#define OG_TL_TLRPCCONTACTS_SENDREQUEST_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLcontacts_SentLink;

@interface TLRPCcontacts_sendRequest : TLMetaRpc

@property (retain, nonatomic) TLInputUser *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_sendRequest$contacts_sendRequest : TLRPCcontacts_sendRequest


@end

#endif
