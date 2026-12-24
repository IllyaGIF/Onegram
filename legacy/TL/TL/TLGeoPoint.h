#ifndef OG_TL_TLGEOPOINT_DECLARED
#define OG_TL_TLGEOPOINT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLGeoPlaceName;

@interface TLGeoPoint : NSObject <TLObject>


@end

@interface TLGeoPoint$geoPointEmpty : TLGeoPoint
@end

@interface TLGeoPoint$geoPoint : TLGeoPoint

@property (assign, nonatomic) double n_long;
@property (assign, nonatomic) double lat;
@property (assign, nonatomic) int64_t access_hash;

@end

@interface TLGeoPoint$geoPlace : TLGeoPoint

@property (assign, nonatomic) double n_long;
@property (assign, nonatomic) double lat;
@property (retain, nonatomic) TLGeoPlaceName *name;

@end

#endif
