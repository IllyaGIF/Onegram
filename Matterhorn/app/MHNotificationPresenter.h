#import <UIKit/UIKit.h>

#include "engine_host.h"

@class MHNotificationBanner;
@class MHNotificationPresenter;

@protocol MHNotificationPresenterDelegate <NSObject>

- (UIView*)viewForNotificationPresenter:(MHNotificationPresenter*)presenter;
- (void)notificationPresenter:(MHNotificationPresenter*)presenter didOpenTab:(uint32_t)tab address:(NSString*)address;

@end

@interface MHNotificationPresenter : NSObject {
    id<MHNotificationPresenterDelegate> _delegate;
    mh::app::EngineHost* _host;
    NSMutableArray* _waiting;
    NSMutableDictionary* _scheduled;
    NSMutableArray* _decisions;
    MHNotificationBanner* _banner;
    BOOL _light;
}

@property (nonatomic, assign) BOOL light;

- (id)initWithHost:(mh::app::EngineHost*)host delegate:(id<MHNotificationPresenterDelegate>)delegate;
- (void)applyRequest:(mh::device::Request&)request;
- (void)authorizeWithCompletion:(void (^)(void))completion;
- (BOOL)openLocalNotification:(UILocalNotification*)notification;
- (void)layoutBanner;
- (void)invalidate;

@end
