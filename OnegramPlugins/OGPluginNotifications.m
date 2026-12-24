#import "OGPluginNotifications.h"

#if OG_PLUGINS_AVAILABLE

#import "OGPlugins.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import "OGPluginManager.h"
#import "../Telegraph/TGMessageNotificationView.h"

static id OGNotificationObject(id object, NSString *name)
{
    SEL selector = NSSelectorFromString(name);
    return object != nil && [object respondsToSelector:selector] ? ((id (*)(id, SEL))objc_msgSend)(object, selector) : nil;
}

static NSInteger OGNotificationInteger(id object, NSString *name)
{
    SEL selector = NSSelectorFromString(name);
    return object != nil && [object respondsToSelector:selector] ? ((NSInteger (*)(id, SEL))objc_msgSend)(object, selector) : 0;
}

static void OGNotificationSetObject(id object, NSString *name, id value)
{
    SEL selector = NSSelectorFromString(name);
    if (object != nil && [object respondsToSelector:selector])
        ((void (*)(id, SEL, id))objc_msgSend)(object, selector, value);
}

static id OGNotificationPlist(id value)
{
    if (value == nil || value == [NSNull null])
        return nil;
    if ([value isKindOfClass:[NSDictionary class]])
    {
        NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
        for (NSString *key in value)
        {
            id item = OGNotificationPlist([value objectForKey:key]);
            if (item != nil)
                [result setObject:item forKey:key];
        }
        return result;
    }
    if ([value isKindOfClass:[NSArray class]])
    {
        NSMutableArray *result = [[NSMutableArray alloc] init];
        for (id item in value)
        {
            id converted = OGNotificationPlist(item);
            if (converted != nil)
                [result addObject:converted];
        }
        return result;
    }
    return value;
}

static NSDictionary *OGNotificationPayload(id notification)
{
    NSDictionary *userInfo = OGNotificationObject(notification, @"userInfo");
    NSDictionary *payload = [userInfo objectForKey:@"onegram.plugin.notification.payload"];
    return [payload isKindOfClass:[NSDictionary class]] ? payload : nil;
}

static NSString *OGNotificationIdentifier(id notification)
{
    return [OGNotificationObject(notification, @"userInfo") objectForKey:@"onegram.plugin.notification.identifier"];
}

static void OGPlayNotificationAlert(NSDictionary *payload)
{
    void (*playSound)(unsigned int) = dlsym(RTLD_DEFAULT, "AudioServicesPlaySystemSound");
    if (playSound == NULL)
        return;
    if ([[payload objectForKey:@"sound"] boolValue])
        playSound(1007);
    if ([[payload objectForKey:@"vibrate"] boolValue])
        playSound(0xfff);
}

@interface OGPluginNotifications ()
@property (nonatomic, strong) NSMutableDictionary *entries;
@property (nonatomic, strong) NSMutableDictionary *localNotifications;
@property (nonatomic, strong) NSMutableArray *authorizationCallbacks;
@property (nonatomic, strong) id center;
@property (nonatomic, strong) id previousDelegate;
@property (nonatomic, strong) NSMutableDictionary *categories;
@property (nonatomic, strong) NSMutableSet *removedCategories;
@property (nonatomic, strong) UIWindow *bannerWindow;
@property (nonatomic, strong) UIViewController *bannerController;
@property (nonatomic, strong) NSTimer *bannerTimer;
@property (nonatomic, copy) NSString *bannerIdentifier;
@property (nonatomic, copy) NSDictionary *bannerPayload;
@property (nonatomic) NSInteger permissionStatus;
- (void)emit:(NSString *)identifier event:(NSString *)event payload:(NSDictionary *)payload;
- (void)showBanner:(NSString *)identifier payload:(NSDictionary *)payload;
- (void)hideBanner;
- (void)bannerTapped;
- (void)bannerDismissed;
- (void)receivedLocalNotification:(id)notification application:(UIApplication *)application;
- (void)registeredSettings:(id)settings;
- (void)installDelegates;
@end

@interface OGPluginMessageBanner : TGMessageNotificationView
@property (nonatomic, assign) OGPluginNotifications *notificationOwner;
@end

@implementation OGPluginMessageBanner
- (void)dismissButtonPressed
{
    [self.notificationOwner bannerDismissed];
}
- (void)tapGestureRecognized:(id)recognizer
{
    if (OGNotificationInteger(recognizer, @"state") == 3)
        [self.notificationOwner bannerTapped];
}
@end

static IMP OGLocalNotificationOriginal = NULL;
static IMP OGNotificationSettingsOriginal = NULL;
static IMP OGUNSetDelegateOriginal = NULL;

static void OGReceiveLocalNotification(id receiver, SEL selector, UIApplication *application, id notification)
{
    if (OGNotificationPayload(notification) != nil)
        [[OGPluginNotifications sharedInstance] receivedLocalNotification:notification application:application];
    else if (OGLocalNotificationOriginal != NULL)
        ((void (*)(id, SEL, id, id))OGLocalNotificationOriginal)(receiver, selector, application, notification);
}

static void OGRegisteredNotificationSettings(id receiver, SEL selector, UIApplication *application, id settings)
{
    if (OGNotificationSettingsOriginal != NULL)
        ((void (*)(id, SEL, id, id))OGNotificationSettingsOriginal)(receiver, selector, application, settings);
    [[OGPluginNotifications sharedInstance] registeredSettings:settings];
}

static void OGSetUNDelegate(id receiver, SEL selector, id delegate)
{
    OGPluginNotifications *owner = [OGPluginNotifications sharedInstance];
    if (delegate != owner)
        owner.previousDelegate = delegate;
    ((void (*)(id, SEL, id))OGUNSetDelegateOriginal)(receiver, selector, owner);
}

@implementation OGPluginNotifications

+ (void)load
{
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationLaunched:) name:UIApplicationDidFinishLaunchingNotification object:nil];
}

+ (void)applicationLaunched:(NSNotification *)notification
{
    OGPluginNotifications *owner = [self sharedInstance];
    [owner installDelegates];
    const CFStringRef *key = dlsym(RTLD_DEFAULT, "UIApplicationLaunchOptionsLocalNotificationKey");
    id local = key != NULL ? [notification.userInfo objectForKey:(__bridge NSString *)*key] : nil;
    if (OGNotificationPayload(local) != nil)
        [owner emit:OGNotificationIdentifier(local) event:@"tap" payload:OGNotificationPayload(local)];
}

+ (instancetype)sharedInstance
{
    static OGPluginNotifications *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _entries = [[NSMutableDictionary alloc] init];
        _localNotifications = [[NSMutableDictionary alloc] init];
        _authorizationCallbacks = [[NSMutableArray alloc] init];
        _categories = [[NSMutableDictionary alloc] init];
        _removedCategories = [[NSMutableSet alloc] init];
        _permissionStatus = 1;
        Class centerClass = NSClassFromString(@"UNUserNotificationCenter");
        if (centerClass == Nil)
        {
            NSBundle *bundle = [NSBundle bundleWithPath:@"/System/Library/Frameworks/UserNotifications.framework"];
            [bundle load];
            centerClass = NSClassFromString(@"UNUserNotificationCenter");
        }
        if (centerClass != Nil && [centerClass respondsToSelector:NSSelectorFromString(@"currentNotificationCenter")])
        {
            _center = OGNotificationObject(centerClass, @"currentNotificationCenter");
            id legacySettings = OGNotificationObject([UIApplication sharedApplication], @"currentUserNotificationSettings");
            _permissionStatus = OGNotificationInteger(legacySettings, @"types") != 0 ? 1 : 0;
            SEL settings = NSSelectorFromString(@"getNotificationSettingsWithCompletionHandler:");
            if ([_center respondsToSelector:settings])
            {
                ((void (*)(id, SEL, id))objc_msgSend)(_center, settings, ^(id value)
                {
                    NSInteger status = OGNotificationInteger(value, @"authorizationStatus");
                    dispatch_async(dispatch_get_main_queue(), ^
                    {
                        self.permissionStatus = status == 0 ? 0 : status == 1 ? -1 : status == 3 || status == 4 ? 3 : 1;
                    });
                });
            }
        }
        else
        {
            id settings = OGNotificationObject([UIApplication sharedApplication], @"currentUserNotificationSettings");
            if (settings != nil)
                _permissionStatus = OGNotificationInteger(settings, @"types") != 0 ? 1 : [[NSUserDefaults standardUserDefaults] boolForKey:@"onegram.plugins.notifications.requested"] ? -1 : 0;
        }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
        [self installDelegates];
    }
    return self;
}

- (void)installDelegates
{
    id delegate = [UIApplication sharedApplication].delegate;
    if (delegate != nil && OGLocalNotificationOriginal == NULL)
    {
        Class cls = object_getClass(delegate);
        SEL local = NSSelectorFromString(@"application:didReceiveLocalNotification:");
        Method method = class_getInstanceMethod(cls, local);
        IMP implementation = method != NULL ? method_getImplementation(method) : NULL;
        if (implementation != (IMP)OGReceiveLocalNotification)
        {
            OGLocalNotificationOriginal = implementation;
            class_replaceMethod(cls, local, (IMP)OGReceiveLocalNotification, method != NULL ? method_getTypeEncoding(method) : "v@:@@");
        }
        SEL settings = NSSelectorFromString(@"application:didRegisterUserNotificationSettings:");
        Method settingsMethod = class_getInstanceMethod(cls, settings);
        IMP settingsImplementation = settingsMethod != NULL ? method_getImplementation(settingsMethod) : NULL;
        if (settingsImplementation != (IMP)OGRegisteredNotificationSettings)
        {
            OGNotificationSettingsOriginal = settingsImplementation;
            class_replaceMethod(cls, settings, (IMP)OGRegisteredNotificationSettings, settingsMethod != NULL ? method_getTypeEncoding(settingsMethod) : "v@:@@");
        }
    }
    if (self.center != nil)
    {
        Class cls = object_getClass(self.center);
        SEL setter = NSSelectorFromString(@"setDelegate:");
        Method method = class_getInstanceMethod(cls, setter);
        if (method != NULL && OGUNSetDelegateOriginal == NULL)
        {
            self.previousDelegate = OGNotificationObject(self.center, @"delegate");
            OGUNSetDelegateOriginal = method_getImplementation(method);
            class_replaceMethod(cls, setter, (IMP)OGSetUNDelegate, method_getTypeEncoding(method));
        }
        if (OGUNSetDelegateOriginal != NULL)
            ((void (*)(id, SEL, id))OGUNSetDelegateOriginal)(self.center, setter, self);
    }
}

- (BOOL)respondsToSelector:(SEL)selector
{
    return [super respondsToSelector:selector] || [self.previousDelegate respondsToSelector:selector];
}

- (id)forwardingTargetForSelector:(SEL)selector
{
    if ([self.previousDelegate respondsToSelector:selector])
        return self.previousDelegate;
    return [super forwardingTargetForSelector:selector];
}

- (void)emit:(NSString *)identifier event:(NSString *)event payload:(NSDictionary *)payload
{
    if (identifier == nil || payload == nil)
        return;
    if (![NSThread isMainThread])
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [self emit:identifier event:event payload:payload];
        });
        return;
    }
    [[OGPluginManager sharedManager] callFunction:@"notification_event" arguments:@[identifier, event, payload] completion:^(id result, NSError *error)
    {
        if (error != nil)
            NSLog(@"Onegram notification action failed: %@", error);
    }];
}

- (NSInteger)authorizationStatus
{
    return self.permissionStatus;
}

- (void)requestAuthorization:(void (^)(BOOL))completion
{
    if (self.center != nil)
    {
        SEL selector = NSSelectorFromString(@"requestAuthorizationWithOptions:completionHandler:");
        if ([self.center respondsToSelector:selector])
        {
            ((void (*)(id, SEL, NSUInteger, id))objc_msgSend)(self.center, selector, 7, ^(BOOL granted, NSError *error)
            {
                dispatch_async(dispatch_get_main_queue(), ^
                {
                    self.permissionStatus = granted ? 1 : -1;
                    completion(granted && error == nil);
                });
            });
            return;
        }
    }
    UIApplication *application = [UIApplication sharedApplication];
    Class settingsClass = NSClassFromString(@"UIUserNotificationSettings");
    SEL selector = NSSelectorFromString(@"settingsForTypes:categories:");
    if (settingsClass != Nil && [settingsClass respondsToSelector:selector] && [application respondsToSelector:NSSelectorFromString(@"registerUserNotificationSettings:")])
    {
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"onegram.plugins.notifications.requested"];
        [self.authorizationCallbacks addObject:[completion copy]];
        id settings = ((id (*)(id, SEL, NSUInteger, id))objc_msgSend)(settingsClass, selector, 7, nil);
        OGNotificationSetObject(application, @"registerUserNotificationSettings:", settings);
        return;
    }
    completion(self.permissionStatus > 0);
}

- (void)registeredSettings:(id)settings
{
    self.permissionStatus = OGNotificationInteger(settings, @"types") != 0 ? 1 : -1;
    NSArray *callbacks = [self.authorizationCallbacks copy];
    [self.authorizationCallbacks removeAllObjects];
    for (void (^callback)(BOOL) in callbacks)
        callback(self.permissionStatus > 0);
}

- (void)applicationActive:(NSNotification *)notification
{
    [self installDelegates];
    SEL selector = NSSelectorFromString(@"getNotificationSettingsWithCompletionHandler:");
    if ([self.center respondsToSelector:selector])
    {
        ((void (*)(id, SEL, id))objc_msgSend)(self.center, selector, ^(id settings)
        {
            NSInteger status = OGNotificationInteger(settings, @"authorizationStatus");
            dispatch_async(dispatch_get_main_queue(), ^
            {
                self.permissionStatus = status == 0 ? 0 : status == 1 ? -1 : status == 3 || status == 4 ? 3 : 1;
            });
        });
    }
    else
    {
        id settings = OGNotificationObject([UIApplication sharedApplication], @"currentUserNotificationSettings");
        if (settings != nil)
            self.permissionStatus = OGNotificationInteger(settings, @"types") != 0 ? 1 : [[NSUserDefaults standardUserDefaults] boolForKey:@"onegram.plugins.notifications.requested"] ? -1 : 0;
    }
    long long now = (long long)([[NSDate date] timeIntervalSince1970] * 1000.0);
    for (NSString *identifier in [self.entries allKeys])
    {
        NSDictionary *payload = [self.entries objectForKey:identifier];
        long long deadline = [[payload objectForKey:@"deadline"] longLongValue];
        if (deadline > 0 && deadline <= now)
        {
            [self cancelNotification:identifier];
            [self emit:identifier event:@"timeout" payload:payload];
        }
    }
}

- (NSDictionary *)userInfo:(NSString *)identifier payload:(NSDictionary *)payload
{
    return @{@"onegram.plugin.notification.identifier": identifier, @"onegram.plugin.notification.payload": OGNotificationPlist(payload)};
}

- (void)postNotification:(NSString *)identifier payload:(NSDictionary *)payload
{
    [self installDelegates];
    [self cancelNotification:identifier];
    [self.entries setObject:payload forKey:identifier];
    UIApplication *application = [UIApplication sharedApplication];
    if (![application respondsToSelector:@selector(applicationState)] || application.applicationState == UIApplicationStateActive)
    {
        OGPlayNotificationAlert(payload);
        if ([[payload objectForKey:@"heads_up"] boolValue])
            [self showBanner:identifier payload:payload];
    }
    else if (self.center != nil)
        [self postModern:identifier payload:payload];
    else
        [self postLegacy:identifier payload:payload];
    long long deadline = [[payload objectForKey:@"deadline"] longLongValue];
    if (deadline > 0)
    {
        NSTimeInterval delay = MAX(0.0, deadline / 1000.0 - [[NSDate date] timeIntervalSince1970]);
        NSString *token = [payload objectForKey:@"token"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
        {
            NSDictionary *current = [self.entries objectForKey:identifier];
            if ([[current objectForKey:@"token"] isEqualToString:token])
            {
                [self cancelNotification:identifier];
                [self emit:identifier event:@"timeout" payload:payload];
            }
        });
    }
}

- (void)postLegacy:(NSString *)identifier payload:(NSDictionary *)payload
{
    Class cls = NSClassFromString(@"UILocalNotification");
    UIApplication *application = [UIApplication sharedApplication];
    if (cls == Nil || ![application respondsToSelector:NSSelectorFromString(@"scheduleLocalNotification:")])
        return;
    id notification = [[cls alloc] init];
    OGNotificationSetObject(notification, @"setFireDate:", [NSDate date]);
    NSString *title = [payload objectForKey:@"title"];
    NSString *body = [payload objectForKey:@"body"];
    NSString *text = title.length > 0 && body.length > 0 ? [NSString stringWithFormat:@"%@\n%@", title, body] : title.length > 0 ? title : body;
    OGNotificationSetObject(notification, @"setAlertBody:", text);
    OGNotificationSetObject(notification, @"setAlertTitle:", title);
    OGNotificationSetObject(notification, @"setUserInfo:", [self userInfo:identifier payload:payload]);
    if ([[payload objectForKey:@"sound"] boolValue])
        OGNotificationSetObject(notification, @"setSoundName:", @"default");
    OGNotificationSetObject(application, @"scheduleLocalNotification:", notification);
    [self.localNotifications setObject:notification forKey:identifier];
}

- (void)postModern:(NSString *)identifier payload:(NSDictionary *)payload
{
    Class contentClass = NSClassFromString(@"UNMutableNotificationContent");
    Class requestClass = NSClassFromString(@"UNNotificationRequest");
    if (contentClass == Nil || requestClass == Nil)
        return;
    id content = [[contentClass alloc] init];
    OGNotificationSetObject(content, @"setTitle:", [payload objectForKey:@"title"]);
    OGNotificationSetObject(content, @"setSubtitle:", [payload objectForKey:@"subtitle"]);
    OGNotificationSetObject(content, @"setBody:", [payload objectForKey:@"body"]);
    OGNotificationSetObject(content, @"setUserInfo:", [self userInfo:identifier payload:payload]);
    NSString *group = [payload objectForKey:@"group"];
    if ([group isKindOfClass:[NSString class]])
        OGNotificationSetObject(content, @"setThreadIdentifier:", group);
    if ([[payload objectForKey:@"sound"] boolValue])
        OGNotificationSetObject(content, @"setSound:", OGNotificationObject(NSClassFromString(@"UNNotificationSound"), @"defaultSound"));
    NSString *path = OGPythonAuditReadablePath(payload[@"image_path"]);
    Class attachmentClass = NSClassFromString(@"UNNotificationAttachment");
    SEL attachmentSelector = NSSelectorFromString(@"attachmentWithIdentifier:URL:options:error:");
    if (path != nil && attachmentClass != Nil && [attachmentClass respondsToSelector:attachmentSelector])
    {
        NSError *error = nil;
        id attachment = ((id (*)(id, SEL, id, id, id, NSError **))objc_msgSend)(attachmentClass, attachmentSelector, identifier, [NSURL fileURLWithPath:path], nil, &error);
        if (attachment != nil && error == nil)
            OGNotificationSetObject(content, @"setAttachments:", @[attachment]);
    }
    [self configureActions:identifier payload:payload content:content completion:^
    {
        NSDictionary *current = [self.entries objectForKey:identifier];
        if (![[current objectForKey:@"token"] isEqualToString:[payload objectForKey:@"token"]])
            return;
        SEL create = NSSelectorFromString(@"requestWithIdentifier:content:trigger:");
        SEL add = NSSelectorFromString(@"addNotificationRequest:withCompletionHandler:");
        if (![requestClass respondsToSelector:create] || ![self.center respondsToSelector:add])
            return;
        id request = ((id (*)(id, SEL, id, id, id))objc_msgSend)(requestClass, create, identifier, content, nil);
        ((void (*)(id, SEL, id, id))objc_msgSend)(self.center, add, request, ^(NSError *error)
        {
            if (error != nil)
                NSLog(@"Onegram plugin notification delivery failed: %@", error);
        });
    }];
}

- (void)configureActions:(NSString *)identifier payload:(NSDictionary *)payload content:(id)content completion:(void (^)(void))completion
{
    NSArray *actions = [payload objectForKey:@"actions"];
    Class actionClass = NSClassFromString(@"UNNotificationAction");
    Class categoryClass = NSClassFromString(@"UNNotificationCategory");
    SEL actionSelector = NSSelectorFromString(@"actionWithIdentifier:title:options:");
    SEL categorySelector = NSSelectorFromString(@"categoryWithIdentifier:actions:intentIdentifiers:options:");
    if (actionClass == Nil || categoryClass == Nil || ![actionClass respondsToSelector:actionSelector] || ![categoryClass respondsToSelector:categorySelector])
    {
        completion();
        return;
    }
    NSMutableArray *nativeActions = [[NSMutableArray alloc] init];
    for (NSDictionary *action in actions)
    {
        NSString *key = [NSString stringWithFormat:@"onegram.action.%@", [action objectForKey:@"index"]];
        NSUInteger options = [[action objectForKey:@"authentication"] boolValue] ? 1 : 0;
        if ([[[action objectForKey:@"intent"] objectForKey:@"kind"] isEqualToString:@"activity"])
            options |= 4;
        id nativeAction = ((id (*)(id, SEL, id, id, NSUInteger))objc_msgSend)(actionClass, actionSelector, key, [action objectForKey:@"title"], options);
        if (nativeAction != nil)
            [nativeActions addObject:nativeAction];
    }
    id category = ((id (*)(id, SEL, id, id, id, NSUInteger))objc_msgSend)(categoryClass, categorySelector, identifier, nativeActions, @[], 1);
    SEL get = NSSelectorFromString(@"getNotificationCategoriesWithCompletionHandler:");
    SEL set = NSSelectorFromString(@"setNotificationCategories:");
    if ([self.center respondsToSelector:get] && [self.center respondsToSelector:set])
    {
        [self.removedCategories removeObject:identifier];
        [self.categories setObject:category forKey:identifier];
        ((void (*)(id, SEL, id))objc_msgSend)(self.center, get, ^(NSSet *existing)
        {
            dispatch_async(dispatch_get_main_queue(), ^
            {
                NSMutableSet *categories = [existing mutableCopy];
                for (id item in existing)
                {
                    NSString *key = OGNotificationObject(item, @"identifier");
                    if ([self.categories objectForKey:key] != nil || [self.removedCategories containsObject:key])
                        [categories removeObject:item];
                }
                [categories addObjectsFromArray:[self.categories allValues]];
                ((void (*)(id, SEL, id))objc_msgSend)(self.center, set, categories);
                [self.removedCategories removeAllObjects];
                completion();
            });
        });
        OGNotificationSetObject(content, @"setCategoryIdentifier:", identifier);
    }
    else
        completion();
}

- (void)receivedLocalNotification:(id)notification application:(UIApplication *)application
{
    NSDictionary *payload = OGNotificationPayload(notification);
    NSString *identifier = OGNotificationIdentifier(notification);
    if ([application respondsToSelector:@selector(applicationState)] && application.applicationState == UIApplicationStateActive)
    {
        OGPlayNotificationAlert(payload);
        if ([[payload objectForKey:@"heads_up"] boolValue])
            [self showBanner:identifier payload:payload];
    }
    else
        [self emit:identifier event:@"tap" payload:payload];
}

- (void)userNotificationCenter:(id)center didReceiveNotificationResponse:(id)response withCompletionHandler:(void (^)(void))completion
{
    id notification = OGNotificationObject(response, @"notification");
    id request = OGNotificationObject(notification, @"request");
    id content = OGNotificationObject(request, @"content");
    NSDictionary *payload = OGNotificationPayload(content);
    if (payload == nil)
    {
        SEL selector = _cmd;
        if ([self.previousDelegate respondsToSelector:selector])
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(self.previousDelegate, selector, center, response, completion);
        else
            completion();
        return;
    }
    NSString *action = OGNotificationObject(response, @"actionIdentifier");
    NSString *event = [action hasPrefix:@"onegram.action."] ? [@"action:" stringByAppendingString:[action substringFromIndex:15]] :
                      [action isEqualToString:@"com.apple.UNNotificationDismissActionIdentifier"] ? @"dismiss" : @"tap";
    [self emit:OGNotificationIdentifier(content) event:event payload:payload];
    completion();
}

- (void)userNotificationCenter:(id)center willPresentNotification:(id)notification withCompletionHandler:(void (^)(NSUInteger))completion
{
    id content = OGNotificationObject(OGNotificationObject(notification, @"request"), @"content");
    NSDictionary *payload = OGNotificationPayload(content);
    if (payload == nil)
    {
        if ([self.previousDelegate respondsToSelector:_cmd])
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(self.previousDelegate, _cmd, center, notification, completion);
        else
            completion(0);
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^
    {
        OGPlayNotificationAlert(payload);
        if ([[payload objectForKey:@"heads_up"] boolValue])
            [self showBanner:OGNotificationIdentifier(content) payload:payload];
    });
    completion(0);
}

- (void)cancelNotification:(NSString *)identifier
{
    [self.entries removeObjectForKey:identifier];
    if ([self.categories objectForKey:identifier] != nil)
    {
        [self.categories removeObjectForKey:identifier];
        [self.removedCategories addObject:identifier];
    }
    if ([self.bannerIdentifier isEqualToString:identifier])
        [self hideBanner];
    id local = [self.localNotifications objectForKey:identifier];
    UIApplication *application = [UIApplication sharedApplication];
    if (local != nil)
        OGNotificationSetObject(application, @"cancelLocalNotification:", local);
    for (id scheduled in OGNotificationObject(application, @"scheduledLocalNotifications"))
        if ([OGNotificationIdentifier(scheduled) isEqualToString:identifier])
            OGNotificationSetObject(application, @"cancelLocalNotification:", scheduled);
    [self.localNotifications removeObjectForKey:identifier];
    if (self.center != nil)
    {
        OGNotificationSetObject(self.center, @"removePendingNotificationRequestsWithIdentifiers:", @[identifier]);
        OGNotificationSetObject(self.center, @"removeDeliveredNotificationsWithIdentifiers:", @[identifier]);
    }
}

- (void)cancelPackage:(NSString *)package
{
    for (NSString *identifier in [self.entries allKeys])
        if ([[[self.entries objectForKey:identifier] objectForKey:@"package"] isEqualToString:package])
            [self cancelNotification:identifier];
    UIApplication *application = [UIApplication sharedApplication];
    for (id notification in OGNotificationObject(application, @"scheduledLocalNotifications"))
        if ([[OGNotificationPayload(notification) objectForKey:@"package"] isEqualToString:package])
            OGNotificationSetObject(application, @"cancelLocalNotification:", notification);
    if (self.center != nil)
    {
        for (NSString *selectorName in @[@"getPendingNotificationRequestsWithCompletionHandler:", @"getDeliveredNotificationsWithCompletionHandler:"])
        {
            SEL selector = NSSelectorFromString(selectorName);
            if (![self.center respondsToSelector:selector])
                continue;
            BOOL requests = [selectorName hasPrefix:@"getPending"];
            ((void (*)(id, SEL, id))objc_msgSend)(self.center, selector, ^(NSArray *items)
            {
                dispatch_async(dispatch_get_main_queue(), ^
                {
                    NSMutableArray *identifiers = [[NSMutableArray alloc] init];
                    for (id item in items)
                    {
                        id request = requests ? item : OGNotificationObject(item, @"request");
                        id content = OGNotificationObject(request, @"content");
                        NSString *identifier = OGNotificationObject(request, @"identifier");
                        if ([[OGNotificationPayload(content) objectForKey:@"package"] isEqualToString:package] && [self.entries objectForKey:identifier] == nil)
                            [identifiers addObject:identifier];
                    }
                    OGNotificationSetObject(self.center, requests ? @"removePendingNotificationRequestsWithIdentifiers:" : @"removeDeliveredNotificationsWithIdentifiers:", identifiers);
                });
            });
        }
    }
}

- (void)showBanner:(NSString *)identifier payload:(NSDictionary *)payload
{
    [self hideBanner];
    CGRect bounds = [UIScreen mainScreen].bounds;
    self.bannerWindow = [[UIWindow alloc] initWithFrame:CGRectMake(0.0, 0.0, bounds.size.width, 64.0)];
    self.bannerWindow.windowLevel = UIWindowLevelStatusBar + 1.0;
    self.bannerWindow.backgroundColor = [UIColor clearColor];
    self.bannerIdentifier = identifier;
    self.bannerPayload = payload;
    UIView *view;
    if ([UIView instancesRespondToSelector:NSSelectorFromString(@"addGestureRecognizer:")])
    {
        OGPluginMessageBanner *banner = [[OGPluginMessageBanner alloc] initWithFrame:self.bannerWindow.bounds];
        banner.notificationOwner = self;
        banner.titleText = [payload objectForKey:@"title"];
        banner.messageText = [payload objectForKey:@"body"];
        banner.firstName = [payload objectForKey:@"title"];
        banner.lastName = @"";
        [banner resetView];
        view = banner;
    }
    else
    {
        UIControl *banner = [[UIControl alloc] initWithFrame:self.bannerWindow.bounds];
        banner.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.8];
        [banner addTarget:self action:@selector(bannerTapped) forControlEvents:UIControlEventTouchUpInside];
        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12.0, 4.0, bounds.size.width - 48.0, 20.0)];
        title.backgroundColor = [UIColor clearColor];
        title.textColor = [UIColor whiteColor];
        title.font = [UIFont boldSystemFontOfSize:14.0];
        title.text = [payload objectForKey:@"title"];
        title.userInteractionEnabled = NO;
        [banner addSubview:title];
        UILabel *body = [[UILabel alloc] initWithFrame:CGRectMake(12.0, 24.0, bounds.size.width - 48.0, 36.0)];
        body.backgroundColor = [UIColor clearColor];
        body.textColor = [UIColor whiteColor];
        body.font = [UIFont systemFontOfSize:14.0];
        body.numberOfLines = 2;
        body.text = [payload objectForKey:@"body"];
        body.userInteractionEnabled = NO;
        [banner addSubview:body];
        UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
        close.frame = CGRectMake(bounds.size.width - 36.0, 0.0, 36.0, 64.0);
        [close setTitle:@"×" forState:UIControlStateNormal];
        [close addTarget:self action:@selector(bannerDismissed) forControlEvents:UIControlEventTouchUpInside];
        [banner addSubview:close];
        view = banner;
    }
    if ([self.bannerWindow respondsToSelector:NSSelectorFromString(@"setRootViewController:")])
    {
        self.bannerController = [[UIViewController alloc] init];
        self.bannerController.view = view;
        OGNotificationSetObject(self.bannerWindow, @"setRootViewController:", self.bannerController);
    }
    else
        [self.bannerWindow addSubview:view];
    self.bannerWindow.hidden = NO;
    CGRect frame = view.frame;
    view.frame = CGRectOffset(frame, 0.0, -64.0);
    [UIView beginAnimations:nil context:NULL];
    [UIView setAnimationDuration:0.2];
    view.frame = frame;
    [UIView commitAnimations];
    self.bannerTimer = [NSTimer scheduledTimerWithTimeInterval:5.0 target:self selector:@selector(hideBanner) userInfo:nil repeats:NO];
}

- (void)hideBanner
{
    [self.bannerTimer invalidate];
    self.bannerTimer = nil;
    self.bannerWindow.hidden = YES;
    self.bannerWindow = nil;
    self.bannerController = nil;
    self.bannerIdentifier = nil;
    self.bannerPayload = nil;
}

- (void)bannerTapped
{
    NSString *identifier = self.bannerIdentifier;
    NSDictionary *payload = self.bannerPayload;
    [self hideBanner];
    [self emit:identifier event:@"tap" payload:payload];
}

- (void)bannerDismissed
{
    NSString *identifier = self.bannerIdentifier;
    NSDictionary *payload = self.bannerPayload;
    [self hideBanner];
    [self emit:identifier event:@"dismiss" payload:payload];
}

@end
#endif
