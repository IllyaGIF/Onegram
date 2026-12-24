#import "TLMetaRpc.h"
#import "TLObject.h"

#import "TLMetaRpc.h"

@class TLInputPeer;
@class TGMessageReplyFragment;

@interface TLRPCmessages_sendInlineBotResult : TLMetaRpc

@property (nonatomic) int32_t flags;
@property (nonatomic, strong) TLInputPeer *peer;
@property (nonatomic) int32_t reply_to_msg_id;
@property (nonatomic, strong) TGMessageReplyFragment *replyFragment;
@property (nonatomic) int32_t forumTopicId;
@property (nonatomic, strong) TLInputPeer *monoforumPeer;
@property (nonatomic, strong) TLInputPeer *sendAs;
@property (nonatomic) int64_t allowPaidStars;
@property (nonatomic) int32_t scheduleDate;
@property (nonatomic) int64_t random_id;
@property (nonatomic) int64_t query_id;
@property (nonatomic) NSString *n_id;

@end
