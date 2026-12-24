#ifndef OG_TL_TLRPCMESSAGES_EXPORTCHATINVITE_DECLARED
#define OG_TL_TLRPCMESSAGES_EXPORTCHATINVITE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLExportedChatInvite;
@class TLInputPeer;
@class TLStarsSubscriptionPricing;

@interface TLRPCmessages_exportChatInvite : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t expire_date;
@property (assign, nonatomic) int32_t usage_limit;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) TLStarsSubscriptionPricing *subscription_pricing;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_exportChatInvite$messages_exportChatInvite : TLRPCmessages_exportChatInvite
@end

#endif
