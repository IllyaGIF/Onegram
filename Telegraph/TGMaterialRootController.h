#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGDialogListController;
@class TGPresentation;

@interface TGMaterialRootController : TGViewController

@property (nonatomic, strong) TGPresentation *presentation;

- (instancetype)initWithDialogListController:(TGDialogListController *)dialogListController presentation:(TGPresentation *)presentation;

- (void)localizationUpdated;
- (NSArray *)rowsForConversations:(NSArray *)conversations;

@end
