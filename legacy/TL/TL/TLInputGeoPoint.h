#ifndef OG_TL_TLINPUTGEOPOINT_DECLARED
#define OG_TL_TLINPUTGEOPOINT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputGeoPoint : NSObject <TLObject>


@end

@interface TLInputGeoPoint$inputGeoPointEmpty : TLInputGeoPoint
@end

@interface TLInputGeoPoint$inputGeoPoint : TLInputGeoPoint

@property (assign, nonatomic) double lat;
@property (assign, nonatomic) double n_long;

@end

#endif
