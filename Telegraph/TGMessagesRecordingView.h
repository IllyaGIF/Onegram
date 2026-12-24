#import <UIKit/UIKit.h>

@interface TGMessagesRecordingView : UIView

@property (nonatomic, strong, readonly) UIButton *deleteButton;
@property (nonatomic, strong, readonly) UIView *waveformView;

+ (CGFloat)height;

- (instancetype)initForRecording;
- (instancetype)initWithRecordedWaveformView:(UIView *)waveformView;

- (void)setDuration:(NSTimeInterval)duration;
- (void)addPowerLevel:(CGFloat)powerLevel;

@end
