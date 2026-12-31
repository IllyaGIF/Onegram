#import "TGServerMenuController.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGStickerPack.h"

@class TGStickerSetContent;

@interface TGStickerSetEditController : TGServerMenuController

- (instancetype)initWithContent:(TGStickerSetContent *)content;

+ (void)presentWithContent:(TGStickerSetContent *)content fromController:(UIViewController *)parentController;

@end
