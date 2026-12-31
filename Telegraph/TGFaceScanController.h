#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@interface TGFaceScanController : TGViewController

+ (bool)isSupported;
+ (void)presentFromController:(UIViewController *)controller completion:(void (^)(int32_t age))completion;

@end
