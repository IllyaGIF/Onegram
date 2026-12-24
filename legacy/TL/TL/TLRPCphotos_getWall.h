#ifndef OG_TL_TLRPCPHOTOS_GETWALL_DECLARED
#define OG_TL_TLRPCPHOTOS_GETWALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLphotos_Photos;

@interface TLRPCphotos_getWall : TLMetaRpc

@property (retain, nonatomic) TLInputUser *user_id;
@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphotos_getWall$photos_getWall : TLRPCphotos_getWall


@end

#endif
