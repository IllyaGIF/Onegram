#import "TGCollectionItemView.h"

@class TGPeerColorOption;

@interface TGPeerColorPickerCollectionItemView : TGCollectionItemView

@property (nonatomic, copy) void (^optionSelected)(TGPeerColorOption *option);

- (void)setOptions:(NSArray *)options selectedColorId:(int32_t)selectedColorId currentLevel:(int32_t)currentLevel broadcast:(bool)broadcast;

+ (CGFloat)heightForOptionCount:(NSUInteger)count width:(CGFloat)width;

@end
