#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@class TGPresentation;

@interface TGScheduledMessageEditController : TGViewController

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic, copy) void (^completion)(NSString *text);

- (instancetype)initWithText:(NSString *)text allowsEmptyText:(bool)allowsEmptyText;

@end
