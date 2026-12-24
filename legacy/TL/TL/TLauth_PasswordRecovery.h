#ifndef OG_TL_TLAUTH_PASSWORDRECOVERY_DECLARED
#define OG_TL_TLAUTH_PASSWORDRECOVERY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLauth_PasswordRecovery : NSObject <TLObject>

@property (retain, nonatomic) NSString *email_pattern;

@end

@interface TLauth_PasswordRecovery$auth_passwordRecovery : TLauth_PasswordRecovery
@end

#endif
