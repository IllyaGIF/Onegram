#ifndef OG_TL_TLRPCMESSAGES_GETSAVEDDIALOGS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETSAVEDDIALOGS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_SavedDialogs;

@interface TLRPCmessages_getSavedDialogs : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *parent_peer;
@property (assign, nonatomic) int32_t offset_date;
@property (assign, nonatomic) int32_t offset_id;
@property (retain, nonatomic) TLInputPeer *offset_peer;
@property (assign, nonatomic) int32_t limit;
@property (assign, nonatomic) int64_t n_hash;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getSavedDialogs$messages_getSavedDialogs : TLRPCmessages_getSavedDialogs
@end

#endif
