#import "TGPollMediaAttachment.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/NSInputStream+TL.h"

static id TGPollDecodedObject(NSCoder *coder, NSString *key, Class objectClass)
{
    id object = [coder decodeObjectForKey:key];
    return [object isKindOfClass:objectClass] ? object : nil;
}

static NSArray *TGPollDecodedArray(NSCoder *coder, NSString *key, Class itemClass)
{
    NSArray *array = TGPollDecodedObject(coder, key, [NSArray class]);
    if (array == nil)
        return nil;
    for (id item in array)
    {
        if (![item isKindOfClass:itemClass])
            return nil;
    }
    return array;
}

static NSData *TGPollEncodedMedia(TGMediaAttachment *media)
{
    if (media == nil)
        return nil;
    return [TGMessage serializeAttachment:media];
}

static TGMediaAttachment *TGPollDecodedMedia(NSCoder *coder, NSString *key)
{
    NSData *data = TGPollDecodedObject(coder, key, [NSData class]);
    if (data.length == 0)
        return nil;
    for (TGMediaAttachment *attachment in [TGMessage parseMediaAttachments:data])
    {
        if ([TGPollMediaAttachment isSupportedPollMedia:attachment])
            return attachment;
    }
    return nil;
}

static bool TGPollObjectsEqual(id first, id second)
{
    return first == second || (first != nil && second != nil && [first isEqual:second]);
}

static bool TGPollMediaEqual(TGMediaAttachment *first, TGMediaAttachment *second)
{
    if (first == second)
        return true;
    if (first == nil || second == nil)
        return false;
    return TGPollObjectsEqual(TGPollEncodedMedia(first), TGPollEncodedMedia(second));
}

static void TGPollAppendPeerIds(NSArray *peerIds, NSMutableArray *result)
{
    for (NSNumber *peerId in peerIds)
    {
        if ([peerId longLongValue] != 0 && ![result containsObject:peerId])
            [result addObject:peerId];
    }
}

static uint32_t TGPollChecksum(NSData *data)
{
    uint32_t value = 0xffffffffU;
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger length = data.length;
    for (NSUInteger index = 0; index < length; index++)
    {
        value ^= bytes[index];
        for (int bit = 0; bit < 8; bit++)
            value = (value >> 1) ^ (0xedb88320U & (uint32_t)(-(int32_t)(value & 1)));
    }
    return ~value;
}

@implementation TGPollAnswer

- (instancetype)initWithText:(NSString *)text option:(NSData *)option
{
    return [self initWithText:text entities:nil option:option media:nil addedById:0 date:0];
}

- (instancetype)initWithText:(NSString *)text entities:(NSArray *)entities option:(NSData *)option media:(TGMediaAttachment *)media addedById:(int64_t)addedById date:(int32_t)date
{
    self = [super init];
    if (self != nil)
    {
        _text = [text copy] ?: @"";
        _entities = entities.count != 0 ? [entities copy] : nil;
        _option = [option copy] ?: [NSData data];
        _media = [TGPollMediaAttachment isSupportedPollMedia:media] ? media : nil;
        _addedById = addedById;
        _date = date;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    return [self initWithText:TGPollDecodedObject(aDecoder, @"text", [NSString class]) entities:TGPollDecodedArray(aDecoder, @"entities", [TGMessageEntity class]) option:TGPollDecodedObject(aDecoder, @"option", [NSData class]) media:TGPollDecodedMedia(aDecoder, @"media") addedById:[aDecoder decodeInt64ForKey:@"addedById"] date:[aDecoder decodeInt32ForKey:@"date"]];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    [aCoder encodeObject:_text forKey:@"text"];
    if (_entities != nil)
        [aCoder encodeObject:_entities forKey:@"entities"];
    [aCoder encodeObject:_option forKey:@"option"];
    NSData *media = TGPollEncodedMedia(_media);
    if (media != nil)
        [aCoder encodeObject:media forKey:@"media"];
    [aCoder encodeInt64:_addedById forKey:@"addedById"];
    [aCoder encodeInt32:_date forKey:@"date"];
}

- (bool)isEqualToAnswer:(TGPollAnswer *)answer
{
    if (answer == nil)
        return false;
    return [_text isEqualToString:answer.text] && [_option isEqualToData:answer.option] && TGPollObjectsEqual(_entities, answer.entities) && _addedById == answer.addedById && _date == answer.date && TGPollMediaEqual(_media, answer.media);
}

@end

@implementation TGPollAnswerVoters

- (instancetype)initWithOption:(NSData *)option chosen:(bool)chosen correct:(bool)correct voters:(int32_t)voters
{
    return [self initWithOption:option chosen:chosen correct:correct hasVoters:true voters:voters recentVoterIds:nil];
}

- (instancetype)initWithOption:(NSData *)option chosen:(bool)chosen correct:(bool)correct hasVoters:(bool)hasVoters voters:(int32_t)voters recentVoterIds:(NSArray *)recentVoterIds
{
    self = [super init];
    if (self != nil)
    {
        _option = [option copy] ?: [NSData data];
        _chosen = chosen;
        _correct = correct;
        _hasVoters = hasVoters;
        _voters = hasVoters ? MAX(0, voters) : 0;
        _recentVoterIds = recentVoterIds.count != 0 ? [recentVoterIds copy] : nil;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    bool hasVoters = [aDecoder containsValueForKey:@"hasVoters"] ? [aDecoder decodeBoolForKey:@"hasVoters"] : true;
    return [self initWithOption:TGPollDecodedObject(aDecoder, @"option", [NSData class]) chosen:[aDecoder decodeBoolForKey:@"chosen"] correct:[aDecoder decodeBoolForKey:@"correct"] hasVoters:hasVoters voters:[aDecoder decodeInt32ForKey:@"voters"] recentVoterIds:TGPollDecodedArray(aDecoder, @"recentVoterIds", [NSNumber class])];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    [aCoder encodeObject:_option forKey:@"option"];
    [aCoder encodeBool:_chosen forKey:@"chosen"];
    [aCoder encodeBool:_correct forKey:@"correct"];
    [aCoder encodeBool:_hasVoters forKey:@"hasVoters"];
    [aCoder encodeInt32:_voters forKey:@"voters"];
    if (_recentVoterIds != nil)
        [aCoder encodeObject:_recentVoterIds forKey:@"recentVoterIds"];
}

@end

@implementation TGPollResults

- (instancetype)initWithMin:(bool)min voters:(NSArray *)voters hasTotalVoters:(bool)hasTotalVoters totalVoters:(int32_t)totalVoters recentVoterIds:(NSArray *)recentVoterIds solution:(NSString *)solution
{
    return [self initWithMin:min voters:voters hasTotalVoters:hasTotalVoters totalVoters:totalVoters recentVoterIds:recentVoterIds solution:solution solutionEntities:nil solutionMedia:nil unreadVotes:TGPollUnreadVotesUnknown canViewStats:false];
}

- (instancetype)initWithMin:(bool)min voters:(NSArray *)voters hasTotalVoters:(bool)hasTotalVoters totalVoters:(int32_t)totalVoters recentVoterIds:(NSArray *)recentVoterIds solution:(NSString *)solution solutionEntities:(NSArray *)solutionEntities solutionMedia:(TGMediaAttachment *)solutionMedia unreadVotes:(TGPollUnreadVotes)unreadVotes canViewStats:(bool)canViewStats
{
    self = [super init];
    if (self != nil)
    {
        _min = min;
        _voters = [voters copy];
        _hasTotalVoters = hasTotalVoters;
        _totalVoters = hasTotalVoters ? MAX(0, totalVoters) : 0;
        _recentVoterIds = [recentVoterIds copy];
        _solution = solution.length != 0 ? [solution copy] : nil;
        _solutionEntities = _solution != nil && solutionEntities.count != 0 ? [solutionEntities copy] : nil;
        _solutionMedia = _solution != nil && [TGPollMediaAttachment isSupportedPollMedia:solutionMedia] ? solutionMedia : nil;
        _unreadVotes = unreadVotes;
        _canViewStats = canViewStats;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    int32_t unreadVotes = [aDecoder decodeInt32ForKey:@"unreadVotes"];
    if (unreadVotes < TGPollUnreadVotesUnknown || unreadVotes > TGPollUnreadVotesPresent)
        unreadVotes = TGPollUnreadVotesUnknown;
    return [self initWithMin:[aDecoder decodeBoolForKey:@"min"] voters:TGPollDecodedArray(aDecoder, @"voters", [TGPollAnswerVoters class]) hasTotalVoters:[aDecoder decodeBoolForKey:@"hasTotalVoters"] totalVoters:[aDecoder decodeInt32ForKey:@"totalVoters"] recentVoterIds:TGPollDecodedArray(aDecoder, @"recentVoterIds", [NSNumber class]) solution:TGPollDecodedObject(aDecoder, @"solution", [NSString class]) solutionEntities:TGPollDecodedArray(aDecoder, @"solutionEntities", [TGMessageEntity class]) solutionMedia:TGPollDecodedMedia(aDecoder, @"solutionMedia") unreadVotes:(TGPollUnreadVotes)unreadVotes canViewStats:[aDecoder decodeBoolForKey:@"canViewStats"]];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    [aCoder encodeBool:_min forKey:@"min"];
    if (_voters != nil)
        [aCoder encodeObject:_voters forKey:@"voters"];
    [aCoder encodeBool:_hasTotalVoters forKey:@"hasTotalVoters"];
    [aCoder encodeInt32:_totalVoters forKey:@"totalVoters"];
    if (_recentVoterIds != nil)
        [aCoder encodeObject:_recentVoterIds forKey:@"recentVoterIds"];
    if (_solution != nil)
        [aCoder encodeObject:_solution forKey:@"solution"];
    if (_solutionEntities != nil)
        [aCoder encodeObject:_solutionEntities forKey:@"solutionEntities"];
    NSData *solutionMedia = TGPollEncodedMedia(_solutionMedia);
    if (solutionMedia != nil)
        [aCoder encodeObject:solutionMedia forKey:@"solutionMedia"];
    [aCoder encodeInt32:(int32_t)_unreadVotes forKey:@"unreadVotes"];
    [aCoder encodeBool:_canViewStats forKey:@"canViewStats"];
}

- (TGPollAnswerVoters *)votersForOption:(NSData *)option
{
    for (TGPollAnswerVoters *voters in _voters)
    {
        if ([voters.option isEqualToData:option])
            return voters;
    }
    return nil;
}

- (int32_t)effectiveTotalVoters
{
    if (_hasTotalVoters)
        return _totalVoters;
    int32_t total = 0;
    for (TGPollAnswerVoters *voters in _voters)
        total += voters.voters;
    return total;
}

- (TGPollResults *)resultsByApplyingResults:(TGPollResults *)results
{
    if (results == nil)
        return self;
    if (!results.min)
        return results;

    NSArray *voters = _voters;
    if (results.voters != nil)
    {
        if (_voters != nil)
        {
            NSMutableArray *mergedVoters = [[NSMutableArray alloc] initWithCapacity:results.voters.count];
            for (TGPollAnswerVoters *answerVoters in results.voters)
            {
                TGPollAnswerVoters *previous = [self votersForOption:answerVoters.option];
                [mergedVoters addObject:[[TGPollAnswerVoters alloc] initWithOption:answerVoters.option chosen:previous.chosen correct:previous.correct || answerVoters.correct hasVoters:answerVoters.hasVoters voters:answerVoters.voters recentVoterIds:answerVoters.recentVoterIds]];
            }
            voters = mergedVoters;
        }
        else
            voters = results.voters;
    }

    bool hasSolution = results.solution != nil;
    return [[TGPollResults alloc] initWithMin:_min && results.min voters:voters hasTotalVoters:results.hasTotalVoters || _hasTotalVoters totalVoters:results.hasTotalVoters ? results.totalVoters : _totalVoters recentVoterIds:results.recentVoterIds solution:hasSolution ? results.solution : _solution solutionEntities:hasSolution ? results.solutionEntities : _solutionEntities solutionMedia:hasSolution ? results.solutionMedia : _solutionMedia unreadVotes:results.unreadVotes != TGPollUnreadVotesUnknown ? results.unreadVotes : _unreadVotes canViewStats:results.canViewStats];
}

- (TGPollResults *)resultsWithoutUnreadVotes
{
    if (_unreadVotes != TGPollUnreadVotesPresent)
        return self;
    return [[TGPollResults alloc] initWithMin:_min voters:_voters hasTotalVoters:_hasTotalVoters totalVoters:_totalVoters recentVoterIds:_recentVoterIds solution:_solution solutionEntities:_solutionEntities solutionMedia:_solutionMedia unreadVotes:TGPollUnreadVotesNone canViewStats:_canViewStats];
}

@end

@implementation TGPollMediaAttachment

- (instancetype)init
{
    return [self initWithPollId:0 flags:0 question:nil answers:nil closePeriod:0 closeDate:0 countries:nil pollHash:0 results:nil];
}

- (instancetype)initWithPollId:(int64_t)pollId flags:(int32_t)flags question:(NSString *)question answers:(NSArray *)answers closePeriod:(int32_t)closePeriod closeDate:(int32_t)closeDate countries:(NSArray *)countries pollHash:(int64_t)pollHash results:(TGPollResults *)results
{
    return [self initWithPollId:pollId flags:flags question:question questionEntities:nil answers:answers closePeriod:closePeriod closeDate:closeDate countries:countries pollHash:pollHash results:results attachedMedia:nil];
}

- (instancetype)initWithPollId:(int64_t)pollId flags:(int32_t)flags question:(NSString *)question questionEntities:(NSArray *)questionEntities answers:(NSArray *)answers closePeriod:(int32_t)closePeriod closeDate:(int32_t)closeDate countries:(NSArray *)countries pollHash:(int64_t)pollHash results:(TGPollResults *)results attachedMedia:(TGMediaAttachment *)attachedMedia
{
    self = [super init];
    if (self != nil)
    {
        self.type = TGPollMediaAttachmentType;
        _pollId = pollId;
        _flags = flags;
        _question = [question copy] ?: @"";
        _questionEntities = questionEntities.count != 0 ? [questionEntities copy] : nil;
        _answers = [answers copy] ?: @[];
        _closePeriod = MAX(0, closePeriod);
        _closeDate = MAX(0, closeDate);
        _countries = countries.count != 0 ? [countries copy] : nil;
        _pollHash = pollHash;
        _results = results;
        _attachedMedia = [TGPollMediaAttachment isSupportedPollMedia:attachedMedia] ? attachedMedia : nil;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    return [self initWithPollId:[aDecoder decodeInt64ForKey:@"pollId"] flags:[aDecoder decodeInt32ForKey:@"flags"] question:TGPollDecodedObject(aDecoder, @"question", [NSString class]) questionEntities:TGPollDecodedArray(aDecoder, @"questionEntities", [TGMessageEntity class]) answers:TGPollDecodedArray(aDecoder, @"answers", [TGPollAnswer class]) closePeriod:[aDecoder decodeInt32ForKey:@"closePeriod"] closeDate:[aDecoder decodeInt32ForKey:@"closeDate"] countries:TGPollDecodedArray(aDecoder, @"countries", [NSString class]) pollHash:[aDecoder decodeInt64ForKey:@"pollHash"] results:TGPollDecodedObject(aDecoder, @"results", [TGPollResults class]) attachedMedia:TGPollDecodedMedia(aDecoder, @"attachedMedia")];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    [aCoder encodeInt64:_pollId forKey:@"pollId"];
    [aCoder encodeInt32:_flags forKey:@"flags"];
    [aCoder encodeObject:_question forKey:@"question"];
    if (_questionEntities != nil)
        [aCoder encodeObject:_questionEntities forKey:@"questionEntities"];
    [aCoder encodeObject:_answers forKey:@"answers"];
    [aCoder encodeInt32:_closePeriod forKey:@"closePeriod"];
    [aCoder encodeInt32:_closeDate forKey:@"closeDate"];
    if (_countries != nil)
        [aCoder encodeObject:_countries forKey:@"countries"];
    [aCoder encodeInt64:_pollHash forKey:@"pollHash"];
    if (_results != nil)
        [aCoder encodeObject:_results forKey:@"results"];
    NSData *attachedMedia = TGPollEncodedMedia(_attachedMedia);
    if (attachedMedia != nil)
        [aCoder encodeObject:attachedMedia forKey:@"attachedMedia"];
}

- (void)serialize:(NSMutableData *)data
{
    NSData *serializedData = [NSKeyedArchiver archivedDataWithRootObject:self];
    int32_t length = (int32_t)serializedData.length;
    [data appendBytes:&length length:4];
    [data appendData:serializedData];
}

- (TGMediaAttachment *)parseMediaAttachment:(NSInputStream *)is
{
    int32_t length = [is readInt32];
    NSData *data = [is readData:length];
    @try
    {
        id attachment = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        if ([attachment isKindOfClass:[TGPollMediaAttachment class]] && ((TGPollMediaAttachment *)attachment).pollId != 0)
            return attachment;
    }
    @catch (__unused NSException *e)
    {
    }
    return nil;
}

- (bool)closed
{
    return (_flags & TGPollFlagClosed) != 0;
}

- (bool)publicVoters
{
    return (_flags & TGPollFlagPublicVoters) != 0;
}

- (bool)multipleChoice
{
    return (_flags & TGPollFlagMultipleChoice) != 0;
}

- (bool)quiz
{
    return (_flags & TGPollFlagQuiz) != 0;
}

- (bool)openAnswers
{
    return (_flags & TGPollFlagOpenAnswers) != 0;
}

- (bool)revotingDisabled
{
    return (_flags & TGPollFlagRevotingDisabled) != 0;
}

- (bool)shuffleAnswers
{
    return (_flags & TGPollFlagShuffleAnswers) != 0;
}

- (bool)hideResultsUntilClose
{
    return (_flags & TGPollFlagHideResultsUntilClose) != 0;
}

- (bool)creator
{
    return (_flags & TGPollFlagCreator) != 0;
}

- (bool)subscribersOnly
{
    return (_flags & TGPollFlagSubscribersOnly) != 0;
}

- (int32_t)deadlineWithMessageDate:(int32_t)messageDate
{
    if (_closeDate != 0)
        return _closeDate;
    if (_closePeriod != 0 && messageDate > 0)
        return messageDate + _closePeriod;
    return 0;
}

- (bool)isClosedAtTime:(int32_t)time
{
    return [self closed] || (_closeDate != 0 && time >= _closeDate);
}

- (bool)hasVoted
{
    for (TGPollAnswerVoters *voters in _results.voters)
    {
        if (voters.chosen)
            return true;
    }
    return false;
}

- (NSArray *)chosenOptions
{
    NSMutableArray *options = [[NSMutableArray alloc] init];
    for (TGPollAnswerVoters *voters in _results.voters)
    {
        if (voters.chosen)
            [options addObject:voters.option];
    }
    return options;
}

- (NSArray *)correctAnswerIndices
{
    NSMutableArray *indices = [[NSMutableArray alloc] init];
    [_answers enumerateObjectsUsingBlock:^(TGPollAnswer *answer, NSUInteger index, __unused BOOL *stop)
    {
        if ([_results votersForOption:answer.option].correct)
            [indices addObject:@((int32_t)index)];
    }];
    return indices;
}

- (TGPollAnswer *)answerForOption:(NSData *)option
{
    for (TGPollAnswer *answer in _answers)
    {
        if ([answer.option isEqualToData:option])
            return answer;
    }
    return nil;
}

- (NSArray *)answersShuffledForUserId:(int64_t)userId
{
    if (![self shuffleAnswers] || [self creator] || _answers.count < 2)
        return _answers;

    NSData *userPrefix = [[[NSString alloc] initWithFormat:@"%lld", userId] dataUsingEncoding:NSUTF8StringEncoding];
    NSData *pollSuffix = [[[NSString alloc] initWithFormat:@"%lld", _pollId] dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableArray *entries = [[NSMutableArray alloc] initWithCapacity:_answers.count];
    [_answers enumerateObjectsUsingBlock:^(TGPollAnswer *answer, NSUInteger index, __unused BOOL *stop)
    {
        NSMutableData *seed = [[NSMutableData alloc] initWithData:userPrefix];
        [seed appendData:answer.option];
        [seed appendData:pollSuffix];
        uint32_t value = TGPollChecksum(seed);
        [entries addObject:@[@(value), @(index), answer]];
    }];
    [entries sortUsingComparator:^NSComparisonResult(NSArray *first, NSArray *second)
    {
        uint32_t firstValue = [first[0] unsignedIntValue];
        uint32_t secondValue = [second[0] unsignedIntValue];
        if (firstValue != secondValue)
            return firstValue < secondValue ? NSOrderedAscending : NSOrderedDescending;
        return [first[1] compare:second[1]];
    }];
    NSMutableArray *answers = [[NSMutableArray alloc] initWithCapacity:entries.count];
    for (NSArray *entry in entries)
        [answers addObject:entry[2]];
    return answers;
}

- (NSArray *)relatedPeerIds
{
    NSMutableArray *peerIds = [[NSMutableArray alloc] init];
    TGPollAppendPeerIds(_results.recentVoterIds, peerIds);
    for (TGPollAnswerVoters *voters in _results.voters)
        TGPollAppendPeerIds(voters.recentVoterIds, peerIds);
    for (TGPollAnswer *answer in _answers)
    {
        if (answer.addedById != 0)
            TGPollAppendPeerIds(@[@(answer.addedById)], peerIds);
    }
    return peerIds;
}

- (TGPollMediaAttachment *)pollByApplyingPoll:(TGPollMediaAttachment *)poll results:(TGPollResults *)results
{
    TGPollMediaAttachment *definition = poll != nil ? poll : self;
    TGPollResults *mergedResults = _results;
    if (results != nil)
        mergedResults = mergedResults != nil ? [mergedResults resultsByApplyingResults:results] : results;
    return [[TGPollMediaAttachment alloc] initWithPollId:_pollId flags:definition.flags question:definition.question questionEntities:definition.questionEntities answers:definition.answers closePeriod:definition.closePeriod closeDate:definition.closeDate countries:definition.countries pollHash:definition.pollHash results:mergedResults attachedMedia:definition.attachedMedia ?: _attachedMedia];
}

- (TGPollMediaAttachment *)pollWithResults:(TGPollResults *)results
{
    return [[TGPollMediaAttachment alloc] initWithPollId:_pollId flags:_flags question:_question questionEntities:_questionEntities answers:_answers closePeriod:_closePeriod closeDate:_closeDate countries:_countries pollHash:_pollHash results:results attachedMedia:_attachedMedia];
}

- (TGPollMediaAttachment *)closedPoll
{
    return [[TGPollMediaAttachment alloc] initWithPollId:_pollId flags:_flags | TGPollFlagClosed question:_question questionEntities:_questionEntities answers:_answers closePeriod:_closePeriod closeDate:_closeDate countries:_countries pollHash:_pollHash results:_results attachedMedia:_attachedMedia];
}

- (NSString *)previewText
{
    NSString *text = _question.length != 0 ? _question : TGLocalized(@"Message.Poll");
    if (iosMajorVersion() >= 5)
        return [@"📊 " stringByAppendingString:text];
    return text;
}

+ (TGPollMediaAttachment *)pollInMediaAttachments:(NSArray *)mediaAttachments
{
    for (id attachment in mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGPollMediaAttachment class]])
            return attachment;
    }
    return nil;
}

+ (bool)isSupportedPollMedia:(TGMediaAttachment *)media
{
    return [media isKindOfClass:[TGImageMediaAttachment class]] || [media isKindOfClass:[TGVideoMediaAttachment class]] || [media isKindOfClass:[TGDocumentMediaAttachment class]] || [media isKindOfClass:[TGLocationMediaAttachment class]] || [media isKindOfClass:[TGAudioMediaAttachment class]];
}

@end
