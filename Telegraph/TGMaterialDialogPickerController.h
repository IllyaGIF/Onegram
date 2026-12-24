#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGDialogListController;

@interface TGMaterialDialogPickerController : TGViewController

@property (nonatomic, copy) NSString *trailingTabTitle;
@property (nonatomic, copy) void (^trailingTabSelected)(void);
@property (nonatomic, copy) void (^tabsChanged)(void);
@property (nonatomic, strong, readonly) NSArray *tabs;

- (instancetype)initWithDialogListController:(TGDialogListController *)dialogListController;

- (void)selectTabAtIndex:(NSInteger)index;

@end
