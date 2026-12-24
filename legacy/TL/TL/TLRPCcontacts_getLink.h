#ifndef OG_TL_TLRPCCONTACTS_GETLINK_DECLARED
#define OG_TL_TLRPCCONTACTS_GETLINK_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLcontacts_Link;

@interface TLRPCcontacts_getLink : TLMetaRpc

@property (retain, nonatomic) TLInputUser *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_getLink$contacts_getLink : TLRPCcontacts_getLink


@end

#endif
