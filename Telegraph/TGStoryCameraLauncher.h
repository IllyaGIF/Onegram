#import <UIKit/UIKit.h>

@class TGStoryComposerController;

@interface TGStoryCameraLauncher : NSObject

+ (bool)canPresentCamera;
+ (bool)canPresentAssetPicker;

+ (void)presentCameraFromController:(UIViewController *)controller completion:(void (^)(TGStoryComposerController *composer))completion;
+ (void)presentAssetPickerFromController:(UIViewController *)controller completion:(void (^)(TGStoryComposerController *composer))completion;

@end
