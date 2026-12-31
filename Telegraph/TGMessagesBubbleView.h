#import "TGModernImageView.h"

@interface TGMessagesBubbleView : TGModernImageView

@property (nonatomic) bool displaysGradient;
@property (nonatomic, strong) NSArray *gradientColors;

+ (void)updateGradients;

@end
