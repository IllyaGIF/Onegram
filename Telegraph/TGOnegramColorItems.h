#import "TGCollectionItem.h"
#import "TGOnegramColorPreview.h"

@interface TGOnegramColorSwatchesItem : TGCollectionItem

@property (nonatomic) uint32_t selectedColor;
@property (nonatomic, copy) void (^colorSelected)(uint32_t color);

@end

@interface TGOnegramColorSliderItem : TGCollectionItem

@property (nonatomic) TGOnegramColorSliderKind kind;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, copy) void (^valueChanged)(CGFloat value, bool finished);

- (void)setHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness;

@end
