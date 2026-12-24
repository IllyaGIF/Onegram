#ifndef OG_TL_TLRPCMESSAGES_REORDERPINNEDFORUMTOPICS_DECLARED
#define OG_TL_TLRPCMESSAGES_REORDERPINNEDFORUMTOPICS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_reorderPinnedForumTopics : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSArray *order;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_reorderPinnedForumTopics$messages_reorderPinnedForumTopics : TLRPCmessages_reorderPinnedForumTopics
@end

#endif
