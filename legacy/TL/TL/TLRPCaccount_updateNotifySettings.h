#ifndef OG_TL_TLRPCACCOUNT_UPDATENOTIFYSETTINGS_DECLARED
#define OG_TL_TLRPCACCOUNT_UPDATENOTIFYSETTINGS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputNotifyPeer;
@class TLInputPeerNotifySettings;

@interface TLRPCaccount_updateNotifySettings : TLMetaRpc
@property (retain, nonatomic) TLInputNotifyPeer *peer;
@property (retain, nonatomic) TLInputPeerNotifySettings *settings;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_updateNotifySettings$account_updateNotifySettings : TLRPCaccount_updateNotifySettings
@end

#endif
