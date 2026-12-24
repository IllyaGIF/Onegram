#ifndef OG_TL_TLRPCAUTH_IMPORTAUTHORIZATION_DECLARED
#define OG_TL_TLRPCAUTH_IMPORTAUTHORIZATION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLauth_Authorization;

@interface TLRPCauth_importAuthorization : TLMetaRpc

@property (assign, nonatomic) int64_t n_id;
@property (retain, nonatomic) NSData *bytes;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_importAuthorization$auth_importAuthorization : TLRPCauth_importAuthorization


@end

#endif
