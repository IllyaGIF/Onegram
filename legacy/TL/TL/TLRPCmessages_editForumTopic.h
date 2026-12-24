#ifndef OG_TL_TLRPCMESSAGES_EDITFORUMTOPIC_DECLARED
#define OG_TL_TLRPCMESSAGES_EDITFORUMTOPIC_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_editForumTopic : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t topic_id;
@property (retain, nonatomic) NSString *title;
@property (assign, nonatomic) int64_t icon_emoji_id;
@property (assign, nonatomic) bool closed;
@property (assign, nonatomic) bool hidden;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_editForumTopic$messages_editForumTopic : TLRPCmessages_editForumTopic
@end

#endif
