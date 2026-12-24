#import "TGDefaultPresentationPallete.h"

@interface TGMessagesPresentationPallete : TGDefaultPresentationPallete

+ (UIColor *)gradientTopColor;
+ (UIColor *)gradientBottomColor;
+ (UIColor *)highlightColorOutgoing:(bool)outgoing;

@end
