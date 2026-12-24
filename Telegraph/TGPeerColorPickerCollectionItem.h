#import "TGCollectionItem.h"

@class TGPeerColorOption;

@interface TGPeerColorPickerCollectionItem : TGCollectionItem

@property (nonatomic, strong) NSArray *options;
@property (nonatomic) int32_t selectedColorId;
@property (nonatomic) int32_t currentLevel;
@property (nonatomic) bool broadcast;
@property (nonatomic, copy) void (^optionSelected)(TGPeerColorOption *option);

@end
