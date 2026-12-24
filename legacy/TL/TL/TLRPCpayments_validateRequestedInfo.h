#ifndef OG_TL_TLRPCPAYMENTS_VALIDATEREQUESTEDINFO_DECLARED
#define OG_TL_TLRPCPAYMENTS_VALIDATEREQUESTEDINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPaymentRequestedInfo;
@class TLpayments_ValidatedRequestedInfo;

@interface TLRPCpayments_validateRequestedInfo : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) TLPaymentRequestedInfo *info;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCpayments_validateRequestedInfo$payments_validateRequestedInfo : TLRPCpayments_validateRequestedInfo


@end

#endif
