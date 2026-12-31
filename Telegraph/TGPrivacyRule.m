#import "TGPrivacyRule.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"

static NSArray *TGPrivacyPeerIdsExcluding(NSArray *peerIds, NSArray *excludedPeerIds)
{
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (NSNumber *peerId in peerIds)
    {
        if (![excludedPeerIds containsObject:peerId])
            [result addObject:peerId];
    }
    return result;
}

static int64_t TGPrivacyPeerIdFromChatId(int64_t chatId)
{
    int64_t channelPeerId = TGPeerIdFromChannelId(chatId);
    int64_t groupPeerId = TGPeerIdFromGroupId(chatId);
    if (channelPeerId != 0 && [TGDatabaseInstance() loadConversationWithId:channelPeerId] != nil)
        return channelPeerId;
    if (groupPeerId != 0 && [TGDatabaseInstance() loadConversationWithId:groupPeerId] != nil)
        return groupPeerId;
    return channelPeerId != 0 ? channelPeerId : groupPeerId;
}

@implementation TGPrivacyRule

- (instancetype)initWithAudience:(TGPrivacyAudience)audience allowedPeerIds:(NSArray *)allowedPeerIds disallowedPeerIds:(NSArray *)disallowedPeerIds allowsPremium:(bool)allowsPremium allowsBots:(bool)allowsBots allowsCloseFriends:(bool)allowsCloseFriends
{
    self = [super init];
    if (self != nil)
    {
        _audience = audience;
        _allowedPeerIds = [allowedPeerIds copy] ?: @[];
        _disallowedPeerIds = [disallowedPeerIds copy] ?: @[];
        _allowsPremium = allowsPremium;
        _allowsBots = allowsBots;
        _allowsCloseFriends = allowsCloseFriends;
    }
    return self;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGPrivacyRule class]])
        return false;
    TGPrivacyRule *other = object;
    return _audience == other->_audience && _allowsPremium == other->_allowsPremium && _allowsBots == other->_allowsBots && _allowsCloseFriends == other->_allowsCloseFriends && [[NSSet setWithArray:_allowedPeerIds] isEqualToSet:[NSSet setWithArray:other->_allowedPeerIds]] && [[NSSet setWithArray:_disallowedPeerIds] isEqualToSet:[NSSet setWithArray:other->_disallowedPeerIds]];
}

- (NSUInteger)hash
{
    return (NSUInteger)_audience * 31 + _allowedPeerIds.count * 7 + _disallowedPeerIds.count;
}

+ (void)addPeerIdsFromRule:(TGTLDynamicObject *)rule field:(NSString *)field toArray:(NSMutableArray *)peerIds
{
    bool users = [field isEqualToString:@"users"];
    for (NSNumber *serverId in [rule arrayField:field])
    {
        int64_t peerId = users ? TGPeerIdFromUserId([serverId longLongValue]) : TGPrivacyPeerIdFromChatId([serverId longLongValue]);
        if (peerId != 0 && ![peerIds containsObject:@(peerId)])
            [peerIds addObject:@(peerId)];
    }
}

+ (instancetype)ruleWithServerRules:(NSArray *)serverRules
{
    TGPrivacyAudience audience = TGPrivacyAudienceNobody;
    NSMutableArray *allowedPeerIds = [[NSMutableArray alloc] init];
    NSMutableArray *disallowedPeerIds = [[NSMutableArray alloc] init];
    bool allowsPremium = false;
    bool allowsBots = false;
    bool allowsCloseFriends = false;
    for (TGTLDynamicObject *rule in serverRules)
    {
        if (![rule isKindOfClass:[TGTLDynamicObject class]])
            continue;
        if ([rule isConstructor:@"privacyValueAllowAll"])
            audience = TGPrivacyAudienceEverybody;
        else if ([rule isConstructor:@"privacyValueAllowContacts"])
            audience = TGPrivacyAudienceContacts;
        else if ([rule isConstructor:@"privacyValueAllowUsers"])
            [self addPeerIdsFromRule:rule field:@"users" toArray:allowedPeerIds];
        else if ([rule isConstructor:@"privacyValueAllowChatParticipants"])
            [self addPeerIdsFromRule:rule field:@"chats" toArray:allowedPeerIds];
        else if ([rule isConstructor:@"privacyValueDisallowUsers"])
            [self addPeerIdsFromRule:rule field:@"users" toArray:disallowedPeerIds];
        else if ([rule isConstructor:@"privacyValueDisallowChatParticipants"])
            [self addPeerIdsFromRule:rule field:@"chats" toArray:disallowedPeerIds];
        else if ([rule isConstructor:@"privacyValueAllowPremium"])
            allowsPremium = true;
        else if ([rule isConstructor:@"privacyValueAllowBots"])
            allowsBots = true;
        else if ([rule isConstructor:@"privacyValueAllowCloseFriends"])
            allowsCloseFriends = true;
    }
    return [[self alloc] initWithAudience:audience allowedPeerIds:allowedPeerIds disallowedPeerIds:disallowedPeerIds allowsPremium:allowsPremium allowsBots:allowsBots allowsCloseFriends:allowsCloseFriends];
}

+ (void)addInputRulesForPeerIds:(NSArray *)peerIds allowed:(bool)allowed toArray:(NSMutableArray *)rules
{
    NSMutableArray *users = [[NSMutableArray alloc] init];
    NSMutableArray *chats = [[NSMutableArray alloc] init];
    for (NSNumber *nPeerId in peerIds)
    {
        int64_t peerId = [nPeerId longLongValue];
        if (TGPeerIdIsUser(peerId))
        {
            id inputUser = [TGStoriesSignals inputUserForUserId:peerId];
            if (inputUser != nil)
                [users addObject:inputUser];
        }
        else
        {
            int64_t chatId = TGPeerIdIsChannel(peerId) ? TGChannelIdFromPeerId(peerId) : TGGroupIdFromPeerId(peerId);
            if (chatId != 0)
                [chats addObject:@(chatId)];
        }
    }
    if (users.count != 0)
        [rules addObject:[TGTLDynamicObject objectWithConstructor:allowed ? @"inputPrivacyValueAllowUsers" : @"inputPrivacyValueDisallowUsers" fields:@{@"users": users}]];
    if (chats.count != 0)
        [rules addObject:[TGTLDynamicObject objectWithConstructor:allowed ? @"inputPrivacyValueAllowChatParticipants" : @"inputPrivacyValueDisallowChatParticipants" fields:@{@"chats": chats}]];
}

- (NSArray *)inputRules
{
    NSMutableArray *rules = [[NSMutableArray alloc] init];
    if (_audience != TGPrivacyAudienceEverybody)
        [TGPrivacyRule addInputRulesForPeerIds:_allowedPeerIds allowed:true toArray:rules];
    if (_audience != TGPrivacyAudienceNobody)
        [TGPrivacyRule addInputRulesForPeerIds:_disallowedPeerIds allowed:false toArray:rules];

    NSString *audienceConstructor = @"inputPrivacyValueDisallowAll";
    if (_audience == TGPrivacyAudienceEverybody)
        audienceConstructor = @"inputPrivacyValueAllowAll";
    else if (_audience == TGPrivacyAudienceContacts)
        audienceConstructor = @"inputPrivacyValueAllowContacts";
    [rules addObject:[TGTLDynamicObject objectWithConstructor:audienceConstructor fields:nil]];

    if (_audience == TGPrivacyAudienceNobody && _allowsCloseFriends)
        [rules addObject:[TGTLDynamicObject objectWithConstructor:@"inputPrivacyValueAllowCloseFriends" fields:nil]];
    if (_audience != TGPrivacyAudienceEverybody && _allowsPremium)
        [rules addObject:[TGTLDynamicObject objectWithConstructor:@"inputPrivacyValueAllowPremium" fields:nil]];
    if (_audience != TGPrivacyAudienceEverybody && _allowsBots)
        [rules addObject:[TGTLDynamicObject objectWithConstructor:@"inputPrivacyValueAllowBots" fields:nil]];
    return rules;
}

- (TGPrivacyRule *)ruleWithAudience:(TGPrivacyAudience)audience
{
    return [[TGPrivacyRule alloc] initWithAudience:audience allowedPeerIds:_allowedPeerIds disallowedPeerIds:_disallowedPeerIds allowsPremium:_allowsPremium allowsBots:_allowsBots allowsCloseFriends:_allowsCloseFriends];
}

- (TGPrivacyRule *)ruleWithAllowedPeerIds:(NSArray *)peerIds allowsPremium:(bool)allowsPremium allowsBots:(bool)allowsBots
{
    return [[TGPrivacyRule alloc] initWithAudience:_audience allowedPeerIds:peerIds disallowedPeerIds:TGPrivacyPeerIdsExcluding(_disallowedPeerIds, peerIds) allowsPremium:allowsPremium allowsBots:allowsBots allowsCloseFriends:_allowsCloseFriends];
}

- (TGPrivacyRule *)ruleWithDisallowedPeerIds:(NSArray *)peerIds
{
    return [[TGPrivacyRule alloc] initWithAudience:_audience allowedPeerIds:TGPrivacyPeerIdsExcluding(_allowedPeerIds, peerIds) disallowedPeerIds:peerIds allowsPremium:_allowsPremium allowsBots:_allowsBots allowsCloseFriends:_allowsCloseFriends];
}

+ (NSInteger)userCountForPeerIds:(NSArray *)peerIds
{
    NSInteger count = 0;
    for (NSNumber *peerId in peerIds)
    {
        if (TGPeerIdIsUser([peerId longLongValue]))
            count++;
        else
            count += MAX(1, [TGDatabaseInstance() loadConversationWithId:[peerId longLongValue]].chatParticipantCount);
    }
    return count;
}

+ (NSString *)stringForKey:(NSString *)key plusKey:(NSString *)plusKey count:(NSInteger)count
{
    if (count == 0)
        return TGLocalized(key);
    return [[NSString alloc] initWithFormat:TGLocalized(plusKey), [[NSString alloc] initWithFormat:@"%d", (int)count]];
}

- (NSString *)summary
{
    NSInteger allowed = [TGPrivacyRule userCountForPeerIds:_allowedPeerIds];
    NSInteger disallowed = [TGPrivacyRule userCountForPeerIds:_disallowedPeerIds];
    if (_audience == TGPrivacyAudienceEverybody)
        return [TGPrivacyRule stringForKey:@"PrivacySettings.LastSeenEverybody" plusKey:@"PrivacySettings.LastSeenEverybodyMinus" count:disallowed];
    if (_audience == TGPrivacyAudienceContacts)
    {
        if (_allowsPremium)
            return TGLocalized(@"PrivacySettings.ValuePremiumAndContacts");
        if (_allowsBots)
            return TGLocalized(@"PrivacySettings.ValueBots");
        if (allowed != 0 && disallowed != 0)
            return [[NSString alloc] initWithFormat:TGLocalized(@"PrivacySettings.LastSeenContactsMinusPlus"), [[NSString alloc] initWithFormat:@"%d", (int)disallowed], [[NSString alloc] initWithFormat:@"%d", (int)allowed]];
        if (allowed != 0)
            return [TGPrivacyRule stringForKey:@"PrivacySettings.LastSeenContacts" plusKey:@"PrivacySettings.LastSeenContactsPlus" count:allowed];
        return [TGPrivacyRule stringForKey:@"PrivacySettings.LastSeenContacts" plusKey:@"PrivacySettings.LastSeenContactsMinus" count:disallowed];
    }
    if (_allowsCloseFriends && _allowsPremium)
        return [TGPrivacyRule stringForKey:@"PrivacySettings.ValueCloseFriendsAndPremium" plusKey:@"PrivacySettings.ValueCloseFriendsAndPremiumPlus" count:allowed];
    if (_allowsCloseFriends)
        return [TGPrivacyRule stringForKey:@"PrivacySettings.LastSeenCloseFriends" plusKey:@"PrivacySettings.LastSeenCloseFriendsPlus" count:allowed];
    if (_allowsPremium)
        return [TGPrivacyRule stringForKey:@"PrivacySettings.ValuePremium" plusKey:@"PrivacySettings.ValuePremiumPlus" count:allowed];
    if (_allowsBots)
        return [TGPrivacyRule stringForKey:@"PrivacySettings.ValueBots" plusKey:@"PrivacySettings.ValueBotsPlus" count:allowed];
    return [TGPrivacyRule stringForKey:@"PrivacySettings.LastSeenNobody" plusKey:@"PrivacySettings.LastSeenNobodyPlus" count:allowed];
}

+ (NSString *)exceptionSummaryForPeerIds:(NSArray *)peerIds
{
    NSInteger count = [self userCountForPeerIds:peerIds];
    return count == 0 ? TGLocalized(@"PrivacyLastSeenSettings.EmpryUsersPlaceholder") : [TGStringUtils stringForUserCount:(NSUInteger)count];
}

- (NSString *)allowedSummary
{
    NSInteger count = [TGPrivacyRule userCountForPeerIds:_allowedPeerIds];
    if (_allowsPremium)
        return [TGPrivacyRule stringForKey:@"PrivacySettings.ValuePremium" plusKey:@"PrivacySettings.ValuePremiumPlus" count:count];
    if (_allowsBots)
        return [TGPrivacyRule stringForKey:@"PrivacySettings.ValueBots" plusKey:@"PrivacySettings.ValueBotsPlus" count:count];
    return [TGPrivacyRule exceptionSummaryForPeerIds:_allowedPeerIds];
}

- (NSString *)disallowedSummary
{
    return [TGPrivacyRule exceptionSummaryForPeerIds:_disallowedPeerIds];
}

@end
