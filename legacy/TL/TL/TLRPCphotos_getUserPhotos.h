#ifndef OG_TL_TLRPCPHOTOS_GETUSERPHOTOS_DECLARED
#define OG_TL_TLRPCPHOTOS_GETUSERPHOTOS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLphotos_Photos;

@interface TLRPCphotos_getUserPhotos : TLMetaRpc
@property (retain, nonatomic) TLInputUser *user_id;
@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int64_t max_id;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphotos_getUserPhotos$photos_getUserPhotos : TLRPCphotos_getUserPhotos
@end

#endif
