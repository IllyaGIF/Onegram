#ifndef OG_TL_TLRPCACCOUNT_RESETNOTIFYSETTINGS_DECLARED
#define OG_TL_TLRPCACCOUNT_RESETNOTIFYSETTINGS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_resetNotifySettings : TLMetaRpc
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_resetNotifySettings$account_resetNotifySettings : TLRPCaccount_resetNotifySettings
@end

#endif
