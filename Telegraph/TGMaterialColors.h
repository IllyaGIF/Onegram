#import <UIKit/UIKit.h>

@class TGPresentationPallete;

@interface TGMaterialColors : NSObject

+ (bool)enabled;
+ (UIColor *)seedColor;

+ (void)loadSeedsForImage:(UIImage *)image completion:(void (^)(NSArray *seeds))completion;
+ (NSArray *)swatchColorsForSeed:(UIColor *)seed dark:(bool)dark;

+ (void)enableWithSeedColor:(UIColor *)seedColor;
+ (void)disable;
+ (void)updateSolidWallpaper;

+ (TGPresentationPallete *)palleteWithSeedColor:(UIColor *)seedColor basePallete:(TGPresentationPallete *)basePallete;
+ (TGPresentationPallete *)personalPalleteWithSeedColor:(UIColor *)seedColor basePallete:(TGPresentationPallete *)basePallete;

@end
