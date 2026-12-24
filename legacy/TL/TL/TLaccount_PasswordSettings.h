#ifndef OG_TL_TLACCOUNT_PASSWORDSETTINGS_DECLARED
#define OG_TL_TLACCOUNT_PASSWORDSETTINGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLSecureSecretSettings;

@interface TLaccount_PasswordSettings : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *email;
@property (retain, nonatomic) TLSecureSecretSettings *secure_settings;

@end

@interface TLaccount_PasswordSettings$account_passwordSettingsMeta : TLaccount_PasswordSettings


@end

#endif
