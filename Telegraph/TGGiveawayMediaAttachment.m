#import "TGGiveawayMediaAttachment.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGTLDynamic.h"

@implementation TGGiveawayMediaAttachment

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        self.type = TGGiveawayMediaAttachmentType;
    return self;
}

- (instancetype)initWithTelegraphObject:(TGTLDynamicObject *)object
{
    self = [self init];
    if (self != nil)
    {
        _isResults = [object isConstructor:@"messageMediaGiveawayResults"];
        _onlyNewSubscribers = [object flag:@"only_new_subscribers"];
        _winnersAreVisible = [object flag:@"winners_are_visible"];
        _refunded = [object flag:@"refunded"];
        _countries = [object arrayField:@"countries_iso2"] ?: @[];
        _prizeDescription = [object stringField:@"prize_description"];
        _months = [object int32Field:@"months"];
        _stars = [object int64Field:@"stars"];
        _untilDate = [object int32Field:@"until_date"];
        _launchMessageId = [object int32Field:@"launch_msg_id"];
        _additionalChannelsCount = [object int32Field:@"additional_peers_count"];
        _winnersCount = [object int32Field:@"winners_count"];
        _unclaimedCount = [object int32Field:@"unclaimed_count"];
        _quantity = _isResults ? _winnersCount : [object int32Field:@"quantity"];
        _winnerPeerIds = [object arrayField:@"winners"] ?: @[];
        
        NSArray *channelIds = _isResults ? @[@([object int64Field:@"channel_id"])] : [object arrayField:@"channels"];
        NSMutableArray *channelPeerIds = [[NSMutableArray alloc] init];
        for (NSNumber *channelId in channelIds)
            [channelPeerIds addObject:@(TGPeerIdFromChannelId([channelId longLongValue]))];
        _channelPeerIds = channelPeerIds;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [self init];
    if (self != nil)
    {
        _isResults = [coder decodeBoolForKey:@"results"];
        _onlyNewSubscribers = [coder decodeBoolForKey:@"onlyNew"];
        _winnersAreVisible = [coder decodeBoolForKey:@"winnersVisible"];
        _refunded = [coder decodeBoolForKey:@"refunded"];
        _channelPeerIds = [coder decodeObjectForKey:@"channels"] ?: @[];
        _countries = [coder decodeObjectForKey:@"countries"] ?: @[];
        _prizeDescription = [coder decodeObjectForKey:@"prize"];
        _quantity = [coder decodeInt32ForKey:@"quantity"];
        _months = [coder decodeInt32ForKey:@"months"];
        _stars = [coder decodeInt64ForKey:@"stars"];
        _untilDate = [coder decodeInt32ForKey:@"untilDate"];
        _launchMessageId = [coder decodeInt32ForKey:@"launchMid"];
        _additionalChannelsCount = [coder decodeInt32ForKey:@"additionalChannels"];
        _winnersCount = [coder decodeInt32ForKey:@"winnersCount"];
        _unclaimedCount = [coder decodeInt32ForKey:@"unclaimedCount"];
        _winnerPeerIds = [coder decodeObjectForKey:@"winners"] ?: @[];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeBool:_isResults forKey:@"results"];
    [coder encodeBool:_onlyNewSubscribers forKey:@"onlyNew"];
    [coder encodeBool:_winnersAreVisible forKey:@"winnersVisible"];
    [coder encodeBool:_refunded forKey:@"refunded"];
    [coder encodeObject:_channelPeerIds forKey:@"channels"];
    [coder encodeObject:_countries forKey:@"countries"];
    [coder encodeObject:_prizeDescription forKey:@"prize"];
    [coder encodeInt32:_quantity forKey:@"quantity"];
    [coder encodeInt32:_months forKey:@"months"];
    [coder encodeInt64:_stars forKey:@"stars"];
    [coder encodeInt32:_untilDate forKey:@"untilDate"];
    [coder encodeInt32:_launchMessageId forKey:@"launchMid"];
    [coder encodeInt32:_additionalChannelsCount forKey:@"additionalChannels"];
    [coder encodeInt32:_winnersCount forKey:@"winnersCount"];
    [coder encodeInt32:_unclaimedCount forKey:@"unclaimedCount"];
    [coder encodeObject:_winnerPeerIds forKey:@"winners"];
}

- (NSUInteger)hash
{
    return (NSUInteger)(_untilDate ^ _quantity);
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGGiveawayMediaAttachment class]])
        return false;
    TGGiveawayMediaAttachment *other = object;
    return _isResults == other->_isResults && _quantity == other->_quantity && _months == other->_months && _stars == other->_stars && _untilDate == other->_untilDate && _launchMessageId == other->_launchMessageId && _winnersCount == other->_winnersCount && _unclaimedCount == other->_unclaimedCount && _refunded == other->_refunded && [_winnerPeerIds isEqualToArray:other->_winnerPeerIds] && [_channelPeerIds isEqualToArray:other->_channelPeerIds];
}

- (NSString *)previewText
{
    return TGLocalized(@"Message.Giveaway");
}

- (NSString *)chatListTextWithAttachments:(NSArray *)attachments isChannelGroup:(bool)isChannelGroup
{
    if (_isResults)
        return _winnersCount == 0 ? TGLocalized(@"Message.GiveawayEndedNoWinners") : [effectiveLocalization() getPluralized:@"Message.GiveawayEndedWinners" count:_winnersCount];
    
    for (TGMediaAttachment *attachment in attachments)
    {
        if (attachment.type != TGForwardedMessageMediaAttachmentType)
            continue;
        int64_t sourcePeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
        NSString *sourceName = TGPeerIdIsUser(sourcePeerId) ? [TGDatabaseInstance() loadUser:sourcePeerId].displayFirstName : [TGDatabaseInstance() loadConversationWithId:sourcePeerId].chatTitle;
        if (sourceName.length != 0)
            return [[NSString alloc] initWithFormat:TGLocalized(@"Message.GiveawayStartedOther"), sourceName];
    }
    return TGLocalized(isChannelGroup ? @"Message.GiveawayStartedGroup" : @"Message.GiveawayStarted");
}

@end
