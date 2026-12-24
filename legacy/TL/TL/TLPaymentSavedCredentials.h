#ifndef OG_TL_TLPAYMENTSAVEDCREDENTIALS_DECLARED
#define OG_TL_TLPAYMENTSAVEDCREDENTIALS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPaymentSavedCredentials : NSObject <TLObject>

@property (retain, nonatomic) NSString *n_id;
@property (retain, nonatomic) NSString *title;

@end

@interface TLPaymentSavedCredentials$paymentSavedCredentialsCard : TLPaymentSavedCredentials
@end

#endif
