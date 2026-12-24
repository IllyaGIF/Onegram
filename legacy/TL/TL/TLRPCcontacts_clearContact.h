#ifndef OG_TL_TLRPCCONTACTS_CLEARCONTACT_DECLARED
#define OG_TL_TLRPCCONTACTS_CLEARCONTACT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLcontacts_Link;

@interface TLRPCcontacts_clearContact : TLMetaRpc

@property (retain, nonatomic) TLInputUser *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_clearContact$contacts_clearContact : TLRPCcontacts_clearContact


@end

#endif
