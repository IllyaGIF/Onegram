#ifndef OG_TL_TLRPCACCOUNT_GETWALLPAPERS_DECLARED
#define OG_TL_TLRPCACCOUNT_GETWALLPAPERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLaccount_WallPapers;

@interface TLRPCaccount_getWallPapers : TLMetaRpc
@property (assign, nonatomic) int64_t n_hash;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_getWallPapers$account_getWallPapers : TLRPCaccount_getWallPapers
@end

#endif
