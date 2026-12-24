#ifndef OG_TL_TLPAYMENTREQUESTEDINFO_DECLARED
#define OG_TL_TLPAYMENTREQUESTEDINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPostAddress;

@interface TLPaymentRequestedInfo : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *name;
@property (retain, nonatomic) NSString *phone;
@property (retain, nonatomic) NSString *email;
@property (retain, nonatomic) TLPostAddress *shipping_address;

@end

@interface TLPaymentRequestedInfo$paymentRequestedInfoMeta : TLPaymentRequestedInfo


@end

#endif
