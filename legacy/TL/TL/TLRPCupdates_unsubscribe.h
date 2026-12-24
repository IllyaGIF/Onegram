#ifndef OG_TL_TLRPCUPDATES_UNSUBSCRIBE_DECLARED
#define OG_TL_TLRPCUPDATES_UNSUBSCRIBE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCupdates_unsubscribe : TLMetaRpc

@property (retain, nonatomic) NSArray *users;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCupdates_unsubscribe$updates_unsubscribe : TLRPCupdates_unsubscribe


@end

#endif
