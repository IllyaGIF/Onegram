#ifndef OG_TL_TLACCOUNT_TMPPASSWORD_DECLARED
#define OG_TL_TLACCOUNT_TMPPASSWORD_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLaccount_TmpPassword : NSObject <TLObject>

@property (retain, nonatomic) NSData *tmp_password;
@property (assign, nonatomic) int32_t valid_until;

@end

@interface TLaccount_TmpPassword$account_tmpPassword : TLaccount_TmpPassword
@end

#endif
