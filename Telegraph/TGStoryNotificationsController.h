#import "TGCollectionMenuController.h"

@interface TGStoryNotificationsController : TGCollectionMenuController

@property (nonatomic, copy) void (^summaryChanged)(void);

@end
