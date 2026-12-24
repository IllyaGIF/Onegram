#ifndef OG_TL_TLACCOUNT_AUTHORIZATIONFORM_DECLARED
#define OG_TL_TLACCOUNT_AUTHORIZATIONFORM_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLaccount_AuthorizationForm : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *required_types;
@property (retain, nonatomic) NSArray *values;
@property (retain, nonatomic) NSArray *errors;
@property (retain, nonatomic) NSArray *users;
@property (retain, nonatomic) NSString *privacy_policy_url;

@end

@interface TLaccount_AuthorizationForm$account_authorizationFormMeta : TLaccount_AuthorizationForm

@end

#endif
