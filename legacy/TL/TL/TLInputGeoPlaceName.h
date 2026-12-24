#ifndef OG_TL_TLINPUTGEOPLACENAME_DECLARED
#define OG_TL_TLINPUTGEOPLACENAME_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputGeoPlaceName : NSObject <TLObject>

@property (retain, nonatomic) NSString *country;
@property (retain, nonatomic) NSString *state;
@property (retain, nonatomic) NSString *city;
@property (retain, nonatomic) NSString *district;
@property (retain, nonatomic) NSString *street;

@end

@interface TLInputGeoPlaceName$inputGeoPlaceName : TLInputGeoPlaceName


@end

#endif
