#import <UIKit/UIKit.h>

typedef enum {
    TGMaterialChatLookFloating = 0,
    TGMaterialChatLookPersonal = 1
} TGMaterialChatLook;

@class TGPresentationPallete;

@interface TGMaterialDesign : NSObject

+ (bool)configurable;
+ (NSArray *)settingKeys;
+ (NSArray *)settingTitles;

+ (bool)loadingEnabled;
+ (bool)slidersEnabled;
+ (bool)switchesEnabled;
+ (bool)chatHeaderEnabled;
+ (bool)personalChatEnabled;
+ (bool)rotatesAvatars;
+ (bool)navigationBarEnabled;
+ (bool)floatingButtonEnabled;
+ (bool)profileButtonsEnabled;

+ (UIColor *)floatingSurfaceColorForPallete:(TGPresentationPallete *)pallete;
+ (UIColor *)pageColorForPallete:(TGPresentationPallete *)pallete;
+ (CGFloat)titleTopForFont:(UIFont *)font centerY:(CGFloat)centerY;
+ (UIColor *)controlColorForPallete:(TGPresentationPallete *)pallete;

@end
