#import "TGModernConversationAssociatedInputPanel.h"

extern NSString *const TGAlphacodePanelCellKind;

@class TGConversationAssociatedInputPanelPallete;
@class SSignal;

@interface TGAlphacodePanelCell : UITableViewCell

@property (nonatomic, strong) TGConversationAssociatedInputPanelPallete *pallete;

- (instancetype)initWithStyle:(TGModernConversationAssociatedInputPanelStyle)style;
- (void)setEmoji:(NSString *)emoji label:(NSString *)label;
- (void)setEmoji:(NSString *)emoji label:(NSString *)label imageSignal:(SSignal *)imageSignal;

@end
