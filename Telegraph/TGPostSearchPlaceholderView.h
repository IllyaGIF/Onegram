#import <UIKit/UIKit.h>

@class TGPresentation;

@interface TGPostSearchPlaceholderView : UIView

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic, copy) void (^buttonPressed)(void);

- (void)setTitle:(NSString *)title text:(NSString *)text buttonTitle:(NSString *)buttonTitle buttonSubtitle:(NSString *)buttonSubtitle buttonEnabled:(bool)buttonEnabled footer:(NSString *)footer;
- (void)setButtonSubtitle:(NSString *)buttonSubtitle;

@end
