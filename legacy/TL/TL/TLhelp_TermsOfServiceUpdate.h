#ifndef OG_TL_TLHELP_TERMSOFSERVICEUPDATE_DECLARED
#define OG_TL_TLHELP_TERMSOFSERVICEUPDATE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLhelp_TermsOfService;

@interface TLhelp_TermsOfServiceUpdate : NSObject <TLObject>

@property (assign, nonatomic) int32_t expires;

@end

@interface TLhelp_TermsOfServiceUpdate$help_termsOfServiceUpdateEmpty : TLhelp_TermsOfServiceUpdate
@end

@interface TLhelp_TermsOfServiceUpdate$help_termsOfServiceUpdate : TLhelp_TermsOfServiceUpdate
@property (retain, nonatomic) TLhelp_TermsOfService *terms_of_service;
@end

#endif
