#ifndef OG_TL_TLRPCACCOUNT_GETNOTIFYSETTINGS_DECLARED
#define OG_TL_TLRPCACCOUNT_GETNOTIFYSETTINGS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputNotifyPeer;
@class TLPeerNotifySettings;

@interface TLRPCaccount_getNotifySettings : TLMetaRpc
@property (retain, nonatomic) TLInputNotifyPeer *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_getNotifySettings$account_getNotifySettings : TLRPCaccount_getNotifySettings
@end

#endif
