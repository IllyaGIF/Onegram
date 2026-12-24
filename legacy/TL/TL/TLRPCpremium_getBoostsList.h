#ifndef OG_TL_TLRPCPREMIUM_GETBOOSTSLIST_DECLARED
#define OG_TL_TLRPCPREMIUM_GETBOOSTSLIST_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLpremium_BoostsList;

@interface TLRPCpremium_getBoostsList : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSString *offset;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCpremium_getBoostsList$premium_getBoostsList : TLRPCpremium_getBoostsList
@end

#endif
