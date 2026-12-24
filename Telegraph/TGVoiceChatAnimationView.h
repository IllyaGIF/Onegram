#import <UIKit/UIKit.h>

@interface TGVoiceChatAnimationView : UIView

@property (nonatomic, strong, readonly) NSString *currentName;
@property (nonatomic, readonly) bool isPlaying;
@property (nonatomic, copy) void (^completion)(void);

- (void)playAnimationNamed:(NSString *)name;
- (void)showFirstFrameOfAnimationNamed:(NSString *)name;
- (void)showLastFrameOfAnimationNamed:(NSString *)name;
- (void)stop;

@end
