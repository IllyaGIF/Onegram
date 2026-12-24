#import <UIKit/UIKit.h>

@interface TGMessageEffectPickerView : UIView

+ (void)presentInView:(UIView *)view sourceRect:(CGRect)sourceRect peerId:(int64_t)peerId;

@end
