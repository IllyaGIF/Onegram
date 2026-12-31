#import "TGInterfacePreviewController.h"

@class TGExteriaSettings;

@interface TGExteriaTransferController : TGInterfacePreviewController

- (instancetype)initWithPreviewWindow:(UIWindow *)previewWindow settings:(TGExteriaSettings *)settings completion:(dispatch_block_t)completion;

@end
