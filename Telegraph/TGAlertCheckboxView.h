#import <UIKit/UIKit.h>

@interface TGAlertCheckboxView : UIView

@property (nonatomic, readonly) bool isChecked;

- (instancetype)initWithTitle:(NSString *)title width:(CGFloat)width;

@end
