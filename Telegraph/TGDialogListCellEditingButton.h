#import <UIKit/UIKit.h>

@interface TGDialogListCellEditingButton : UIButton

@property (nonatomic, assign) bool labelOnly;
@property (nonatomic, assign) bool smallLabel;
@property (nonatomic, assign) bool offsetLabel;

@property (nonatomic, assign) CGFloat buttonWidth;
@property (nonatomic, assign) bool currentStyle;
@property (nonatomic, assign) bool expandsTowardTrailing;
@property (nonatomic, assign) CGFloat revealProgress;
@property (nonatomic, strong) UIColor *currentCaptionColor;
@property (nonatomic, strong) UIColor *currentForegroundColor;

- (void)setTitle:(NSString *)title animationName:(NSString *)animationName fallbackImage:(UIImage *)image;
- (void)playAnimation;
- (void)resetAnimation;
- (void)skipAnimation;

@property (nonatomic, assign) bool triggered;
- (void)setTriggered:(bool)triggered animated:(bool)animated;

- (void)setTitle:(NSString *)title image:(UIImage *)image;
- (void)setBackgroundColor:(UIColor *)backgroundColor force:(bool)force;

@end
