#ifndef OG_TL_TLRPCMESSAGES_REORDERSTICKERSETS_DECLARED
#define OG_TL_TLRPCMESSAGES_REORDERSTICKERSETS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCmessages_reorderStickerSets : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *order;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_reorderStickerSets$messages_reorderStickerSets : TLRPCmessages_reorderStickerSets
@end

#endif
