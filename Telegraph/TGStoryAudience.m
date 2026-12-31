#import "TGStoryAudience.h"

#import "TGPrivacyRule.h"
#import "TGTLDynamic.h"

@implementation TGStoryAudience

- (instancetype)initWithPrivacy:(TGStoryPrivacy)privacy peerIds:(NSArray *)peerIds
{
    self = [super init];
    if (self != nil)
    {
        _privacy = privacy;
        _peerIds = [self supportsPeers] && peerIds != nil ? [peerIds copy] : @[];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithPrivacy:(TGStoryPrivacy)[coder decodeIntForKey:@"privacy"] peerIds:[coder decodeObjectForKey:@"peerIds"]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt:(int)_privacy forKey:@"privacy"];
    [coder encodeObject:_peerIds forKey:@"peerIds"];
}

+ (TGStoryAudience *)audienceWithServerRules:(NSArray *)rules
{
    TGPrivacyRule *rule = [TGPrivacyRule ruleWithServerRules:rules];
    if (rule.audience == TGPrivacyAudienceEverybody)
        return [[TGStoryAudience alloc] initWithPrivacy:TGStoryPrivacyEveryone peerIds:rule.disallowedPeerIds];
    if (rule.audience == TGPrivacyAudienceContacts)
        return [[TGStoryAudience alloc] initWithPrivacy:TGStoryPrivacyContacts peerIds:rule.disallowedPeerIds];
    if (rule.allowsCloseFriends)
        return [[TGStoryAudience alloc] initWithPrivacy:TGStoryPrivacyCloseFriends peerIds:nil];
    return [[TGStoryAudience alloc] initWithPrivacy:TGStoryPrivacySelected peerIds:rule.allowedPeerIds];
}

- (bool)supportsPeers
{
    return _privacy != TGStoryPrivacyCloseFriends;
}

- (NSArray *)inputRules
{
    if (_privacy == TGStoryPrivacyCloseFriends)
        return @[[TGTLDynamicObject objectWithConstructor:@"inputPrivacyValueAllowCloseFriends" fields:nil]];
    
    TGPrivacyAudience audience = TGPrivacyAudienceNobody;
    if (_privacy == TGStoryPrivacyEveryone)
        audience = TGPrivacyAudienceEverybody;
    else if (_privacy == TGStoryPrivacyContacts)
        audience = TGPrivacyAudienceContacts;
    bool selected = _privacy == TGStoryPrivacySelected;
    TGPrivacyRule *rule = [[TGPrivacyRule alloc] initWithAudience:audience allowedPeerIds:selected ? _peerIds : nil disallowedPeerIds:selected ? nil : _peerIds allowsPremium:false allowsBots:false allowsCloseFriends:false];
    NSArray *rules = [rule inputRules];
    if (!selected || rules.count < 2)
        return rules;
    return [rules subarrayWithRange:NSMakeRange(0, rules.count - 1)];
}

- (NSUInteger)hash
{
    return (NSUInteger)_privacy * 31 + _peerIds.count;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGStoryAudience class]])
        return false;
    TGStoryAudience *other = object;
    return _privacy == other->_privacy && [[NSSet setWithArray:_peerIds] isEqualToSet:[NSSet setWithArray:other->_peerIds]];
}

@end
