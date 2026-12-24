#ifndef OG_TL_TLRPCMESSAGES_UPDATEPINNEDFORUMTOPIC_DECLARED
#define OG_TL_TLRPCMESSAGES_UPDATEPINNEDFORUMTOPIC_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_updatePinnedForumTopic : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t topic_id;
@property (assign, nonatomic) bool pinned;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_updatePinnedForumTopic$messages_updatePinnedForumTopic : TLRPCmessages_updatePinnedForumTopic
@end

#endif
