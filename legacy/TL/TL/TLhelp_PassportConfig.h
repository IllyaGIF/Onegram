#ifndef OG_TL_TLHELP_PASSPORTCONFIG_DECLARED
#define OG_TL_TLHELP_PASSPORTCONFIG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDataJSON;

@interface TLhelp_PassportConfig : NSObject <TLObject>

@end


@interface TLhelp_PassportConfig$help_passportConfigNotModified : TLhelp_PassportConfig

@end

@interface TLhelp_PassportConfig$help_passportConfig : TLhelp_PassportConfig

@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) TLDataJSON *countries_langs;

@end

#endif
