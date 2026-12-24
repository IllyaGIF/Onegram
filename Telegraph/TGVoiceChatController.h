#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGGroupCallSession;

@interface TGVoiceChatControllerWindow : TGOverlayControllerWindow

@end

@interface TGVoiceChatController : TGOverlayController

@property (nonatomic, strong, readonly) TGGroupCallSession *session;

- (instancetype)initWithSession:(TGGroupCallSession *)session;

- (void)presentController;
- (void)minimize;

@end
