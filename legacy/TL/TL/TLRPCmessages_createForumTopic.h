#ifndef OG_TL_TLRPCMESSAGES_CREATEFORUMTOPIC_DECLARED
#define OG_TL_TLRPCMESSAGES_CREATEFORUMTOPIC_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_createForumTopic : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSString *title;
@property (assign, nonatomic) int32_t icon_color;
@property (assign, nonatomic) int64_t icon_emoji_id;
@property (assign, nonatomic) int64_t random_id;
@property (retain, nonatomic) TLInputPeer *send_as;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_createForumTopic$messages_createForumTopic : TLRPCmessages_createForumTopic
@end

#endif
