#import "TGCollectionMenuController.h"

@interface TGPasswordPromptController : TGCollectionMenuController

@property (nonatomic, copy) void (^completion)(NSString *password);

- (instancetype)initWithTitle:(NSString *)title info:(NSString *)info;

@end
