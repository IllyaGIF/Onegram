#import <UIKit/UIKit.h>

@class TGNavigationBarPallete;
@class TGPresentationPallete;

@interface TGMaterialTheme : NSObject

+ (NSDictionary *)themeForPallete:(TGPresentationPallete *)pallete;
+ (TGNavigationBarPallete *)navigationBarPalleteForPallete:(TGPresentationPallete *)pallete;

@end
