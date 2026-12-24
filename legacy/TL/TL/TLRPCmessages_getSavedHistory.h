#ifndef OG_TL_TLRPCMESSAGES_GETSAVEDHISTORY_DECLARED
#define OG_TL_TLRPCMESSAGES_GETSAVEDHISTORY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_Messages;

@interface TLRPCmessages_getSavedHistory : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *parent_peer;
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

@interface TLRPCmessages_getSavedHistory$messages_getSavedHistory : TLRPCmessages_getSavedHistory
@end

#endif
