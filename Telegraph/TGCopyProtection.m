#import "TGCopyProtection.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppConfiguration.h"
#import "TGCachedUserData.h"
#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGDialogFilterSignals.h"
#import "TGPeerSettingsSignals.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"

static const int32_t TGCopyProtectionOwnChangePeriod = 24 * 60 * 60;
static const NSInteger TGCopyProtectionInfoDisplayLimit = 3;
static NSString *const TGCopyProtectionInfoDisplayCountKey = @"TGCopyProtectionInfoDisplayCount";

@implementation TGCopyProtection

+ (bool)isActiveInPeerId:(int64_t)peerId
{
    if (!TGPeerIdIsUser(peerId) || peerId == TGTelegraphInstance.clientUserId)
        return false;
    TGCachedUserData *data = [TGDatabaseInstance() _userCachedDataSync:peerId];
    return data.copyProtectedBySelf || data.copyProtectedByPeer;
}

+ (bool)isAvailableForUser:(TGUser *)user
{
    if (user == nil || user.uid <= 0 || user.uid == TGTelegraphInstance.clientUserId || user.uid == 777000 || user.uid == 333000)
        return false;
    return user.kind == TGUserKindGeneric;
}

+ (NSString *)toggleTitleForPeerId:(int64_t)peerId
{
    return [self isActiveInPeerId:peerId] ? TGLocalized(@"PeerInfo.EnableSharing") : TGLocalized(@"PeerInfo.DisableSharing");
}

+ (NSString *)plainText:(NSString *)text
{
    return [text stringByReplacingOccurrencesOfString:@"**" withString:@""];
}

+ (SSignal *)setProtected:(bool)protected peerId:(int64_t)peerId requestMessageId:(int32_t)requestMessageId
{
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    parameters[@"peer"] = inputPeer;
    parameters[@"enabled"] = @(protected);
    if (requestMessageId != 0)
        parameters[@"request_msg_id"] = @(requestMessageId);
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.toggleNoForwards" parameters:parameters dynamicTypes:[NSSet set]] mapToSignal:^SSignal *(TLUpdates *updates)
    {
        [TGPeerSettingsSignals applyUpdates:updates];
        return [SSignal complete];
    }];
}

+ (void)performChangeToProtected:(bool)protected peerId:(int64_t)peerId requestMessageId:(int32_t)requestMessageId
{
    [[[self setProtected:protected peerId:peerId requestMessageId:requestMessageId] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil];
}

+ (void)presentToggleForUser:(TGUser *)user completion:(void (^)(void))completion
{
    int64_t peerId = user.uid;
    if ([self isActiveInPeerId:peerId])
        [self presentDisablingForUser:user completion:completion];
    else if (![TGDialogFilterSignals hasPremium])
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Premium.CopyProtection") message:[[NSString alloc] initWithFormat:@"%@\n\n%@", TGLocalized(@"Premium.CopyProtectionInfo"), TGLocalized(@"CopyProtection.PremiumRequired")] cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    else
        [self presentEnablingForPeerId:peerId completion:completion];
}

+ (void)presentEnablingForPeerId:(int64_t)peerId completion:(void (^)(void))completion
{
    void (^enable)(void) = ^
    {
        [self performChangeToProtected:true peerId:peerId requestMessageId:0];
        if (completion != nil)
            completion();
    };
    
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSInteger displayCount = [defaults integerForKey:TGCopyProtectionInfoDisplayCountKey];
    if (displayCount > TGCopyProtectionInfoDisplayLimit)
    {
        enable();
        return;
    }
    
    NSString *information = [@[TGLocalized(@"DisableSharing.Screenshot.Text"), TGLocalized(@"DisableSharing.Forwarding.Text"), TGLocalized(@"DisableSharing.Saving.Text")] componentsJoinedByString:@"\n\n"];
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"DisableSharing.Title") message:information cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"DisableSharing.Confirm") completionBlock:^(bool okButtonPressed)
    {
        if (!okButtonPressed)
            return;
        [defaults setInteger:displayCount + 1 forKey:TGCopyProtectionInfoDisplayCountKey];
        enable();
    }];
}

+ (void)presentDisablingForUser:(TGUser *)user completion:(void (^)(void))completion
{
    int64_t peerId = user.uid;
    void (^disable)(void) = ^
    {
        [self performChangeToProtected:false peerId:peerId requestMessageId:0];
        if (completion != nil)
            completion();
    };
    
    TGCachedUserData *data = [TGDatabaseInstance() _userCachedDataSync:peerId];
    int32_t currentTime = (int32_t)[[TGTelegramNetworking instance] approximateRemoteTime];
    if (!data.copyProtectedByPeer && data.copyProtectionEnableDate != 0 && currentTime < data.copyProtectionEnableDate + TGCopyProtectionOwnChangePeriod)
    {
        disable();
        return;
    }
    
    NSString *text = [[NSString alloc] initWithFormat:[self plainText:TGLocalized(@"EnableSharing.Text")], user.displayFirstName ?: @""];
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"EnableSharing.Title") message:text cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"EnableSharing.SendRequest") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            disable();
    }];
}

+ (void)applyServiceMessage:(TGMessage *)message
{
    TGActionMediaAttachment *action = message.actionInfo;
    if (action.actionType != TGMessageActionCopyProtectionToggle || !TGPeerIdIsUser(message.cid))
        return;
    bool enabled = [action.actionData[@"updatedValue"] boolValue];
    bool outgoing = message.outgoing;
    int32_t date = (int32_t)message.date;
    [TGDatabaseInstance() updateCachedUserData:message.cid block:^TGCachedUserData *(TGCachedUserData *data)
    {
        if (data == nil)
            data = [[TGCachedUserData alloc] initWithAbout:nil groupsInCommonCount:0 groupsInCommon:nil supportsCalls:false callsPrivate:false];
        if (!enabled)
            return [data updateCopyProtectedBySelf:false byPeer:false];
        if (!outgoing)
            return [data updateCopyProtectedBySelf:data.copyProtectedBySelf byPeer:true];
        return [[data updateCopyProtectedBySelf:true byPeer:data.copyProtectedByPeer] updateCopyProtectionEnableDate:date];
    }];
}

+ (bool)canAnswerRequestInMessage:(TGMessage *)message
{
    TGActionMediaAttachment *action = message.actionInfo;
    if (action.actionType != TGMessageActionCopyProtectionRequest || message.outgoing || [action.actionData[@"expired"] boolValue])
        return false;
    int32_t period = (int32_t)TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"no_forwards_request_expire_period", TGCopyProtectionOwnChangePeriod);
    return message.date + period > [[TGTelegramNetworking instance] approximateRemoteTime];
}

+ (void)answerRequestInMessage:(TGMessage *)message accept:(bool)accept
{
    int64_t peerId = message.cid;
    int32_t messageId = message.mid;
    NSString *title = TGLocalized(accept ? @"Chat.EnableSharingOffer.AcceptConfirmation.Title" : @"Chat.EnableSharingOffer.RejectConfirmation.Title");
    NSString *text = TGLocalized(accept ? @"Chat.EnableSharingOffer.AcceptConfirmation.Text" : @"Chat.EnableSharingOffer.RejectConfirmation.Text");
    NSString *button = TGLocalized(accept ? @"Chat.EnableSharingOffer.AcceptConfirmation.Accept" : @"Chat.EnableSharingOffer.RejectConfirmation.Reject");
    [TGCustomAlertView presentAlertWithTitle:title message:text cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:button completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [self performChangeToProtected:!accept peerId:peerId requestMessageId:messageId];
    }];
}

+ (NSString *)serviceTextForAction:(TGActionMediaAttachment *)action outgoing:(bool)outgoing peerId:(int64_t)peerId
{
    NSString *peerName = [TGDatabaseInstance() loadUser:peerId].displayFirstName ?: @"";
    if (action.actionType == TGMessageActionCopyProtectionRequest)
        return outgoing ? TGLocalized(@"Notification.CopyProtection.RequestYou") : [[NSString alloc] initWithFormat:TGLocalized(@"Notification.CopyProtection.Request"), peerName];
    
    bool enabled = [action.actionData[@"updatedValue"] boolValue];
    if (enabled && [action.actionData[@"previousValue"] boolValue])
        return TGLocalized(@"Notification.CopyProtection.StillEnabled");
    if (outgoing)
        return TGLocalized(enabled ? @"Notification.CopyProtection.EnabledYou" : @"Notification.CopyProtection.DisabledYou");
    return [[NSString alloc] initWithFormat:TGLocalized(enabled ? @"Notification.CopyProtection.Enabled" : @"Notification.CopyProtection.Disabled"), peerName];
}

@end
