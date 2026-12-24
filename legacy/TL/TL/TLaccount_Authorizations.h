#ifndef OG_TL_TLACCOUNT_AUTHORIZATIONS_DECLARED
#define OG_TL_TLACCOUNT_AUTHORIZATIONS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLaccount_Authorizations : NSObject <TLObject>

@property (retain, nonatomic) NSArray *authorizations;

@end

@interface TLaccount_Authorizations$account_authorizations : TLaccount_Authorizations


@end

#endif
