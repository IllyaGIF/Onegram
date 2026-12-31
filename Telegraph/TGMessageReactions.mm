#import "TGMessageReactions.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TLRPCmessages_sendMessage_manual.h"
#import "TLRPCchannels_getFullChannel.h"
#import "TLRPCmessages_getFullChat.h"
#import "TLInputPeer.h"
#import "TLInputChannel.h"
#import "TLmessages_ChatFull.h"
#import "TLChatFull.h"
#import "TLChatFull$channelFull.h"

#import "TGAppConfiguration.h"
#import "TGChatReactionSettings.h"
#import "TGCustomAlertView.h"
#import "TGReactionCatalog.h"
#import "TGCustomEmojiSignals.h"
#import "TGDatabase.h"
#import "TGDatabaseUpdateMessage.h"
#import "TGDownloadMessagesSignal.h"
#import "TGMessageReactionsLayout.h"
#import "TGOnegramGhostPolicy.h"
#import "TGOnegramSettings.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"

static NSString *const OGReactionSummaryPropertyKey = @"ios6ReactionSummary";

static TGMessageReactionDigestContentProperty *OGReactionSummaryProperty(TGMessage *message)
{
    id value = message.contentProperties[OGReactionSummaryPropertyKey];
    return [value isKindOfClass:[TGMessageReactionDigestContentProperty class]] ? value : nil;
}

NSString *OGMessageChosenReactionValue(TGMessage *message)
{
    return OGReactionSummaryProperty(message).chosenReaction;
}

NSArray *OGMessageChosenReactions(TGMessage *message)
{
    return [TGMessageReactionItem chosenReactionsFromValue:OGMessageChosenReactionValue(message)];
}

static NSArray *OGRegularReactions(NSArray *reactions)
{
    NSMutableArray *regularReactions = [[NSMutableArray alloc] initWithCapacity:reactions.count];
    for (NSString *reaction in reactions)
    {
        if (![TGMessageReactionItem isPaidReaction:reaction])
            [regularReactions addObject:reaction];
    }
    return regularReactions;
}

bool OGMessageHasOwnReaction(TGMessage *message)
{
    return OGRegularReactions(OGMessageChosenReactions(message)).count != 0;
}

NSString *OGMessageDisplayedReactionSummary(TGMessage *message)
{
    id value = message.contentProperties[OGReactionSummaryPropertyKey];
    if ([value isKindOfClass:[NSString class]])
        return value;
    return OGReactionSummaryProperty(message).summary;
}

void OGStoreReactionSummary(TGMessage *message, NSString *summary, NSString *chosenReactionValue)
{
    NSMutableDictionary *updated = [message.contentProperties mutableCopy] ?: [[NSMutableDictionary alloc] init];
    [updated removeObjectForKey:OGReactionSummaryPropertyKey];
    if (summary.length != 0)
    {
        TGMessageReactionDigestContentProperty *digest = [[TGMessageReactionDigestContentProperty alloc] initWithSummaryText:summary selectedReaction:chosenReactionValue];
        [updated setObject:digest forKey:OGReactionSummaryPropertyKey];
    }
    message.contentProperties = updated;
}

static NSString *OGReactionKey(NSString *reaction)
{
    if (reaction.length == 0)
        return nil;
    NSCharacterSet *variationSelectors = [NSCharacterSet characterSetWithCharactersInString:@"\uFE0E\uFE0F"];
    return [[reaction componentsSeparatedByCharactersInSet:variationSelectors] componentsJoinedByString:@""];
}

NSUInteger OGReactionIndexInList(NSArray *reactions, NSString *reaction)
{
    NSString *key = OGReactionKey(reaction);
    if (key.length == 0)
        return NSNotFound;
    for (NSUInteger index = 0; index < reactions.count; index++)
    {
        if ([OGReactionKey(reactions[index]) isEqualToString:key])
            return index;
    }
    return NSNotFound;
}

static NSMutableDictionary *OGReactionTallyEntry(NSArray *tally, NSString *key)
{
    for (NSMutableDictionary *entry in tally)
    {
        if ([entry[@"key"] isEqualToString:key])
            return entry;
    }
    return nil;
}

static NSString *OGReactionSummaryByApplying(NSString *summary, NSArray *previousReactions, NSArray *updatedReactions)
{
    NSMutableArray *tally = [[NSMutableArray alloc] init];

    for (NSString *part in [summary componentsSeparatedByString:@"  "])
    {
        NSMutableArray *words = [[part componentsSeparatedByString:@" "] mutableCopy];
        NSInteger count = 1;
        if (words.count > 1)
        {
            count = MAX(1, [[words lastObject] integerValue]);
            [words removeLastObject];
        }
        NSString *emoji = [words componentsJoinedByString:@" "];
        NSString *key = OGReactionKey(emoji);
        if (key.length == 0)
            continue;

        NSMutableDictionary *entry = OGReactionTallyEntry(tally, key);
        if (entry == nil)
            [tally addObject:[@{ @"key": key, @"emoji": emoji, @"count": @(count) } mutableCopy]];
        else
            entry[@"count"] = @(MAX([entry[@"count"] integerValue], count));
    }

    for (NSString *previousReaction in previousReactions)
    {
        if (OGReactionIndexInList(updatedReactions, previousReaction) != NSNotFound)
            continue;
        NSMutableDictionary *previousEntry = OGReactionTallyEntry(tally, OGReactionKey(previousReaction));
        NSInteger previousCount = [previousEntry[@"count"] integerValue];
        if (previousCount > 1)
            previousEntry[@"count"] = @(previousCount - 1);
        else if (previousEntry != nil)
            [tally removeObject:previousEntry];
    }

    for (NSString *updatedReaction in updatedReactions)
    {
        if (OGReactionIndexInList(previousReactions, updatedReaction) != NSNotFound)
            continue;
        NSString *updatedKey = OGReactionKey(updatedReaction);
        if (updatedKey.length == 0)
            continue;
        NSMutableDictionary *updatedEntry = OGReactionTallyEntry(tally, updatedKey);
        if (updatedEntry == nil)
        {
            updatedEntry = [@{ @"key": updatedKey, @"count": @0 } mutableCopy];
            [tally addObject:updatedEntry];
        }
        updatedEntry[@"emoji"] = updatedReaction;
        updatedEntry[@"count"] = @([updatedEntry[@"count"] integerValue] + 1);
    }

    NSMutableArray *parts = [[NSMutableArray alloc] init];
    for (NSDictionary *entry in tally)
    {
        NSString *emoji = entry[@"emoji"];
        int count = [entry[@"count"] intValue];
        if (emoji.length != 0 && count > 0)
            [parts addObject:[NSString stringWithFormat:@"%@ %d", emoji, count]];
    }
    return [parts componentsJoinedByString:@"  "];
}

static bool OGCurrentUserHasPremium(void)
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    return userId != 0 && [TGDatabaseInstance() loadUser:userId].hasPremium;
}

static NSUInteger OGReactionUserLimit(void)
{
    NSDictionary *configuration = [TGAppConfiguration currentConfiguration];
    double limit = OGCurrentUserHasPremium() ? TGAppConfigurationDouble(configuration, @"reactions_user_max_premium", 3.0) : TGAppConfigurationDouble(configuration, @"reactions_user_max_default", 1.0);
    return (NSUInteger)MAX(1.0, limit);
}

static NSArray *OGReactionsByToggling(NSArray *chosenReactions, NSString *reaction, NSUInteger limit)
{
    NSMutableArray *updatedReactions = [OGRegularReactions(chosenReactions) mutableCopy];
    NSUInteger existingIndex = OGReactionIndexInList(updatedReactions, reaction);
    if (existingIndex != NSNotFound)
    {
        [updatedReactions removeObjectAtIndex:existingIndex];
        return updatedReactions;
    }
    [updatedReactions addObject:reaction];
    while (updatedReactions.count > MAX((NSUInteger)1, limit))
        [updatedReactions removeObjectAtIndex:0];
    return updatedReactions;
}

static NSArray *OGRegularReactionsInSummary(NSString *summary)
{
    NSMutableArray *reactions = [[NSMutableArray alloc] init];
    for (TGMessageReactionItem *item in [TGMessageReactionItem itemsWithSummary:summary chosenReaction:nil])
    {
        if (!item.paid)
            [reactions addObject:item.reaction];
    }
    return reactions;
}

static const NSUInteger OGReactionLeadingSectionLimit = 16;

static NSMutableSet *OGReactionKeys(NSArray *reactions)
{
    NSMutableSet *keys = [[NSMutableSet alloc] init];
    for (NSString *reaction in reactions)
    {
        NSString *key = [TGMessageReactionItem keyForReaction:reaction];
        if (key != nil)
            [keys addObject:key];
    }
    return keys;
}

static NSArray *OGReactionsExcluding(NSArray *reactions, NSArray *excludedReactions)
{
    NSMutableSet *keys = OGReactionKeys(excludedReactions);
    NSMutableArray *remaining = [[NSMutableArray alloc] init];
    for (NSString *reaction in reactions)
    {
        NSString *key = [TGMessageReactionItem keyForReaction:reaction];
        if (key == nil || [keys containsObject:key])
            continue;
        [keys addObject:key];
        [remaining addObject:reaction];
    }
    return remaining;
}

static NSArray *OGReactionsOrderedByUse(NSArray *permittedReactions, bool includesAnyCustom)
{
    NSSet *permittedKeys = OGReactionKeys(permittedReactions);
    NSMutableArray *ordered = [[NSMutableArray alloc] init];
    for (NSString *reaction in [TGReactionCatalog topReactions])
    {
        if ([permittedKeys containsObject:[TGMessageReactionItem keyForReaction:reaction]] || (includesAnyCustom && [TGMessageReactionItem isCustomReaction:reaction]))
            [ordered addObject:reaction];
    }
    [ordered addObjectsFromArray:OGReactionsExcluding(permittedReactions, ordered)];
    return [TGMessageReactionItem reactionsOrderedForDisplay:ordered];
}

@implementation OGReactionPolicy

- (instancetype)initWithSettings:(TGChatReactionSettings *)settings
{
    self = [super init];
    if (self != nil)
        _settings = settings;
    return self;
}

- (bool)disabled
{
    return _settings.mode == TGChatReactionModeNone;
}

- (NSArray *)permittedReactions
{
    if (_settings.mode != TGChatReactionModeSome)
        return [TGReactionCatalog activeReactions];
    NSMutableArray *reactions = [[NSMutableArray alloc] initWithArray:_settings.emojis];
    for (NSNumber *documentId in _settings.customEmojiIds)
        [reactions addObject:[TGMessageReactionItem reactionWithCustomEmojiId:[documentId longLongValue]]];
    return reactions;
}

- (NSUInteger)uniqueReactionLimit
{
    if (_settings.limit > 0)
        return (NSUInteger)_settings.limit;
    return (NSUInteger)MAX(1.0, TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"reactions_uniq_max", 11.0));
}

- (bool)uniqueReactionLimitReachedForMessage:(TGMessage *)message
{
    return OGRegularReactionsInSummary(OGMessageDisplayedReactionSummary(message)).count >= [self uniqueReactionLimit];
}

- (NSArray *)reactionsForMessage:(TGMessage *)message
{
    if ([self disabled])
        return @[];
    if ([self uniqueReactionLimitReachedForMessage:message])
        return OGReactionsOrderedByUse(OGRegularReactionsInSummary(OGMessageDisplayedReactionSummary(message)), false);
    return OGReactionsOrderedByUse([self permittedReactions], [self allowsCustomReactionsForMessage:message]);
}

- (SSignal *)sectionsForMessage:(TGMessage *)message
{
    NSArray *reactions = [self reactionsForMessage:message];
    if (![self allowsCustomReactionsForMessage:message])
        return [SSignal single:@[[[TGReactionSection alloc] initWithTitle:nil reactions:reactions]]];

    NSArray *leading = [reactions subarrayWithRange:NSMakeRange(0, MIN(OGReactionLeadingSectionLimit, reactions.count))];
    NSArray *recent = [TGReactionCatalog recentReactions];
    NSArray *remaining = OGReactionsExcluding([recent arrayByAddingObjectsFromArray:[TGReactionCatalog activeReactions]], leading);
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    [sections addObject:[[TGReactionSection alloc] initWithTitle:nil reactions:leading]];
    if (remaining.count != 0)
        [sections addObject:[[TGReactionSection alloc] initWithTitle:recent.count != 0 ? TGLocalized(@"MessageReactions.Recent") : TGLocalized(@"MessageReactions.Popular") reactions:remaining]];
    return [[SSignal single:sections] then:[[TGCustomEmojiSignals installedPacks] map:^id(NSArray *packs)
    {
        NSMutableArray *sectionsWithPacks = [[NSMutableArray alloc] initWithArray:sections];
        for (TGCustomEmojiPack *pack in packs)
        {
            NSMutableArray *packReactions = [[NSMutableArray alloc] init];
            for (TGCustomEmojiItem *item in pack.items)
                [packReactions addObject:[TGMessageReactionItem reactionWithCustomEmojiId:item.documentId]];
            if (packReactions.count != 0)
                [sectionsWithPacks addObject:[[TGReactionSection alloc] initWithTitle:pack.title reactions:packReactions]];
        }
        return sectionsWithPacks;
    }]];
}

- (bool)allowsCustomReactionsForMessage:(TGMessage *)message
{
    return _settings.mode == TGChatReactionModeAll && _settings.allowCustom && [TGCustomEmojiSignals canSendCustomEmoji] && ![self uniqueReactionLimitReachedForMessage:message];
}

@end

static TGChatReactionSettings *OGReactionSettingsForFullChat(TLChatFull *fullChat)
{
    TLChatReactions *availableReactions = nil;
    int32_t limit = 0;
    bool paidEnabled = false;
    if ([fullChat isKindOfClass:[TLChatFull$channelFull class]])
    {
        TLChatFull$channelFull *channelFull = (TLChatFull$channelFull *)fullChat;
        availableReactions = channelFull.available_reactions;
        limit = channelFull.reactions_limit;
        paidEnabled = (channelFull.flags2 & (1 << 16)) != 0;
    }
    else if ([fullChat isKindOfClass:[TLChatFull$chatFull class]])
    {
        TLChatFull$chatFull *chatFull = (TLChatFull$chatFull *)fullChat;
        availableReactions = chatFull.available_reactions;
        limit = chatFull.reactions_limit;
    }
    else
        return nil;

    if (availableReactions == nil)
        return [[TGChatReactionSettings alloc] initWithMode:TGChatReactionModeAll allowCustom:false emojis:@[] customEmojiIds:@[] limit:limit paidEnabled:paidEnabled];
    return [[TGChatReactionSettings alloc] initWithTL:availableReactions limit:limit paidEnabled:paidEnabled];
}

static NSMutableDictionary *OGPeerReactionPolicies(void)
{
    static NSMutableDictionary *policies = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        policies = [[NSMutableDictionary alloc] init];
    });
    return policies;
}

static OGReactionPolicy *OGCachedReactionPolicy(NSNumber *peerKey)
{
    NSMutableDictionary *policies = OGPeerReactionPolicies();
    @synchronized (policies)
    {
        return policies[peerKey];
    }
}

static void OGStoreReactionPolicy(NSNumber *peerKey, OGReactionPolicy *policy)
{
    NSMutableDictionary *policies = OGPeerReactionPolicies();
    @synchronized (policies)
    {
        policies[peerKey] = policy;
    }
}

static void OGDiscardReactionPolicies(NSNumber *peerKey)
{
    NSMutableDictionary *policies = OGPeerReactionPolicies();
    @synchronized (policies)
    {
        [policies removeObjectForKey:peerKey];
    }
    [TGReactionCatalog setNeedsRefresh];
}

static void OGCommitStoredMessage(TGMessage *message, int64_t peerId, int32_t mid)
{
    NSArray *pendingUpdates = @[ [[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:peerId messageId:mid message:message dispatchEdited:true] ];
    [TGDatabaseInstance() transactionUpdateMessages:pendingUpdates updateConversationDatas:nil];
}

@implementation TGMessageReactions

+ (SSignal *)fullChatSignalForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    TLInputPeer *resolvedPeer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    if ([resolvedPeer isKindOfClass:[TLInputPeer$inputPeerChannel class]])
    {
        TLInputPeer$inputPeerChannel *channelPeer = (TLInputPeer$inputPeerChannel *)resolvedPeer;
        TLInputChannel$inputChannel *channelRef = [[TLInputChannel$inputChannel alloc] init];
        channelRef.channel_id = channelPeer.channel_id;
        channelRef.access_hash = channelPeer.access_hash;
        TLRPCchannels_getFullChannel$channels_getFullChannel *channelRequest = [[TLRPCchannels_getFullChannel$channels_getFullChannel alloc] init];
        channelRequest.channel = channelRef;
        return [[TGTelegramNetworking instance] requestSignal:channelRequest];
    }
    if ([resolvedPeer isKindOfClass:[TLInputPeer$inputPeerChat class]])
    {
        TLRPCmessages_getFullChat$messages_getFullChat *chatRequest = [[TLRPCmessages_getFullChat$messages_getFullChat alloc] init];
        chatRequest.chat_id = ((TLInputPeer$inputPeerChat *)resolvedPeer).chat_id;
        return [[TGTelegramNetworking instance] requestSignal:chatRequest];
    }
    return nil;
}

+ (SSignal *)settingsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    SSignal *fullChatSignal = [self fullChatSignalForPeerId:peerId accessHash:accessHash];
    if (fullChatSignal == nil)
        return [SSignal single:[[TGChatReactionSettings alloc] initWithMode:TGChatReactionModeAll allowCustom:true emojis:@[] customEmojiIds:@[] limit:0 paidEnabled:false]];
    return [fullChatSignal mapToSignal:^SSignal *(TLmessages_ChatFull *result)
    {
        TGChatReactionSettings *settings = OGReactionSettingsForFullChat(result.full_chat);
        if (settings == nil)
            return [SSignal fail:[NSError errorWithDomain:@"TGReactionPolicy" code:2 userInfo:nil]];
        return [SSignal single:settings];
    }];
}

+ (SSignal *)policyForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    NSNumber *peerKey = @(peerId);
    OGReactionPolicy *cachedPolicy = OGCachedReactionPolicy(peerKey);
    if (cachedPolicy != nil)
        return [SSignal single:cachedPolicy];

    return [[[self settingsForPeerId:peerId accessHash:accessHash] mapToSignal:^SSignal *(TGChatReactionSettings *settings)
    {
        return [[TGReactionCatalog loadedSignal] map:^id(__unused id next)
        {
            return [[OGReactionPolicy alloc] initWithSettings:settings];
        }];
    }] map:^id(OGReactionPolicy *policy)
    {
        OGStoreReactionPolicy(peerKey, policy);
        return policy;
    }];
}

+ (void)toggleReaction:(NSString *)reaction large:(bool)large message:(TGMessage *)message peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    if (reaction.length == 0 || message == nil || [TGMessageReactionItem isPaidReaction:reaction])
        return;
    [self setReactions:OGReactionsByToggling(OGMessageChosenReactions(message), reaction, OGReactionUserLimit()) large:large messageId:message.mid message:message peerId:peerId accessHash:accessHash];
}

+ (void)setReactions:(NSArray *)reactions large:(bool)large messageId:(int32_t)messageId message:(TGMessage *)message peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    if (!(messageId > 0))
        return;
    bool adds = false;
    if ([TGOnegramSettings boolForKey:TGOnegramSettingConfirmReactions])
    {
        NSArray *current = message == nil ? @[] : OGMessageChosenReactions(message);
        for (NSString *reaction in OGRegularReactions(reactions))
        {
            if (![current containsObject:reaction])
                adds = true;
        }
    }
    if (!adds)
    {
        [self performSetReactions:reactions large:large messageId:messageId peerId:peerId accessHash:accessHash];
        return;
    }
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramConfirm.Reaction") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramConfirm.Send") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [TGMessageReactions performSetReactions:reactions large:large messageId:messageId peerId:peerId accessHash:accessHash];
    }];
}

+ (void)performSetReactions:(NSArray *)reactions large:(bool)large messageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    NSArray *requestedReactions = OGRegularReactions(reactions);
    if (requestedReactions.count != 0)
        [TGOnegramGhostPolicy readHistoryOfPeerIdAfterInteraction:peerId];
    TGMessage *storedMessage = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
    NSString *previousSummary = OGMessageDisplayedReactionSummary(storedMessage);
    NSString *previousValue = OGMessageChosenReactionValue(storedMessage);
    [self applyReactions:requestedReactions messageId:messageId peerId:peerId];

    TLRPCmessages_applyReaction_manual *reactionRequest = [TLRPCmessages_applyReaction_manual new];
    if (requestedReactions.count != 0)
        reactionRequest.flags = (1 << 2) | (large ? (1 << 1) : 0);
    reactionRequest.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    reactionRequest.msg_id = messageId;
    reactionRequest.reactions = requestedReactions;

    [[[[TGTelegramNetworking instance] requestSignal:reactionRequest] deliverOn:[SQueue mainQueue]] startWithNext:^(TLUpdates *confirmedUpdates)
    {
        if (confirmedUpdates != nil)
            [[TGTelegramNetworking instance] addUpdates:confirmedUpdates];
        [TGReactionCatalog setNeedsRefresh];
        [TGMessageReactions refreshReactionsOfMessageId:messageId peerId:peerId accessHash:accessHash];
    } error:^(id error)
    {
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        if ([errorType isEqualToString:@"REACTION_INVALID"] || [errorType isEqualToString:@"REACTIONS_TOO_MANY"])
            OGDiscardReactionPolicies(@(peerId));
        [TGMessageReactions restoreSummary:previousSummary chosenValue:previousValue afterReactions:requestedReactions messageId:messageId peerId:peerId];

        NSString *failureText = requestedReactions.count == 0 ? @"Не удалось убрать реакцию" : @"Не удалось отправить реакцию";
        if (errorType.length != 0)
            failureText = [NSString stringWithFormat:@"%@: %@", failureText, errorType];
        [TGCustomAlertView presentAlertWithTitle:nil message:failureText cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil];
}

+ (void)applyReactions:(NSArray *)reactions messageId:(int32_t)messageId peerId:(int64_t)peerId
{
    TGMessage *cachedMessage = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
    if (cachedMessage == nil)
        return;

    NSArray *previousReactions = OGMessageChosenReactions(cachedMessage);
    NSMutableArray *storedReactions = [[NSMutableArray alloc] init];
    for (NSString *previousReaction in previousReactions)
    {
        if ([TGMessageReactionItem isPaidReaction:previousReaction])
            [storedReactions addObject:previousReaction];
    }
    [storedReactions addObjectsFromArray:reactions];

    NSString *updatedSummary = OGReactionSummaryByApplying(OGMessageDisplayedReactionSummary(cachedMessage), OGRegularReactions(previousReactions), reactions);
    OGStoreReactionSummary(cachedMessage, updatedSummary, [TGMessageReactionItem valueWithChosenReactions:storedReactions]);
    OGCommitStoredMessage(cachedMessage, peerId, messageId);
}

+ (void)restoreSummary:(NSString *)summary chosenValue:(NSString *)chosenValue afterReactions:(NSArray *)reactions messageId:(int32_t)messageId peerId:(int64_t)peerId
{
    TGMessage *cachedMessage = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
    if (cachedMessage == nil || ![OGRegularReactions(OGMessageChosenReactions(cachedMessage)) isEqualToArray:reactions])
        return;
    OGStoreReactionSummary(cachedMessage, summary, chosenValue);
    OGCommitStoredMessage(cachedMessage, peerId, messageId);
}

+ (void)refreshReactionsOfMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    TGDownloadMessage *singleRequest = [[TGDownloadMessage alloc] initWithPeerId:peerId accessHash:accessHash messageId:messageId];
    [[[[TGDownloadMessagesSignal downloadMessages:@[ singleRequest ]] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *messages)
    {
        NSUInteger remoteIndex = messages.count == 0 ? NSNotFound : [messages indexOfObjectPassingTest:^BOOL(TGMessage *candidate, __unused NSUInteger index, __unused BOOL *stop)
        {
            return candidate.mid == messageId;
        }];
        TGMessage *cachedMessage = remoteIndex == NSNotFound ? nil : [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
        if (cachedMessage == nil)
            return;

        TGMessage *remoteMessage = messages[remoteIndex];
        OGStoreReactionSummary(cachedMessage, OGMessageDisplayedReactionSummary(remoteMessage), OGMessageChosenReactionValue(remoteMessage));
        OGCommitStoredMessage(cachedMessage, peerId, messageId);
    } error:^(id error)
    {
        TGLog(@"REACTION refresh.error %@", error);
    } completed:nil];
}

@end
