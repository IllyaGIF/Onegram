#import "TLMessage.h"

@class TLReplyMarkup;
@class TLPeer;
@class TLMessageFwdHeader;
@class TGRichMessage;

@interface TLMessage$modernMessage : TLMessage$messageMeta

@property (nonatomic, strong) NSString *reactionSummary;
@property (nonatomic, strong) NSString *chosenReaction;
@property (nonatomic) int64_t senderPeerId;
@property (nonatomic) int64_t saved_peer_id;
@property (nonatomic) int64_t effect_id;
@property (nonatomic) int32_t forwards;
@property (nonatomic, strong) NSString *factCheckCountry;
@property (nonatomic, strong) NSString *factCheckText;
@property (nonatomic) bool factCheckPending;

@property (nonatomic) int32_t reply_to_top_id;
@property (nonatomic) bool forum_topic;
@property (nonatomic, strong) NSString *reply_quote_text;
@property (nonatomic, strong) NSArray *reply_quote_entities;
@property (nonatomic) int64_t reply_to_peer_id;
@property (nonatomic, strong) NSData *reply_poll_option;
@property (nonatomic) int64_t reply_to_story_peer_id;
@property (nonatomic) int32_t reply_to_story_id;

@property (nonatomic) bool discussion_comments;
@property (nonatomic) int32_t discussion_replies;
@property (nonatomic) int64_t discussion_channel_id;
@property (nonatomic) int32_t discussion_max_id;
@property (nonatomic) int32_t discussion_read_max_id;
@property (nonatomic, strong) NSArray *discussion_recent_repliers;

@property (nonatomic, strong) TGRichMessage *richMessage;
@property (nonatomic, strong) NSArray *richMessagePhotos;
@property (nonatomic, strong) NSArray *richMessageDocuments;

+ (NSDictionary *)readMessageRepliesFromStream:(NSInputStream *)is error:(__autoreleasing NSError **)error;

@end
