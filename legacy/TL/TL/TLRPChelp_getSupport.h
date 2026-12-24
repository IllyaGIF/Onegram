#ifndef OG_TL_TLRPCHELP_GETSUPPORT_DECLARED
#define OG_TL_TLRPCHELP_GETSUPPORT_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLhelp_Support;

@interface TLRPChelp_getSupport : TLMetaRpc
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPChelp_getSupport$help_getSupport : TLRPChelp_getSupport
@end

#endif
