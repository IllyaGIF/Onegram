#ifndef OG_TL_TLRPCDESTROY_SESSION_DECLARED
#define OG_TL_TLRPCDESTROY_SESSION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDestroySessionRes;

@interface TLRPCdestroy_session : TLMetaRpc
@property (assign, nonatomic) int64_t session_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCdestroy_session$destroy_session : TLRPCdestroy_session
@end

#endif
