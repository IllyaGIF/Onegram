#import "TGModernFlatteningViewModel.h"

typedef enum {
    TGClassicMessageInfoStateNone = 0,
    TGClassicMessageInfoStatePending = 1,
    TGClassicMessageInfoStateDelivered = 2,
    TGClassicMessageInfoStateRead = 3
} TGClassicMessageInfoState;

@class TGModernClockProgressViewModel;

@interface TGClassicMessageInfoModel : TGModernFlatteningViewModel

@property (nonatomic, strong, readonly) TGModernClockProgressViewModel *clockModel;

+ (CGFloat)reservedWidthForTextWidth:(CGFloat)textWidth outgoing:(bool)outgoing;
+ (CGRect)frameForTextWidth:(CGFloat)textWidth outgoing:(bool)outgoing besideFrame:(CGRect)frame;
+ (CGPoint)textOriginForOutgoing:(bool)outgoing;
+ (CGRect)textFrameForSize:(CGSize)size originX:(CGFloat)originX outgoing:(bool)outgoing;

- (instancetype)initWithContext:(TGModernViewContext *)context outgoing:(bool)outgoing;
- (void)setDateText:(NSString *)dateText editedText:(NSString *)editedText state:(TGClassicMessageInfoState)state concealed:(bool)concealed;
- (CGFloat)reservedWidth;
- (void)layoutBesideFrame:(CGRect)frame containerWidth:(CGFloat)containerWidth;

@end
