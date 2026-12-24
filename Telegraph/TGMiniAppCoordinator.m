#import "TGMiniAppCoordinator.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "../OnegramRuntime/OGRuntime.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGGenericModernConversationCompanion.h"
#import "TGInterfaceManager.h"
#import "TGMiniAppBrowser.h"
#import "TGMiniAppLaunch.h"
#import "TGMiniAppSession.h"
#import "TGMiniAppTheme.h"
#import "TGMiniAppTitlePanel.h"
#import "TGModernConversationController.h"
#import "TGPresentation.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"

static NSString *const TGMiniAppStorageRequestedNotification = @"TGMiniAppStorageRequestedNotification";

@interface TGMiniAppCoordinator ()
{
    __weak TGGenericModernConversationCompanion *_companion;
    id<SDisposable> _launchDisposable;
    TGMiniAppLaunch *_preparedLaunch;
    bool _launching;
    bool _preparing;
    bool _chatVisible;
    bool _coversChat;
    UINavigationController *_minimizedNavigation;
    TGMiniAppLaunch *_minimizedLaunch;
    NSString *_minimizedTitle;
    void (^_visibleAction)(void);
}

@end

@implementation TGMiniAppCoordinator

- (instancetype)initWithCompanion:(TGGenericModernConversationCompanion *)companion
{
    self = [super init];
    if (self != nil)
    {
        _companion = companion;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(miniAppStorageRequested:) name:TGMiniAppStorageRequestedNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_launchDisposable dispose];
    [self setCoversChat:false];
    UINavigationController *minimizedNavigation = _minimizedNavigation;
    if (minimizedNavigation != nil)
    {
        TGDispatchOnMainThread(^
        {
            [minimizedNavigation.viewControllers.firstObject closeMiniApp];
        });
    }
}

- (TGModernConversationController *)controller
{
    return _companion.controller;
}

- (int64_t)conversationId
{
    return _companion.conversationId;
}

#pragma mark - Launching

- (void)prepareLaunch:(TGMiniAppLaunch *)launch
{
    if (launch == nil || !_chatVisible || _launching || _preparing || _minimizedNavigation != nil || self.controller.presentedViewController != nil)
        return;
    if (TGTelegraphInstance.networkTypeManager.networkType != TGNetworkTypeWiFi)
        return;
    [self requestLaunch:launch linkedApp:nil writeAllowed:false presenting:false];
}

- (void)cancelPreparation
{
    if (_preparing && !_launching)
    {
        [_launchDisposable dispose];
        _launchDisposable = nil;
        _preparing = false;
        _preparedLaunch = nil;
    }
    [NSClassFromString(@"MHBrowserController") cancelMiniAppPreparation];
}

- (void)openLaunch:(TGMiniAppLaunch *)launch
{
    if (launch == nil || _launching || NSClassFromString(@"MHBrowserController") == Nil || self.controller.presentedViewController != nil)
        return;
    if (_minimizedNavigation != nil)
    {
        if ([_minimizedLaunch isEqualToLaunch:launch])
        {
            [self expandMinimizedNavigation];
            return;
        }
        [self discardMinimizedNavigation];
    }
    if (_preparing)
    {
        if (!launch.requiresConfirmation && [_preparedLaunch isEqualToLaunch:launch])
        {
            _launching = true;
            return;
        }
        [self cancelPreparation];
    }
    if (launch.source == TGMiniAppSourceAppLink)
    {
        [self resolveLinkedApp:launch];
        return;
    }
    __weak TGMiniAppCoordinator *weakSelf = self;
    [self confirmLaunch:launch always:false completion:^
    {
        [weakSelf requestLaunch:launch linkedApp:nil writeAllowed:false presenting:true];
    }];
}

- (void)confirmLaunch:(TGMiniAppLaunch *)launch always:(bool)always completion:(void (^)(void))completion
{
    int64_t botId = launch.bot.uid;
    int32_t accessProperty = murMurHash32(@"botWebAccessAllowed");
    bool allowed = !launch.requiresConfirmation || launch.bot.isVerified || [TGDatabaseInstance() conversationCustomPropertySync:botId name:accessProperty].length != 0;
    if (allowed && !always)
    {
        completion();
        return;
    }
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"WebApp.OpenWebViewAlertTitle") message:[[NSString alloc] initWithFormat:TGLocalized(@"WebApp.OpenWebViewAlertText"), launch.bot.displayName] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
    {
        if (!okButtonPressed)
            return;
        int8_t one = 1;
        [TGDatabaseInstance() setConversationCustomProperty:botId name:accessProperty value:[NSData dataWithBytes:&one length:1]];
        completion();
    }];
}

- (void)resolveLinkedApp:(TGMiniAppLaunch *)launch
{
    TGTLDynamicObject *app = [TGTLDynamicObject objectWithConstructor:@"inputBotAppShortName" fields:@{@"bot_id": [launch inputBotUser], @"short_name": launch.shortName}];
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    _launching = true;
    __weak TGMiniAppCoordinator *weakSelf = self;
    [_launchDisposable dispose];
    _launchDisposable = [[[[TGTLDynamicRpc requestSignalWithMethod:@"messages.getBotApp" parameters:@{@"app": app, @"hash": @0}] deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGMiniAppCoordinator *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_launching = false;
        TGTLDynamicObject *resolvedApp = [result objectField:@"app"];
        if (![resolvedApp isConstructor:@"botApp"])
        {
            [strongSelf showLaunchError];
            return;
        }
        TGTLDynamicObject *linkedApp = [TGTLDynamicObject objectWithConstructor:@"inputBotAppID" fields:@{@"id": @([resolvedApp int64Field:@"id"]), @"access_hash": @([resolvedApp int64Field:@"access_hash"])}];
        bool requestsWriteAccess = [result flag:@"request_write_access"];
        [strongSelf confirmLaunch:launch always:[result flag:@"inactive"] || requestsWriteAccess completion:^
        {
            if (!requestsWriteAccess)
            {
                [weakSelf requestLaunch:launch linkedApp:linkedApp writeAllowed:false presenting:true];
                return;
            }
            [TGMiniAppSession confirmWriteAccessForBot:launch.bot completion:^(bool allowed)
            {
                [weakSelf requestLaunch:launch linkedApp:linkedApp writeAllowed:allowed presenting:true];
            }];
        }];
    } error:^(__unused id error)
    {
        __strong TGMiniAppCoordinator *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_launching = false;
        [strongSelf showLaunchError];
    } completed:nil];
}

- (id)inputPeerForLaunch:(TGMiniAppLaunch *)launch
{
    int64_t conversationId = self.conversationId;
    if (conversationId != launch.bot.uid && (TGPeerIdIsUser(conversationId) || TGPeerIdIsGroup(conversationId) || TGPeerIdIsChannel(conversationId)))
    {
        id peer = [TGStoriesSignals inputPeerForPeerId:conversationId];
        if (peer != nil)
            return peer;
    }
    return [launch inputBotPeer];
}

- (NSString *)methodForLaunch:(TGMiniAppLaunch *)launch parameters:(NSMutableDictionary *)parameters peer:(id)peer linkedApp:(TGTLDynamicObject *)linkedApp writeAllowed:(bool)writeAllowed
{
    parameters[@"platform"] = @"ios";
    if (launch.startParameter.length != 0)
        parameters[@"start_param"] = launch.startParameter;
    if (launch.source != TGMiniAppSourceAppLink)
        parameters[@"bot"] = [launch inputBotUser];
    if (launch.source != TGMiniAppSourceKeyboardButton)
        parameters[@"peer"] = peer;
    switch (launch.source)
    {
        case TGMiniAppSourceMainApp:
            return @"messages.requestMainWebView";
        case TGMiniAppSourceMenuButton:
            parameters[@"from_bot_menu"] = @YES;
            parameters[@"url"] = launch.url;
            return @"messages.requestWebView";
        case TGMiniAppSourceMessageButton:
            parameters[@"url"] = launch.url;
            return @"messages.requestWebView";
        case TGMiniAppSourceKeyboardButton:
            parameters[@"url"] = launch.url;
            return @"messages.requestSimpleWebView";
        case TGMiniAppSourceAppLink:
            parameters[@"app"] = linkedApp;
            if (writeAllowed)
                parameters[@"write_allowed"] = @YES;
            return @"messages.requestAppWebView";
    }
}

- (void)requestLaunch:(TGMiniAppLaunch *)launch linkedApp:(TGTLDynamicObject *)linkedApp writeAllowed:(bool)writeAllowed presenting:(bool)presenting
{
    TGModernConversationController *controller = self.controller;
    if (controller == nil || _launching || (presenting && controller.presentedViewController != nil))
        return;
    int64_t accountId = TGTelegraphInstance.clientUserId;
    TGUser *bot = launch.bot;
    TGMiniAppTheme *theme = [[TGMiniAppTheme alloc] initWithPresentation:controller.presentation];
    NSString *storageKey = [TGMiniAppTheme storageKeyForLaunch:launch accountId:accountId];
    NSString *retentionKey = [theme retentionKeyForLaunch:launch accountId:accountId];
    Class browserClass = NSClassFromString(@"MHBrowserController");
    if (presenting)
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGMiniAppStorageRequestedNotification object:self userInfo:@{@"botId": @(bot.uid)}];
        UINavigationController *retainedNavigation = retentionKey == nil ? nil : [browserClass takeRetainedMiniAppForKey:retentionKey];
        if (retainedNavigation != nil)
        {
            [controller endEditing];
            [self presentNavigation:retainedNavigation launch:launch];
            return;
        }
        [browserClass discardRetainedMiniApp];
    }
    else if (retentionKey == nil || ![browserClass canPrepareMiniAppWithStorageKey:storageKey retentionKey:retentionKey])
        return;

    id peer = [self inputPeerForLaunch:launch];
    id inputBot = [launch inputBotUser];
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    parameters[@"theme_params"] = [TGTLDynamicObject objectWithConstructor:@"dataJSON" fields:@{@"data": theme.serverJSON}];
    NSString *method = [self methodForLaunch:launch parameters:parameters peer:peer linkedApp:linkedApp writeAllowed:writeAllowed];
    _launching = presenting;
    _preparing = !presenting;
    _preparedLaunch = presenting ? nil : launch;
    __weak TGMiniAppCoordinator *weakSelf = self;
    [_launchDisposable dispose];
    _launchDisposable = [[[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters dynamicTypes:[NSSet setWithObject:@"WebViewResult"]] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGMiniAppCoordinator *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        const bool present = [strongSelf finishRequest];
        if (TGTelegraphInstance.clientUserId != accountId || strongSelf.controller.view.window == nil)
            return;
        if (present && strongSelf.controller.presentedViewController != nil)
            return;
        NSString *encodedURL = [result isKindOfClass:[TGTLDynamicObject class]] ? [result stringField:@"url"] : nil;
        NSURL *url = encodedURL.length != 0 ? [NSURL URLWithString:encodedURL] : nil;
        if (url.host.length == 0 || ![[url.scheme lowercaseString] isEqualToString:@"https"])
        {
            if (present)
                [strongSelf showLaunchError];
            return;
        }
        int64_t queryId = [result int64Field:@"query_id"];
        TGMiniAppSession *session = [[TGMiniAppSession alloc] initWithLaunch:launch accountId:accountId theme:theme coordinator:strongSelf];
        void (^keepAlive)(void) = nil;
        if (queryId != 0)
        {
            __weak TGMiniAppSession *weakSession = session;
            keepAlive = ^
            {
                if (TGTelegraphInstance.clientUserId != accountId)
                    return;
                [[[TGTLDynamicRpc requestSignalWithMethod:@"messages.prolongWebView" parameters:@{@"peer": peer, @"bot": inputBot, @"query_id": @(queryId)}] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(id error)
                {
                    if ([[[TGTelegramNetworking instance] extractNetworkErrorType:error] isEqualToString:@"QUERY_ID_INVALID"])
                        [weakSession.browser endMiniApp];
                } completed:nil];
            };
        }
        UIViewController *browser = [(id)[browserClass alloc] initWithMiniAppURL:url theme:theme.pageTheme storageKey:storageKey keepAlive:keepAlive];
        browser.title = bot.displayName;
        [browser setMiniAppRetentionKey:retentionKey];
        [session attachToBrowser:browser];
        session.queryId = queryId;
        UINavigationController *navigation = [TGNavigationController navigationControllerWithControllers:@[browser]];
        [session followPresentation];
        if (present)
            [strongSelf presentNavigation:navigation launch:launch];
        else
            [browserClass prepareMiniAppNavigation:navigation];
    } error:^(__unused id error)
    {
        __strong TGMiniAppCoordinator *strongSelf = weakSelf;
        if (strongSelf != nil && [strongSelf finishRequest])
            [strongSelf showLaunchError];
    } completed:nil];
}

- (bool)finishRequest
{
    const bool present = _launching;
    _launching = false;
    _preparing = false;
    _preparedLaunch = nil;
    return present;
}

- (void)showLaunchError
{
    if (self.controller.view.window != nil)
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Common.Error") message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

- (void)miniAppStorageRequested:(NSNotification *)notification
{
    if (notification.object != self && _minimizedLaunch != nil && [notification.userInfo[@"botId"] longLongValue] == _minimizedLaunch.bot.uid)
        [self discardMinimizedNavigation];
}

+ (void)openLinkedLaunch:(TGMiniAppLaunch *)launch
{
    UIViewController *topController = TGAppDelegateInstance.rootController.viewControllers.lastObject;
    if ([topController isKindOfClass:[TGModernConversationController class]])
    {
        id companion = ((TGModernConversationController *)topController).companion;
        if ([companion isKindOfClass:[TGGenericModernConversationCompanion class]])
        {
            TGMiniAppCoordinator *coordinator = ((TGGenericModernConversationCompanion *)companion).miniAppCoordinator;
            __weak TGMiniAppCoordinator *weakCoordinator = coordinator;
            [coordinator performWhenChatIsVisible:^
            {
                [weakCoordinator openLaunch:launch];
            }];
            return;
        }
    }
    [[TGInterfaceManager instance] navigateToConversationWithId:launch.bot.uid conversation:nil performActions:@{@"miniAppLaunch": launch}];
}

#pragma mark - Presentation

- (void)presentNavigation:(UINavigationController *)navigation launch:(TGMiniAppLaunch *)launch
{
    UIViewController *browser = [self browserOfNavigation:navigation];
    [TGMiniAppSession sessionOfBrowser:browser].coordinator = self;
    __weak TGMiniAppCoordinator *weakSelf = self;
    __weak UINavigationController *weakNavigation = navigation;
    [browser setMiniAppMinimizeHandler:^
    {
        [weakSelf minimizeNavigation:weakNavigation launch:launch];
    }];
    [browser setMiniAppCloseHandler:^
    {
        [weakSelf navigationClosed:weakNavigation];
    }];
    [self setCoversChat:true];
    [self.controller presentViewController:navigation animated:true completion:nil];
}

- (void)setCoversChat:(bool)coversChat
{
    if (_coversChat == coversChat)
        return;
    _coversChat = coversChat;
    OGRuntimeSetLayoutLaneCovered(coversChat);
}

- (UIViewController *)browserOfNavigation:(UINavigationController *)navigation
{
    UIViewController *browser = navigation.viewControllers.firstObject;
    return [browser respondsToSelector:@selector(closeMiniApp)] ? browser : nil;
}

- (void)minimizeNavigation:(UINavigationController *)navigation launch:(TGMiniAppLaunch *)launch
{
    if (navigation == nil || _minimizedNavigation == navigation)
        return;
    if (_minimizedNavigation != nil)
        [self discardMinimizedNavigation];
    _minimizedNavigation = navigation;
    _minimizedLaunch = launch;
    _minimizedTitle = [[self browserOfNavigation:navigation].title copy];
    [navigation.presentingViewController dismissViewControllerAnimated:true completion:nil];
    [self updateDock];
}

- (void)expandMinimizedNavigation
{
    UINavigationController *navigation = _minimizedNavigation;
    TGModernConversationController *controller = self.controller;
    if (navigation == nil || controller == nil || controller.presentedViewController != nil)
        return;
    [self clearMinimizedNavigation];
    [controller endEditing];
    [self setCoversChat:true];
    [controller presentViewController:navigation animated:true completion:nil];
}

- (void)closeMinimizedNavigation
{
    UIViewController *browser = [self browserOfNavigation:_minimizedNavigation];
    if (browser == nil)
        return;
    if (![browser miniAppNeedsCloseConfirmation])
    {
        [self discardMinimizedNavigation];
        return;
    }
    __weak TGMiniAppCoordinator *weakSelf = self;
    [TGMiniAppSession confirmClosingInController:self.controller completion:^
    {
        [weakSelf discardMinimizedNavigation];
    }];
}

- (void)discardMinimizedNavigation
{
    UINavigationController *navigation = _minimizedNavigation;
    if (navigation == nil)
        return;
    [[self browserOfNavigation:navigation] closeMiniApp];
    [self navigationClosed:navigation];
}

- (void)navigationClosed:(UINavigationController *)navigation
{
    if (navigation != nil && _minimizedNavigation == navigation)
        [self clearMinimizedNavigation];
}

- (void)clearMinimizedNavigation
{
    _minimizedNavigation = nil;
    _minimizedLaunch = nil;
    _minimizedTitle = nil;
    [self updateDock];
}

- (void)updateDock
{
    TGModernConversationController *controller = self.controller;
    if (_minimizedNavigation == nil)
    {
        [controller setMiniAppDockPanel:nil];
        return;
    }
    TGMiniAppTitlePanel *panel = [[TGMiniAppTitlePanel alloc] init];
    __weak TGMiniAppCoordinator *weakSelf = self;
    panel.expandPressed = ^
    {
        [weakSelf expandMinimizedNavigation];
    };
    panel.closePressed = ^
    {
        [weakSelf closeMinimizedNavigation];
    };
    [panel setTitle:_minimizedTitle.length != 0 ? _minimizedTitle : _minimizedLaunch.bot.displayName];
    [controller setMiniAppDockPanel:panel];
}

#pragma mark - Chat

- (void)chatWillAppear
{
    [self setCoversChat:false];
}

- (void)chatDidAppear
{
    _chatVisible = true;
    if (_visibleAction == nil)
        return;
    TGDispatchAfter(0.0, dispatch_get_main_queue(), ^
    {
        void (^action)(void) = _visibleAction;
        _visibleAction = nil;
        if (action != nil)
            action();
    });
}

- (void)chatWillDisappear
{
    _chatVisible = false;
    [self cancelPreparation];
}

- (void)performWhenChatIsVisible:(void (^)(void))action
{
    if (_chatVisible && self.controller.presentedViewController == nil)
        action();
    else
        _visibleAction = [action copy];
}

- (void)switchInlineQuery:(NSString *)query username:(NSString *)username samePeer:(bool)samePeer
{
    [_companion switchInlineQuery:query username:username samePeer:samePeer];
}

@end
