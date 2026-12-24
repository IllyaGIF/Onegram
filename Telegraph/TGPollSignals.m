#import "TGPollSignals.h"
#import "TGOnegramGhostPolicy.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGPollMediaAttachment+Telegraph.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGDatabaseUpdateMessage.h"
#import "TGMessage+Telegraph.h"
#import "TGModernSendCommonMessageActor.h"
#import "TGUserDataRequestBuilder.h"
#import "TGPeerSettingsSignals.h"
#import "TLRPCmessages_sendMessage_manual.h"
#import "TLUpdates+TG.h"

NSString *const TGPollErrorMemberRestricted = @"POLL_MEMBER_RESTRICTED";

static NSMutableDictionary *TGPollMessageIndex(void)
{
    static NSMutableDictionary *index = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        index = [[NSMutableDictionary alloc] init];
    });
    return index;
}

static NSString *TGPollMessageKey(int64_t peerId, int32_t messageId)
{
    return [[NSString alloc] initWithFormat:@"%lld:%d", peerId, messageId];
}

@implementation TGPollVote

- (instancetype)initWithPeerId:(int64_t)peerId options:(NSArray *)options date:(int32_t)date
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _options = [options copy] ?: @[];
        _date = date;
    }
    return self;
}

@end

@implementation TGPollVotesPage

- (instancetype)initWithCount:(int32_t)count votes:(NSArray *)votes nextOffset:(NSString *)nextOffset
{
    self = [super init];
    if (self != nil)
    {
        _count = MAX(0, count);
        _votes = [votes copy] ?: @[];
        _nextOffset = nextOffset.length != 0 ? [nextOffset copy] : nil;
    }
    return self;
}

@end

@interface TGPollSignals ()

+ (NSArray *)registeredMessageKeysForPollId:(int64_t)pollId;
+ (NSArray *)databaseUpdatesForMessages:(NSArray *)messages;

@end

@implementation TGPollSignals

+ (SSignal *)signalByMappingErrorType:(SSignal *)signal
{
    return [signal catch:^SSignal *(id error)
    {
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        return [SSignal fail:errorType.length != 0 ? errorType : error];
    }];
}

+ (SSignal *)updatesSignalForRequest:(TLMetaRpc *)request
{
    return [[self signalByMappingErrorType:[[TGTelegramNetworking instance] requestSignal:request]] mapToSignal:^SSignal *(TLUpdates *updates)
    {
        if (![updates isKindOfClass:[TLUpdates class]])
            return [SSignal single:@[]];
        return [TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id
        {
            NSArray *messages = [self messagesByApplyingPollUpdates:[updates updatesList] baseMessages:nil];
            if (messages.count != 0)
                [TGDatabaseInstance() transactionUpdateMessages:[self databaseUpdatesForMessages:messages] updateConversationDatas:nil];
            [[TGTelegramNetworking instance] addUpdates:updates];
            return messages;
        }];
    }];
}

+ (SSignal *)voteWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId options:(NSArray *)options
{
    TLRPCmessages_sendVote_manual *request = [[TLRPCmessages_sendVote_manual alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.msg_id = messageId;
    request.options = options ?: @[];
    return [[self updatesSignalForRequest:request] onCompletion:^
    {
        if (options.count != 0)
            [TGOnegramGhostPolicy readHistoryOfPeerIdAfterInteraction:peerId];
    }];
}

+ (SSignal *)pollResultsWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId pollHash:(int64_t)pollHash
{
    TLRPCmessages_getPollResults_manual *request = [[TLRPCmessages_getPollResults_manual alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.msg_id = messageId;
    request.poll_hash = pollHash;
    return [self updatesSignalForRequest:request];
}

+ (SSignal *)closePoll:(TGPollMediaAttachment *)poll peerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId
{
    TLRPCmessages_editMessagePoll_manual *request = [[TLRPCmessages_editMessagePoll_manual alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.msg_id = messageId;
    request.poll = [poll telegraphPollForClosing];
    request.correct_answers = [poll quiz] ? [poll correctAnswerIndices] : nil;
    request.solution = poll.results.solution;
    request.solution_entities = [TGModernSendCommonMessageActor convertEntities:poll.results.solutionEntities];
    return [self updatesSignalForRequest:request];
}

+ (SSignal *)pollVotesWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId option:(NSData *)option offset:(NSString *)offset limit:(int32_t)limit
{
    TLRPCmessages_getPollVotes_manual *request = [[TLRPCmessages_getPollVotes_manual alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.msg_id = messageId;
    request.option = option;
    request.offset = offset;
    request.limit = limit;
    return [[self signalByMappingErrorType:[[TGTelegramNetworking instance] requestSignal:request]] map:^id(TLPollVotesList_manual *result)
    {
        if (![result isKindOfClass:[TLPollVotesList_manual class]])
            return [[TGPollVotesPage alloc] initWithCount:0 votes:nil nextOffset:nil];

        [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
        [TGPeerSettingsSignals applyChats:result.chats];

        NSMutableArray *votes = [[NSMutableArray alloc] initWithCapacity:result.votes.count];
        for (TLPollPeerVote_manual *vote in result.votes)
        {
            if (![vote isKindOfClass:[TLPollPeerVote_manual class]])
                continue;
            int64_t voterId = [TGPollMediaAttachment peerIdWithTelegraphPeer:vote.peer];
            if (voterId == 0)
                continue;
            NSArray *options = vote.options.count != 0 ? vote.options : (option != nil ? @[option] : @[]);
            [votes addObject:[[TGPollVote alloc] initWithPeerId:voterId options:options date:vote.date]];
        }
        return [[TGPollVotesPage alloc] initWithCount:result.count votes:votes nextOffset:result.nextOffset];
    }];
}

+ (SSignal *)addAnswerWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId text:(NSString *)text entities:(NSArray *)entities inputMedia:(TLInputMedia *)inputMedia
{
    OGTLPollAnswerValue *answer = [[OGTLPollAnswerValue alloc] init];
    answer.text = text ?: @"";
    answer.entities = [TGModernSendCommonMessageActor convertEntities:entities];
    answer.inputMedia = inputMedia;

    TLRPCmessages_addPollAnswer_manual *request = [[TLRPCmessages_addPollAnswer_manual alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.msg_id = messageId;
    request.answer = answer;
    return [self updatesSignalForRequest:request];
}

+ (SSignal *)deleteAnswerWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId option:(NSData *)option
{
    TLRPCmessages_deletePollAnswer_manual *request = [[TLRPCmessages_deletePollAnswer_manual alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.msg_id = messageId;
    request.option = option;
    return [self updatesSignalForRequest:request];
}

+ (SSignal *)unreadPollVoteMessagesWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash topMessageId:(int32_t)topMessageId offsetId:(int32_t)offsetId limit:(int32_t)limit
{
    TLRPCmessages_getUnreadPollVotes_manual *request = [[TLRPCmessages_getUnreadPollVotes_manual alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.top_msg_id = topMessageId;
    request.offset_id = offsetId;
    request.limit = limit;
    return [[self signalByMappingErrorType:[[TGTelegramNetworking instance] requestSignal:request]] map:^id(TLmessages_Messages *result)
    {
        if (![result isKindOfClass:[TLmessages_Messages class]])
            return @[];

        [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
        [TGPeerSettingsSignals applyChats:result.chats];

        NSMutableArray *messages = [[NSMutableArray alloc] initWithCapacity:result.messages.count];
        for (TLMessage *messageDesc in result.messages)
        {
            TGMessage *message = [[TGMessage alloc] initWithTelegraphMessageDesc:messageDesc];
            if (message.mid != 0 && [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments] != nil)
                [messages addObject:message];
        }
        return messages;
    }];
}

+ (SSignal *)readPollVotesWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash topMessageId:(int32_t)topMessageId
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
        __block void (^recurse)(void) = nil;
        void (^request)(void) = ^
        {
            TLRPCmessages_readPollVotes_manual *readVotes = [[TLRPCmessages_readPollVotes_manual alloc] init];
            readVotes.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
            readVotes.top_msg_id = topMessageId;
            [disposable setDisposable:[[[TGTelegramNetworking instance] requestSignal:readVotes] startWithNext:^(TLmessages_AffectedHistory *result)
            {
                if ([result isKindOfClass:[TLmessages_AffectedHistory class]] && !TGPeerIdIsChannel(peerId))
                    [[TGTelegramNetworking instance] updatePts:result.pts ptsCount:result.pts_count seq:0];
                if ([result isKindOfClass:[TLmessages_AffectedHistory class]] && result.offset > 0)
                {
                    if (recurse != nil)
                        recurse();
                }
                else
                {
                    recurse = nil;
                    [subscriber putCompletion];
                }
            } error:^(id error)
            {
                recurse = nil;
                [subscriber putError:error];
            } completed:nil]];
        };
        recurse = [request copy];
        recurse();
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            recurse = nil;
            [disposable dispose];
        }];
    }];
}

+ (SSignal *)markPollVotesSeenWithPeerId:(int64_t)peerId messageId:(int32_t)messageId
{
    return [TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id
    {
        TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
        TGPollMediaAttachment *poll = [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments];
        if (poll == nil || poll.results.unreadVotes != TGPollUnreadVotesPresent)
            return @[];

        TGPollMediaAttachment *updatedPoll = [poll pollWithResults:[poll.results resultsWithoutUnreadVotes]];
        NSMutableArray *attachments = [[NSMutableArray alloc] initWithCapacity:message.mediaAttachments.count];
        for (id attachment in message.mediaAttachments)
            [attachments addObject:attachment == poll ? updatedPoll : attachment];
        TGMessage *updatedMessage = [message copy];
        updatedMessage.mediaAttachments = attachments;
        [TGDatabaseInstance() transactionUpdateMessages:[self databaseUpdatesForMessages:@[updatedMessage]] updateConversationDatas:nil];
        return @[updatedMessage];
    }];
}

+ (NSString *)serviceTextForAction:(TGActionMediaAttachment *)action outgoing:(bool)outgoing authorName:(NSString *)authorName
{
    bool removed = action.actionType == TGMessageActionPollAnswerRemoved;
    NSString *text = action.actionData[@"text"] ?: @"";
    if (outgoing || authorName.length == 0)
        return [[NSString alloc] initWithFormat:TGLocalized(removed ? @"Notification.PollOptionRemovedYou" : @"Notification.PollOptionAddedYou"), text];
    return [[NSString alloc] initWithFormat:TGLocalized(removed ? @"Notification.PollOptionRemoved" : @"Notification.PollOptionAdded"), authorName, text];
}

+ (void)reloadForAccountSwitch
{
    NSMutableDictionary *index = TGPollMessageIndex();
    @synchronized (index)
    {
        [index removeAllObjects];
    }
}

+ (void)registerPollId:(int64_t)pollId peerId:(int64_t)peerId messageId:(int32_t)messageId
{
    if (pollId == 0 || peerId == 0 || messageId <= 0)
        return;
    NSMutableDictionary *index = TGPollMessageIndex();
    @synchronized (index)
    {
        NSMutableSet *messageKeys = index[@(pollId)] ?: [NSMutableSet set];
        [messageKeys addObject:TGPollMessageKey(peerId, messageId)];
        index[@(pollId)] = messageKeys;
    }
}

+ (NSArray *)registeredMessageKeysForPollId:(int64_t)pollId
{
    NSMutableDictionary *index = TGPollMessageIndex();
    @synchronized (index)
    {
        return [index[@(pollId)] allObjects] ?: @[];
    }
}

+ (TGMessage *)message:(TGMessage *)message byApplyingPoll:(TGPollMediaAttachment *)poll pollId:(int64_t)pollId results:(TGPollResults *)results
{
    if (message == nil)
        return nil;
    bool changed = false;
    NSMutableArray *attachments = [[NSMutableArray alloc] initWithCapacity:message.mediaAttachments.count];
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGPollMediaAttachment class]] && ((TGPollMediaAttachment *)attachment).pollId == pollId)
        {
            [attachments addObject:[(TGPollMediaAttachment *)attachment pollByApplyingPoll:poll results:results]];
            changed = true;
        }
        else
            [attachments addObject:attachment];
    }
    if (!changed)
        return nil;
    TGMessage *updatedMessage = [message copy];
    updatedMessage.mediaAttachments = attachments;
    return updatedMessage;
}

+ (NSArray *)messageUpdatesForPollUpdates:(NSArray *)updates baseMessages:(NSArray *)baseMessages
{
    return [self databaseUpdatesForMessages:[self messagesByApplyingPollUpdates:updates baseMessages:baseMessages]];
}

+ (NSArray *)databaseUpdatesForMessages:(NSArray *)messages
{
    NSMutableArray *messageUpdates = [[NSMutableArray alloc] initWithCapacity:messages.count];
    for (TGMessage *message in messages)
        [messageUpdates addObject:[[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:message.cid messageId:message.mid message:message dispatchEdited:true]];
    return messageUpdates;
}

+ (NSArray *)messagesByApplyingPollUpdates:(NSArray *)updates baseMessages:(NSArray *)baseMessages
{
    NSMutableDictionary *updatedMessages = [[NSMutableDictionary alloc] init];
    NSMutableArray *updatedKeys = [[NSMutableArray alloc] init];
    NSMutableDictionary *messagesByKey = [[NSMutableDictionary alloc] init];
    for (TGMessage *message in baseMessages)
        messagesByKey[TGPollMessageKey(message.cid, message.mid)] = message;

    for (TLUpdate$updateMessagePollModern *update in updates)
    {
        if (![update isKindOfClass:[TLUpdate$updateMessagePollModern class]] || update.poll_id == 0)
            continue;

        TGPollMediaAttachment *poll = update.poll != nil ? [TGPollMediaAttachment pollWithTelegraphPoll:update.poll results:nil] : nil;
        TGPollResults *results = [TGPollMediaAttachment pollResultsWithTelegraphResults:update.results];

        NSMutableArray *keys = [[NSMutableArray alloc] initWithArray:[self registeredMessageKeysForPollId:update.poll_id]];
        int64_t updatePeerId = [TGPollMediaAttachment peerIdWithTelegraphPeer:update.peer];
        if (updatePeerId != 0 && update.msg_id > 0)
        {
            NSString *key = TGPollMessageKey(updatePeerId, update.msg_id);
            if (![keys containsObject:key])
                [keys addObject:key];
        }

        for (NSString *key in keys)
        {
            NSArray *components = [key componentsSeparatedByString:@":"];
            if (components.count != 2)
                continue;
            int64_t peerId = [components[0] longLongValue];
            int32_t messageId = [components[1] intValue];

            TGMessage *message = updatedMessages[key];
            if (message == nil)
                message = messagesByKey[key];
            if (message == nil)
                message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
            TGMessage *updatedMessage = [self message:message byApplyingPoll:poll pollId:update.poll_id results:results];
            if (updatedMessage == nil)
                continue;
            if (updatedMessages[key] == nil)
                [updatedKeys addObject:key];
            updatedMessages[key] = updatedMessage;
            [self registerPollId:update.poll_id peerId:peerId messageId:messageId];
        }
    }

    NSMutableArray *messages = [[NSMutableArray alloc] initWithCapacity:updatedKeys.count];
    for (NSString *key in updatedKeys)
        [messages addObject:updatedMessages[key]];
    return messages;
}

@end
