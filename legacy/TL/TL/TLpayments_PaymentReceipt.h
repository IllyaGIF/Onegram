#ifndef OG_TL_TLPAYMENTS_PAYMENTRECEIPT_DECLARED
#define OG_TL_TLPAYMENTS_PAYMENTRECEIPT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInvoice;
@class TLPaymentRequestedInfo;
@class TLShippingOption;

@interface TLpayments_PaymentReceipt : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t bot_id;
@property (retain, nonatomic) TLInvoice *invoice;
@property (assign, nonatomic) int64_t provider_id;
@property (retain, nonatomic) TLPaymentRequestedInfo *info;
@property (retain, nonatomic) TLShippingOption *shipping;
@property (retain, nonatomic) NSString *currency;
@property (assign, nonatomic) int64_t total_amount;
@property (retain, nonatomic) NSString *credentials_title;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLpayments_PaymentReceipt$payments_paymentReceiptMeta : TLpayments_PaymentReceipt


@end

#endif
