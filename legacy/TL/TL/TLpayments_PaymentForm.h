#ifndef OG_TL_TLPAYMENTS_PAYMENTFORM_DECLARED
#define OG_TL_TLPAYMENTS_PAYMENTFORM_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInvoice;
@class TLDataJSON;
@class TLPaymentRequestedInfo;
@class TLPaymentSavedCredentials;

@interface TLpayments_PaymentForm : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t bot_id;
@property (retain, nonatomic) TLInvoice *invoice;
@property (assign, nonatomic) int64_t provider_id;
@property (retain, nonatomic) NSString *url;
@property (retain, nonatomic) NSString *native_provider;
@property (retain, nonatomic) TLDataJSON *native_params;
@property (retain, nonatomic) TLPaymentRequestedInfo *saved_info;
@property (retain, nonatomic) TLPaymentSavedCredentials *saved_credentials;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLpayments_PaymentForm$payments_paymentFormMeta : TLpayments_PaymentForm


@end

#endif
