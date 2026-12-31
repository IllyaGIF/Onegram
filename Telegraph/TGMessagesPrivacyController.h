#import "TGCollectionMenuController.h"

@class TGTLDynamicObject;
@class TGPrivacyRule;

@interface TGMessagesPrivacyController : TGCollectionMenuController

@property (nonatomic, copy) void (^restrictedByUser)(void);

- (instancetype)initWithGlobalSettings:(TGTLDynamicObject *)settings;

+ (NSString *)summaryForGlobalSettings:(TGTLDynamicObject *)settings;
+ (bool)canRestrict;

@end
