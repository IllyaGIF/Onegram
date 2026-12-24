#ifndef OG_TL_TLRPCMESSAGES_GETRECENTSTICKERS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETRECENTSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_RecentStickers;

@interface TLRPCmessages_getRecentStickers : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getRecentStickers$messages_getRecentStickers : TLRPCmessages_getRecentStickers


@end

#endif
