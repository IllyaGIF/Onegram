#import "TGModernConversationTitlePanel.h"

@interface TGSessionReviewTitlePanel : TGModernConversationTitlePanel

@property (nonatomic, copy) void (^confirmed)(void);
@property (nonatomic, copy) void (^rejected)(void);

- (void)setTitle:(NSString *)title text:(NSString *)text width:(CGFloat)width;

@end
