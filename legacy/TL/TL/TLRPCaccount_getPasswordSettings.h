#ifndef OG_TL_TLRPCACCOUNT_GETPASSWORDSETTINGS_DECLARED
#define OG_TL_TLRPCACCOUNT_GETPASSWORDSETTINGS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputCheckPasswordSRP;
@class TLaccount_PasswordSettings;

@interface TLRPCaccount_getPasswordSettings : TLMetaRpc
@property (retain, nonatomic) TLInputCheckPasswordSRP *password;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_getPasswordSettings$account_getPasswordSettings : TLRPCaccount_getPasswordSettings
@end

#endif
