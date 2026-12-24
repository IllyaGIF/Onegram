#ifndef OG_TL_TLRPCMESSAGES_CLEARRECENTSTICKERS_DECLARED
#define OG_TL_TLRPCMESSAGES_CLEARRECENTSTICKERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCmessages_clearRecentStickers : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_clearRecentStickers$messages_clearRecentStickers : TLRPCmessages_clearRecentStickers
@end

#endif
