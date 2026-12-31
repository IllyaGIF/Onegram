#import "TLRPCmessages_sendMessage_manual.h"

#import "TL/TLMetaScheme.h"
#import "TL/TLBool.h"
#import "TLMetaClassStore.h"
#import "../../Telegraph/TGTLDynamic.h"

#define OG_COMPAT_MANUAL_RPC(signatureValue, responseClassName, layerValue) \
- (int32_t)TLconstructorSignature { return (int32_t)signatureValue; } \
- (int32_t)TLconstructorName { return -1; } \
- (Class)responseClass { return [responseClassName class]; } \
- (int)layerVersion { return layerValue; }

static void OGCompatWriteVectorHeader(NSOutputStream *os, NSUInteger count)
{
    [os writeInt32:TL_UNIVERSAL_VECTOR_CONSTRUCTOR];
    [os writeInt32:(int32_t)count];
}

static void OGCompatWriteReaction(NSOutputStream *os, NSString *reaction)
{
    if ([reaction hasPrefix:@"◆"] && reaction.length > 1)
    {
        [os writeInt32:(int32_t)0x8935fc73];
        [os writeInt64:[[reaction substringFromIndex:1] longLongValue]];
    }
    else
    {
        [os writeInt32:(int32_t)0x1b2286b8];
        [os writeString:reaction];
    }
}

static void OGCompatWriteInt32Vector(NSOutputStream *os, NSArray *indexes)
{
    OGCompatWriteVectorHeader(os, indexes.count);
    for (NSNumber *index in indexes)
        [os writeInt32:[index intValue]];
}

bool TGMessageSendUsesReplyTo(int32_t topicId, TLInputPeer *monoforumPeer)
{
    return topicId != 0 || monoforumPeer != nil;
}

int32_t TGMessageSendFlags(int32_t flags, int32_t replyMessageId, int32_t topicId, TLInputPeer *monoforumPeer, bool modernReply)
{
    if (!modernReply)
        return flags;
    flags &= ~((1 << 4) | (1 << 0));
    if (replyMessageId != 0 || topicId > 1 || monoforumPeer != nil)
        flags |= (1 << 0);
    return flags;
}

@implementation TGMessageReplyFragment

@end

bool TGMessageSendUsesReplyFragment(TGMessageReplyFragment *fragment, int32_t replyMessageId, TLInputPeer *monoforumPeer)
{
    return fragment != nil && replyMessageId != 0 && monoforumPeer == nil && (fragment.quoteText.length != 0 || fragment.pollOption.length != 0 || fragment.peer != nil);
}

void TGSerializeMessageReply(NSOutputStream *stream, int32_t flags, int32_t replyMessageId, int32_t topicId, TLInputPeer *monoforumPeer, bool modernReply)
{
    TGSerializeMessageReplyFragment(stream, flags, replyMessageId, topicId, monoforumPeer, modernReply, nil);
}

void TGSerializeMessageReplyFragment(NSOutputStream *stream, int32_t flags, int32_t replyMessageId, int32_t topicId, TLInputPeer *monoforumPeer, bool modernReply, TGMessageReplyFragment *fragment)
{
    if ((flags & (1 << 0)) == 0)
        return;
    if (monoforumPeer != nil)
    {
        if (replyMessageId != 0)
        {
            [stream writeInt32:(int32_t)0x75c1ad70];
            [stream writeInt32:(1 << 5)];
            [stream writeInt32:replyMessageId];
        }
        else
            [stream writeInt32:(int32_t)0x69d66c45];
        TLMetaClassStore::serializeObject(stream, monoforumPeer, true);
        return;
    }
    if (!modernReply)
    {
        [stream writeInt32:replyMessageId];
        return;
    }
    int32_t replyId = replyMessageId != 0 ? replyMessageId : topicId;
    bool includeTopId = topicId > 1 && replyId != topicId;
    bool usesFragment = TGMessageSendUsesReplyFragment(fragment, replyMessageId, monoforumPeer);
    TLInputPeer *replyPeer = usesFragment ? fragment.peer : nil;
    bool hasQuote = usesFragment && fragment.quoteText.length != 0;
    bool hasQuoteEntities = hasQuote && fragment.quoteEntities.count != 0;
    bool hasPollOption = usesFragment && !hasQuote && fragment.pollOption.length != 0;
    [stream writeInt32:(int32_t)0x75c1ad70];
    [stream writeInt32:(includeTopId ? (1 << 0) : 0) | (replyPeer != nil ? (1 << 1) : 0) | (hasQuote ? ((1 << 2) | (1 << 4)) : 0) | (hasQuoteEntities ? (1 << 3) : 0) | (hasPollOption ? (1 << 7) : 0)];
    [stream writeInt32:replyId];
    if (includeTopId)
        [stream writeInt32:topicId];
    if (replyPeer != nil)
        TLMetaClassStore::serializeObject(stream, replyPeer, true);
    if (hasQuote)
        [stream writeString:fragment.quoteText];
    if (hasQuoteEntities)
    {
        OGCompatWriteVectorHeader(stream, fragment.quoteEntities.count);
        for (id<TLObject> entity in fragment.quoteEntities)
            TLMetaClassStore::serializeObject(stream, entity, true);
    }
    if (hasQuote)
        [stream writeInt32:fragment.quoteOffset];
    if (hasPollOption)
        [stream writeBytes:fragment.pollOption];
}

@implementation TGIOS6ForwardMessagesToThreadRpc

OG_COMPAT_MANUAL_RPC(0x13704a7c, TLUpdates, 225)

- (void)TLserialize:(NSOutputStream *)os
{
    [os writeInt32:self.flags | (self.scheduleDate != 0 ? (1 << 10) : 0) | (self.sendAs != nil ? (1 << 13) : 0) | (self.effectId != 0 ? (1 << 18) : 0) | (self.allowPaidStars > 0 ? (1 << 21) : 0)];
    TLMetaClassStore::serializeObject(os, self.fromPeer, true);

    OGCompatWriteInt32Vector(os, self.messageIds);

    OGCompatWriteVectorHeader(os, self.randomIds.count);
    for (NSNumber *randomId in self.randomIds)
        [os writeInt64:[randomId longLongValue]];

    TLMetaClassStore::serializeObject(os, self.toPeer, true);
    if ((self.flags & (1 << 9)) != 0)
        [os writeInt32:self.topMessageId];
    if ((self.flags & (1 << 22)) != 0)
    {
        [os writeInt32:(int32_t)0x69d66c45];
        TLMetaClassStore::serializeObject(os, self.monoforumPeer, true);
    }
    if (self.scheduleDate != 0)
        [os writeInt32:self.scheduleDate];
    if (self.sendAs != nil)
        TLMetaClassStore::serializeObject(os, self.sendAs, true);
    if (self.effectId != 0)
        [os writeInt64:self.effectId];
    if (self.allowPaidStars > 0)
        [os writeInt64:self.allowPaidStars];
}

@end

@implementation TLRPCmessages_sendMessage_manual

- (bool)usesModernLayout
{
    return TGMessageSendUsesReplyTo(_forumTopicId, _monoforumPeer) || _sendAs != nil || _replyToStoryPeer != nil || _allowPaidStars > 0 || _effectId != 0 || _scheduleDate != 0 || _serializedRichMessage != nil || [self hasReplyFragment];
}

- (bool)hasReplyFragment
{
    return _replyToStoryPeer == nil && TGMessageSendUsesReplyFragment(_replyFragment, _reply_to_msg_id, _monoforumPeer);
}

- (int32_t)TLconstructorSignature
{
    if (_allowPaidStars > 0 || _effectId != 0 || _scheduleDate != 0 || _serializedRichMessage != nil)
        return (int32_t)0xfef48f62;
    return [self usesModernLayout] ? (int32_t)0x545cd15a : (int32_t)0xFA88427A;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (Class)responseClass
{
    return [TLUpdates class];
}

- (int)layerVersion
{
    return [self usesModernLayout] ? 225 : 26;
}

- (void)TLserialize:(NSOutputStream *)os
{
    bool modernLayout = [self usesModernLayout];
    int32_t flags = TGMessageSendFlags(_flags, _reply_to_msg_id, _forumTopicId, _monoforumPeer, modernLayout);
    if (_replyToStoryPeer != nil)
        flags |= (1 << 0);
    if (_sendAs != nil)
        flags |= (1 << 13);
    if (_allowPaidStars > 0)
        flags |= (1 << 21);
    if (_effectId != 0)
        flags |= (1 << 18);
    if (_scheduleDate != 0)
        flags |= (1 << 10);
    if (_serializedRichMessage != nil)
        flags |= (1 << 23);
    [os writeInt32:flags];
    
    TLMetaClassStore::serializeObject(os, _peer, true);
    
    if (_replyToStoryPeer != nil)
    {
        [os writeInt32:(int32_t)0x5881323a];
        TLMetaClassStore::serializeObject(os, _replyToStoryPeer, true);
        [os writeInt32:_replyToStoryId];
    }
    else
        TGSerializeMessageReplyFragment(os, flags, _reply_to_msg_id, _forumTopicId, _monoforumPeer, modernLayout, _replyFragment);
    
    [os writeString:_message];
    [os writeInt64:_random_id];
    
    if (_flags & (1 << 3))
    {
        OGCompatWriteVectorHeader(os, _entities.count);
        for (TLMessageEntity *entity in _entities)
            TLMetaClassStore::serializeObject(os, entity, true);
    }
    if (_scheduleDate != 0)
        [os writeInt32:_scheduleDate];
    if (_sendAs != nil)
        TLMetaClassStore::serializeObject(os, _sendAs, true);
    if (_effectId != 0)
        [os writeInt64:_effectId];
    if (_allowPaidStars > 0)
        [os writeInt64:_allowPaidStars];
    if (_serializedRichMessage != nil)
        [os writeData:_serializedRichMessage];
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)__unused is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)__unused environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)__unused error
{
    TGLog(@"***** TLRPCmessages_sendMessage_manual deserialization not supported");
    return nil;
}

@end

@implementation TLRPCmessages_applyReaction_manual

OG_COMPAT_MANUAL_RPC(0xd30d78d4, TLUpdates, 26)

- (void)TLserialize:(NSOutputStream *)os
{
    int32_t flags = _flags & ~(1 << 0);
    if (_reactions.count != 0)
        flags |= (1 << 0);

    [os writeInt32:flags];
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];

    if (flags & (1 << 0))
    {
        OGCompatWriteVectorHeader(os, _reactions.count);
        for (NSString *reaction in _reactions)
            OGCompatWriteReaction(os, reaction);
    }
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)__unused is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)__unused environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)__unused error
{
    return nil;
}

@end

@implementation TLManualPlaceholderObject

- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLReactionEntry_manual

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc077ec01;
}

@end

@implementation TLReactionCatalog_manual

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x768e3aad;
}

@end

@implementation TLRPCmessages_fetchReactionCatalog_manual

OG_COMPAT_MANUAL_RPC(0x18dea0ac, TLReactionCatalog_manual, 26)

- (void)TLserialize:(NSOutputStream *)os
{
    [os writeInt32:_hashValue];
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)__unused is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)__unused environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)__unused error
{
    return nil;
}

@end

@implementation TLRPCmessages_setDefaultReaction_manual

OG_COMPAT_MANUAL_RPC(0x4f47a016, TLBool, 228)

- (void)TLserialize:(NSOutputStream *)os
{
    OGCompatWriteReaction(os, _reaction);
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)__unused is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)__unused environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)__unused error
{
    return nil;
}

@end

static void TLRPCWritePollTextWithEntities(NSOutputStream *os, NSString *text, NSArray *entities)
{
    [os writeInt32:(int32_t)0x751f3146];
    [os writeString:text ?: @""];
    OGCompatWriteVectorHeader(os, entities.count);
    for (id<TLObject> entity in entities)
        TLMetaClassStore::serializeObject(os, entity, true);
}

static void TLRPCWritePollAnswer(NSOutputStream *os, OGTLPollAnswerValue *answer)
{
    if (answer.inputMedia != nil)
    {
        [os writeInt32:(int32_t)0x199fed96];
        [os writeInt32:(1 << 0)];
        TLRPCWritePollTextWithEntities(os, answer.text, answer.entities);
        TLMetaClassStore::serializeObject(os, answer.inputMedia, true);
        return;
    }
    [os writeInt32:(int32_t)0x4b7d786a];
    [os writeInt32:0];
    TLRPCWritePollTextWithEntities(os, answer.text, answer.entities);
    [os writeBytes:answer.option ?: [NSData data]];
}

static void TLRPCWriteInputPollAnswer(NSOutputStream *os, OGTLPollAnswerValue *answer)
{
    [os writeInt32:(int32_t)0x199fed96];
    [os writeInt32:answer.inputMedia != nil ? (1 << 0) : 0];
    TLRPCWritePollTextWithEntities(os, answer.text, answer.entities);
    if (answer.inputMedia != nil)
        TLMetaClassStore::serializeObject(os, answer.inputMedia, true);
}

static void TLRPCWritePoll(NSOutputStream *os, OGTLPollValue *poll)
{
    int32_t flags = poll.flags;
    if (poll.countries.count == 0)
        flags &= ~(1 << 12);
    if (poll.closePeriod <= 0)
        flags &= ~(1 << 4);
    if (poll.closeDate <= 0)
        flags &= ~(1 << 5);
    [os writeInt32:(int32_t)0x966e2dbf];
    [os writeInt64:poll.pollId];
    [os writeInt32:flags];
    TLRPCWritePollTextWithEntities(os, poll.question, poll.questionEntities);
    OGCompatWriteVectorHeader(os, poll.answers.count);
    for (OGTLPollAnswerValue *answer in poll.answers)
        TLRPCWritePollAnswer(os, answer);
    if (flags & (1 << 4))
        [os writeInt32:poll.closePeriod];
    if (flags & (1 << 5))
        [os writeInt32:poll.closeDate];
    if (flags & (1 << 12))
    {
        OGCompatWriteVectorHeader(os, poll.countries.count);
        for (NSString *country in poll.countries)
            [os writeString:country];
    }
    [os writeInt64:poll.pollHash];
}

static void TLRPCWriteInputMediaPoll(NSOutputStream *os, OGTLPollValue *poll, NSArray *correctAnswers, TLInputMedia *attachedMedia, NSString *solution, NSArray *solutionEntities, TLInputMedia *solutionMedia)
{
    int32_t flags = 0;
    if (correctAnswers.count != 0)
        flags |= (1 << 0);
    if (solution.length != 0)
        flags |= (1 << 1);
    if (solutionMedia != nil && solution.length != 0)
        flags |= (1 << 2);
    if (attachedMedia != nil)
        flags |= (1 << 3);
    [os writeInt32:flags];
    TLRPCWritePoll(os, poll);
    if (flags & (1 << 0))
        OGCompatWriteInt32Vector(os, correctAnswers);
    if (flags & (1 << 3))
        TLMetaClassStore::serializeObject(os, attachedMedia, true);
    if (flags & (1 << 1))
    {
        [os writeString:solution];
        OGCompatWriteVectorHeader(os, solutionEntities.count);
        for (id<TLObject> entity in solutionEntities)
            TLMetaClassStore::serializeObject(os, entity, true);
    }
    if (flags & (1 << 2))
        TLMetaClassStore::serializeObject(os, solutionMedia, true);
}

#define OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY \
- (id<TLObject>)TLdeserialize:(NSInputStream *)__unused is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)__unused environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)__unused error \
{ \
    return nil; \
}

@implementation TLRPCmessages_sendVote_manual

OG_COMPAT_MANUAL_RPC(0x10ea6184, TLUpdates, 26)

- (void)TLserialize:(NSOutputStream *)os
{
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
    OGCompatWriteVectorHeader(os, _options.count);
    for (NSData *option in _options)
        [os writeBytes:option];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCmessages_getPollResults_manual

OG_COMPAT_MANUAL_RPC(0xeda3e33b, TLUpdates, 26)

- (void)TLserialize:(NSOutputStream *)os
{
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
    [os writeInt64:_poll_hash];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCmessages_editMessagePoll_manual

OG_COMPAT_MANUAL_RPC(0xb106e66c, TLUpdates, 26)

- (void)TLserialize:(NSOutputStream *)os
{
    [os writeInt32:(1 << 14)];
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
    [os writeInt32:(int32_t)0x883a4108];
    TLRPCWriteInputMediaPoll(os, _poll, _correct_answers, nil, _solution, _solution_entities, nil);
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLInputMedia$inputMediaPoll_manual

- (int32_t)TLconstructorSignature { return (int32_t)0x883a4108; }
- (int32_t)TLconstructorName { return -1; }

- (void)TLserialize:(NSOutputStream *)os
{
    TLRPCWriteInputMediaPoll(os, _poll, _correct_answers, _attached_media, _solution, _solution_entities, _solution_media);
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLInputMedia$inputMediaDynamic_manual

+ (instancetype)inputMediaWithObject:(TGTLDynamicObject *)object
{
    TLInputMedia$inputMediaDynamic_manual *media = [[self alloc] init];
    media.object = object;
    return media;
}

- (int32_t)TLconstructorSignature
{
    NSData *data = [_object serializedData];
    int32_t signature = 0;
    if (data.length >= 4)
        [data getBytes:&signature length:4];
    return signature;
}

- (int32_t)TLconstructorName { return -1; }

- (void)TLserialize:(NSOutputStream *)os
{
    NSData *data = [_object serializedData];
    if (data.length > 4)
        [os writeData:[data subdataWithRange:NSMakeRange(4, data.length - 4)]];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLPollPeerVote_manual

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb6cc2d5c;
}

@end

@implementation TLPollVotesList_manual

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4899484e;
}

@end

@implementation TLPollStats_manual

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2999beed;
}

@end

@implementation TLTranscribedAudio_manual

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcfb9d957;
}

@end

@implementation TLRPCmessages_getPollVotes_manual

OG_COMPAT_MANUAL_RPC(0xb86e380e, TLPollVotesList_manual, 233)

- (void)TLserialize:(NSOutputStream *)os
{
    int32_t flags = 0;
    if (_option != nil)
        flags |= (1 << 0);
    if (_offset.length != 0)
        flags |= (1 << 1);
    [os writeInt32:flags];
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
    if (flags & (1 << 0))
        [os writeBytes:_option];
    if (flags & (1 << 1))
        [os writeString:_offset];
    [os writeInt32:_limit];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCmessages_addPollAnswer_manual

OG_COMPAT_MANUAL_RPC(0x19bc4b6d, TLUpdates, 233)

- (void)TLserialize:(NSOutputStream *)os
{
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
    TLRPCWriteInputPollAnswer(os, _answer);
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCmessages_deletePollAnswer_manual

OG_COMPAT_MANUAL_RPC(0xac8505a5, TLUpdates, 233)

- (void)TLserialize:(NSOutputStream *)os
{
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
    [os writeBytes:_option ?: [NSData data]];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCmessages_getUnreadPollVotes_manual

OG_COMPAT_MANUAL_RPC(0x43286cf2, TLmessages_Messages, 233)

- (void)TLserialize:(NSOutputStream *)os
{
    int32_t flags = _top_msg_id != 0 ? (1 << 0) : 0;
    [os writeInt32:flags];
    TLMetaClassStore::serializeObject(os, _peer, true);
    if (flags & (1 << 0))
        [os writeInt32:_top_msg_id];
    [os writeInt32:_offset_id];
    [os writeInt32:_add_offset];
    [os writeInt32:_limit];
    [os writeInt32:_max_id];
    [os writeInt32:_min_id];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCmessages_readPollVotes_manual

OG_COMPAT_MANUAL_RPC(0x1720b4d8, TLmessages_AffectedHistory, 233)

- (void)TLserialize:(NSOutputStream *)os
{
    int32_t flags = _top_msg_id != 0 ? (1 << 0) : 0;
    [os writeInt32:flags];
    TLMetaClassStore::serializeObject(os, _peer, true);
    if (flags & (1 << 0))
        [os writeInt32:_top_msg_id];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCmessages_transcribeAudio_manual

OG_COMPAT_MANUAL_RPC(0x269e9a49, TLTranscribedAudio_manual, 233)

- (void)TLserialize:(NSOutputStream *)os
{
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCmessages_rateTranscribedAudio_manual

OG_COMPAT_MANUAL_RPC(0x7f1d072f, TLBool, 233)

- (void)TLserialize:(NSOutputStream *)os
{
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
    [os writeInt64:_transcription_id];
    [os writeInt32:_good ? (int32_t)0x997275b5 : (int32_t)0xbc799737];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end

@implementation TLRPCstats_getPollStats_manual

OG_COMPAT_MANUAL_RPC(0xc27dfa68, TLPollStats_manual, 233)

- (void)TLserialize:(NSOutputStream *)os
{
    [os writeInt32:_dark ? (1 << 0) : 0];
    TLMetaClassStore::serializeObject(os, _peer, true);
    [os writeInt32:_msg_id];
}

OG_COMPAT_MANUAL_RPC_NO_RESPONSE_BODY

@end
