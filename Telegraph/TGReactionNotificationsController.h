#import "TGCollectionMenuController.h"

@interface TGReactionNotificationsController : TGCollectionMenuController

@property (nonatomic, copy) void (^summaryChanged)(void);

@end
