#import <UIKit/UIKit.h>

extern NSString *const TGMaterialStylePaletteOuterRadius;
extern NSString *const TGMaterialStylePaletteInnerRadius;
extern NSString *const TGMaterialStylePalettePanelRadius;
extern NSString *const TGMaterialStylePaletteGloss;

@interface TGMaterialStyleElementView : UIView

@property (nonatomic, assign) CGFloat topMargin;
@property (nonatomic, assign) CGFloat sideMargin;

- (CGFloat)heightForWidth:(CGFloat)width;
- (void)setPalette:(NSDictionary *)palette;
- (void)refresh;

@end

@interface TGMaterialStyleLabel : TGMaterialStyleElementView

- (instancetype)initHeaderWithText:(NSString *)text;
- (instancetype)initInfoWithText:(NSString *)text;

@end

@interface TGMaterialStyleSegments : TGMaterialStyleElementView

@property (nonatomic, assign) NSInteger selectedValue;
@property (nonatomic, assign) bool insideCard;
@property (nonatomic, copy) void (^valueSelected)(NSInteger value);

- (instancetype)initWithTitles:(NSArray *)titles values:(NSArray *)values;
- (instancetype)initWithSetting:(NSString *)setting titles:(NSArray *)titles values:(NSArray *)values;

@end

@interface TGMaterialStyleSlider : TGMaterialStyleElementView

- (instancetype)initWithSetting:(NSString *)setting title:(NSString *)title valueFormat:(NSString *)valueFormat minimum:(NSInteger)minimum maximum:(NSInteger)maximum step:(NSInteger)step;

@end

@interface TGMaterialStyleChips : TGMaterialStyleElementView

- (instancetype)initWithSettings:(NSArray *)settings titles:(NSArray *)titles;
- (void)setVisibleSettings:(NSArray *)visibleSettings;

@end

@interface TGMaterialStyleCard : TGMaterialStyleElementView

@property (nonatomic, strong) NSArray *elements;
@property (nonatomic, assign) bool expanded;
@property (nonatomic, assign) bool firstInGroup;
@property (nonatomic, assign) bool lastInGroup;
@property (nonatomic, assign) bool movableUp;
@property (nonatomic, assign) bool movableDown;
@property (nonatomic, copy) void (^headerPressed)(void);
@property (nonatomic, copy) void (^movePressed)(NSInteger direction);

- (instancetype)initWithTitle:(NSString *)title movable:(bool)movable visibilitySetting:(NSString *)visibilitySetting;

@end
