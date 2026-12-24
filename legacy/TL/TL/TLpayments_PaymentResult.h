#ifndef OG_TL_TLPAYMENTS_PAYMENTRESULT_DECLARED
#define OG_TL_TLPAYMENTS_PAYMENTRESULT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLpayments_PaymentResult : NSObject <TLObject>


@end

@interface TLpayments_PaymentResult$payments_paymentResult : TLpayments_PaymentResult
@property (retain, nonatomic) TLUpdates *updates;
@end

@interface TLpayments_PaymentResult$payments_paymentVerficationNeeded : TLpayments_PaymentResult

@property (retain, nonatomic) NSString *url;

@end

#endif
