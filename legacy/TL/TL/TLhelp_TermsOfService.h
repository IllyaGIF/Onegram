#ifndef OG_TL_TLHELP_TERMSOFSERVICE_DECLARED
#define OG_TL_TLHELP_TERMSOFSERVICE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDataJSON;

@interface TLhelp_TermsOfService : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLDataJSON *n_id;
@property (retain, nonatomic) NSString *text;
@property (retain, nonatomic) NSArray *entities;
@property (assign, nonatomic) int32_t min_age_confirm;

@end

@interface TLhelp_TermsOfService$help_termsOfServiceMeta : TLhelp_TermsOfService


@end

#endif
