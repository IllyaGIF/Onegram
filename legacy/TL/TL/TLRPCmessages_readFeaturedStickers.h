#ifndef OG_TL_TLRPCMESSAGES_READFEATUREDSTICKERS_DECLARED
#define OG_TL_TLRPCMESSAGES_READFEATUREDSTICKERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCmessages_readFeaturedStickers : TLMetaRpc
@property (retain, nonatomic) NSArray *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_readFeaturedStickers$messages_readFeaturedStickers : TLRPCmessages_readFeaturedStickers
@end

#endif
