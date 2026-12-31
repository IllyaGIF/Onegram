#import <UIKit/UIKit.h>

@class TGMaterialStyleCard;
@class TGMaterialStyleChips;
@class TGMaterialStyleElementView;
@class TGMaterialStyleLabel;
@class TGMaterialStyleSegments;
@class TGMaterialStyleSlider;
@class TGPresentation;

@interface TGPlayerStyleEditorView : UIView

@property (nonatomic, copy) void (^donePressed)(void);
@property (nonatomic, assign) UIEdgeInsets safeAreaInset;
@property (nonatomic, strong, readonly) TGPresentation *presentation;
@property (nonatomic, strong, readonly) NSDictionary *palette;
@property (nonatomic, strong, readonly) TGMaterialStyleCard *expandedCard;

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation palette:(NSDictionary *)palette;

- (void)setPalette:(NSDictionary *)palette;
- (void)revealElement:(NSString *)element;

- (NSArray *)localizedTitles:(NSArray *)names;
- (TGMaterialStyleSegments *)segmentsWithSetting:(NSString *)setting names:(NSArray *)names values:(NSArray *)values;
- (TGMaterialStyleSegments *)cardSegmentsWithSetting:(NSString *)setting names:(NSArray *)names values:(NSArray *)values;
- (TGMaterialStyleChips *)chipsWithSettings:(NSArray *)settings names:(NSArray *)names;
- (TGMaterialStyleSlider *)sliderWithSetting:(NSString *)setting name:(NSString *)name valueFormat:(NSString *)valueFormat minimum:(NSInteger)minimum maximum:(NSInteger)maximum step:(NSInteger)step;
- (TGMaterialStyleLabel *)headerWithName:(NSString *)name;
- (TGMaterialStyleCard *)cardWithName:(NSString *)name movable:(bool)movable visibilitySetting:(NSString *)visibilitySetting;
- (void)setElements:(NSArray *)elements ofCard:(TGMaterialStyleCard *)card;

@end

@interface TGPlayerStyleEditorView (Content)

- (NSArray *)tabNames;
- (NSInteger)rememberedTab;
- (void)rememberTab:(NSInteger)tab;
- (NSArray *)createElements;
- (NSArray *)elementsForTab:(NSInteger)tab;
- (NSArray *)cards;
- (void)updateConditionalElements;
- (NSInteger)tabForElement:(NSString *)element;
- (TGMaterialStyleCard *)cardForElement:(NSString *)element;
- (bool)styleAffectedByNotification:(NSNotification *)notification;
- (void)resetStyle;

@end
