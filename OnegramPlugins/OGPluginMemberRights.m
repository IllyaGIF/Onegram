#import "OGPluginMemberRights.h"

#if OG_PLUGINS_AVAILABLE

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../Telegraph/TGChannelBanController.h"
#import "../Telegraph/TGChannelManagementSignals.h"
#import "../Telegraph/TGChannelModeratorController.h"
#import "../Telegraph/TGCustomAlertView.h"
#import "../Telegraph/TGDatabase.h"

static void OGPluginPerformRightsUpdate(SSignal *signal, UIViewController *controller)
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    __weak UIViewController *weakController = controller;
    [[signal deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Profile.CreateEncryptedChatError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        [progressWindow dismissWithSuccess];
        __strong UIViewController *strongController = weakController;
        [strongController.navigationController.presentingViewController dismissViewControllerAnimated:true completion:nil];
    }];
}

static UIViewController *OGPluginBanController(TGConversation *conversation, TGUser *user, SSignal *member)
{
    TGChannelBanController *controller = [[TGChannelBanController alloc] initWithConversation:conversation user:user current:nil member:member];
    __weak TGChannelBanController *weakController = controller;
    controller.done = ^(TGChannelBannedRights *rights)
    {
        __strong TGChannelBanController *strongController = weakController;
        if (rights != nil)
            OGPluginPerformRightsUpdate([TGChannelManagementSignals updateChannelBannedRightsAndGetMembership:conversation.conversationId accessHash:conversation.accessHash user:user rights:rights], strongController);
        else
            [strongController.navigationController.presentingViewController dismissViewControllerAnimated:true completion:nil];
    };
    return controller;
}

static UIViewController *OGPluginModeratorController(TGConversation *conversation, TGUser *user, SSignal *member)
{
    TGChannelModeratorController *controller = [[TGChannelModeratorController alloc] initWithConversation:conversation user:user currentSignal:member];
    __weak TGChannelModeratorController *weakController = controller;
    controller.done = ^(TGChannelAdminRights *rights, NSString *rank)
    {
        __strong TGChannelModeratorController *strongController = weakController;
        if (rights != nil)
            OGPluginPerformRightsUpdate([TGChannelManagementSignals updateChannelAdminRights:conversation.conversationId accessHash:conversation.accessHash user:user rights:rights rank:rank], strongController);
        else
            [strongController.navigationController.presentingViewController dismissViewControllerAnimated:true completion:nil];
    };
    controller.revoke = ^
    {
        OGPluginPerformRightsUpdate([TGChannelManagementSignals updateChannelAdminRights:conversation.conversationId accessHash:conversation.accessHash user:user rights:nil], weakController);
    };
    return controller;
}

bool OGPluginPresentMemberRights(UIViewController *presenter, int64_t peerId, int64_t userId, bool banned)
{
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
    TGUser *user = [TGDatabaseInstance() loadUser:userId];
    if (presenter == nil || conversation == nil || user == nil || !TGPeerIdIsChannel(peerId))
        return false;
    SSignal *member = [TGChannelManagementSignals channelRole:peerId accessHash:conversation.accessHash user:user];
    UIViewController *controller = banned ? OGPluginBanController(conversation, user, member) : OGPluginModeratorController(conversation, user, member);
    [presenter presentViewController:[TGNavigationController navigationControllerWithControllers:@[controller]] animated:true completion:nil];
    return true;
}

#endif
