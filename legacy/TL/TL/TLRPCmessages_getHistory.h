#ifndef OG_TL_TLRPCMESSAGES_GETHISTORY_DECLARED
#define OG_TL_TLRPCMESSAGES_GETHISTORY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_Messages;

@interface TLRPCmessages_getHistory : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t offset_id;
@property (assign, nonatomic) int32_t offset_date;
@property (assign, nonatomic) int32_t add_offset;
@property (assign, nonatomic) int32_t limit;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t min_id;
@property (assign, nonatomic) int64_t n_hash;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getHistory$messages_getHistory : TLRPCmessages_getHistory
@end

#endif
