#ifndef OG_TL_TLAUTH_CHECKEDPHONE_DECLARED
#define OG_TL_TLAUTH_CHECKEDPHONE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLauth_CheckedPhone : NSObject <TLObject>

@property (assign, nonatomic) bool phone_registered;

@end

@interface TLauth_CheckedPhone$auth_checkedPhone : TLauth_CheckedPhone


@end

#endif
