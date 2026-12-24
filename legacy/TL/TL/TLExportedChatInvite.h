#ifndef OG_TL_TLEXPORTEDCHATINVITE_DECLARED
#define OG_TL_TLEXPORTEDCHATINVITE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLStarsSubscriptionPricing;


@interface TLExportedChatInvite : NSObject <TLObject>


@end

@interface TLExportedChatInvite$chatInviteEmpty : TLExportedChatInvite


@end

@interface TLExportedChatInvite$chatInviteExported : TLExportedChatInvite
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *link;
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t start_date;
@property (assign, nonatomic) int32_t expire_date;
@property (assign, nonatomic) int32_t usage_limit;
@property (assign, nonatomic) int32_t usage;
@property (assign, nonatomic) int32_t requested;
@property (assign, nonatomic) int32_t subscription_expired;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) TLStarsSubscriptionPricing *subscription_pricing;
@end

@interface TLExportedChatInvite$chatInvitePublicJoinRequests : TLExportedChatInvite
@end

#endif
