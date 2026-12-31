#import <UIKit/UIKit.h>

@interface TGPlayerWaveView : UIView

@property (nonatomic, assign) CGFloat lineWidth;
@property (nonatomic, assign) CGFloat trackWidth;
@property (nonatomic, assign) bool playing;

- (instancetype)initWithColor:(UIColor *)color;

+ (CGFloat)heightForLineWidth:(CGFloat)lineWidth;

@end
