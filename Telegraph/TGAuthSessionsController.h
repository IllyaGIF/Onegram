#import "TGCollectionMenuController.h"

@interface TGAuthSessionsController : TGCollectionMenuController

+ (bool)confirmLoginTokenFromLink:(NSString *)link;

@end
