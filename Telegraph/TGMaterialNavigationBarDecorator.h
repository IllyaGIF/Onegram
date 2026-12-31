#import "TGCurrentNavigationBarDecorator.h"

@protocol TGMaterialNavigationPalleteSource <NSObject>

- (TGPresentationPallete *)materialNavigationPallete;

@end

@protocol TGMaterialNavigationPage <NSObject>

- (TGPresentationPallete *)materialNavigationPagePallete;
- (UIColor *)materialNavigationEdgeColor;

@end

@protocol TGMaterialNavigationTitleLayout <NSObject>

- (void)layoutMaterialTitleWithLeading:(CGFloat)leading trailing:(CGFloat)trailing;

@end

@interface TGMaterialNavigationBarDecorator : TGCurrentNavigationBarDecorator

@end
