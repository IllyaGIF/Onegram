#import "TGCollectionMenuController.h"

@interface TGAuthSessionsController : TGCollectionMenuController

- (instancetype)initWithWebsites:(NSArray *)websites;

+ (void)showSessionError:(id)error;
+ (bool)confirmLoginTokenFromLink:(NSString *)link;

@end
