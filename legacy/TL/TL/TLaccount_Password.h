#ifndef OG_TL_TLACCOUNT_PASSWORD_DECLARED
#define OG_TL_TLACCOUNT_PASSWORD_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPasswordKdfAlgo;
@class TLSecurePasswordKdfAlgo;


@interface TLaccount_Password : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPasswordKdfAlgo *current_algo;
@property (retain, nonatomic) NSData *srp_B;
@property (assign, nonatomic) int64_t srp_id;
@property (retain, nonatomic) NSString *hint;
@property (retain, nonatomic) NSString *email_unconfirmed_pattern;
@property (retain, nonatomic) TLPasswordKdfAlgo *n_new_algo;
@property (retain, nonatomic) TLSecurePasswordKdfAlgo *n_new_secure_algo;
@property (retain, nonatomic) NSData *secure_random;


@end


@interface TLaccount_Password$account_passwordMeta : TLaccount_Password

@end

#endif
