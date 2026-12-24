#ifndef OG_TL_TLRPCUSERS_GETFULLUSER_DECLARED
#define OG_TL_TLRPCUSERS_GETFULLUSER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLUserFull;

@interface TLRPCusers_getFullUser : TLMetaRpc

@property (retain, nonatomic) TLInputUser *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCusers_getFullUser$users_getFullUser : TLRPCusers_getFullUser


@end

#endif
