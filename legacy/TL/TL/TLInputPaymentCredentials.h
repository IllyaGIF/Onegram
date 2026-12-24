#ifndef OG_TL_TLINPUTPAYMENTCREDENTIALS_DECLARED
#define OG_TL_TLINPUTPAYMENTCREDENTIALS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDataJSON;

@interface TLInputPaymentCredentials : NSObject <TLObject>


@end

@interface TLInputPaymentCredentials$inputPaymentCredentialsSaved : TLInputPaymentCredentials
@property (retain, nonatomic) NSString *n_id;
@property (retain, nonatomic) NSData *tmp_password;
@end

@interface TLInputPaymentCredentials$inputPaymentCredentials : TLInputPaymentCredentials
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLDataJSON *data;
@end

@interface TLInputPaymentCredentials$inputPaymentCredentialsApplePay : TLInputPaymentCredentials
@property (retain, nonatomic) TLDataJSON *payment_data;
@end

#endif
