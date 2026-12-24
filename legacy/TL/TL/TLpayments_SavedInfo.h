#ifndef OG_TL_TLPAYMENTS_SAVEDINFO_DECLARED
#define OG_TL_TLPAYMENTS_SAVEDINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPaymentRequestedInfo;

@interface TLpayments_SavedInfo : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPaymentRequestedInfo *saved_info;

@end

@interface TLpayments_SavedInfo$payments_savedInfoMeta : TLpayments_SavedInfo


@end

#endif
