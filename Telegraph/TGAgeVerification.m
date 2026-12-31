#import "TGAgeVerification.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGAppConfiguration.h"
#import "TGCustomAlertView.h"
#import "TGFaceScanController.h"
#import "TGMiniAppCoordinator.h"
#import "TGMiniAppLaunch.h"
#import "TGPeerInfoSignals.h"
#import "TGPrivacyInterface.h"
#import "TGPrivacySignals.h"
#import "TGTLDynamic.h"

static const int32_t TGAgeVerificationDefaultMinimumAge = 18;
static const NSTimeInterval TGAgeVerificationBotTimeout = 30.0;

static NSString *TGAgeVerificationPendingBot = nil;
static void (^TGAgeVerificationPendingCompletion)(void) = nil;

@implementation TGAgeVerification

+ (bool)isRequired
{
    return TGAppConfigurationBool([TGAppConfiguration currentConfiguration], @"need_age_video_verification", false);
}

+ (NSString *)requiredBotUsername
{
    if (!TGAppConfigurationBool([TGAppConfiguration currentConfiguration], @"force_verify_age_bot", false))
        return nil;
    return [self botUsername];
}

+ (NSString *)botUsername
{
    return TGAppConfigurationString([TGAppConfiguration currentConfiguration], @"verify_age_bot_username");
}

+ (void)verifyFromController:(UIViewController *)controller completion:(void (^)(void))completion
{
    __weak UIViewController *weakController = controller;
    [[[TGPrivacySignals contentSettings] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *settings)
    {
        if (![settings flag:@"sensitive_can_change"])
        {
            [self presentTitle:TGLocalized(@"AgeVerification.Unavailable.Title") text:TGLocalized(@"AgeVerification.Unavailable.Text")];
            return;
        }
        bool isBritish = [TGAppConfigurationString([TGAppConfiguration currentConfiguration], @"verify_age_country") isEqualToString:@"GB"];
        NSString *text = isBritish ? TGLocalized(@"AgeVerification.Text.GB") : TGLocalized(@"AgeVerification.Text");
        [TGPrivacyInterface confirmWithTitle:TGLocalized(@"AgeVerification.Title") text:[TGPrivacyInterface plainText:text] action:TGLocalized(@"AgeVerification.Verify") destructive:false completion:^
        {
            [self startCheckFromController:weakController completion:completion];
        }];
    } error:^(__unused id error)
    {
        [TGPrivacyInterface presentNotice:TGLocalized(@"Login.UnknownError")];
    } completed:nil];
}

+ (void)startCheckFromController:(UIViewController *)controller completion:(void (^)(void))completion
{
    NSString *botUsername = [self requiredBotUsername];
    if (botUsername.length == 0 && [TGFaceScanController isSupported])
    {
        [TGFaceScanController presentFromController:controller completion:^(int32_t age)
        {
            [self finishWithAge:age completion:completion];
        }];
        return;
    }
    if (botUsername.length == 0)
        botUsername = [self botUsername];
    if (botUsername.length == 0)
    {
        [TGPrivacyInterface presentNotice:TGLocalized(@"SensitiveContent.AgeVerificationUnavailable")];
        return;
    }
    [self openBotWithUsername:botUsername completion:completion];
}

+ (void)openBotWithUsername:(NSString *)username completion:(void (^)(void))completion
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    SSignal *bot = [[[TGPeerInfoSignals resolveBotDomain:username contextBotsOnly:false] take:1] timeout:TGAgeVerificationBotTimeout onQueue:[SQueue mainQueue] orSignal:[SSignal fail:nil]];
    [[bot deliverOn:[SQueue mainQueue]] startWithNext:^(TGUser *user)
    {
        [progressWindow dismiss:true];
        TGAgeVerificationPendingBot = [username lowercaseString];
        TGAgeVerificationPendingCompletion = [completion copy];
        [TGMiniAppCoordinator openLinkedLaunch:[TGMiniAppLaunch launchWithBot:user linkedApp:nil startParameter:nil]];
    } error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGPrivacyInterface presentNotice:TGLocalized(@"Login.UnknownError")];
    } completed:nil];
}

+ (bool)finishWithAge:(int32_t)age fromBot:(TGUser *)bot
{
    if (TGAgeVerificationPendingBot == nil || ![[bot.userName lowercaseString] isEqualToString:TGAgeVerificationPendingBot])
        return false;
    void (^completion)(void) = TGAgeVerificationPendingCompletion;
    TGAgeVerificationPendingBot = nil;
    TGAgeVerificationPendingCompletion = nil;
    [self finishWithAge:age completion:completion];
    return true;
}

+ (void)finishWithAge:(int32_t)age completion:(void (^)(void))completion
{
    int32_t minimumAge = (int32_t)TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"verify_age_min", TGAgeVerificationDefaultMinimumAge);
    if (age < minimumAge)
    {
        [self presentTitle:TGLocalized(@"AgeVerification.Fail.Title") text:TGLocalized(@"AgeVerification.Fail.Text")];
        return;
    }
    if (completion != nil)
        completion();
    [self presentTitle:TGLocalized(@"AgeVerification.Success.Title") text:TGLocalized(@"AgeVerification.Success.Text")];
}

+ (void)presentTitle:(NSString *)title text:(NSString *)text
{
    [TGCustomAlertView presentAlertWithTitle:title message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

@end
