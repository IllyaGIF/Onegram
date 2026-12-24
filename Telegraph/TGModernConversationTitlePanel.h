#import <UIKit/UIKit.h>

@class TGPresentation;

@interface TGModernConversationTitlePanel : UIView

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic, assign) UIEdgeInsets safeAreaInset;

+ (UIEdgeInsets)currentStyleMargins;

- (void)viewWillAppear;
- (void)viewDidDisappear;

- (bool)usesCurrentGlass;
- (CGRect)currentGlassFrame;

@end
