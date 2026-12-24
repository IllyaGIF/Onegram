#import "TGModernConversationTitlePanel.h"

@interface TGMiniAppTitlePanel : TGModernConversationTitlePanel

@property (nonatomic, copy) void (^expandPressed)(void);
@property (nonatomic, copy) void (^closePressed)(void);

+ (CGFloat)panelHeight;

- (void)setTitle:(NSString *)title;

@end
