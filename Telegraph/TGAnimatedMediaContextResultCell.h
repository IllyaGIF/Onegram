#import <UIKit/UIKit.h>

#import "TGBotContextResult.h"

@interface TGAnimatedMediaContextResultCellContents : UIView

@property (nonatomic, strong, readonly) TGBotContextResult *result;
@property (nonatomic) int64_t peerId;

@end

@interface TGAnimatedMediaContextResultCell : PSUICollectionViewCell

@property (nonatomic, strong) TGBotContextResult *result;
@property (nonatomic) int64_t peerId;

- (TGAnimatedMediaContextResultCellContents *)_takeContent;
- (void)_putContent:(TGAnimatedMediaContextResultCellContents *)content;
- (bool)hasContent;

- (void)setSelectionColor:(UIColor *)color;
- (void)setHighlighted:(bool)highlighted animated:(bool)animated;

@end
