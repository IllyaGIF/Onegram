#ifndef OG_TL_TLRPCCONTACTS_GETSTATUSES_DECLARED
#define OG_TL_TLRPCCONTACTS_GETSTATUSES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCcontacts_getStatuses : TLMetaRpc
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCcontacts_getStatuses$contacts_getStatuses : TLRPCcontacts_getStatuses
@end

#endif
