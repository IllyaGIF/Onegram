#ifndef OG_TL_TLRPCMESSAGES_GETARCHIVEDSTICKERS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETARCHIVEDSTICKERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_ArchivedStickers;

@interface TLRPCmessages_getArchivedStickers : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t offset_id;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getArchivedStickers$messages_getArchivedStickers : TLRPCmessages_getArchivedStickers
@end

#endif
