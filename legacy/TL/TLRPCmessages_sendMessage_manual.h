#ifndef OG_TL_TLRPCMESSAGES_SENDMESSAGE_MANUAL_DECLARED
#define OG_TL_TLRPCMESSAGES_SENDMESSAGE_MANUAL_DECLARED

#import "TLObject.h"
#import "TLMetaRpc.h"
#import "TL/TLInputMedia.h"

@class TLInputPeer;
@class TLPeer;
@class OGTLPollValue;
@class OGTLPollAnswerValue;
@class TGTLDynamicObject;

@interface TGMessageReplyFragment : NSObject

@property (retain, nonatomic) NSString *quoteText;
@property (assign, nonatomic) int32_t quoteOffset;
@property (retain, nonatomic) NSArray *quoteEntities;
@property (retain, nonatomic) NSData *pollOption;
@property (retain, nonatomic) TLInputPeer *peer;

@end

#ifdef __cplusplus
extern "C" {
#endif
bool TGMessageSendUsesReplyTo(int32_t topicId, TLInputPeer *monoforumPeer);
int32_t TGMessageSendFlags(int32_t flags, int32_t replyMessageId, int32_t topicId, TLInputPeer *monoforumPeer, bool modernReply);
void TGSerializeMessageReply(NSOutputStream *stream, int32_t flags, int32_t replyMessageId, int32_t topicId, TLInputPeer *monoforumPeer, bool modernReply);
bool TGMessageSendUsesReplyFragment(TGMessageReplyFragment *fragment, int32_t replyMessageId, TLInputPeer *monoforumPeer);
void TGSerializeMessageReplyFragment(NSOutputStream *stream, int32_t flags, int32_t replyMessageId, int32_t topicId, TLInputPeer *monoforumPeer, bool modernReply, TGMessageReplyFragment *fragment);
#ifdef __cplusplus
}
#endif

@interface TLRPCmessages_sendMessage_manual : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t reply_to_msg_id;
@property (retain, nonatomic) TGMessageReplyFragment *replyFragment;
@property (assign, nonatomic) int32_t forumTopicId;
@property (retain, nonatomic) TLInputPeer *monoforumPeer;
@property (retain, nonatomic) TLInputPeer *sendAs;
@property (retain, nonatomic) TLInputPeer *replyToStoryPeer;
@property (assign, nonatomic) int32_t replyToStoryId;
@property (assign, nonatomic) int64_t allowPaidStars;
@property (assign, nonatomic) int64_t effectId;
@property (assign, nonatomic) int32_t scheduleDate;
@property (retain, nonatomic) NSString *message;
@property (assign, nonatomic) int64_t random_id;
@property (retain, nonatomic) NSArray *entities;
@property (retain, nonatomic) NSData *serializedRichMessage;

@end

@interface TGIOS6ForwardMessagesToThreadRpc : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *fromPeer;
@property (retain, nonatomic) NSArray *messageIds;
@property (retain, nonatomic) NSArray *randomIds;
@property (retain, nonatomic) TLInputPeer *toPeer;
@property (assign, nonatomic) int32_t topMessageId;
@property (retain, nonatomic) TLInputPeer *monoforumPeer;
@property (retain, nonatomic) TLInputPeer *sendAs;
@property (assign, nonatomic) int64_t allowPaidStars;
@property (assign, nonatomic) int64_t effectId;
@property (assign, nonatomic) int32_t scheduleDate;
@end

@interface TLRPCmessages_applyReaction_manual : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) NSArray *reactions;

@end

@interface TLManualPlaceholderObject : NSObject <TLObject>

@end

@interface TLReactionEntry_manual : TLManualPlaceholderObject

@property (assign, nonatomic) bool inactive;
@property (assign, nonatomic) bool premium;
@property (retain, nonatomic) NSString *reaction;

@end

@interface TLReactionCatalog_manual : TLManualPlaceholderObject

@property (retain, nonatomic) NSArray *reactions;
@property (retain, nonatomic) NSArray *activeEmojis;

@end


@interface TLRPCmessages_fetchReactionCatalog_manual : TLMetaRpc

@property (assign, nonatomic) int32_t hashValue;

@end

@interface TLRPCmessages_setDefaultReaction_manual : TLMetaRpc

@property (retain, nonatomic) NSString *reaction;

@end

@interface TLRPCmessages_sendVote_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) NSArray *options;

@end

@interface TLRPCmessages_getPollResults_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (assign, nonatomic) int64_t poll_hash;

@end

@interface TLRPCmessages_editMessagePoll_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) OGTLPollValue *poll;
@property (retain, nonatomic) NSArray *correct_answers;
@property (retain, nonatomic) NSString *solution;
@property (retain, nonatomic) NSArray *solution_entities;

@end

@interface TLInputMedia$inputMediaPoll_manual : TLInputMedia

@property (retain, nonatomic) OGTLPollValue *poll;
@property (retain, nonatomic) NSArray *correct_answers;
@property (retain, nonatomic) TLInputMedia *attached_media;
@property (retain, nonatomic) NSString *solution;
@property (retain, nonatomic) NSArray *solution_entities;
@property (retain, nonatomic) TLInputMedia *solution_media;

@end

@interface TLInputMedia$inputMediaDynamic_manual : TLInputMedia

@property (retain, nonatomic) TGTLDynamicObject *object;

+ (instancetype)inputMediaWithObject:(TGTLDynamicObject *)object;

@end

@interface TLPollPeerVote_manual : TLManualPlaceholderObject

@property (retain, nonatomic) TLPeer *peer;
@property (retain, nonatomic) NSArray *options;
@property (assign, nonatomic) int32_t date;

@end

@interface TLPollVotesList_manual : TLManualPlaceholderObject

@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *votes;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@property (retain, nonatomic) NSString *nextOffset;

@end

@interface TLPollStats_manual : TLManualPlaceholderObject

@property (retain, nonatomic) id votesGraph;

@end

@interface TLRPCmessages_getPollVotes_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) NSData *option;
@property (retain, nonatomic) NSString *offset;
@property (assign, nonatomic) int32_t limit;

@end

@interface TLRPCmessages_addPollAnswer_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) OGTLPollAnswerValue *answer;

@end

@interface TLRPCmessages_deletePollAnswer_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) NSData *option;

@end

@interface TLRPCmessages_getUnreadPollVotes_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t top_msg_id;
@property (assign, nonatomic) int32_t offset_id;
@property (assign, nonatomic) int32_t add_offset;
@property (assign, nonatomic) int32_t limit;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t min_id;

@end

@interface TLRPCmessages_readPollVotes_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t top_msg_id;

@end

@interface TLTranscribedAudio_manual : TLManualPlaceholderObject

@property (assign, nonatomic) bool pending;
@property (assign, nonatomic) int64_t transcription_id;
@property (retain, nonatomic) NSString *text;
@property (assign, nonatomic) bool hasTrial;
@property (assign, nonatomic) int32_t trial_remains_num;
@property (assign, nonatomic) int32_t trial_remains_until_date;

@end

@interface TLRPCmessages_transcribeAudio_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;

@end

@interface TLRPCmessages_rateTranscribedAudio_manual : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (assign, nonatomic) int64_t transcription_id;
@property (assign, nonatomic) bool good;

@end

@interface TLRPCstats_getPollStats_manual : TLMetaRpc

@property (assign, nonatomic) bool dark;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t msg_id;

@end

#endif
