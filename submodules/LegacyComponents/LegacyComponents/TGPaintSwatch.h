#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface TGPaintSwatch : NSObject

@property (nonatomic, readonly) UIColor *color;
@property (nonatomic, readonly) CGFloat colorLocaton;
@property (nonatomic, readonly) CGFloat brushWeight;
@property (nonatomic, readonly) bool custom;

+ (instancetype)swatchWithColor:(UIColor *)color colorLocation:(CGFloat)colorLocation brushWeight:(CGFloat)brushWeight;
- (instancetype)swatchWithCustomColor:(UIColor *)color colorLocation:(CGFloat)colorLocation;
- (instancetype)swatchWithBrushWeight:(CGFloat)brushWeight;

@end
