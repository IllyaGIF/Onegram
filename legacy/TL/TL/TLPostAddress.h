#ifndef OG_TL_TLPOSTADDRESS_DECLARED
#define OG_TL_TLPOSTADDRESS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPostAddress : NSObject <TLObject>

@property (retain, nonatomic) NSString *street_line1;
@property (retain, nonatomic) NSString *street_line2;
@property (retain, nonatomic) NSString *city;
@property (retain, nonatomic) NSString *state;
@property (retain, nonatomic) NSString *country_iso2;
@property (retain, nonatomic) NSString *post_code;

@end

@interface TLPostAddress$postAddress : TLPostAddress
@end

#endif
