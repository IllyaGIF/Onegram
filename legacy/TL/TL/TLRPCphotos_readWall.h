#ifndef OG_TL_TLRPCPHOTOS_READWALL_DECLARED
#define OG_TL_TLRPCPHOTOS_READWALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;

@interface TLRPCphotos_readWall : TLMetaRpc

@property (retain, nonatomic) TLInputUser *user_id;
@property (assign, nonatomic) int64_t max_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphotos_readWall$photos_readWall : TLRPCphotos_readWall


@end

#endif
