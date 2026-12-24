#import <UIKit/UIKit.h>

#ifdef __cplusplus

#import <vector>

struct TGMessagesScrollElement
{
    UIView *view;
    const void *identifier;
    CGRect frame;
    CGFloat easingBase;
    bool usesTransform;
    CGFloat offset;
    CGFloat easing;
    bool tracked;
};

@interface TGMessagesScrollDynamics : NSObject

+ (bool)isAvailable;

- (instancetype)initWithScrollView:(UIScrollView *)scrollView;

- (void)beginScrollingAtPosition:(CGFloat)position;
- (void)setTargetOffset:(CGFloat)targetOffset;

- (void)restoreElements;
- (void)updateElements:(std::vector<TGMessagesScrollElement> &)elements;
- (void)reset;

@end

#endif
