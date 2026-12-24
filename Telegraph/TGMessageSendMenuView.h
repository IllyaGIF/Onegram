#import <UIKit/UIKit.h>

@interface TGMessageSendMenuItem : NSObject

@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, copy, readonly) void (^action)(void);

+ (instancetype)itemWithTitle:(NSString *)title action:(void (^)(void))action;

@end

@interface TGMessageSendMenuView : UIView

+ (void)presentInView:(UIView *)view sourceRect:(CGRect)sourceRect items:(NSArray *)items;

@end
