#ifndef OG_TL_TLCDNCONFIG_DECLARED
#define OG_TL_TLCDNCONFIG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLCdnConfig : NSObject <TLObject>

@property (retain, nonatomic) NSArray *public_keys;

@end

@interface TLCdnConfig$cdnConfig : TLCdnConfig
@end

#endif
