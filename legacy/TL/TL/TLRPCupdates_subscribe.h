#ifndef OG_TL_TLRPCUPDATES_SUBSCRIBE_DECLARED
#define OG_TL_TLRPCUPDATES_SUBSCRIBE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCupdates_subscribe : TLMetaRpc

@property (retain, nonatomic) NSArray *users;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCupdates_subscribe$updates_subscribe : TLRPCupdates_subscribe


@end

#endif
