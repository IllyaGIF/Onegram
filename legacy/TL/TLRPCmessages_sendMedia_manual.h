#ifndef OG_TL_TLRPCMESSAGES_SENDMEDIA_MANUAL_DECLARED
#define OG_TL_TLRPCMESSAGES_SENDMEDIA_MANUAL_DECLARED

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputMedia;
@class TLReplyMarkup;
@class TLUpdates;
@class TGMessageReplyFragment;


@interface TLRPCmessages_sendMedia_manual : TLMetaRpc

@property (nonatomic) int32_t flags;
@property (nonatomic, strong) TLInputPeer *peer;
@property (nonatomic) int32_t reply_to_msg_id;
@property (nonatomic, strong) TGMessageReplyFragment *replyFragment;
@property (nonatomic) int32_t forumTopicId;
@property (nonatomic, strong) TLInputPeer *monoforumPeer;
@property (nonatomic, strong) TLInputPeer *sendAs;
@property (nonatomic) int64_t allowPaidStars;
@property (nonatomic) int64_t effectId;
@property (nonatomic) int32_t scheduleDate;
@property (nonatomic, strong) TLInputMedia *media;
@property (nonatomic, strong) NSString *message;
@property (nonatomic) int64_t random_id;
@property (nonatomic, strong) NSArray *entities;

@end

#endif
