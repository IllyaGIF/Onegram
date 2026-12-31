#import "TGCollectionMenuController.h"

#import "TGPrivacyRule.h"

@interface TGPrivacyRuleController : TGCollectionMenuController

- (instancetype)initWithKey:(TGPrivacyRuleKey)key rule:(TGPrivacyRule *)rule;

+ (NSString *)titleForKey:(TGPrivacyRuleKey)key;

@end
