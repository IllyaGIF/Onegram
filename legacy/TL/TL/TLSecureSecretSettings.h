#ifndef OG_TL_TLSECURESECRETSETTINGS_DECLARED
#define OG_TL_TLSECURESECRETSETTINGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLSecurePasswordKdfAlgo;

@interface TLSecureSecretSettings : NSObject <TLObject>

@property (retain, nonatomic) TLSecurePasswordKdfAlgo *secure_algo;
@property (retain, nonatomic) NSData *secure_secret;
@property (assign, nonatomic) int64_t secure_secret_id;

@end

@interface TLSecureSecretSettings$secureSecretSettings : TLSecureSecretSettings

@end

#endif
