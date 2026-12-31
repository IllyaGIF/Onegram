#import <UIKit/UIKit.h>

@interface TGReactionItemView : UIView

@property (nonatomic, strong, readonly) NSString *reaction;
@property (nonatomic, readonly) CGFloat side;
@property (nonatomic, strong) UIColor *placeholderColor;

- (instancetype)initWithReaction:(NSString *)reaction side:(CGFloat)side renderScale:(CGFloat)renderScale animatesAppearance:(bool)animatesAppearance;

- (void)appearAnimated:(bool)animated;

@end
