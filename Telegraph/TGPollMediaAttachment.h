#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAttachment.h"

#define TGPollMediaAttachmentType ((int)0x5f0c2b91)

typedef enum {
    TGPollFlagClosed = 1 << 0,
    TGPollFlagPublicVoters = 1 << 1,
    TGPollFlagMultipleChoice = 1 << 2,
    TGPollFlagQuiz = 1 << 3,
    TGPollFlagClosePeriod = 1 << 4,
    TGPollFlagCloseDate = 1 << 5,
    TGPollFlagOpenAnswers = 1 << 6,
    TGPollFlagRevotingDisabled = 1 << 7,
    TGPollFlagShuffleAnswers = 1 << 8,
    TGPollFlagHideResultsUntilClose = 1 << 9,
    TGPollFlagCreator = 1 << 10,
    TGPollFlagSubscribersOnly = 1 << 11,
    TGPollFlagCountries = 1 << 12
} TGPollFlags;

typedef enum {
    TGPollUnreadVotesUnknown = 0,
    TGPollUnreadVotesNone,
    TGPollUnreadVotesPresent
} TGPollUnreadVotes;

@interface TGPollAnswer : NSObject <NSCoding>

@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) NSArray *entities;
@property (nonatomic, strong, readonly) NSData *option;
@property (nonatomic, strong, readonly) TGMediaAttachment *media;
@property (nonatomic, readonly) int64_t addedById;
@property (nonatomic, readonly) int32_t date;

- (instancetype)initWithText:(NSString *)text option:(NSData *)option;
- (instancetype)initWithText:(NSString *)text entities:(NSArray *)entities option:(NSData *)option media:(TGMediaAttachment *)media addedById:(int64_t)addedById date:(int32_t)date;

- (bool)isEqualToAnswer:(TGPollAnswer *)answer;

@end

@interface TGPollAnswerVoters : NSObject <NSCoding>

@property (nonatomic, strong, readonly) NSData *option;
@property (nonatomic, readonly) bool chosen;
@property (nonatomic, readonly) bool correct;
@property (nonatomic, readonly) bool hasVoters;
@property (nonatomic, readonly) int32_t voters;
@property (nonatomic, strong, readonly) NSArray *recentVoterIds;

- (instancetype)initWithOption:(NSData *)option chosen:(bool)chosen correct:(bool)correct voters:(int32_t)voters;
- (instancetype)initWithOption:(NSData *)option chosen:(bool)chosen correct:(bool)correct hasVoters:(bool)hasVoters voters:(int32_t)voters recentVoterIds:(NSArray *)recentVoterIds;

@end

@interface TGPollResults : NSObject <NSCoding>

@property (nonatomic, readonly) bool min;
@property (nonatomic, strong, readonly) NSArray *voters;
@property (nonatomic, readonly) bool hasTotalVoters;
@property (nonatomic, readonly) int32_t totalVoters;
@property (nonatomic, strong, readonly) NSArray *recentVoterIds;
@property (nonatomic, strong, readonly) NSString *solution;
@property (nonatomic, strong, readonly) NSArray *solutionEntities;
@property (nonatomic, strong, readonly) TGMediaAttachment *solutionMedia;
@property (nonatomic, readonly) TGPollUnreadVotes unreadVotes;
@property (nonatomic, readonly) bool canViewStats;

- (instancetype)initWithMin:(bool)min voters:(NSArray *)voters hasTotalVoters:(bool)hasTotalVoters totalVoters:(int32_t)totalVoters recentVoterIds:(NSArray *)recentVoterIds solution:(NSString *)solution;
- (instancetype)initWithMin:(bool)min voters:(NSArray *)voters hasTotalVoters:(bool)hasTotalVoters totalVoters:(int32_t)totalVoters recentVoterIds:(NSArray *)recentVoterIds solution:(NSString *)solution solutionEntities:(NSArray *)solutionEntities solutionMedia:(TGMediaAttachment *)solutionMedia unreadVotes:(TGPollUnreadVotes)unreadVotes canViewStats:(bool)canViewStats;

- (TGPollResults *)resultsByApplyingResults:(TGPollResults *)results;
- (TGPollResults *)resultsWithoutUnreadVotes;
- (TGPollAnswerVoters *)votersForOption:(NSData *)option;
- (int32_t)effectiveTotalVoters;

@end

@interface TGPollMediaAttachment : TGMediaAttachment <TGMediaAttachmentParser, NSCoding>

@property (nonatomic, readonly) int64_t pollId;
@property (nonatomic, readonly) int32_t flags;
@property (nonatomic, strong, readonly) NSString *question;
@property (nonatomic, strong, readonly) NSArray *questionEntities;
@property (nonatomic, strong, readonly) NSArray *answers;
@property (nonatomic, readonly) int32_t closePeriod;
@property (nonatomic, readonly) int32_t closeDate;
@property (nonatomic, strong, readonly) NSArray *countries;
@property (nonatomic, readonly) int64_t pollHash;
@property (nonatomic, strong, readonly) TGPollResults *results;
@property (nonatomic, strong, readonly) TGMediaAttachment *attachedMedia;

- (instancetype)initWithPollId:(int64_t)pollId flags:(int32_t)flags question:(NSString *)question answers:(NSArray *)answers closePeriod:(int32_t)closePeriod closeDate:(int32_t)closeDate countries:(NSArray *)countries pollHash:(int64_t)pollHash results:(TGPollResults *)results;
- (instancetype)initWithPollId:(int64_t)pollId flags:(int32_t)flags question:(NSString *)question questionEntities:(NSArray *)questionEntities answers:(NSArray *)answers closePeriod:(int32_t)closePeriod closeDate:(int32_t)closeDate countries:(NSArray *)countries pollHash:(int64_t)pollHash results:(TGPollResults *)results attachedMedia:(TGMediaAttachment *)attachedMedia;

- (bool)closed;
- (bool)publicVoters;
- (bool)multipleChoice;
- (bool)quiz;
- (bool)openAnswers;
- (bool)revotingDisabled;
- (bool)shuffleAnswers;
- (bool)hideResultsUntilClose;
- (bool)creator;
- (bool)subscribersOnly;

- (bool)isClosedAtTime:(int32_t)time;
- (int32_t)deadlineWithMessageDate:(int32_t)messageDate;
- (bool)hasVoted;
- (NSArray *)chosenOptions;
- (NSArray *)correctAnswerIndices;
- (TGPollAnswer *)answerForOption:(NSData *)option;
- (NSArray *)answersShuffledForUserId:(int64_t)userId;
- (NSArray *)relatedPeerIds;

- (TGPollMediaAttachment *)pollByApplyingPoll:(TGPollMediaAttachment *)poll results:(TGPollResults *)results;
- (TGPollMediaAttachment *)pollWithResults:(TGPollResults *)results;
- (TGPollMediaAttachment *)closedPoll;

- (NSString *)previewText;

+ (TGPollMediaAttachment *)pollInMediaAttachments:(NSArray *)mediaAttachments;
+ (bool)isSupportedPollMedia:(TGMediaAttachment *)media;

@end
