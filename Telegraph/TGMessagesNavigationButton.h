#import <UIKit/UIKit.h>

typedef enum {
    TGMessagesNavigationButtonPlacementLeading,
    TGMessagesNavigationButtonPlacementBack,
    TGMessagesNavigationButtonPlacementTrailing
} TGMessagesNavigationButtonPlacement;

@interface TGMessagesNavigationButton : UIButton

@property (nonatomic, copy) NSString *caption;

+ (bool)isRequired;
+ (CGFloat)captionTopForHeight:(CGFloat)captionHeight inBarHeight:(CGFloat)barHeight;

- (instancetype)initWithPlacement:(TGMessagesNavigationButtonPlacement)placement caption:(NSString *)caption emphasized:(bool)emphasized;
- (void)updateColors;

@end
