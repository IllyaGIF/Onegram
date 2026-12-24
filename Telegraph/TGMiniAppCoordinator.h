#import <UIKit/UIKit.h>

@class TGGenericModernConversationCompanion;
@class TGMiniAppLaunch;
@class TGModernConversationController;

@interface TGMiniAppCoordinator : NSObject

- (instancetype)initWithCompanion:(TGGenericModernConversationCompanion *)companion;

- (void)prepareLaunch:(TGMiniAppLaunch *)launch;
- (void)cancelPreparation;
- (void)openLaunch:(TGMiniAppLaunch *)launch;

- (void)chatWillAppear;
- (void)chatDidAppear;
- (void)chatWillDisappear;
- (void)performWhenChatIsVisible:(void (^)(void))action;
- (void)switchInlineQuery:(NSString *)query username:(NSString *)username samePeer:(bool)samePeer;
- (int64_t)conversationId;
- (TGModernConversationController *)controller;

+ (void)openLinkedLaunch:(TGMiniAppLaunch *)launch;

@end
