#ifndef OG_TL_TLINPUTUSER_DECLARED
#define OG_TL_TLINPUTUSER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputUser : NSObject <TLObject>


@end

@interface TLInputUser$inputUserEmpty : TLInputUser
@end

@interface TLInputUser$inputUserSelf : TLInputUser
@end

@interface TLInputUser$inputUser : TLInputUser
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int64_t access_hash;
@end

#endif
