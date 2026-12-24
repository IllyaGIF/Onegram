#ifndef OG_TL_TLRPCPAYMENTS_GETPAYMENTFORM_DECLARED
#define OG_TL_TLRPCPAYMENTS_GETPAYMENTFORM_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLpayments_PaymentForm;

@interface TLRPCpayments_getPaymentForm : TLMetaRpc

@property (assign, nonatomic) int32_t msg_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCpayments_getPaymentForm$payments_getPaymentForm : TLRPCpayments_getPaymentForm


@end

#endif
