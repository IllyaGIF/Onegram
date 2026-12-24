#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"
#import "TGOnegramSettingsController.h"

@class TGPresentation;

@interface TGOnegramAIChatController : TGViewController

@property (nonatomic, strong) TGPresentation *presentation;

@end

@interface TGOnegramAIRolesController : TGOnegramSettingsController

- (instancetype)init;

@end
