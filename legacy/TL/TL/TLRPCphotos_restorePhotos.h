#ifndef OG_TL_TLRPCPHOTOS_RESTOREPHOTOS_DECLARED
#define OG_TL_TLRPCPHOTOS_RESTOREPHOTOS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class NSArray_long;

@interface TLRPCphotos_restorePhotos : TLMetaRpc

@property (retain, nonatomic) NSArray *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphotos_restorePhotos$photos_restorePhotos : TLRPCphotos_restorePhotos


@end

#endif
