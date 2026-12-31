#import <UIKit/UIKit.h>

@class OGCurrentGlassView;
@class TGReactionItemView;

typedef enum {
    TGReactionPickerLayoutIOS = 0,
    TGReactionPickerLayoutAndroid = 1
} TGReactionPickerLayout;

@interface TGReactionPickerView : UIView

@property (nonatomic, copy) void (^reactionSelected)(TGReactionItemView *itemView, bool large);
@property (nonatomic, copy) void (^customReactionRequested)(void);
@property (nonatomic, copy) void (^expansionRequested)(void);

@property (nonatomic, strong) UIImage *expandImage;
@property (nonatomic, strong) UIImage *customReactionImage;
@property (nonatomic, strong) UIView *pendingView;
@property (nonatomic) bool staticContents;

@property (nonatomic, readonly) bool loaded;
@property (nonatomic, readonly) bool expanded;
@property (nonatomic) CGFloat tailX;
@property (nonatomic) bool tailTurnsLeft;

+ (CGFloat)itemSideForLayout:(TGReactionPickerLayout)layout containerWidth:(CGFloat)containerWidth;

- (instancetype)initWithLayout:(TGReactionPickerLayout)layout surfaceColor:(UIColor *)surfaceColor textColor:(UIColor *)textColor glassFactory:(OGCurrentGlassView *(^)(void))glassFactory;

- (void)setReactions:(NSArray *)reactions chosenReactions:(NSArray *)chosenReactions customReactionsAvailable:(bool)customReactionsAvailable;
- (void)setSections:(NSArray *)sections;
- (bool)isChosenReaction:(NSString *)reaction;

- (CGFloat)collapsedHeight;
- (CGSize)sizeForContainerWidth:(CGFloat)containerWidth maximumHeight:(CGFloat)maximumHeight;
- (void)expand;

- (void)animateAppearance;
- (void)animateDisappearance;

- (bool)highlightReactionAtPoint:(CGPoint)point;
- (void)finishHighlightingAndSelect:(bool)select;

@end
