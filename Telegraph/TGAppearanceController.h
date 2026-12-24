#import "TGCollectionMenuController.h"

@class TGPresentationPallete;

@interface TGAppearanceController : TGCollectionMenuController

+ (NSArray *)previewMessages;
+ (void)applyPallete:(TGPresentationPallete *)pallete;

@end
