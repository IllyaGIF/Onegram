#import "TGPreparedPollMessage.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPollMediaAttachment.h"
#import "TGPollMediaSignals.h"
#import "TGModernSendCommonMessageActor.h"
#import "TL/TLMessageMedia.h"
#import "TLRPCmessages_sendMessage_manual.h"

static const int32_t TGPreparedPollSendableFlags = TGPollFlagPublicVoters | TGPollFlagMultipleChoice | TGPollFlagQuiz | TGPollFlagOpenAnswers | TGPollFlagRevotingDisabled | TGPollFlagShuffleAnswers | TGPollFlagHideResultsUntilClose | TGPollFlagSubscribersOnly;

@implementation TGPreparedPollMessage

- (instancetype)initWithQuestion:(NSString *)question answers:(NSArray *)answers publicVoters:(bool)publicVoters multipleChoice:(bool)multipleChoice quiz:(bool)quiz correctAnswerIndices:(NSArray *)correctAnswerIndices solution:(NSString *)solution replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup
{
    int32_t flags = 0;
    if (publicVoters)
        flags |= TGPollFlagPublicVoters;
    if (multipleChoice)
        flags |= TGPollFlagMultipleChoice;
    if (quiz)
        flags |= TGPollFlagQuiz;
    return [self initWithQuestion:question questionEntities:nil answers:answers answerEntities:nil flags:flags correctAnswerIndices:correctAnswerIndices solution:solution solutionEntities:nil closePeriod:0 closeDate:0 countries:nil replyMessage:replyMessage replyMarkup:replyMarkup];
}

- (instancetype)initWithQuestion:(NSString *)question questionEntities:(NSArray *)questionEntities answers:(NSArray *)answers answerEntities:(NSArray *)answerEntities flags:(int32_t)flags correctAnswerIndices:(NSArray *)correctAnswerIndices solution:(NSString *)solution solutionEntities:(NSArray *)solutionEntities closePeriod:(int32_t)closePeriod closeDate:(int32_t)closeDate countries:(NSArray *)countries replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup
{
    self = [super init];
    if (self != nil)
    {
        _question = [question copy] ?: @"";
        _questionEntities = [questionEntities copy];
        _answers = [answers copy] ?: @[];
        _answerEntities = answerEntities.count == _answers.count ? [answerEntities copy] : nil;
        _flags = flags & TGPreparedPollSendableFlags;
        _closePeriod = MAX(0, closePeriod);
        _closeDate = _closePeriod == 0 ? MAX(0, closeDate) : 0;
        if (_closePeriod == 0 && _closeDate == 0)
            _flags &= ~TGPollFlagHideResultsUntilClose;
        _publicVoters = (_flags & TGPollFlagPublicVoters) != 0;
        _multipleChoice = (_flags & TGPollFlagMultipleChoice) != 0;
        _quiz = (_flags & TGPollFlagQuiz) != 0;
        _correctAnswerIndices = _quiz ? ([correctAnswerIndices copy] ?: @[]) : @[];
        _solution = _quiz && solution.length != 0 ? [solution copy] : nil;
        _solutionEntities = _solution != nil ? [solutionEntities copy] : nil;
        _countries = countries.count != 0 ? [countries copy] : nil;
        self.replyMessage = replyMessage;
        self.replyMarkup = replyMarkup;
    }
    return self;
}

- (instancetype)initWithPoll:(TGPollMediaAttachment *)poll replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup
{
    NSMutableArray *answers = [[NSMutableArray alloc] initWithCapacity:poll.answers.count];
    NSMutableArray *answerEntities = [[NSMutableArray alloc] initWithCapacity:poll.answers.count];
    for (TGPollAnswer *answer in poll.answers)
    {
        [answers addObject:answer.text ?: @""];
        [answerEntities addObject:answer.entities ?: @[]];
    }
    self = [self initWithQuestion:poll.question questionEntities:poll.questionEntities answers:answers answerEntities:answerEntities flags:poll.flags correctAnswerIndices:[poll correctAnswerIndices] solution:poll.results.solution solutionEntities:poll.results.solutionEntities closePeriod:poll.closePeriod closeDate:poll.closeDate countries:poll.countries replyMessage:replyMessage replyMarkup:replyMarkup];
    if (self != nil)
    {
        NSMutableArray *answerMedia = [[NSMutableArray alloc] initWithCapacity:poll.answers.count];
        for (TGPollAnswer *answer in poll.answers)
            [answerMedia addObject:[TGPollMediaSignals attachedMediaWithAttachment:answer.media] ?: [NSNull null]];
        [self setAttachedMedia:[TGPollMediaSignals attachedMediaWithAttachment:poll.attachedMedia] answerMedia:answerMedia solutionMedia:[TGPollMediaSignals attachedMediaWithAttachment:poll.results.solutionMedia]];
    }
    return self;
}

- (void)setAttachedMedia:(TGPollAttachedMedia *)attachedMedia answerMedia:(NSArray *)answerMedia solutionMedia:(TGPollAttachedMedia *)solutionMedia
{
    _attachedMedia = attachedMedia;
    _answerMedia = answerMedia.count == _answers.count ? [answerMedia copy] : nil;
    _solutionMedia = _solution != nil ? solutionMedia : nil;
}

- (TGPollAttachedMedia *)mediaForAnswerAtIndex:(NSUInteger)index
{
    id media = index < _answerMedia.count ? _answerMedia[index] : nil;
    return [media isKindOfClass:[TGPollAttachedMedia class]] ? media : nil;
}

- (int32_t)pollFlags
{
    int32_t flags = _flags;
    if (_closePeriod != 0)
        flags |= TGPollFlagClosePeriod;
    if (_closeDate != 0)
        flags |= TGPollFlagCloseDate;
    if (_countries.count != 0)
        flags |= TGPollFlagCountries;
    return flags;
}

+ (NSData *)optionForIndex:(NSUInteger)index
{
    uint8_t value = (uint8_t)index;
    return [NSData dataWithBytes:&value length:1];
}

- (NSArray *)entitiesForAnswerAtIndex:(NSUInteger)index
{
    NSArray *entities = index < _answerEntities.count ? _answerEntities[index] : nil;
    return entities.count != 0 ? entities : nil;
}

- (TGPollMediaAttachment *)pollAttachment
{
    NSMutableArray *answers = [[NSMutableArray alloc] initWithCapacity:_answers.count];
    NSMutableArray *voters = [[NSMutableArray alloc] initWithCapacity:_answers.count];
    [_answers enumerateObjectsUsingBlock:^(NSString *text, NSUInteger index, __unused BOOL *stop)
    {
        NSData *option = [TGPreparedPollMessage optionForIndex:index];
        [answers addObject:[[TGPollAnswer alloc] initWithText:text entities:[self entitiesForAnswerAtIndex:index] option:option media:[self mediaForAnswerAtIndex:index].attachment addedById:0 date:0]];
        [voters addObject:[[TGPollAnswerVoters alloc] initWithOption:option chosen:false correct:[_correctAnswerIndices containsObject:@((int32_t)index)] voters:0]];
    }];
    TGPollResults *results = [[TGPollResults alloc] initWithMin:false voters:voters hasTotalVoters:true totalVoters:0 recentVoterIds:nil solution:_solution solutionEntities:_solutionEntities solutionMedia:_solutionMedia.attachment unreadVotes:TGPollUnreadVotesNone canViewStats:false];
    int64_t pollId = self.randomId != 0 ? self.randomId : 1;
    return [[TGPollMediaAttachment alloc] initWithPollId:pollId flags:[self pollFlags] | TGPollFlagCreator question:_question questionEntities:_questionEntities answers:answers closePeriod:_closePeriod closeDate:_closeDate countries:_countries pollHash:0 results:results attachedMedia:_attachedMedia.attachment];
}

- (TLInputMedia *)inputMedia
{
    OGTLPollValue *poll = [[OGTLPollValue alloc] init];
    poll.pollId = 0;
    poll.flags = [self pollFlags];
    poll.question = _question;
    poll.questionEntities = [TGModernSendCommonMessageActor convertEntities:_questionEntities];
    NSMutableArray *answers = [[NSMutableArray alloc] initWithCapacity:_answers.count];
    [_answers enumerateObjectsUsingBlock:^(NSString *text, NSUInteger index, __unused BOOL *stop)
    {
        OGTLPollAnswerValue *answer = [[OGTLPollAnswerValue alloc] init];
        answer.text = text;
        answer.entities = [TGModernSendCommonMessageActor convertEntities:[self entitiesForAnswerAtIndex:index]];
        answer.option = [TGPreparedPollMessage optionForIndex:index];
        answer.inputMedia = [self mediaForAnswerAtIndex:index].inputMedia;
        [answers addObject:answer];
    }];
    poll.answers = answers;
    poll.closePeriod = _closePeriod;
    poll.closeDate = _closeDate;
    poll.countries = _countries;
    poll.pollHash = 0;

    TLInputMedia$inputMediaPoll_manual *media = [[TLInputMedia$inputMediaPoll_manual alloc] init];
    media.poll = poll;
    media.correct_answers = _quiz ? _correctAnswerIndices : nil;
    media.solution = _solution;
    media.solution_entities = [TGModernSendCommonMessageActor convertEntities:_solutionEntities];
    media.attached_media = _attachedMedia.inputMedia;
    media.solution_media = _solutionMedia.inputMedia;
    return media;
}

- (TGMessage *)message
{
    TGMessage *message = [[TGMessage alloc] init];
    message.mid = self.mid;
    message.date = self.date;
    message.isBroadcast = self.isBroadcast;
    message.messageLifetime = self.messageLifetime;

    NSMutableArray *attachments = [[NSMutableArray alloc] init];
    [attachments addObject:[self pollAttachment]];

    if (self.replyMessage != nil)
    {
        TGReplyMessageMediaAttachment *replyMedia = [[TGReplyMessageMediaAttachment alloc] init];
        replyMedia.replyMessageId = self.replyMessage.mid;
        replyMedia.replyMessage = self.replyMessage;
        [attachments addObject:replyMedia];
    }

    if (self.replyMarkup != nil)
        [attachments addObject:self.replyMarkup];

    message.mediaAttachments = attachments;
    return message;
}

@end
