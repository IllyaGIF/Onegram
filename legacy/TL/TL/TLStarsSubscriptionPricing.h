#ifndef OG_TL_TLSTARSSUBSCRIPTIONPRICING_DECLARED
#define OG_TL_TLSTARSSUBSCRIPTIONPRICING_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLStarsSubscriptionPricing : NSObject <TLObject>
@property (assign, nonatomic) int32_t period;
@property (assign, nonatomic) int64_t amount;
@end

@interface TLStarsSubscriptionPricing$starsSubscriptionPricing : TLStarsSubscriptionPricing
@end

#endif
