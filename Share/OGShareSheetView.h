#import <UIKit/UIKit.h>

@interface OGShareSheetView : UIView

@property (nonatomic, strong, readonly) UIView *cardView;
@property (nonatomic, copy) void (^cancelled)(void);
@property (nonatomic) UIEdgeInsets contentInsets;

- (void)presentAnimated;
- (void)dismissWithCompletion:(void (^)(void))completion;
- (void)updateLayoutAnimated:(bool)animated;

- (CGFloat)cardHeightForWidth:(CGFloat)width;
- (void)layoutCard;

@end
