#import <UIKit/UIKit.h>

@class AVAsset;
@class TGVideoEditAdjustments;

@interface TGProfileVideoPicker : NSObject

+ (bool)isAvailableForSource:(UIImagePickerControllerSourceType)source;
+ (void)presentFromController:(UIViewController *)controller source:(UIImagePickerControllerSourceType)source sourceRect:(CGRect)sourceRect completion:(void (^)(AVAsset *asset, TGVideoEditAdjustments *adjustments))completion;

@end
