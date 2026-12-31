#import "TGOnegramSettings.h"
#import "TGMiniAppSession.h"

#import <objc/message.h>
#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGActionSheet.h"
#import "TGApplication.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGMiniAppBiometry.h"
#import "TGMiniAppBrowser.h"
#import "TGAgeVerification.h"
#import "TGBotSettingsController.h"
#import "TGMiniAppCoordinator.h"
#import "TGMiniAppLaunch.h"
#import "TGMiniAppTheme.h"
#import "TGModernConversationController.h"
#import "TGOnegramBrowser.h"
#import "TGPresentation.h"
#import "TGQRCodeScanController.h"
#import "TGStarsPaymentPresenter.h"
#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"

static NSString *const TGMiniAppResultSentNotification = @"TGMiniAppResultSentNotification";
static char TGMiniAppSessionKey;
static const NSUInteger TGMiniAppPopupButtonLimit = 3;
static const NSUInteger TGMiniAppSentDataLimit = 4096;

static NSString *TGMiniAppInvoiceStatus(TGStarsPaymentStatus status)
{
    switch (status)
    {
        case TGStarsPaymentStatusPaid:
            return @"paid";
        case TGStarsPaymentStatusPending:
            return @"pending";
        case TGStarsPaymentStatusFailed:
            return @"failed";
        case TGStarsPaymentStatusCancelled:
            return @"cancelled";
    }
}

static NSString *TGMiniAppString(NSDictionary *data, NSString *key)
{
    id value = data[key];
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

@interface TGMiniAppSession ()
{
    TGMiniAppLaunch *_launch;
    TGMiniAppTheme *_theme;
    id<SDisposable> _presentationDisposable;
    int64_t _accountId;
    __weak UIViewController *_browser;
    __weak TGQRCodeScanController *_scanController;
    bool _popupVisible;
    bool _dataSent;
}

@end

@implementation TGMiniAppSession

@synthesize browser = _browser;

- (instancetype)initWithLaunch:(TGMiniAppLaunch *)launch accountId:(int64_t)accountId theme:(TGMiniAppTheme *)theme coordinator:(TGMiniAppCoordinator *)coordinator
{
    self = [super init];
    if (self != nil)
    {
        _launch = launch;
        _accountId = accountId;
        _theme = theme;
        _coordinator = coordinator;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(resultSent:) name:TGMiniAppResultSentNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_presentationDisposable dispose];
}

+ (TGMiniAppSession *)sessionOfBrowser:(UIViewController *)browser
{
    return browser == nil ? nil : objc_getAssociatedObject(browser, &TGMiniAppSessionKey);
}

+ (void)resultSentForQueryId:(int64_t)queryId
{
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGMiniAppResultSentNotification object:nil userInfo:@{@"queryId": @(queryId)}];
    });
}

- (void)resultSent:(NSNotification *)notification
{
    if (_queryId == 0 || [notification.userInfo[@"queryId"] longLongValue] != _queryId)
        return;
    _queryId = 0;
    [_browser endMiniApp];
}

- (void)attachToBrowser:(UIViewController *)browser
{
    _browser = browser;
    objc_setAssociatedObject(browser, &TGMiniAppSessionKey, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [browser setMiniAppCustomMethodHandler:^(uint32_t documentId, NSString *requestId, NSString *method, NSString *parameters)
    {
        [self invokeCustomMethod:method parameters:parameters requestId:requestId documentId:documentId];
    }];
    [browser setMiniAppInvoiceHandler:^(uint32_t documentId, NSString *slug)
    {
        [self openInvoice:slug documentId:documentId];
    }];
    [browser setMiniAppEventHandler:^(uint32_t documentId, NSString *name, NSDictionary *data)
    {
        [self handleEvent:name data:data documentId:documentId];
    }];
    [browser setMiniAppHeaderHandler:^(UIColor *backgroundColor, UIColor *titleColor)
    {
        [self updateHeaderWithBackgroundColor:backgroundColor titleColor:titleColor];
    }];
    [browser setMiniAppMenuHandler:^
    {
        [self presentMenu];
    }];
    [browser setMiniAppCloseConfirmationHandler:^
    {
        UIViewController *confirmedBrowser = _browser;
        [TGMiniAppSession confirmClosingInController:confirmedBrowser completion:^
        {
            [confirmedBrowser closeMiniApp];
        }];
    }];
}

- (void)followPresentation
{
    __weak TGMiniAppSession *weakSelf = self;
    _presentationDisposable = [[TGPresentation signal] startWithNext:^(TGPresentation *presentation)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGMiniAppSession *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf applyPresentation:strongSelf->_coordinator.controller.presentation ?: presentation];
        });
    }];
}

- (void)applyPresentation:(TGPresentation *)presentation
{
    TGMiniAppTheme *theme = [[TGMiniAppTheme alloc] initWithPresentation:presentation];
    if ([theme.pageTheme isEqualToDictionary:_theme.pageTheme])
        return;
    _theme = theme;
    UINavigationController *navigation = _browser.navigationController;
    if ([navigation isKindOfClass:[TGNavigationController class]])
        [(TGNavigationController *)navigation setNavigationBarPallete:presentation.navigationBarPallete];
    [_browser setMiniAppRetentionKey:[theme retentionKeyForLaunch:_launch accountId:_accountId]];
    [_browser applyMiniAppTheme:theme.pageTheme];
}

- (bool)accountIsActive
{
    return TGTelegraphInstance.clientUserId == _accountId;
}

- (void)reply:(NSString *)name data:(NSDictionary *)data documentId:(uint32_t)documentId
{
    [_browser sendMiniAppEvent:name data:data documentId:documentId];
}

- (void)handleEvent:(NSString *)name data:(NSDictionary *)data documentId:(uint32_t)documentId
{
    if ([name isEqualToString:@"web_app_open_popup"])
        [self openPopup:data documentId:documentId];
    else if ([name isEqualToString:@"web_app_open_link"])
        [self openLink:TGMiniAppString(data, @"url")];
    else if ([name isEqualToString:@"web_app_open_tg_link"])
        [self openTelegramPath:TGMiniAppString(data, @"path_full")];
    else if ([name isEqualToString:@"web_app_open_scan_qr_popup"])
        [self openScannerWithText:TGMiniAppString(data, @"text") documentId:documentId];
    else if ([name isEqualToString:@"web_app_close_scan_qr_popup"])
        [self closeScannerWithDocumentId:documentId];
    else if ([name isEqualToString:@"web_app_read_text_from_clipboard"])
        [self readClipboardForRequest:TGMiniAppString(data, @"req_id") documentId:documentId];
    else if ([name isEqualToString:@"web_app_trigger_haptic_feedback"])
        [self triggerHapticFeedback:data];
    else if ([name isEqualToString:@"web_app_request_write_access"])
        [self requestWriteAccessWithDocumentId:documentId];
    else if ([name isEqualToString:@"web_app_request_phone"])
        [self requestPhoneWithDocumentId:documentId];
    else if ([name isEqualToString:@"web_app_switch_inline_query"])
        [self switchInlineQuery:data];
    else if ([name isEqualToString:@"web_app_data_send"])
        [self sendData:TGMiniAppString(data, @"data")];
    else if ([name isEqualToString:@"web_app_verify_age"])
        [self finishAgeVerification:data];
    else if ([name hasPrefix:@"web_app_biometry_"])
        [self handleBiometryEvent:name data:data documentId:documentId];
}

- (void)finishAgeVerification:(NSDictionary *)data
{
    NSNumber *age = data[@"age"];
    if ([age isKindOfClass:[NSNumber class]] && [self accountIsActive] && [TGAgeVerification finishWithAge:age.intValue fromBot:_launch.bot])
        [_browser endMiniApp];
}

#pragma mark - Biometry

- (void)handleBiometryEvent:(NSString *)name data:(NSDictionary *)data documentId:(uint32_t)documentId
{
    TGMiniAppBiometry *biometry = [TGMiniAppBiometry stateForBotId:_launch.bot.uid accountId:_accountId];
    if ([name isEqualToString:@"web_app_biometry_get_info"])
        [self sendBiometryInfoWithDocumentId:documentId];
    else if ([name isEqualToString:@"web_app_biometry_request_access"])
    {
        [biometry requestAccessForBot:_launch.bot reason:TGMiniAppString(data, @"reason") completion:^
        {
            [self sendBiometryInfoWithDocumentId:documentId];
        }];
    }
    else if ([name isEqualToString:@"web_app_biometry_request_auth"])
    {
        [biometry authorizeBot:_launch.bot completion:^(bool authorized, NSString *token)
        {
            [self reply:@"biometry_auth_requested" data:authorized ? @{@"status": @"authorized", @"token": token ?: @""} : @{@"status": @"failed"} documentId:documentId];
        }];
    }
    else if ([name isEqualToString:@"web_app_biometry_update_token"])
    {
        NSString *token = TGMiniAppString(data, @"token");
        bool updated = [biometry updateToken:token];
        NSString *savedStatus = token.length == 0 ? @"removed" : @"updated";
        [self reply:@"biometry_token_updated" data:@{@"status": updated ? savedStatus : @"failed"} documentId:documentId];
    }
    else if ([name isEqualToString:@"web_app_biometry_open_settings"] && [_browser miniAppTouchedRecently])
        [_browser.navigationController pushViewController:[[TGBotSettingsController alloc] initWithBot:_launch.bot] animated:true];
}

- (void)sendBiometryInfoWithDocumentId:(uint32_t)documentId
{
    [self reply:@"biometry_info_received" data:[[TGMiniAppBiometry stateForBotId:_launch.bot.uid accountId:_accountId] info] documentId:documentId];
}

#pragma mark - Requests to the bot

- (void)invokeCustomMethod:(NSString *)method parameters:(NSString *)parameters requestId:(NSString *)requestId documentId:(uint32_t)documentId
{
    if (![self accountIsActive])
    {
        [_browser completeMiniAppCustomMethod:requestId documentId:documentId result:nil error:nil];
        return;
    }
    id data = [TGTLDynamicObject objectWithConstructor:@"dataJSON" fields:@{@"data": parameters}];
    [[[TGTLDynamicRpc requestSignalWithMethod:@"bots.invokeWebViewCustomMethod" parameters:@{@"bot": [_launch inputBotUser], @"custom_method": method, @"params": data} dynamicTypes:[NSSet setWithObject:@"DataJSON"]] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *response)
    {
        [_browser completeMiniAppCustomMethod:requestId documentId:documentId result:[response isKindOfClass:[TGTLDynamicObject class]] ? [response stringField:@"data"] : nil error:nil];
    } error:^(id error)
    {
        [_browser completeMiniAppCustomMethod:requestId documentId:documentId result:nil error:[[TGTelegramNetworking instance] extractNetworkErrorType:error]];
    } completed:nil];
}

- (void)openInvoice:(NSString *)slug documentId:(uint32_t)documentId
{
    if (![self accountIsActive])
    {
        [_browser completeMiniAppInvoice:slug documentId:documentId status:@"failed"];
        return;
    }
    [TGStarsPaymentPresenter presentPaymentForSlug:slug controller:_browser completion:^(TGStarsPaymentStatus status)
    {
        [_browser completeMiniAppInvoice:slug documentId:documentId status:TGMiniAppInvoiceStatus(status)];
    }];
}

- (void)sendData:(NSString *)data
{
    if (_launch.source != TGMiniAppSourceKeyboardButton || _dataSent || data.length == 0 || ![self accountIsActive])
        return;
    if ([data lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > TGMiniAppSentDataLimit)
        return;
    _dataSent = true;
    int64_t randomId = 0;
    arc4random_buf(&randomId, sizeof(randomId));
    [[TGTLDynamicRpc requestSignalWithMethod:@"messages.sendWebViewData" parameters:@{@"bot": [_launch inputBotUser], @"random_id": @(randomId), @"button_text": _launch.buttonText ?: @"", @"data": data} dynamicTypes:[NSSet set]] startWithNext:^(id updates)
    {
        [[TGTelegramNetworking instance] addUpdates:updates];
    } error:^(__unused id error)
    {
        TGDispatchOnMainThread(^
        {
            [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Common.Error") message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        });
    } completed:nil];
    [_browser endMiniApp];
}

- (void)requestWriteAccessWithDocumentId:(uint32_t)documentId
{
    void (^finish)(bool) = ^(bool allowed)
    {
        [self reply:@"write_access_requested" data:@{@"status": allowed ? @"allowed" : @"cancelled"} documentId:documentId];
    };
    if (![self accountIsActive])
    {
        finish(false);
        return;
    }
    id bot = [_launch inputBotUser];
    [[[TGTLDynamicRpc requestSignalWithMethod:@"bots.canSendMessage" parameters:@{@"bot": bot}] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *allowed)
    {
        if ([allowed boolValue])
        {
            finish(true);
            return;
        }
        [TGMiniAppSession confirmWriteAccessForBot:_launch.bot completion:^(bool confirmed)
        {
            if (!confirmed)
            {
                finish(false);
                return;
            }
            [[[TGTLDynamicRpc requestSignalWithMethod:@"bots.allowSendMessage" parameters:@{@"bot": bot} dynamicTypes:[NSSet set]] deliverOn:[SQueue mainQueue]] startWithNext:^(id updates)
            {
                [[TGTelegramNetworking instance] addUpdates:updates];
                finish(true);
            } error:^(__unused id error)
            {
                finish(false);
            } completed:nil];
        }];
    } error:^(__unused id error)
    {
        finish(false);
    } completed:nil];
}

- (void)requestPhoneWithDocumentId:(uint32_t)documentId
{
    void (^finish)(bool) = ^(bool sent)
    {
        [self reply:@"phone_requested" data:@{@"status": sent ? @"sent" : @"cancelled"} documentId:documentId];
    };
    if (![self accountIsActive])
    {
        finish(false);
        return;
    }
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Conversation.ShareBotContactConfirmationTitle") message:TGLocalized(@"Conversation.ShareBotContactConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
    {
        TGUser *user = okButtonPressed && [self accountIsActive] ? [TGDatabaseInstance() loadUser:_accountId] : nil;
        if (user.phoneNumber.length == 0)
        {
            finish(false);
            return;
        }
        id contact = [TGTLDynamicObject objectWithConstructor:@"inputMediaContact" fields:@{@"phone_number": user.phoneNumber, @"first_name": user.firstName ?: @"", @"last_name": user.lastName ?: @"", @"vcard": @""}];
        int64_t randomId = 0;
        arc4random_buf(&randomId, sizeof(randomId));
        [[[TGTLDynamicRpc requestSignalWithMethod:@"messages.sendMedia" parameters:@{@"peer": [_launch inputBotPeer], @"media": contact, @"message": @"", @"random_id": @(randomId)} dynamicTypes:[NSSet set]] deliverOn:[SQueue mainQueue]] startWithNext:^(id updates)
        {
            [[TGTelegramNetworking instance] addUpdates:updates];
            finish(true);
        } error:^(__unused id error)
        {
            finish(false);
        } completed:nil];
    }];
}

+ (void)confirmWriteAccessForBot:(TGUser *)bot completion:(void (^)(bool allowed))completion
{
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"WebApp.AllowWriteTitle") message:[[NSString alloc] initWithFormat:TGLocalized(@"WebApp.AllowWriteConfirmation"), bot.displayName] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:completion];
}

#pragma mark - Popups

- (NSString *)titleOfPopupButton:(NSDictionary *)button
{
    NSString *type = TGMiniAppString(button, @"type");
    if ([type isEqualToString:@"ok"])
        return TGLocalized(@"Common.OK");
    if ([type isEqualToString:@"close"])
        return TGLocalized(@"Common.Close");
    if ([type isEqualToString:@"cancel"])
        return TGLocalized(@"Common.Cancel");
    return TGMiniAppString(button, @"text");
}

- (void)openPopup:(NSDictionary *)data documentId:(uint32_t)documentId
{
    if (_popupVisible)
        return;
    NSString *message = TGMiniAppString(data, @"message");
    NSMutableArray *buttons = [[NSMutableArray alloc] init];
    NSArray *descriptions = [data[@"buttons"] isKindOfClass:[NSArray class]] ? data[@"buttons"] : nil;
    for (NSDictionary *button in descriptions)
    {
        if ([button isKindOfClass:[NSDictionary class]] && [self titleOfPopupButton:button].length != 0 && buttons.count < TGMiniAppPopupButtonLimit)
            [buttons addObject:button];
    }
    if (message.length == 0 || buttons.count == 0)
        return;

    _popupVisible = true;
    __block bool dismissedOutside = false;
    void (^finish)(NSDictionary *) = ^(NSDictionary *button)
    {
        _popupVisible = false;
        [self reply:@"popup_closed" data:button == nil ? @{} : @{@"button_id": TGMiniAppString(button, @"id") ?: @""} documentId:documentId];
    };
    NSDictionary *firstButton = buttons[0];
    NSDictionary *lastButton = buttons.lastObject;
    bool single = buttons.count == 1;
    bool stacked = buttons.count == TGMiniAppPopupButtonLimit;
    NSDictionary *cancelButton = stacked ? lastButton : firstButton;
    NSDictionary *doneButton = single ? nil : stacked ? firstButton : lastButton;
    TGCustomAlertView *alertView = [TGCustomAlertView presentAlertWithTitle:TGMiniAppString(data, @"title") message:message cancelButtonTitle:[self titleOfPopupButton:cancelButton] okButtonTitle:doneButton == nil ? nil : [self titleOfPopupButton:doneButton] completionBlock:^(bool okButtonPressed)
    {
        finish(dismissedOutside ? nil : okButtonPressed ? doneButton : cancelButton);
    }];
    alertView.shouldDismissOnDimTap = ^bool
    {
        dismissedOutside = true;
        return true;
    };
    UIColor *destructiveColor = TGPresentation.current.pallete.menuDestructiveColor;
    if ([TGMiniAppString(cancelButton, @"type") isEqualToString:@"destructive"])
        [alertView.cancelButton setTitleColor:destructiveColor forState:UIControlStateNormal];
    if ([TGMiniAppString(doneButton, @"type") isEqualToString:@"destructive"])
        [alertView.doneButton setTitleColor:destructiveColor forState:UIControlStateNormal];
    if (stacked)
    {
        NSDictionary *middleButton = buttons[1];
        [alertView setMiddleButtonTitle:[self titleOfPopupButton:middleButton] destructive:[TGMiniAppString(middleButton, @"type") isEqualToString:@"destructive"] action:^
        {
            finish(middleButton);
        }];
    }
}

+ (void)confirmClosingInController:(UIViewController *)controller completion:(void (^)(void))completion
{
    if (controller == nil)
        return;
    NSArray *actions = @[[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"WebApp.CloseAnyway") action:@"close" type:TGActionSheetActionTypeDestructive], [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"WebApp.CloseConfirmation") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"close"])
            completion();
    } target:controller];
    [actionSheet showInView:controller.view];
}

- (void)presentMenu
{
    UIViewController *browser = _browser;
    if (browser == nil)
        return;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if ([browser miniAppHasSettings])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Settings.Title") action:@"settings"]];
    if (_coordinator.conversationId != _launch.bot.uid)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"WebApp.OpenBot") action:@"openBot"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"WebApp.ReloadPage") action:@"reload"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(UIViewController *target, NSString *action)
    {
        if ([action isEqualToString:@"settings"])
            [target openMiniAppSettings];
        else if ([action isEqualToString:@"reload"])
            [target reloadMiniApp];
        else if ([action isEqualToString:@"openBot"])
        {
            int64_t botId = _launch.bot.uid;
            [self leaveAndPerform:^
            {
                [[TGInterfaceManager instance] navigateToConversationWithId:botId conversation:nil performActions:nil atMessage:nil clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
            }];
        }
    } target:browser];
    [actionSheet showInView:browser.view];
}

- (void)updateHeaderWithBackgroundColor:(UIColor *)backgroundColor titleColor:(UIColor *)titleColor
{
    UINavigationController *navigation = _browser.navigationController;
    if ([navigation isKindOfClass:[TGNavigationController class]])
        [(TGNavigationController *)navigation setNavigationBarPallete:[TGNavigationBarPallete palleteWithBackgroundColor:backgroundColor separatorColor:backgroundColor titleColor:titleColor tintColor:titleColor]];
}

#pragma mark - Links

- (void)leaveAndPerform:(void (^)(void))action
{
    TGMiniAppCoordinator *coordinator = _coordinator;
    [_browser minimizeMiniApp];
    [coordinator performWhenChatIsVisible:action];
}

- (void)openLink:(NSString *)address
{
    NSURL *url = address.length != 0 && [_browser miniAppTouchedRecently] ? [NSURL URLWithString:address] : nil;
    NSString *scheme = [url.scheme lowercaseString];
    if (url.host.length != 0 && ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]))
        [TGOnegramBrowser openURL:url];
}

- (void)openTelegramPath:(NSString *)path
{
    if (![path hasPrefix:@"/"] || path.length < 2)
        return;
    NSURL *url = [NSURL URLWithString:[@"https://t.me" stringByAppendingString:path]];
    if (![[url.host lowercaseString] isEqualToString:@"t.me"])
        return;
    [self leaveAndPerform:^
    {
        [(TGApplication *)[UIApplication sharedApplication] openURL:url forceNative:false keepStack:true];
    }];
}

- (void)switchInlineQuery:(NSDictionary *)data
{
    NSString *query = TGMiniAppString(data, @"query");
    NSString *username = _launch.bot.userName;
    if (query == nil || username.length == 0)
        return;
    NSArray *chatTypes = data[@"chat_types"];
    bool samePeer = ![chatTypes isKindOfClass:[NSArray class]] || chatTypes.count == 0;
    TGMiniAppCoordinator *coordinator = _coordinator;
    __weak TGMiniAppCoordinator *weakCoordinator = coordinator;
    [_browser endMiniApp];
    [coordinator performWhenChatIsVisible:^
    {
        [weakCoordinator switchInlineQuery:query username:username samePeer:samePeer];
    }];
}

#pragma mark - Device

- (void)openScannerWithText:(NSString *)text documentId:(uint32_t)documentId
{
    UIViewController *browser = _browser;
    if (browser == nil || _scanController != nil)
        return;
    if (![TGQRCodeScanController isAvailable])
    {
        [self reply:@"scan_qr_popup_closed" data:nil documentId:documentId];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"WebApp.CameraUnavailable") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }
    TGQRCodeScanController *scanController = [[TGQRCodeScanController alloc] initWithTitle:TGLocalized(@"WebApp.ScanQRCode") hint:text invalidHint:nil];
    scanController.scansContinuously = true;
    __weak TGMiniAppSession *weakSelf = self;
    scanController.completion = ^(NSString *payload)
    {
        if (payload != nil)
            [weakSelf reply:@"qr_text_received" data:@{@"data": payload} documentId:documentId];
        else
            [weakSelf closeScannerWithDocumentId:documentId];
    };
    _scanController = scanController;
    TGPresentViewController(browser, scanController, true, nil);
}

- (void)closeScannerWithDocumentId:(uint32_t)documentId
{
    if (_scanController == nil)
        return;
    _scanController = nil;
    TGDismissViewController(_browser, true, nil);
    [self reply:@"scan_qr_popup_closed" data:nil documentId:documentId];
}

- (void)readClipboardForRequest:(NSString *)requestId documentId:(uint32_t)documentId
{
    if (requestId.length == 0)
        return;
    void (^refuse)(void) = ^
    {
        [self reply:@"clipboard_text_received" data:@{@"req_id": requestId} documentId:documentId];
    };
    if (![_browser miniAppTouchedRecently] || ![self accountIsActive])
    {
        refuse();
        return;
    }
    [[[TGTLDynamicRpc requestSignalWithMethod:@"messages.getAttachMenuBot" parameters:@{@"bot": [_launch inputBotUser]}] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        TGTLDynamicObject *menuBot = [result objectField:@"bot"];
        if (menuBot == nil || [menuBot flag:@"inactive"] || ![_browser miniAppTouchedRecently])
            refuse();
        else
            [self reply:@"clipboard_text_received" data:@{@"req_id": requestId, @"data": [UIPasteboard generalPasteboard].string ?: @""} documentId:documentId];
    } error:^(__unused id error)
    {
        refuse();
    } completed:nil];
}

- (void)triggerHapticFeedback:(NSDictionary *)data
{
    if (!TGOnegramHapticsEnabled())
        return;
    NSString *type = TGMiniAppString(data, @"type");
    if ([type isEqualToString:@"impact"])
    {
        NSUInteger style = [@[@"light", @"medium", @"heavy", @"soft", @"rigid"] indexOfObject:TGMiniAppString(data, @"impact_style") ?: @""];
        Class generatorClass = NSClassFromString(@"UIImpactFeedbackGenerator");
        if (generatorClass == Nil || style == NSNotFound || (style > 2 && iosMajorVersion() < 13))
            return;
        id generator = ((id (*)(id, SEL, NSInteger))objc_msgSend)([generatorClass alloc], NSSelectorFromString(@"initWithStyle:"), (NSInteger)style);
        ((void (*)(id, SEL))objc_msgSend)(generator, NSSelectorFromString(@"impactOccurred"));
    }
    else if ([type isEqualToString:@"notification"])
    {
        NSUInteger kind = [@[@"success", @"warning", @"error"] indexOfObject:TGMiniAppString(data, @"notification_type") ?: @""];
        Class generatorClass = NSClassFromString(@"UINotificationFeedbackGenerator");
        if (generatorClass == Nil || kind == NSNotFound)
            return;
        id generator = [[generatorClass alloc] init];
        ((void (*)(id, SEL, NSInteger))objc_msgSend)(generator, NSSelectorFromString(@"notificationOccurred:"), (NSInteger)kind);
    }
    else if ([type isEqualToString:@"selection_change"])
    {
        id generator = [[NSClassFromString(@"UISelectionFeedbackGenerator") alloc] init];
        if (generator != nil)
            ((void (*)(id, SEL))objc_msgSend)(generator, NSSelectorFromString(@"selectionChanged"));
    }
}

@end
