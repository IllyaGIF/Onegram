#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/TGModernConversationInputMicButton.h"

@interface TGMessagesActionMenuItem : NSObject

+ (instancetype)sendItemWithColor:(UIColor *)color action:(void (^)(void))action;
+ (instancetype)recordingItemWithAction:(void (^)(void))action;
+ (instancetype)playbackItemWithColor:(UIColor *)color playing:(bool)playing action:(void (^)(void))action;
+ (instancetype)viewOnceItemWithColor:(UIColor *)color selected:(bool)selected action:(void (^)(void))action;

@end

@interface TGMessagesActionMenu : NSObject <TGModernConversationInputMicButtonTracker>

@property (nonatomic, copy) void (^released)(void);
@property (nonatomic, copy) void (^dismissed)(void);

- (instancetype)initWithItems:(NSArray *)items defaultIndex:(NSUInteger)defaultIndex;

- (void)setItems:(NSArray *)items defaultIndex:(NSUInteger)defaultIndex animated:(bool)animated;
- (void)presentFromPoint:(CGPoint)point inView:(UIView *)view;
- (void)moveToPoint:(CGPoint)point inView:(UIView *)view;
- (void)dismissAnimated:(bool)animated;
- (CGRect)frameInView:(UIView *)view;

@end
