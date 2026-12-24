#import <UIKit/UIKit.h>

void TGVoiceChatAddSvgPath(CGContextRef context, const char *path);

@interface TGVoiceChatMicrophoneView : UIView

- (void)setMuted:(bool)muted color:(UIColor *)color animated:(bool)animated;

@end
