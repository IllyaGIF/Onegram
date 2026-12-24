#import "TGInterfacePreviewController.h"

@class TGCloudTheme;

@interface TGCloudThemeEditorController : TGInterfacePreviewController

+ (void)presentForNewTheme;
+ (void)presentWithDraft:(TGCloudTheme *)draft;

@end
