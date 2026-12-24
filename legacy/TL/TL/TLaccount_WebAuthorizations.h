#ifndef OG_TL_TLACCOUNT_WEBAUTHORIZATIONS_DECLARED
#define OG_TL_TLACCOUNT_WEBAUTHORIZATIONS_DECLARED

#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLaccount_WebAuthorizations : NSObject <TLObject>

@property (retain, nonatomic) NSArray *authorizations;
@property (retain, nonatomic) NSArray *users;

@end


@interface TLaccount_WebAuthorizations$account_webAuthorizations : TLaccount_WebAuthorizations


@end

#endif
