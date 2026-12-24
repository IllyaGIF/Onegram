#import <Foundation/Foundation.h>
#import "OGStripeCompat.h"

#if OG_COMPAT_STRIPE_HAS_PASSKIT
#import <PassKit/PassKit.h>
#else
@class PKPayment, PKPaymentRequest, PKPaymentSummaryItem;
#endif
