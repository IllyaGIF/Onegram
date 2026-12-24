#ifndef OG_TL_TLRPCCONTACTS_RESETSAVED_DECLARED
#define OG_TL_TLRPCCONTACTS_RESETSAVED_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCcontacts_resetSaved : TLMetaRpc
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCcontacts_resetSaved$contacts_resetSaved : TLRPCcontacts_resetSaved
@end

#endif
