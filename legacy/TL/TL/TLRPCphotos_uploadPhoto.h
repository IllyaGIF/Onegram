#ifndef OG_TL_TLRPCPHOTOS_UPLOADPHOTO_DECLARED
#define OG_TL_TLRPCPHOTOS_UPLOADPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputFile;
@class TLInputGeoPoint;
@class TLphotos_Photo;

@interface TLRPCphotos_uploadPhoto : TLMetaRpc

@property (retain, nonatomic) TLInputFile *file;
@property (retain, nonatomic) NSString *caption;
@property (retain, nonatomic) TLInputGeoPoint *geo_point;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphotos_uploadPhoto$photos_uploadPhoto : TLRPCphotos_uploadPhoto


@end

#endif
