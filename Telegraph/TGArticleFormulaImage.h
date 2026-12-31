#import <UIKit/UIKit.h>

@interface TGArticleFormulaImage : NSObject

@property (nonatomic, strong, readonly) UIImage *image;
@property (nonatomic, readonly) CGFloat descent;

- (instancetype)initWithSource:(NSString *)source fontSize:(CGFloat)fontSize maximumWidth:(CGFloat)maximumWidth display:(bool)display color:(UIColor *)color;

@end
