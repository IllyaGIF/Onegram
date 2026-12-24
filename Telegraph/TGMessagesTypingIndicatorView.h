#import <UIKit/UIKit.h>

@interface TGMessagesTypingIndicatorView : UIView

+ (CGFloat)reservedHeight;
+ (CGRect)frameForContainerWidth:(CGFloat)containerWidth;

- (void)startAnimating:(bool)animated;
- (void)stopAnimatingWithCompletion:(void (^)(void))completion;

@end
