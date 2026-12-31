#import <Foundation/Foundation.h>

typedef enum {
    TGPrivacyRuleKeyPhoneNumber = 0,
    TGPrivacyRuleKeyAddedByPhone = 1,
    TGPrivacyRuleKeyLastSeen = 2,
    TGPrivacyRuleKeyProfilePhoto = 3,
    TGPrivacyRuleKeyBio = 4,
    TGPrivacyRuleKeyGifts = 5,
    TGPrivacyRuleKeyBirthday = 6,
    TGPrivacyRuleKeySavedMusic = 7,
    TGPrivacyRuleKeyForwards = 8,
    TGPrivacyRuleKeyCalls = 9,
    TGPrivacyRuleKeyCallsP2P = 10,
    TGPrivacyRuleKeyVoiceMessages = 11,
    TGPrivacyRuleKeyInvites = 12,
    TGPrivacyRuleKeyNoPaidMessages = 13
} TGPrivacyRuleKey;

typedef enum {
    TGPrivacyAudienceEverybody = 0,
    TGPrivacyAudienceContacts = 1,
    TGPrivacyAudienceNobody = 2
} TGPrivacyAudience;

@interface TGPrivacyRule : NSObject

@property (nonatomic, readonly) TGPrivacyAudience audience;
@property (nonatomic, strong, readonly) NSArray *allowedPeerIds;
@property (nonatomic, strong, readonly) NSArray *disallowedPeerIds;
@property (nonatomic, readonly) bool allowsPremium;
@property (nonatomic, readonly) bool allowsBots;
@property (nonatomic, readonly) bool allowsCloseFriends;

- (instancetype)initWithAudience:(TGPrivacyAudience)audience allowedPeerIds:(NSArray *)allowedPeerIds disallowedPeerIds:(NSArray *)disallowedPeerIds allowsPremium:(bool)allowsPremium allowsBots:(bool)allowsBots allowsCloseFriends:(bool)allowsCloseFriends;

+ (instancetype)ruleWithServerRules:(NSArray *)serverRules;
- (NSArray *)inputRules;

- (TGPrivacyRule *)ruleWithAudience:(TGPrivacyAudience)audience;
- (TGPrivacyRule *)ruleWithAllowedPeerIds:(NSArray *)peerIds allowsPremium:(bool)allowsPremium allowsBots:(bool)allowsBots;
- (TGPrivacyRule *)ruleWithDisallowedPeerIds:(NSArray *)peerIds;

- (NSString *)summary;
- (NSString *)allowedSummary;
- (NSString *)disallowedSummary;

+ (NSInteger)userCountForPeerIds:(NSArray *)peerIds;

@end
