#import <UIKit/UIKit.h>

@class TGPresentation;

@interface TGTabBarEditorView : UIView

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic) bool outlined;

+ (CGFloat)height;
- (void)reload;

@end

@interface TGTabBarEditorPanel : UIView

+ (void)presentInView:(UIView *)view presentation:(TGPresentation *)presentation;

@end
