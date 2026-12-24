#ifndef OG_TL_TLRPCPHOTOS_EDITPHOTO_DECLARED
#define OG_TL_TLRPCPHOTOS_EDITPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoto;
@class TLInputGeoPoint;
@class TLphotos_Photo;

@interface TLRPCphotos_editPhoto : TLMetaRpc

@property (retain, nonatomic) TLInputPhoto *n_id;
@property (retain, nonatomic) NSString *caption;
@property (retain, nonatomic) TLInputGeoPoint *geo_point;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphotos_editPhoto$photos_editPhoto : TLRPCphotos_editPhoto


@end

#endif
