#import <UIKit/UIKit.h>

typedef NS_ENUM(int32_t, TGVoiceChatActionButtonState) {
    TGVoiceChatActionButtonStateConnecting = 0,
    TGVoiceChatActionButtonStateMuted = 1,
    TGVoiceChatActionButtonStateOn = 2,
    TGVoiceChatActionButtonStateCantSpeak = 3,
    TGVoiceChatActionButtonStateScheduledStart = 4,
    TGVoiceChatActionButtonStateScheduledSubscribe = 5,
    TGVoiceChatActionButtonStateScheduledUnsubscribe = 6
};

@interface TGVoiceChatActionButton : UIView

@property (nonatomic, readonly) TGVoiceChatActionButtonState state;
@property (nonatomic) bool pressing;
@property (nonatomic, readonly) bool wasActiveWhenPressed;
@property (nonatomic, copy) void (^colorsUpdated)(UIColor *outerColor, UIColor *activeColor);

- (void)setState:(TGVoiceChatActionButtonState)state title:(NSString *)title subtitle:(NSString *)subtitle animated:(bool)animated;
- (void)updateLevel:(CGFloat)level;
- (void)playRandomHandAnimation;
- (bool)isPointInsideButton:(CGPoint)point;

@end
