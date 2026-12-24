#ifndef OG_TL_TLRPCACCOUNT_UPDATEPASSWORDSETTINGS_DECLARED
#define OG_TL_TLRPCACCOUNT_UPDATEPASSWORDSETTINGS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputCheckPasswordSRP;
@class TLaccount_PasswordInputSettings;

@interface TLRPCaccount_updatePasswordSettings : TLMetaRpc
@property (retain, nonatomic) TLInputCheckPasswordSRP *password;
@property (retain, nonatomic) TLaccount_PasswordInputSettings *n_new_settings;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_updatePasswordSettings$account_updatePasswordSettings : TLRPCaccount_updatePasswordSettings
@end

#endif
