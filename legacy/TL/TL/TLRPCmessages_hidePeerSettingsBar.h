#ifndef OG_TL_TLRPCMESSAGES_HIDEPEERSETTINGSBAR_DECLARED
#define OG_TL_TLRPCMESSAGES_HIDEPEERSETTINGSBAR_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCmessages_hidePeerSettingsBar : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_hidePeerSettingsBar$messages_hidePeerSettingsBar : TLRPCmessages_hidePeerSettingsBar
@end

#endif
