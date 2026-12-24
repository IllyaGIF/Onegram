#ifndef OG_TL_TLRPCGEO_SAVEGEOPLACE_DECLARED
#define OG_TL_TLRPCGEO_SAVEGEOPLACE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGeoPoint;
@class TLInputGeoPlaceName;

@interface TLRPCgeo_saveGeoPlace : TLMetaRpc

@property (retain, nonatomic) TLInputGeoPoint *geo_point;
@property (retain, nonatomic) NSString *lang_code;
@property (retain, nonatomic) TLInputGeoPlaceName *place_name;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCgeo_saveGeoPlace$geo_saveGeoPlace : TLRPCgeo_saveGeoPlace


@end

#endif
