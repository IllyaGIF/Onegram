#ifndef OG_TL_TLHELP_PROMODATA_DECLARED
#define OG_TL_TLHELP_PROMODATA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;
@class TLPendingSuggestion;

@interface TLhelp_PromoData : NSObject <TLObject>


@end

@interface TLhelp_PromoData$help_promoDataEmpty : TLhelp_PromoData
@property (assign, nonatomic) int32_t expires;
@end

@interface TLhelp_PromoData$help_promoData : TLhelp_PromoData
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t expires;
@property (retain, nonatomic) TLPeer *peer;
@property (retain, nonatomic) NSString *psa_type;
@property (retain, nonatomic) NSString *psa_message;
@property (retain, nonatomic) NSArray *pending_suggestions;
@property (retain, nonatomic) NSArray *dismissed_suggestions;
@property (retain, nonatomic) TLPendingSuggestion *custom_pending_suggestion;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@end

#endif
