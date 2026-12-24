#ifndef OG_TL_TLRPCPHOTOS_GETPHOTOS_DECLARED
#define OG_TL_TLRPCPHOTOS_GETPHOTOS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLphotos_Photos;

@interface TLRPCphotos_getPhotos : TLMetaRpc

@property (retain, nonatomic) NSArray *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphotos_getPhotos$photos_getPhotos : TLRPCphotos_getPhotos


@end

#endif
