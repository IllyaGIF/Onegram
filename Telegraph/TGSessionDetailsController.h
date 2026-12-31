#import "TGCollectionMenuController.h"

@class TGAuthSession;
@class TGAppSession;

@interface TGSessionDetailsController : TGCollectionMenuController

@property (nonatomic, copy) void (^terminateRequested)(void);

- (instancetype)initWithAuthSession:(TGAuthSession *)session;
- (instancetype)initWithAppSession:(TGAppSession *)session;

@end
