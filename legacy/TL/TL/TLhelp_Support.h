#ifndef OG_TL_TLHELP_SUPPORT_DECLARED
#define OG_TL_TLHELP_SUPPORT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUser;

@interface TLhelp_Support : NSObject <TLObject>

@property (retain, nonatomic) NSString *phone_number;
@property (retain, nonatomic) TLUser *user;

@end

@interface TLhelp_Support$help_support : TLhelp_Support
@end

#endif
