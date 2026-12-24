#import "TGPollMediaAttachment+Telegraph.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "TGConversation+Telegraph.h"

#import "TGMessage+Telegraph.h"
#import "TGModernSendCommonMessageActor.h"

@implementation TGPollMediaAttachment (Telegraph)

+ (NSArray *)peerIdsWithTelegraphPeers:(NSArray *)peers
{
    NSMutableArray *peerIds = [[NSMutableArray alloc] initWithCapacity:peers.count];
    for (id peer in peers)
    {
        int64_t peerId = [peer isKindOfClass:[TLPeer class]] ? [self peerIdWithTelegraphPeer:peer] : 0;
        if (peerId != 0)
            [peerIds addObject:@(peerId)];
    }
    return peerIds;
}

+ (TGMediaAttachment *)pollMediaWithTelegraphMedia:(id)media
{
    if (![media isKindOfClass:[TLMessageMedia class]] || [media isKindOfClass:[TLMessageMedia$messageMediaPollModern class]])
        return nil;
    for (TGMediaAttachment *attachment in [TGMessage parseTelegraphMedia:media mediaLifetime:NULL cid:0 mid:0])
    {
        if ([TGPollMediaAttachment isSupportedPollMedia:attachment])
            return attachment;
    }
    return nil;
}

+ (TGPollMediaAttachment *)pollWithTelegraphPoll:(OGTLPollValue *)poll results:(OGTLPollResultsValue *)results
{
    return [self pollWithTelegraphPoll:poll results:results attachedMedia:nil];
}

+ (TGPollMediaAttachment *)pollWithTelegraphPoll:(OGTLPollValue *)poll results:(OGTLPollResultsValue *)results attachedMedia:(id)attachedMedia
{
    if (poll == nil || poll.pollId == 0)
        return nil;

    NSMutableArray *answers = [[NSMutableArray alloc] initWithCapacity:poll.answers.count];
    for (OGTLPollAnswerValue *answer in poll.answers)
    {
        if (![answer isKindOfClass:[OGTLPollAnswerValue class]] || answer.option == nil)
            continue;
        bool hasAuthor = (answer.flags & (1 << 1)) != 0;
        int64_t addedById = hasAuthor && [answer.addedBy isKindOfClass:[TLPeer class]] ? [self peerIdWithTelegraphPeer:answer.addedBy] : 0;
        [answers addObject:[[TGPollAnswer alloc] initWithText:answer.text entities:[TGMessage parseTelegraphEntities:answer.entities] option:answer.option media:[self pollMediaWithTelegraphMedia:answer.media] addedById:addedById date:hasAuthor ? answer.date : 0]];
    }

    return [[TGPollMediaAttachment alloc] initWithPollId:poll.pollId flags:poll.flags question:poll.question questionEntities:[TGMessage parseTelegraphEntities:poll.questionEntities] answers:answers closePeriod:(poll.flags & TGPollFlagClosePeriod) ? poll.closePeriod : 0 closeDate:(poll.flags & TGPollFlagCloseDate) ? poll.closeDate : 0 countries:poll.countries pollHash:poll.pollHash results:[self pollResultsWithTelegraphResults:results] attachedMedia:[self pollMediaWithTelegraphMedia:attachedMedia]];
}

+ (TGPollResults *)pollResultsWithTelegraphResults:(OGTLPollResultsValue *)results
{
    if (results == nil)
        return nil;

    NSMutableArray *voters = nil;
    if (results.flags & (1 << 1))
    {
        voters = [[NSMutableArray alloc] initWithCapacity:results.results.count];
        for (OGTLPollAnswerVotersValue *answerVoters in results.results)
        {
            if (![answerVoters isKindOfClass:[OGTLPollAnswerVotersValue class]] || answerVoters.option == nil)
                continue;
            bool hasVoters = (answerVoters.flags & (1 << 2)) != 0;
            [voters addObject:[[TGPollAnswerVoters alloc] initWithOption:answerVoters.option chosen:(answerVoters.flags & (1 << 0)) != 0 correct:(answerVoters.flags & (1 << 1)) != 0 hasVoters:hasVoters voters:hasVoters ? answerVoters.voters : 0 recentVoterIds:hasVoters ? [self peerIdsWithTelegraphPeers:answerVoters.recentVoters] : nil]];
        }
    }

    bool min = (results.flags & (1 << 0)) != 0;
    NSArray *recentVoterIds = (results.flags & (1 << 3)) ? [self peerIdsWithTelegraphPeers:results.recentVoters] : @[];
    bool hasSolution = (results.flags & (1 << 4)) != 0 && results.solution.length != 0;
    TGPollUnreadVotes unreadVotes = TGPollUnreadVotesUnknown;
    if (!min)
        unreadVotes = (results.flags & (1 << 6)) ? TGPollUnreadVotesPresent : TGPollUnreadVotesNone;

    return [[TGPollResults alloc] initWithMin:min voters:voters hasTotalVoters:(results.flags & (1 << 2)) != 0 totalVoters:results.totalVoters recentVoterIds:recentVoterIds solution:hasSolution ? results.solution : nil solutionEntities:hasSolution ? [TGMessage parseTelegraphEntities:results.solutionEntities] : nil solutionMedia:hasSolution ? [self pollMediaWithTelegraphMedia:results.solutionMedia] : nil unreadVotes:unreadVotes canViewStats:(results.flags & (1 << 7)) != 0];
}

+ (int64_t)peerIdWithTelegraphPeer:(TLPeer *)peer
{
    return TGPeerIdFromTelegraphPeer(peer);
}

- (OGTLPollValue *)telegraphPollForClosing
{
    OGTLPollValue *poll = [[OGTLPollValue alloc] init];
    poll.pollId = self.pollId;
    poll.flags = (self.flags | TGPollFlagClosed) & ~TGPollFlagCreator;
    poll.question = self.question;
    poll.questionEntities = [TGModernSendCommonMessageActor convertEntities:self.questionEntities];
    NSMutableArray *answers = [[NSMutableArray alloc] initWithCapacity:self.answers.count];
    for (TGPollAnswer *answer in self.answers)
    {
        OGTLPollAnswerValue *answerValue = [[OGTLPollAnswerValue alloc] init];
        answerValue.text = answer.text;
        answerValue.entities = [TGModernSendCommonMessageActor convertEntities:answer.entities];
        answerValue.option = answer.option;
        [answers addObject:answerValue];
    }
    poll.answers = answers;
    poll.closePeriod = self.closePeriod;
    poll.closeDate = self.closeDate;
    poll.countries = self.countries;
    poll.pollHash = 0;
    return poll;
}

@end
