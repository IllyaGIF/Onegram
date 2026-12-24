#ifndef OG_TL_TLAUTH_AUTHORIZATION_DECLARED
#define OG_TL_TLAUTH_AUTHORIZATION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUser;

@interface TLauth_Authorization : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t tmp_sessions;
@property (retain, nonatomic) TLUser *user;

@end

@interface TLauth_Authorization$auth_authorizationMeta : TLauth_Authorization


@end

#endif
