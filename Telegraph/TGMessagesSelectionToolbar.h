#import <UIKit/UIKit.h>

@class TGPresentation;

@interface TGMessagesSelectionToolbar : UIView

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic, copy) void (^readPressed)(void);
@property (nonatomic, copy) void (^deletePressed)(void);

+ (CGFloat)contentHeight;

- (void)setReadTitle:(NSString *)readTitle enabled:(bool)enabled;
- (void)setDeleteEnabled:(bool)enabled;

@end
