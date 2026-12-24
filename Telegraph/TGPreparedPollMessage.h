#import "TGPreparedMessage.h"

@class TGPollMediaAttachment;
@class TGPollAttachedMedia;
@class TLInputMedia;

@interface TGPreparedPollMessage : TGPreparedMessage

@property (nonatomic, strong, readonly) NSString *question;
@property (nonatomic, strong, readonly) NSArray *questionEntities;
@property (nonatomic, strong, readonly) NSArray *answers;
@property (nonatomic, strong, readonly) NSArray *answerEntities;
@property (nonatomic, readonly) int32_t flags;
@property (nonatomic, readonly) bool publicVoters;
@property (nonatomic, readonly) bool multipleChoice;
@property (nonatomic, readonly) bool quiz;
@property (nonatomic, strong, readonly) NSArray *correctAnswerIndices;
@property (nonatomic, strong, readonly) NSString *solution;
@property (nonatomic, strong, readonly) NSArray *solutionEntities;
@property (nonatomic, readonly) int32_t closePeriod;
@property (nonatomic, readonly) int32_t closeDate;
@property (nonatomic, strong, readonly) NSArray *countries;
@property (nonatomic, strong, readonly) TGPollAttachedMedia *attachedMedia;
@property (nonatomic, strong, readonly) NSArray *answerMedia;
@property (nonatomic, strong, readonly) TGPollAttachedMedia *solutionMedia;

- (instancetype)initWithQuestion:(NSString *)question answers:(NSArray *)answers publicVoters:(bool)publicVoters multipleChoice:(bool)multipleChoice quiz:(bool)quiz correctAnswerIndices:(NSArray *)correctAnswerIndices solution:(NSString *)solution replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup;
- (instancetype)initWithQuestion:(NSString *)question questionEntities:(NSArray *)questionEntities answers:(NSArray *)answers answerEntities:(NSArray *)answerEntities flags:(int32_t)flags correctAnswerIndices:(NSArray *)correctAnswerIndices solution:(NSString *)solution solutionEntities:(NSArray *)solutionEntities closePeriod:(int32_t)closePeriod closeDate:(int32_t)closeDate countries:(NSArray *)countries replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup;
- (instancetype)initWithPoll:(TGPollMediaAttachment *)poll replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup;

- (void)setAttachedMedia:(TGPollAttachedMedia *)attachedMedia answerMedia:(NSArray *)answerMedia solutionMedia:(TGPollAttachedMedia *)solutionMedia;
- (TLInputMedia *)inputMedia;

@end
