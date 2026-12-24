#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGMessage;
@class TGPollMediaAttachment;
@class TGPollResults;
@class TLInputMedia;
@class TGActionMediaAttachment;

extern NSString *const TGPollErrorMemberRestricted;

@interface TGPollVote : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) NSArray *options;
@property (nonatomic, readonly) int32_t date;

- (instancetype)initWithPeerId:(int64_t)peerId options:(NSArray *)options date:(int32_t)date;

@end

@interface TGPollVotesPage : NSObject

@property (nonatomic, readonly) int32_t count;
@property (nonatomic, strong, readonly) NSArray *votes;
@property (nonatomic, strong, readonly) NSString *nextOffset;

- (instancetype)initWithCount:(int32_t)count votes:(NSArray *)votes nextOffset:(NSString *)nextOffset;

@end

@interface TGPollSignals : NSObject

+ (SSignal *)voteWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId options:(NSArray *)options;
+ (SSignal *)pollResultsWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId pollHash:(int64_t)pollHash;
+ (SSignal *)closePoll:(TGPollMediaAttachment *)poll peerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId;
+ (SSignal *)pollVotesWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId option:(NSData *)option offset:(NSString *)offset limit:(int32_t)limit;
+ (SSignal *)addAnswerWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId text:(NSString *)text entities:(NSArray *)entities inputMedia:(TLInputMedia *)inputMedia;
+ (SSignal *)deleteAnswerWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId option:(NSData *)option;
+ (SSignal *)unreadPollVoteMessagesWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash topMessageId:(int32_t)topMessageId offsetId:(int32_t)offsetId limit:(int32_t)limit;
+ (SSignal *)readPollVotesWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash topMessageId:(int32_t)topMessageId;
+ (SSignal *)markPollVotesSeenWithPeerId:(int64_t)peerId messageId:(int32_t)messageId;

+ (void)registerPollId:(int64_t)pollId peerId:(int64_t)peerId messageId:(int32_t)messageId;
+ (NSArray *)messagesByApplyingPollUpdates:(NSArray *)updates baseMessages:(NSArray *)baseMessages;
+ (NSArray *)messageUpdatesForPollUpdates:(NSArray *)updates baseMessages:(NSArray *)baseMessages;
+ (TGMessage *)message:(TGMessage *)message byApplyingPoll:(TGPollMediaAttachment *)poll pollId:(int64_t)pollId results:(TGPollResults *)results;

+ (NSString *)serviceTextForAction:(TGActionMediaAttachment *)action outgoing:(bool)outgoing authorName:(NSString *)authorName;

+ (void)reloadForAccountSwitch;

@end
