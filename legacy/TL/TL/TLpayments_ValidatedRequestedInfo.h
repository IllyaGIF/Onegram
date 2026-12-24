#ifndef OG_TL_TLPAYMENTS_VALIDATEDREQUESTEDINFO_DECLARED
#define OG_TL_TLPAYMENTS_VALIDATEDREQUESTEDINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLpayments_ValidatedRequestedInfo : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *n_id;
@property (retain, nonatomic) NSArray *shipping_options;

@end

@interface TLpayments_ValidatedRequestedInfo$payments_validatedRequestedInfoMeta : TLpayments_ValidatedRequestedInfo


@end

#endif
