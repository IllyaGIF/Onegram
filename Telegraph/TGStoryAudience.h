#import <Foundation/Foundation.h>

typedef enum {
    TGStoryPrivacyEveryone = 0,
    TGStoryPrivacyContacts = 1,
    TGStoryPrivacyCloseFriends = 2,
    TGStoryPrivacySelected = 3
} TGStoryPrivacy;

@interface TGStoryAudience : NSObject <NSCoding>

@property (nonatomic, readonly) TGStoryPrivacy privacy;
@property (nonatomic, strong, readonly) NSArray *peerIds;

- (instancetype)initWithPrivacy:(TGStoryPrivacy)privacy peerIds:(NSArray *)peerIds;
+ (TGStoryAudience *)audienceWithServerRules:(NSArray *)rules;

- (bool)supportsPeers;
- (NSArray *)inputRules;

@end
