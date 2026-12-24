#ifndef OG_TL_TLRPCPHOTOS_UPDATEPROFILEPHOTO_DECLARED
#define OG_TL_TLRPCPHOTOS_UPDATEPROFILEPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoto;
@class TLInputPhotoCrop;
@class TLUserProfilePhoto;

@interface TLRPCphotos_updateProfilePhoto : TLMetaRpc

@property (retain, nonatomic) TLInputPhoto *n_id;
@property (retain, nonatomic) TLInputPhotoCrop *crop;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphotos_updateProfilePhoto$photos_updateProfilePhoto : TLRPCphotos_updateProfilePhoto


@end

#endif
