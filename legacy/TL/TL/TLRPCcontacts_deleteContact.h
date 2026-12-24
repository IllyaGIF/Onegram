#ifndef OG_TL_TLRPCCONTACTS_DELETECONTACT_DECLARED
#define OG_TL_TLRPCCONTACTS_DELETECONTACT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLcontacts_Link;

@interface TLRPCcontacts_deleteContact : TLMetaRpc

@property (retain, nonatomic) TLInputUser *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_deleteContact$contacts_deleteContact : TLRPCcontacts_deleteContact


@end

#endif
