#import "TGMessageReactionListSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGStoriesSignals.h"
#import "TGMessageReactionsLayout.h"

static NSString *const TGMessageReactionListCustomPrefix = @"◆";
static NSString *const TGMessageReactionListPaid = @"★";
static NSString *const TGMessageReactionListSummarySeparator = @"  ";

static const int32_t TGMessageReactionListDefaultExpirePeriod = 7 * 24 * 60 * 60;
static const int32_t TGMessageReactionListDefaultSizeThreshold = 100;
static const int32_t TGMessageReactionListParticipantsLimit = 200;

static bool TGMessageReactionListLimitsRequested = false;
static int32_t TGMessageReactionListExpirePeriod = 0;
static int32_t TGMessageReactionListSizeThreshold = 0;

static NSString *TGMessageReactionListLabel(TGTLDynamicObject *reaction)
{
    if (![reaction isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    if ([reaction isConstructor:@"reactionEmoji"])
    {
        NSString *emoticon = [reaction stringField:@"emoticon"];
        return emoticon.length != 0 ? emoticon : nil;
    }
    if ([reaction isConstructor:@"reactionCustomEmoji"])
        return [[NSString alloc] initWithFormat:@"%@%lld", TGMessageReactionListCustomPrefix, (long long)[reaction int64Field:@"document_id"]];
    if ([reaction isConstructor:@"reactionPaid"])
        return TGMessageReactionListPaid;
    return nil;
}

static TGTLDynamicObject *TGMessageReactionListInputReaction(NSString *reaction)
{
    if (reaction.length == 0)
        return nil;
    if ([reaction isEqualToString:TGMessageReactionListPaid])
        return [TGTLDynamicObject objectWithConstructor:@"reactionPaid" fields:nil];
    if ([reaction hasPrefix:TGMessageReactionListCustomPrefix] && reaction.length > TGMessageReactionListCustomPrefix.length)
        return [TGTLDynamicObject objectWithConstructor:@"reactionCustomEmoji" fields:@{@"document_id": @([[reaction substringFromIndex:TGMessageReactionListCustomPrefix.length] longLongValue])}];
    return [TGTLDynamicObject objectWithConstructor:@"reactionEmoji" fields:@{@"emoticon": reaction}];
}

static int64_t TGMessageReactionListPeerId(TGTLDynamicObject *peer)
{
    if (![peer isKindOfClass:[TGTLDynamicObject class]])
        return 0;
    if ([peer isConstructor:@"peerUser"])
        return TGPeerIdFromUserId([peer int64Field:@"user_id"]);
    if ([peer isConstructor:@"peerChannel"])
        return TGPeerIdFromChannelId([peer int64Field:@"channel_id"]);
    if ([peer isConstructor:@"peerChat"])
        return TGPeerIdFromGroupId([peer int64Field:@"chat_id"]);
    return 0;
}

static NSArray *TGMessageReactionListEntries(NSArray *reactions)
{
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *reaction in reactions)
    {
        if (![reaction isKindOfClass:[TGTLDynamicObject class]] || ![reaction isConstructor:@"messagePeerReaction"])
            continue;
        int64_t peerId = TGMessageReactionListPeerId([reaction objectField:@"peer_id"]);
        NSString *label = TGMessageReactionListLabel([reaction objectField:@"reaction"]);
        if (peerId == 0 || label.length == 0)
            continue;
        [entries addObject:[[TGMessageReactionEntry alloc] initWithPeerId:peerId reaction:label date:[reaction int32Field:@"date"]]];
    }
    return entries;
}

static NSString *TGMessageReactionListCacheKey(int64_t peerId, int32_t messageId)
{
    return [[NSString alloc] initWithFormat:@"%lld:%lld:%d", (long long)TGTelegraphInstance.clientUserId, (long long)peerId, (int)messageId];
}

static NSCache *TGMessageReactionListCache(void)
{
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 256;
    });
    return cache;
}

static NSDictionary *TGMessageReactionListCounts(NSArray *items)
{
    NSMutableDictionary *counts = [[NSMutableDictionary alloc] init];
    for (TGMessageReactionItem *item in items)
    {
        NSString *key = [TGMessageReactionItem keyForReaction:item.reaction];
        if (key.length != 0)
            counts[key] = @(item.count);
    }
    return counts;
}

@implementation TGMessageReactionEntry

- (instancetype)initWithPeerId:(int64_t)peerId reaction:(NSString *)reaction date:(int32_t)date
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _reaction = [reaction copy];
        _date = date;
    }
    return self;
}

@end

@implementation TGMessageReactionListPage

- (instancetype)initWithCount:(int32_t)count entries:(NSArray *)entries nextOffset:(NSString *)nextOffset
{
    self = [super init];
    if (self != nil)
    {
        _count = count;
        _entries = entries == nil ? @[] : entries;
        _nextOffset = nextOffset.length != 0 ? [nextOffset copy] : nil;
    }
    return self;
}

@end

@implementation TGMessageReactionDetails

- (instancetype)initWithCanSeeList:(bool)canSeeList summary:(NSString *)summary recentEntries:(NSArray *)recentEntries
{
    self = [super init];
    if (self != nil)
    {
        _canSeeList = canSeeList;
        _summary = summary == nil ? @"" : [summary copy];
        _recentEntries = recentEntries == nil ? @[] : recentEntries;
    }
    return self;
}

- (NSArray *)items
{
    return [TGMessageReactionItem itemsWithSummary:_summary chosenReaction:nil];
}

- (NSInteger)totalCount
{
    return [TGMessageReactionListSignals totalCountOfItems:[self items]];
}

- (bool)matchesSummary:(NSString *)summary
{
    return [TGMessageReactionListSignals summary:_summary matchesSummary:summary];
}

@end

@implementation TGMessageReactionListSignals

+ (NSArray *)itemsForMessage:(TGMessage *)message
{
    return [TGMessageReactionItem itemsWithSummary:[TGMessageReactionsModel summaryForMessage:message] chosenReaction:[TGMessageReactionsModel chosenReactionForMessage:message]];
}

+ (NSInteger)totalCountOfItems:(NSArray *)items
{
    NSInteger total = 0;
    for (TGMessageReactionItem *item in items)
        total += item.count;
    return total;
}

+ (bool)summary:(NSString *)summary matchesSummary:(NSString *)otherSummary
{
    NSDictionary *counts = TGMessageReactionListCounts([TGMessageReactionItem itemsWithSummary:summary chosenReaction:nil]);
    NSDictionary *otherCounts = TGMessageReactionListCounts([TGMessageReactionItem itemsWithSummary:otherSummary chosenReaction:nil]);
    return [counts isEqualToDictionary:otherCounts];
}

+ (void)requestLimitsIfNeeded
{
    @synchronized ([TGMessageReactionListSignals class])
    {
        if (TGMessageReactionListLimitsRequested)
            return;
        TGMessageReactionListLimitsRequested = true;
    }

    [[TGTLDynamicRpc requestSignalWithMethod:@"help.getAppConfig" parameters:@{@"hash": @0}] startWithNext:^(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"help.appConfig"])
            return;
        TGTLDynamicObject *config = [result objectField:@"config"];
        for (TGTLDynamicObject *entry in [config arrayField:@"value"])
        {
            if (![entry isKindOfClass:[TGTLDynamicObject class]])
                continue;
            NSString *key = [entry stringField:@"key"];
            TGTLDynamicObject *value = [entry objectField:@"value"];
            if (![value isConstructor:@"jsonNumber"])
                continue;
            double number = [value doubleField:@"value"];
            if (number < 1.0 || number > (double)INT32_MAX)
                continue;
            @synchronized ([TGMessageReactionListSignals class])
            {
                if ([key isEqualToString:@"chat_read_mark_expire_period"])
                    TGMessageReactionListExpirePeriod = (int32_t)number;
                else if ([key isEqualToString:@"chat_read_mark_size_threshold"])
                    TGMessageReactionListSizeThreshold = (int32_t)number;
            }
        }
    } error:^(__unused id error)
    {
        @synchronized ([TGMessageReactionListSignals class])
        {
            TGMessageReactionListLimitsRequested = false;
        }
    } completed:nil];
}

+ (int32_t)readMarkExpirePeriod
{
    [self requestLimitsIfNeeded];
    @synchronized ([TGMessageReactionListSignals class])
    {
        return TGMessageReactionListExpirePeriod > 0 ? TGMessageReactionListExpirePeriod : TGMessageReactionListDefaultExpirePeriod;
    }
}

+ (int32_t)readMarkSizeThreshold
{
    [self requestLimitsIfNeeded];
    @synchronized ([TGMessageReactionListSignals class])
    {
        return TGMessageReactionListSizeThreshold > 0 ? TGMessageReactionListSizeThreshold : TGMessageReactionListDefaultSizeThreshold;
    }
}

+ (TGMessageReactionDetails *)cachedDetailsForPeerId:(int64_t)peerId messageId:(int32_t)messageId
{
    return [TGMessageReactionListCache() objectForKey:TGMessageReactionListCacheKey(peerId, messageId)];
}

+ (TGMessageReactionDetails *)detailsWithReactionsObject:(TGTLDynamicObject *)reactions
{
    if (![reactions isKindOfClass:[TGTLDynamicObject class]] || ![reactions isConstructor:@"messageReactions"])
        return [[TGMessageReactionDetails alloc] initWithCanSeeList:false summary:nil recentEntries:nil];

    NSMutableArray *parts = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *result in [reactions arrayField:@"results"])
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"reactionCount"])
            continue;
        NSString *label = TGMessageReactionListLabel([result objectField:@"reaction"]);
        int32_t count = [result int32Field:@"count"];
        if (label.length != 0 && count > 0)
            [parts addObject:[[NSString alloc] initWithFormat:@"%@ %d", label, (int)count]];
    }
    return [[TGMessageReactionDetails alloc] initWithCanSeeList:[reactions flag:@"can_see_list"] || [reactions flag:@"min"] summary:[parts componentsJoinedByString:TGMessageReactionListSummarySeparator] recentEntries:TGMessageReactionListEntries([reactions arrayField:@"recent_reactions"])];
}

+ (SSignal *)detailsForPeerId:(int64_t)peerId messageId:(int32_t)messageId
{
    id inputPeer = TGPeerIdIsSecretChat(peerId) ? nil : [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil || messageId <= 0 || messageId >= TGMessageLocalMidBaseline)
        return [SSignal fail:nil];
    NSString *cacheKey = TGMessageReactionListCacheKey(peerId, messageId);
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getMessagesReactions" parameters:@{@"peer": inputPeer, @"id": @[@(messageId)]}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];

        NSArray *updates = [result arrayField:@"updates"];
        if ([result isConstructor:@"updateShort"] && [result objectField:@"update"] != nil)
            updates = @[[result objectField:@"update"]];

        TGTLDynamicObject *reactions = nil;
        for (TGTLDynamicObject *update in updates)
        {
            if (![update isKindOfClass:[TGTLDynamicObject class]] || ![update isConstructor:@"updateMessageReactions"])
                continue;
            if ([update int32Field:@"msg_id"] != messageId)
                continue;
            reactions = [update objectField:@"reactions"];
            break;
        }

        TGMessageReactionDetails *details = [self detailsWithReactionsObject:reactions];
        [TGMessageReactionListCache() setObject:details forKey:cacheKey];
        return [SSignal single:details];
    }];
}

+ (SSignal *)listPageForPeerId:(int64_t)peerId messageId:(int32_t)messageId reaction:(NSString *)reaction offset:(NSString *)offset limit:(int32_t)limit
{
    id inputPeer = TGPeerIdIsSecretChat(peerId) ? nil : [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil || messageId <= 0 || messageId >= TGMessageLocalMidBaseline)
        return [SSignal fail:nil];

    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    parameters[@"peer"] = inputPeer;
    parameters[@"id"] = @(messageId);
    parameters[@"limit"] = @(limit);
    TGTLDynamicObject *inputReaction = TGMessageReactionListInputReaction(reaction);
    if (inputReaction != nil)
        parameters[@"reaction"] = inputReaction;
    if (offset.length != 0)
        parameters[@"offset"] = offset;

    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getMessageReactionsList" parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"messages.messageReactionsList"])
            return [SSignal fail:nil];
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];
        return [SSignal single:[[TGMessageReactionListPage alloc] initWithCount:[result int32Field:@"count"] entries:TGMessageReactionListEntries([result arrayField:@"reactions"]) nextOffset:[result stringField:@"next_offset"]]];
    }];
}

+ (SSignal *)resolvedReadEntries:(NSArray *)entries peerId:(int64_t)peerId
{
    bool hasUnknownUsers = false;
    for (TGMessageReactionEntry *entry in entries)
    {
        if ([TGDatabaseInstance() loadUser:entry.peerId] == nil)
        {
            hasUnknownUsers = true;
            break;
        }
    }
    if (!hasUnknownUsers || !TGPeerIdIsChannel(peerId))
        return [SSignal single:entries];

    int64_t accessHash = [TGDatabaseInstance() loadConversationWithId:peerId].accessHash;
    TGTLDynamicObject *inputChannel = [TGTLDynamicObject objectWithConstructor:@"inputChannel" fields:@{@"channel_id": @(TGChannelIdFromPeerId(peerId)), @"access_hash": @(accessHash)}];
    TGTLDynamicObject *filter = [TGTLDynamicObject objectWithConstructor:@"channelParticipantsRecent" fields:nil];
    NSDictionary *parameters = @{@"channel": inputChannel, @"filter": filter, @"offset": @0, @"limit": @(TGMessageReactionListParticipantsLimit), @"hash": @0};
    return [[[TGTLDynamicRpc requestSignalWithMethod:@"channels.getParticipants" parameters:parameters] map:^id(TGTLDynamicObject *result)
    {
        if ([result isKindOfClass:[TGTLDynamicObject class]] && [result isConstructor:@"channels.channelParticipants"])
            [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];
        return entries;
    }] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:entries];
    }];
}

+ (SSignal *)readParticipantsForPeerId:(int64_t)peerId messageId:(int32_t)messageId
{
    id inputPeer = (TGPeerIdIsGroup(peerId) || TGPeerIdIsChannel(peerId)) ? [TGStoriesSignals inputPeerForPeerId:peerId] : nil;
    if (inputPeer == nil || messageId <= 0 || messageId >= TGMessageLocalMidBaseline)
        return [SSignal fail:nil];
    int64_t clientUserId = TGTelegraphInstance.clientUserId;
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getMessageReadParticipants" parameters:@{@"peer": inputPeer, @"msg_id": @(messageId)}] mapToSignal:^SSignal *(NSArray *result)
    {
        if (![result isKindOfClass:[NSArray class]])
            return [SSignal fail:nil];
        NSMutableArray *entries = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *participant in result)
        {
            if (![participant isKindOfClass:[TGTLDynamicObject class]] || ![participant isConstructor:@"readParticipantDate"])
                continue;
            int64_t userId = TGPeerIdFromUserId([participant int64Field:@"user_id"]);
            if (userId == 0 || userId == clientUserId)
                continue;
            [entries addObject:[[TGMessageReactionEntry alloc] initWithPeerId:userId reaction:nil date:[participant int32Field:@"date"]]];
        }
        [entries sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(TGMessageReactionEntry *lhs, TGMessageReactionEntry *rhs)
        {
            if (lhs.date > rhs.date)
                return NSOrderedAscending;
            if (lhs.date < rhs.date)
                return NSOrderedDescending;
            return NSOrderedSame;
        }];
        return [self resolvedReadEntries:entries peerId:peerId];
    }];
}

@end
