#import "TGChatTargetPicker.h"

#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ASHandle.h"

#import "TGForwardTargetController.h"
#import "TGCustomAlertView.h"

static const char TGChatTargetPickerLifetimeKey;
static const NSTimeInterval TGChatTargetPickerDismissDuration = 0.4;

@interface TGChatTargetPicker () <ASWatcher>
{
    __weak UIViewController *_navigationController;
}

@property (nonatomic, strong) ASHandle *actionHandle;
@property (nonatomic, copy) void (^completion)(int64_t, TGConversation *);

@end

@implementation TGChatTargetPicker

+ (void)presentFromController:(UIViewController *)controller title:(NSString *)title showSecretChats:(bool)showSecretChats completion:(void (^)(int64_t, TGConversation *))completion
{
    TGChatTargetPicker *picker = [[TGChatTargetPicker alloc] init];
    picker.completion = completion;
    [picker presentFromController:controller title:title showSecretChats:showSecretChats];
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
}

- (void)presentFromController:(UIViewController *)controller title:(NSString *)title showSecretChats:(bool)showSecretChats
{
    TGForwardTargetController *targetController = [[TGForwardTargetController alloc] initWithSelectTarget:showSecretChats];
    targetController.controllerTitle = title;
    targetController.watcherHandle = _actionHandle;
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[targetController]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    objc_setAssociatedObject(targetController, &TGChatTargetPickerLifetimeKey, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    _navigationController = navigationController;
    [controller presentViewController:navigationController animated:true completion:nil];
}

- (void)selectPeerId:(int64_t)peerId conversation:(TGConversation *)conversation
{
    if (peerId == 0 || _completion == nil)
        return;
    if (conversation != nil && !conversation.currentUserCanSendMessages)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Forward.ChannelReadOnly") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }
    
    void (^completion)(int64_t, TGConversation *) = _completion;
    _completion = nil;
    [_navigationController dismissViewControllerAnimated:true completion:nil];
    TGDispatchAfter(TGChatTargetPickerDismissDuration, dispatch_get_main_queue(), ^
    {
        completion(peerId, conversation);
    });
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if ([action isEqualToString:@"conversationSelected"] && [options isKindOfClass:[TGConversation class]])
        [self selectPeerId:((TGConversation *)options).conversationId conversation:options];
    else if ([action isEqualToString:@"userSelected"] && [options isKindOfClass:[TGUser class]])
        [self selectPeerId:((TGUser *)options).uid conversation:nil];
}

@end
