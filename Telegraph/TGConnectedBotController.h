#import "TGCollectionMenuController.h"

@class TGConnectedBot;

@interface TGConnectedBotController : TGCollectionMenuController

@property (nonatomic, copy) void (^changed)(TGConnectedBot *connectedBot);
@property (nonatomic, copy) void (^terminateRequested)(void);

- (instancetype)initWithConnectedBot:(TGConnectedBot *)connectedBot;

@end
