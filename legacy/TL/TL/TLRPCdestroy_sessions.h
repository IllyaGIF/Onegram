#ifndef OG_TL_TLRPCDESTROY_SESSIONS_DECLARED
#define OG_TL_TLRPCDESTROY_SESSIONS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDestroySessionsRes;

@interface TLRPCdestroy_sessions : TLMetaRpc

@property (retain, nonatomic) NSArray *session_ids;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCdestroy_sessions$destroy_sessions : TLRPCdestroy_sessions


@end

#endif
