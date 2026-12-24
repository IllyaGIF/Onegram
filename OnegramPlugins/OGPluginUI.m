#import "OGPluginUI.h"

#if OG_PLUGINS_AVAILABLE

#import "OGPythonBridge.h"
#import "OGPythonRuntime.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGHacks.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDocumentMediaAttachment.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGItemMenuSheetPreviewView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetButtonItemView.h"
#import "OGPluginMusicSpectrum.h"
#import "OGPluginChatListLoadPanel.h"
#import "OGPluginStyle.h"
#import "OGPluginMemberRights.h"
#import "../Telegraph/TGPresentation.h"

#include <pthread.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

NSString *const OGPluginUIPayloadCellKey = @"cell";
NSString *const OGPluginUIPayloadMessageKey = @"message";
NSString *const OGPluginUIPayloadMessageIdKey = @"messageId";
NSString *const OGPluginUIPayloadIndexKey = @"index";
NSString *const OGPluginUIPayloadCollapseKey = @"collapse";
NSString *const OGPluginUIPayloadFrameKey = @"frame";
NSString *const OGPluginUIPayloadHeightKey = @"height";
NSString *const OGPluginUIPayloadContentFrameKey = @"contentFrame";
NSString *const OGPluginUIPayloadFirstInChatKey = @"firstInChat";
NSString *const OGPluginUIPayloadLastInChatListKey = @"lastInChatList";

static volatile uint32_t OGPluginUIInterestMask = 0;
static char OGPluginUIChatListSurfaceHostKey;
static char OGPluginUIChatListSurfaceActionKey;
static char OGPluginUIChatListSurfaceIdentifierKey;
static char OGPluginUIChatListSurfaceDotKey;
static NSArray *OGPluginUIChatListSurfaceDescriptions = nil;
static NSHashTable *OGPluginUIChatListSurfaceHosts = nil;
static NSMutableDictionary *OGPluginUIHeights = nil;
static volatile int32_t OGPluginUIHeightCount = 0;
static pthread_mutex_t OGPluginUIHeightsLock = PTHREAD_MUTEX_INITIALIZER;
static char OGPluginUITrackedConversationKey;
static char OGPluginUIBindingKey;
static char OGPluginUIControllerEpochKey;
static char OGPluginUIDialogBindingKey;
static char OGPluginUIProfileBindingKey;
static char OGPluginUIHeaderBindingKey;
static char OGPluginUIHeaderClickKey;
static NSHashTable *OGPluginUIHeaderHosts = nil;
static char OGPluginUIInputTextKey;
static uint64_t OGPluginUIBindingSequence = 0;
static pthread_mutex_t OGPluginUIQueueLock = PTHREAD_MUTEX_INITIALIZER;
static NSMutableArray *OGPluginUIOrderedEvents = nil;
static NSMutableArray *OGPluginUIBindEvents = nil;
static bool OGPluginUIQueueScheduled = false;
static NSMutableDictionary *OGPluginUIStateCache = nil;
static NSMutableDictionary *OGPluginUITranslations = nil;
static const NSTimeInterval OGPluginUIDecisionTimeout = 2.0;
static const NSTimeInterval OGPluginUITranslationTimeout = 30.0;
NSString *const OGPluginUIServiceMessageDidChangeNotification = @"OGPluginUIServiceMessageDidChangeNotification";
static pthread_mutex_t OGPluginUIServiceLock = PTHREAD_MUTEX_INITIALIZER;
static NSArray *OGPluginUIServiceRegistrations = nil;
static NSMutableDictionary *OGPluginUIServiceCache = nil;
static NSUInteger OGPluginUIServiceGeneration = 0;

typedef NS_ENUM(NSUInteger, OGPluginUISynchronousKind)
{
    OGPluginUISynchronousKindMessageCell = 0,
    OGPluginUISynchronousKindConversation = 1,
    OGPluginUISynchronousKindProfile = 2,
    OGPluginUISynchronousKindSettings = 3,
    OGPluginUISynchronousKindDialogs = 4,
    OGPluginUISynchronousKindChatHeader = 5,
    OGPluginUISynchronousKindCount = 6
};

enum
{
    OGPluginUISynchronousWindow = 9
};

typedef struct
{
    CFTimeInterval samples[OGPluginUISynchronousWindow];
    NSUInteger count;
    NSUInteger next;
    uint32_t revision;
    bool suspended;
} OGPluginUISynchronousTiming;

static const CFTimeInterval OGPluginUISynchronousBudgets[OGPluginUISynchronousKindCount] = { 0.008, 0.05, 0.05, 0.05, 0.05, 0.008 };
static const char *const OGPluginUISynchronousNames[OGPluginUISynchronousKindCount] = { "message_cell", "conversation", "profile", "settings", "dialogs", "chat_header" };
static const OGPluginUIInterest OGPluginUISynchronousInterests[OGPluginUISynchronousKindCount] = { OGPluginUIInterestMessageCells, OGPluginUIInterestConversation, OGPluginUIInterestProfile, OGPluginUIInterestSettings, OGPluginUIInterestDialogs, OGPluginUIInterestChatHeader };
static volatile uint32_t OGPluginUISynchronousMask = 0;
static volatile uint32_t OGPluginUISynchronousRevisions[OGPluginUISynchronousKindCount];
static OGPluginUISynchronousTiming OGPluginUISynchronousTimings[OGPluginUISynchronousKindCount];
static NSUInteger OGPluginUISynchronousDepth = 0;

@interface OGPluginSDKDecoration : NSObject

+ (UIView *)sceneViewWithDescription:(NSDictionary *)description;
+ (void)resetMessage:(UIView *)cell controller:(UIViewController *)controller;
+ (void)baseMessageStateDidChange:(UIView *)cell controller:(UIViewController *)controller;
+ (void)resetDialog:(UIView *)cell;
+ (void)resetProfile:(UIViewController *)controller;
+ (void)installDialogBindings;

@end

@interface OGPluginUIWeakReference : NSObject

@property (nonatomic, weak) id value;

@end

@implementation OGPluginUIWeakReference

@end

@interface OGPluginUIFrameInvalidator : NSObject

@property (nonatomic, strong) NSHashTable *controllers;
@property (nonatomic, strong) CADisplayLink *link;

+ (instancetype)shared;
- (void)invalidateController:(UIViewController<OGPluginUIConversationHost> *)controller;
- (void)flush:(CADisplayLink *)link;

@end

@implementation OGPluginUIFrameInvalidator

+ (instancetype)shared
{
    static OGPluginUIFrameInvalidator *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[OGPluginUIFrameInvalidator alloc] init]; });
    return instance;
}

- (void)invalidateController:(UIViewController<OGPluginUIConversationHost> *)controller
{
    if (controller == nil)
        return;
    if (_controllers == nil)
        _controllers = TGWeakObjectHashTable();
    [_controllers addObject:controller];
    if (_link == nil)
    {
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(flush:)];
        [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    _link.paused = false;
}

- (void)flush:(CADisplayLink *)link
{
    link.paused = true;
    NSArray *controllers = [_controllers allObjects];
    [_controllers removeAllObjects];
    for (UIViewController<OGPluginUIConversationHost> *controller in controllers)
        [controller pluginUIInvalidateItemLayout];
}

@end

static NSString *OGPluginUIPhaseName(OGPluginUIConversationPhase phase)
{
    switch (phase)
    {
        case OGPluginUIConversationPhaseCreate:
            return @"create";
        case OGPluginUIConversationPhaseResume:
            return @"resume";
        case OGPluginUIConversationPhaseVisible:
            return @"visible";
        case OGPluginUIConversationPhasePause:
            return @"pause";
        case OGPluginUIConversationPhaseHidden:
            return @"hidden";
        case OGPluginUIConversationPhaseDestroy:
            return @"destroy";
    }
    return nil;
}

static NSString *OGPluginUIHeightKey(int64_t peerId, int32_t messageId)
{
    return [[NSString alloc] initWithFormat:@"%lld:%d", (long long)peerId, (int)messageId];
}

static bool OGPluginUISetHeight(int64_t peerId, int32_t messageId, CGFloat height)
{
    NSString *key = OGPluginUIHeightKey(peerId, messageId);
    bool changed = false;
    pthread_mutex_lock(&OGPluginUIHeightsLock);
    if (OGPluginUIHeights == nil)
        OGPluginUIHeights = [[NSMutableDictionary alloc] init];
    NSNumber *previous = OGPluginUIHeights[key];
    if (height < 0.0f)
    {
        if (previous != nil)
        {
            [OGPluginUIHeights removeObjectForKey:key];
            changed = true;
        }
    }
    else if (previous == nil || ABS([previous doubleValue] - height) > 0.5)
    {
        OGPluginUIHeights[key] = @(height);
        changed = true;
    }
    OGPluginUIHeightCount = (int32_t)OGPluginUIHeights.count;
    pthread_mutex_unlock(&OGPluginUIHeightsLock);
    __sync_synchronize();
    return changed;
}

static void OGPluginUIClearHeights(int64_t peerId)
{
    NSString *prefix = [[NSString alloc] initWithFormat:@"%lld:", (long long)peerId];
    pthread_mutex_lock(&OGPluginUIHeightsLock);
    NSMutableArray *keys = [[NSMutableArray alloc] init];
    for (NSString *key in OGPluginUIHeights)
    {
        if ([key hasPrefix:prefix])
            [keys addObject:key];
    }
    [OGPluginUIHeights removeObjectsForKeys:keys];
    OGPluginUIHeightCount = (int32_t)OGPluginUIHeights.count;
    pthread_mutex_unlock(&OGPluginUIHeightsLock);
    __sync_synchronize();
}

bool OGPluginUIMessageHeight(int64_t peerId, int32_t messageId, CGFloat *height)
{
    __sync_synchronize();
    if (OGPluginUIHeightCount == 0)
        return false;
    NSString *key = OGPluginUIHeightKey(peerId, messageId);
    pthread_mutex_lock(&OGPluginUIHeightsLock);
    NSNumber *value = OGPluginUIHeights[key];
    pthread_mutex_unlock(&OGPluginUIHeightsLock);
    if (value == nil)
        return false;
    if (height != NULL)
        *height = (CGFloat)[value doubleValue];
    return true;
}

bool OGPluginUIWants(OGPluginUIInterest interest)
{
    __sync_synchronize();
    return (OGPluginUIInterestMask & interest) != 0 && OGPythonRuntimeIsRunning();
}

bool OGPluginUIConversationsEnabled(void)
{
    return OGPluginUIWants(OGPluginUIInterestConversation);
}

static id OGPluginUIDispatch(const char *kind, NSDictionary *payload)
{
    if (!OGPythonRuntimeIsRunning())
        return nil;
    id value = nil;
    @autoreleasepool
    {
        PyObject *result = OGPythonCallHandler("ui_event", Py_BuildValue("(sN)", kind, OGPythonFromFoundation(payload)));
        value = result != NULL ? OGPythonToFoundation(result) : nil;
        Py_XDECREF(result);
    }
    return value;
}

static void OGPluginUIQueueDrain(void)
{
    for (NSUInteger batch = 0; batch < 8; batch++)
    {
        @autoreleasepool
        {
            NSDictionary *item = nil;
            pthread_mutex_lock(&OGPluginUIQueueLock);
            if (OGPluginUIOrderedEvents.count != 0)
            {
                item = OGPluginUIOrderedEvents[0];
                [OGPluginUIOrderedEvents removeObjectAtIndex:0];
            }
            else if (OGPluginUIBindEvents.count != 0)
            {
                item = [OGPluginUIBindEvents lastObject];
                [OGPluginUIBindEvents removeLastObject];
            }
            else
                OGPluginUIQueueScheduled = false;
            pthread_mutex_unlock(&OGPluginUIQueueLock);
            if (item == nil)
                return;
            NSMutableDictionary *payload = [item[@"payload"] mutableCopy];
            OGPluginUIWeakReference *controllerReference = item[@"controllerReference"];
            OGPluginUIWeakReference *cellReference = item[@"cellReference"];
            if (controllerReference != nil)
            {
                id controller = controllerReference.value;
                if (controller == nil)
                    continue;
                payload[@"controller"] = controller;
            }
            if (cellReference != nil)
            {
                id cell = cellReference.value;
                if (cell == nil)
                    continue;
                payload[OGPluginUIPayloadCellKey] = cell;
            }
            NSString *kind = item[@"kind"];
            id result = OGPluginUIDispatch(kind.UTF8String, payload);
            void (^completion)(id) = item[@"completion"];
            dispatch_async(dispatch_get_main_queue(), ^
            {
                [payload removeAllObjects];
                if (completion != nil)
                    completion(result);
            });
        }
    }
    [[OGPythonRuntime sharedRuntime] performBlock:^{ OGPluginUIQueueDrain(); }];
}

static void OGPluginUIQueueEvent(NSString *kind, NSDictionary *payload, bool prioritized, void (^completion)(id))
{
    if (!OGPythonRuntimeIsRunning())
    {
        if (completion != nil)
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil); });
        return;
    }
    NSMutableDictionary *event = [payload mutableCopy];
    NSMutableDictionary *item = [[NSMutableDictionary alloc] initWithObjectsAndKeys:kind, @"kind", nil];
    id controller = event[@"controller"];
    if (controller != nil)
    {
        OGPluginUIWeakReference *reference = [[OGPluginUIWeakReference alloc] init];
        reference.value = controller;
        item[@"controllerReference"] = reference;
        [event removeObjectForKey:@"controller"];
    }
    id cell = event[OGPluginUIPayloadCellKey];
    if (cell != nil)
    {
        OGPluginUIWeakReference *reference = [[OGPluginUIWeakReference alloc] init];
        reference.value = cell;
        item[@"cellReference"] = reference;
        [event removeObjectForKey:OGPluginUIPayloadCellKey];
    }
    item[@"payload"] = event;
    if (completion != nil)
        item[@"completion"] = [completion copy];
    pthread_mutex_lock(&OGPluginUIQueueLock);
    if (OGPluginUIOrderedEvents == nil)
    {
        OGPluginUIOrderedEvents = [[NSMutableArray alloc] init];
        OGPluginUIBindEvents = [[NSMutableArray alloc] init];
    }
    [(prioritized ? OGPluginUIBindEvents : OGPluginUIOrderedEvents) addObject:item];
    bool schedule = !OGPluginUIQueueScheduled;
    OGPluginUIQueueScheduled = true;
    pthread_mutex_unlock(&OGPluginUIQueueLock);
    if (schedule)
        [[OGPythonRuntime sharedRuntime] performBlock:^{ OGPluginUIQueueDrain(); }];
}

static bool OGPluginUIQueueHasOrderedEvent(id controller, id cell)
{
    bool pending = false;
    pthread_mutex_lock(&OGPluginUIQueueLock);
    for (NSDictionary *item in OGPluginUIOrderedEvents)
    {
        OGPluginUIWeakReference *controllerReference = item[@"controllerReference"];
        OGPluginUIWeakReference *cellReference = item[@"cellReference"];
        if ((controller != nil && controllerReference.value == controller) || (cell != nil && cellReference.value == cell))
        {
            pending = true;
            break;
        }
    }
    pthread_mutex_unlock(&OGPluginUIQueueLock);
    return pending;
}

static OGPluginUISynchronousTiming *OGPluginUISynchronousCurrentTiming(OGPluginUISynchronousKind kind)
{
    OGPluginUISynchronousTiming *timing = &OGPluginUISynchronousTimings[kind];
    uint32_t revision = __sync_fetch_and_add(&OGPluginUISynchronousRevisions[kind], 0);
    if (timing->revision != revision)
    {
        timing->count = 0;
        timing->next = 0;
        timing->suspended = false;
        timing->revision = revision;
    }
    return timing;
}

static void OGPluginUISynchronousRecord(OGPluginUISynchronousKind kind, uint32_t revision, CFTimeInterval duration)
{
    OGPluginUISynchronousTiming *timing = OGPluginUISynchronousCurrentTiming(kind);
    if (timing->revision != revision || timing->suspended)
        return;
    timing->samples[timing->next] = duration;
    timing->next = (timing->next + 1) % OGPluginUISynchronousWindow;
    if (timing->count < OGPluginUISynchronousWindow)
        timing->count++;
    if (timing->count < OGPluginUISynchronousWindow)
        return;
    CFTimeInterval sorted[OGPluginUISynchronousWindow];
    for (NSUInteger index = 0; index < OGPluginUISynchronousWindow; index++)
    {
        CFTimeInterval value = timing->samples[index];
        NSUInteger position = index;
        while (position > 0 && sorted[position - 1] > value)
        {
            sorted[position] = sorted[position - 1];
            position--;
        }
        sorted[position] = value;
    }
    CFTimeInterval median = sorted[OGPluginUISynchronousWindow / 2];
    if (median <= OGPluginUISynchronousBudgets[kind])
        return;
    timing->suspended = true;
    OGPythonLog(6, @"pysdk", [NSString stringWithFormat:@"Synchronous %s hooks took a median of %.2f ms over the budget of %.1f ms; they run asynchronously until the hooks change", OGPluginUISynchronousNames[kind], median * 1000.0, OGPluginUISynchronousBudgets[kind] * 1000.0]);
}

static bool OGPluginUIPerformSynchronously(OGPluginUISynchronousKind kind, NSDictionary *payload, void (^completion)(id))
{
    if (![NSThread isMainThread] || OGPluginUISynchronousDepth != 0 || !OGPythonRuntimeIsRunning())
        return false;
    __sync_synchronize();
    if ((OGPluginUISynchronousMask & OGPluginUISynchronousInterests[kind]) == 0)
        return false;
    OGPluginUISynchronousTiming *timing = OGPluginUISynchronousCurrentTiming(kind);
    if (timing->suspended || OGPythonRuntimeHasQueuedWork() || OGPluginUIQueueHasOrderedEvent(payload[@"controller"], payload[OGPluginUIPayloadCellKey]))
        return false;
    uint32_t revision = timing->revision;
    const char *name = OGPluginUISynchronousNames[kind];
    OGPluginUISynchronousDepth++;
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    int state = OGPythonRuntimeEnterKind(name);
    id result = OGPluginUIDispatch(name, payload);
    OGPythonRuntimeLeave(state);
    CFTimeInterval duration = CFAbsoluteTimeGetCurrent() - started;
    OGPluginUISynchronousDepth--;
    OGPluginUISynchronousRecord(kind, revision, duration);
    if (completion != nil)
        completion(result);
    return true;
}

@interface OGPluginUIChatListSurfaceHost : NSObject

@property (nonatomic, weak) UIViewController *controller;
@property (nonatomic, weak) UITableView *tableView;
@property (nonatomic, strong) UIBarButtonItem *headerItem;
@property (nonatomic, strong) UIButton *bellButton;
@property (nonatomic, copy) NSString *bellIdentifier;
@property (nonatomic, copy) NSString *bellDock;
@property (nonatomic, strong) OGPluginChatListLoadPanel *loadPanel;
@property (nonatomic, copy) NSString *loadIdentifier;
@property (nonatomic, assign) CGRect pillDragFrame;
@property (nonatomic, assign) BOOL visible;

- (void)refresh;
- (NSArray *)rightBarItems:(NSArray *)original;
- (void)activate:(id)sender;
- (void)moveBell:(UILongPressGestureRecognizer *)recognizer;
- (void)refreshLoad;
- (void)reorderPill:(UILongPressGestureRecognizer *)recognizer;

@end

static OGPluginUIChatListSurfaceHost *OGPluginUIChatListSurfaceHostFor(UIViewController *controller, bool create)
{
    OGPluginUIChatListSurfaceHost *host = objc_getAssociatedObject(controller, &OGPluginUIChatListSurfaceHostKey);
    if (host == nil && create)
    {
        host = [[OGPluginUIChatListSurfaceHost alloc] init];
        host.controller = controller;
        host.visible = YES;
        objc_setAssociatedObject(controller, &OGPluginUIChatListSurfaceHostKey, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (OGPluginUIChatListSurfaceHosts == nil)
            OGPluginUIChatListSurfaceHosts = TGWeakObjectHashTable();
        [OGPluginUIChatListSurfaceHosts addObject:host];
    }
    return host;
}

static NSDictionary *OGPluginUIChatListSurface(NSString *kind)
{
    if (!OGPluginUIWants(OGPluginUIInterestSDKChatListSurfaces))
        return nil;
    for (NSDictionary *item in OGPluginUIChatListSurfaceDescriptions)
        if ([item isKindOfClass:[NSDictionary class]] && [item[@"kind"] isEqualToString:kind])
            return item;
    return nil;
}

static UIButton *OGPluginUIChatListActionButton(OGPluginUIChatListSurfaceHost *host, NSString *identifier, NSString *action, NSString *title)
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont boldSystemFontOfSize:13.0f];
    button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [OGPluginStyle applyActionStyleToButton:button];
    button.layer.cornerRadius = [OGPluginStyle noticeCornerRadius];
    objc_setAssociatedObject(button, &OGPluginUIChatListSurfaceIdentifierKey, identifier, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(button, &OGPluginUIChatListSurfaceActionKey, action, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [button addTarget:host action:@selector(activate:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

static UIColor *OGPluginUIChatListPillColor(NSNumber *number)
{
    NSUInteger rgb = [number unsignedIntegerValue] & 0xffffff;
    return [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0f green:((rgb >> 8) & 255) / 255.0f blue:(rgb & 255) / 255.0f alpha:1.0f];
}

@implementation OGPluginUIChatListSurfaceHost

- (void)refreshLoad
{
    UIViewController *controller = self.controller;
    NSDictionary *info = OGPluginUIChatListSurface(@"load");
    if (info == nil || self.tableView == nil || controller == nil)
    {
        [self.loadPanel setActive:NO tableView:nil];
        [self.loadPanel removeFromSuperview];
        self.loadPanel = nil;
        self.loadIdentifier = nil;
        return;
    }
    NSString *identifier = info[@"id"];
    if (self.loadPanel == nil || ![self.loadIdentifier isEqualToString:identifier])
    {
        [self.loadPanel setActive:NO tableView:nil];
        [self.loadPanel removeFromSuperview];
        NSString *surfaceId = [identifier copy];
        OGPluginChatListLoadPanel *panel = [[OGPluginChatListLoadPanel alloc] initWithTitle:info[@"title"] labels:info[@"labels"] action:^(NSString *action) {
            if (surfaceId.length != 0 && OGPluginUIWants(OGPluginUIInterestSDKChatListSurfaces))
                OGPluginUIQueueEvent(@"sdk_chat_list_action", @{ @"id": surfaceId, @"action": action }, false, nil);
        }];
        CGFloat width = MAX(180.0f, MIN(340.0f, controller.view.bounds.size.width - 24.0f));
        panel.frame = CGRectMake(12, 12, width, 244);
        self.loadPanel = panel;
        self.loadIdentifier = surfaceId;
    }
    [self.loadPanel updateTitle:info[@"title"] labels:info[@"labels"]];
    self.loadPanel.hidden = !self.visible;
    if (self.loadPanel.superview != controller.view)
        [controller.view addSubview:self.loadPanel];
    [self.loadPanel setActive:self.visible tableView:self.tableView];
}

- (void)activate:(id)sender
{
    NSString *identifier = objc_getAssociatedObject(sender, &OGPluginUIChatListSurfaceIdentifierKey);
    NSString *action = objc_getAssociatedObject(sender, &OGPluginUIChatListSurfaceActionKey);
    if (identifier.length == 0 || action.length == 0 || !OGPluginUIWants(OGPluginUIInterestSDKChatListSurfaces))
        return;
    OGPluginUIQueueEvent(@"sdk_chat_list_action", @{ @"id": identifier, @"action": action }, false, nil);
}

- (void)positionBell
{
    UIView *container = self.controller.view;
    UIButton *button = self.bellButton;
    if (container == nil || button == nil)
        return;
    CGFloat width = container.bounds.size.width;
    CGFloat height = container.bounds.size.height;
    CGFloat inset = 8.0f;
    BOOL left = [self.bellDock isEqualToString:@"folders_left"] || [self.bellDock isEqualToString:@"fab_left"];
    BOOL fab = [self.bellDock hasPrefix:@"fab_"];
    CGFloat x = left ? inset : MAX(inset, width - 48.0f - inset);
    CGFloat row = MIN(MAX(inset, CGRectGetMinY(self.tableView.frame) + 8.0f), MAX(inset, height - 56.0f));
    CGFloat y = fab ? ([self.bellDock isEqualToString:@"fab_left"] ? height - 64.0f : height - 126.0f) : row;
    y = MAX(inset, MIN(MAX(inset, height - 56.0f), y));
    button.frame = CGRectMake(x, y, 48.0f, 48.0f);
}

- (void)moveBell:(UILongPressGestureRecognizer *)recognizer
{
    UIButton *button = self.bellButton;
    UIView *container = self.controller.view;
    if (button == nil || container == nil)
        return;
    if (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged)
    {
        CGPoint center = [recognizer locationInView:container];
        center.x = MAX(24.0f, MIN(container.bounds.size.width - 24.0f, center.x));
        center.y = MAX(24.0f, MIN(container.bounds.size.height - 24.0f, center.y));
        button.center = center;
        button.transform = CGAffineTransformMakeScale(1.08f, 1.08f);
    }
    else if (recognizer.state == UIGestureRecognizerStateEnded || recognizer.state == UIGestureRecognizerStateCancelled)
    {
        if (recognizer.state == UIGestureRecognizerStateCancelled)
        {
            button.transform = CGAffineTransformIdentity;
            [self positionBell];
            return;
        }
        CGFloat width = container.bounds.size.width;
        CGFloat height = container.bounds.size.height;
        CGFloat row = MIN(MAX(8.0f, CGRectGetMinY(self.tableView.frame) + 8.0f), MAX(8.0f, height - 56.0f));
        CGFloat x[4] = {MAX(8.0f, width - 56.0f), 8.0f, MAX(8.0f, width - 56.0f), 8.0f};
        CGFloat y[4] = {row, row, MAX(8.0f, height - 126.0f), MAX(8.0f, height - 64.0f)};
        CGFloat smallest = CGFLOAT_MAX;
        NSUInteger nearest = 0;
        for (NSUInteger index = 0; index < 4; index++)
        {
            CGFloat dx = button.center.x - (x[index] + 24.0f);
            CGFloat dy = button.center.y - (y[index] + 24.0f);
            CGFloat distance = dx * dx + dy * dy;
            if (distance < smallest)
            {
                smallest = distance;
                nearest = index;
            }
        }
        self.bellDock = (@[@"folders_right", @"folders_left", @"fab_above", @"fab_left"])[nearest];
        [UIView animateWithDuration:0.18 animations:^{
            button.transform = CGAffineTransformIdentity;
            [self positionBell];
        }];
        if (self.bellIdentifier.length != 0 && OGPluginUIWants(OGPluginUIInterestSDKChatListSurfaces))
            OGPluginUIQueueEvent(@"sdk_chat_list_action", @{ @"id": self.bellIdentifier, @"action": @"move", @"dock": self.bellDock }, false, nil);
    }
}

- (void)reorderPill:(UILongPressGestureRecognizer *)recognizer
{
    UIView *button = recognizer.view;
    UIView *strip = button.superview;
    if (button == nil || strip == nil)
        return;
    if (recognizer.state == UIGestureRecognizerStateBegan)
    {
        self.pillDragFrame = button.frame;
        [strip bringSubviewToFront:button];
        button.transform = CGAffineTransformMakeScale(1.06f, 1.06f);
        return;
    }
    if (recognizer.state == UIGestureRecognizerStateChanged)
    {
        CGFloat half = CGRectGetWidth(self.pillDragFrame) / 2.0f;
        CGFloat x = [recognizer locationInView:strip].x;
        CGFloat limit = MAX(half, [strip isKindOfClass:[UIScrollView class]] ? ((UIScrollView *)strip).contentSize.width - half : CGRectGetWidth(strip.bounds) - half);
        button.center = CGPointMake(MAX(half, MIN(limit, x)), CGRectGetMidY(self.pillDragFrame));
        return;
    }
    if (recognizer.state != UIGestureRecognizerStateEnded && recognizer.state != UIGestureRecognizerStateCancelled)
        return;
    CGFloat center = button.center.x;
    CGRect home = self.pillDragFrame;
    [UIView animateWithDuration:0.18 animations:^{
        button.transform = CGAffineTransformIdentity;
        button.frame = home;
    }];
    if (recognizer.state == UIGestureRecognizerStateCancelled)
        return;
    NSString *identifier = objc_getAssociatedObject(button, &OGPluginUIChatListSurfaceIdentifierKey);
    NSString *action = objc_getAssociatedObject(button, &OGPluginUIChatListSurfaceActionKey);
    if (identifier.length == 0 || ![action hasPrefix:@"pill:"] || action.length <= 5 || !OGPluginUIWants(OGPluginUIInterestSDKChatListSurfaces))
        return;
    NSUInteger index = 0;
    for (UIView *other in strip.subviews)
        if (other != button && [other isKindOfClass:[UIButton class]] && CGRectGetMidX(other.frame) < center)
            index++;
    NSString *order = [NSString stringWithFormat:@"order:%@:%lu", [action substringFromIndex:5], (unsigned long)index];
    OGPluginUIQueueEvent(@"sdk_chat_list_action", @{ @"id": identifier, @"action": order }, false, nil);
}

- (void)refresh
{
    UIViewController *controller = self.controller;
    if (controller == nil)
        return;
    NSDictionary *bell = OGPluginUIChatListSurface(@"bell");
    if (bell == nil || self.tableView == nil)
    {
        [self.bellButton removeFromSuperview];
        self.bellButton = nil;
        self.bellIdentifier = nil;
        [self refreshLoad];
        return;
    }
    NSString *identifier = bell[@"id"];
    if (self.bellButton == nil || ![self.bellIdentifier isEqualToString:identifier])
    {
        [self.bellButton removeFromSuperview];
        self.bellButton = OGPluginUIChatListActionButton(self, identifier, @"tap", @"🔔");
        self.bellButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
        UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(moveBell:)];
        longPress.minimumPressDuration = 0.4;
        [self.bellButton addGestureRecognizer:longPress];
        self.bellIdentifier = identifier;
    }
    self.bellDock = bell[@"dock"];
    self.bellButton.accessibilityLabel = bell[@"title"];
    NSUInteger badge = [bell[@"badge"] unsignedIntegerValue];
    [self.bellButton setTitle:@"🔔" forState:UIControlStateNormal];
    UIView *dot = objc_getAssociatedObject(self.bellButton, &OGPluginUIChatListSurfaceDotKey);
    if (dot == nil)
    {
        dot = [[UIView alloc] initWithFrame:CGRectMake(34, 9, 9, 9)];
        dot.backgroundColor = TGPresentation.current.pallete.tabBadgeColor;
        dot.layer.cornerRadius = 4.5f;
        dot.userInteractionEnabled = NO;
        [self.bellButton addSubview:dot];
        objc_setAssociatedObject(self.bellButton, &OGPluginUIChatListSurfaceDotKey, dot, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    dot.hidden = badge == 0;
    [self positionBell];
    self.bellButton.hidden = !self.visible;
    if (self.bellButton.superview != controller.view)
        [controller.view addSubview:self.bellButton];
    [self refreshLoad];
}

- (NSArray *)rightBarItems:(NSArray *)original
{
    NSDictionary *header = OGPluginUIChatListSurface(@"header");
    NSMutableArray *items = [original mutableCopy];
    if (items == nil)
        items = [[NSMutableArray alloc] init];
    if (header != nil)
    {
        NSString *identifier = header[@"id"];
        NSString *title = header[@"title"];
        if (title.length == 0)
            title = @"🔔";
        if (self.headerItem == nil || ![objc_getAssociatedObject(self.headerItem, &OGPluginUIChatListSurfaceIdentifierKey) isEqualToString:identifier])
        {
            self.headerItem = [[UIBarButtonItem alloc] initWithTitle:title style:UIBarButtonItemStylePlain target:self action:@selector(activate:)];
            objc_setAssociatedObject(self.headerItem, &OGPluginUIChatListSurfaceIdentifierKey, identifier, OBJC_ASSOCIATION_COPY_NONATOMIC);
            objc_setAssociatedObject(self.headerItem, &OGPluginUIChatListSurfaceActionKey, @"tap", OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
        else
            self.headerItem.title = title;
        [items addObject:self.headerItem];
    }
    else
        self.headerItem = nil;
    return items;
}

@end

void OGPluginUIChatListSurfacesUpdate(UIViewController *controller, UITableView *tableView)
{
    if (controller == nil || ![NSThread isMainThread])
        return;
    OGPluginUIChatListSurfaceHost *host = OGPluginUIChatListSurfaceHostFor(controller, true);
    host.tableView = tableView;
    [host refresh];
}

NSArray *OGPluginUIChatListSurfacesRightBarItems(UIViewController *controller, NSArray *original)
{
    if (controller == nil || ![NSThread isMainThread])
        return original;
    return [OGPluginUIChatListSurfaceHostFor(controller, true) rightBarItems:original];
}

void OGPluginUIChatListSurfacesVisibility(UIViewController *controller, BOOL visible)
{
    if (controller == nil || ![NSThread isMainThread])
        return;
    OGPluginUIChatListSurfaceHost *host = OGPluginUIChatListSurfaceHostFor(controller, false);
    if (host == nil)
        return;
    host.visible = visible;
    host.bellButton.hidden = !visible;
    host.loadPanel.hidden = !visible;
    [host.loadPanel setActive:visible tableView:host.tableView];
}

CGFloat OGPluginUIChatListSurfacesSectionHeight(UIViewController *controller)
{
    if (controller == nil || !OGPluginUIWants(OGPluginUIInterestSDKChatListSurfaces))
        return 0.0f;
    return (OGPluginUIChatListSurface(@"promo") != nil ? 78.0f : 0.0f) +
           (OGPluginUIChatListSurface(@"pills") != nil ? 46.0f : 0.0f);
}

UIView *OGPluginUIChatListSurfacesSectionView(UIViewController *controller, UIView *original, CGFloat originalHeight, CGFloat width)
{
    CGFloat extra = OGPluginUIChatListSurfacesSectionHeight(controller);
    if (extra <= 0.0f)
        return original;
    OGPluginUIChatListSurfaceHost *host = OGPluginUIChatListSurfaceHostFor(controller, true);
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, extra + originalHeight)];
    container.backgroundColor = [UIColor clearColor];
    CGFloat offset = 0.0f;
    NSDictionary *promo = OGPluginUIChatListSurface(@"promo");
    if (promo != nil)
    {
        UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(8, 5, MAX(80.0f, width - 16), 68)];
        TGPresentationPallete *pallete = TGPresentation.current.pallete;
        panel.backgroundColor = pallete.dialogPinnedBackgroundColor ?: pallete.sectionHeaderBackgroundColor;
        panel.layer.cornerRadius = [OGPluginStyle noticeCornerRadius];
        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 7, MAX(40.0f, width - 90), 22)];
        title.text = promo[@"title"];
        title.font = [UIFont boldSystemFontOfSize:15];
        title.textColor = pallete.dialogTitleColor;
        title.backgroundColor = [UIColor clearColor];
        [panel addSubview:title];
        UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(12, 30, MAX(40.0f, width - 90), 30)];
        subtitle.text = promo[@"subtitle"];
        subtitle.font = [UIFont systemFontOfSize:12];
        subtitle.textColor = pallete.dialogTextColor;
        subtitle.numberOfLines = 2;
        subtitle.backgroundColor = [UIColor clearColor];
        [panel addSubview:subtitle];
        UIButton *tap = OGPluginUIChatListActionButton(host, promo[@"id"], @"tap", @"");
        tap.backgroundColor = [UIColor clearColor];
        tap.frame = CGRectMake(0, 0, panel.bounds.size.width - 44, panel.bounds.size.height);
        [panel addSubview:tap];
        UIButton *close = OGPluginUIChatListActionButton(host, promo[@"id"], @"close", @"×");
        close.frame = CGRectMake(panel.bounds.size.width - 42, 15, 30, 30);
        [panel addSubview:close];
        [container addSubview:panel];
        offset += 78.0f;
    }
    NSDictionary *pills = OGPluginUIChatListSurface(@"pills");
    if (pills != nil)
    {
        UIScrollView *strip = [[UIScrollView alloc] initWithFrame:CGRectMake(0, offset, width, 46)];
        strip.showsHorizontalScrollIndicator = NO;
        CGFloat x = 10;
        for (NSDictionary *item in pills[@"items"])
        {
            NSString *title = item[@"title"];
            NSString *icon = item[@"icon"];
            NSString *caption = icon.length != 0 ? [NSString stringWithFormat:@"%@  %@", icon, title] : title;
            CGFloat itemWidth = MIN(220.0f, MAX(80.0f, caption.length * 7.5f + 24.0f));
            UIButton *button = OGPluginUIChatListActionButton(host, pills[@"id"], [@"pill:" stringByAppendingString:item[@"id"]], caption);
            button.frame = CGRectMake(x, 8, itemWidth, 28);
            button.layer.cornerRadius = 14;
            UILongPressGestureRecognizer *reorder = [[UILongPressGestureRecognizer alloc] initWithTarget:host action:@selector(reorderPill:)];
            reorder.minimumPressDuration = 0.4;
            [button addGestureRecognizer:reorder];
            NSArray *colors = item[@"colors"];
            if ([colors isKindOfClass:[NSArray class]] && colors.count == 2 &&
                [colors[0] isKindOfClass:[NSNumber class]] && [colors[1] isKindOfClass:[NSNumber class]])
            {
                UIColor *first = OGPluginUIChatListPillColor(colors[0]);
                UIColor *second = OGPluginUIChatListPillColor(colors[1]);
                CAGradientLayer *gradient = [CAGradientLayer layer];
                gradient.frame = button.bounds;
                gradient.colors = @[(__bridge id)first.CGColor, (__bridge id)second.CGColor];
                gradient.startPoint = CGPointMake(0, 0.5f);
                gradient.endPoint = CGPointMake(1, 0.5f);
                [button.layer insertSublayer:gradient atIndex:0];
                button.backgroundColor = [UIColor clearColor];
                [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
                button.layer.masksToBounds = YES;
            }
            [strip addSubview:button];
            x += itemWidth + 8;
        }
        strip.contentSize = CGSizeMake(x, 46);
        [container addSubview:strip];
        offset += 46.0f;
    }
    if (original != nil && originalHeight > 0)
    {
        original.frame = CGRectMake(0, offset, width, originalHeight);
        [container addSubview:original];
    }
    return container;
}

void OGPluginUIEmitCanvasEvent(NSDictionary *payload)
{
    if (payload != nil)
        OGPluginUIQueueEvent(@"sdk_canvas", payload, false, nil);
}

void OGPluginUIPlayerTrackChanged(NSString *key, NSString *title, NSString *artist, NSTimeInterval duration, bool voice)
{
    if (!OGPluginUIWants(OGPluginUIInterestSDKPlayer))
        return;
    OGPluginUIQueueEvent(@"sdk_player", @{ @"key": key ?: @"", @"title": title ?: @"", @"artist": artist ?: @"", @"duration": @(duration), @"voice": @(voice) }, false, nil);
}

void OGPluginUIPlayerTrackChangedWithAudio(NSString *key, NSString *title, NSString *artist, NSTimeInterval duration, bool voice, NSString *audioPath)
{
    if (!OGPluginUIWants(OGPluginUIInterestSDKPlayer))
        return;
    NSMutableDictionary *payload = [@{ @"key": key ?: @"", @"title": title ?: @"", @"artist": artist ?: @"", @"duration": @(duration), @"voice": @(voice) } mutableCopy];
    if (!voice && audioPath.length > 0)
        payload[@"audio_path"] = audioPath;
    OGPluginUIQueueEvent(@"sdk_player", payload, false, nil);
}

void OGPluginUIPlayerLyricsRequested(NSString *key, NSString *title, NSString *artist, NSTimeInterval duration)
{
    if (!OGPluginUIWants(OGPluginUIInterestSDKPlayer))
        return;
    OGPluginUIQueueEvent(@"sdk_player", @{ @"action": @"lyrics", @"key": key ?: @"", @"title": title ?: @"", @"artist": artist ?: @"", @"duration": @(duration), @"voice": @NO }, false, nil);
}

static void OGPluginUIServiceNotify(int64_t peerId, int32_t messageId)
{
    NSDictionary *details = @{ @"peerId": @(peerId), @"messageId": @(messageId) };
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:OGPluginUIServiceMessageDidChangeNotification object:nil userInfo:details];
    });
}

@interface OGPluginSDKService : NSObject

+ (void)configure:(NSArray *)registrations;
+ (void)updatePeer:(int64_t)peerId message:(int32_t)messageId description:(NSDictionary *)description version:(NSString *)version;
+ (void)invalidate;

@end

@implementation OGPluginSDKService

+ (void)invalidate
{
    if (![NSThread isMainThread])
    {
        dispatch_async(dispatch_get_main_queue(), ^{ [self invalidate]; });
        return;
    }
    pthread_mutex_lock(&OGPluginUIServiceLock);
    [OGPluginUIServiceCache removeAllObjects];
    OGPluginUIServiceGeneration++;
    pthread_mutex_unlock(&OGPluginUIServiceLock);
    OGPluginUIServiceNotify(0, 0);
}

+ (void)configure:(NSArray *)registrations
{
    if (![NSThread isMainThread])
    {
        dispatch_async(dispatch_get_main_queue(), ^{ [self configure:registrations]; });
        return;
    }
    NSArray *validated = [registrations isKindOfClass:[NSArray class]] ? registrations : @[];
    pthread_mutex_lock(&OGPluginUIServiceLock);
    bool changed = ![OGPluginUIServiceRegistrations isEqualToArray:validated];
    if (changed)
    {
        OGPluginUIServiceRegistrations = [validated copy];
        [OGPluginUIServiceCache removeAllObjects];
        OGPluginUIServiceGeneration++;
    }
    pthread_mutex_unlock(&OGPluginUIServiceLock);
    if (changed)
        OGPluginUIServiceNotify(0, 0);
}

+ (void)updatePeer:(int64_t)peerId message:(int32_t)messageId description:(NSDictionary *)description version:(NSString *)version
{
    if (![NSThread isMainThread])
    {
        dispatch_async(dispatch_get_main_queue(), ^{ [self updatePeer:peerId message:messageId description:description version:version]; });
        return;
    }
    pthread_mutex_lock(&OGPluginUIServiceLock);
    for (NSString *key in OGPluginUIServiceCache)
    {
        NSMutableDictionary *entry = OGPluginUIServiceCache[key];
        if ([entry[@"peerId"] longLongValue] == peerId && [entry[@"messageId"] intValue] == messageId && [entry[@"version"] isEqualToString:version])
            entry[@"description"] = [description isKindOfClass:[NSDictionary class]] ? description : [NSNull null];
    }
    pthread_mutex_unlock(&OGPluginUIServiceLock);
    OGPluginUIServiceNotify(peerId, messageId);
}

@end

bool OGPluginUIServiceMessageCandidate(NSString *text)
{
    if (!OGPluginUIWants(OGPluginUIInterestServiceMessages) || text.length == 0)
        return false;
    bool match = false;
    pthread_mutex_lock(&OGPluginUIServiceLock);
    for (NSDictionary *registration in OGPluginUIServiceRegistrations)
    {
        NSString *prefix = registration[@"prefix"];
        NSString *suffix = registration[@"suffix"];
        if ([prefix isKindOfClass:[NSString class]] && [text hasPrefix:prefix] &&
            (![suffix isKindOfClass:[NSString class]] || suffix.length == 0 || [text hasSuffix:suffix]))
        {
            match = true;
            break;
        }
    }
    pthread_mutex_unlock(&OGPluginUIServiceLock);
    return match;
}

NSDictionary *OGPluginUIServiceMessageDescription(int64_t peerId, int32_t messageId, NSString *text, bool outgoing, bool hasDocument)
{
    if (!OGPluginUIWants(OGPluginUIInterestServiceMessages) || text.length == 0 || messageId == 0)
        return nil;
    pthread_mutex_lock(&OGPluginUIServiceLock);
    NSDictionary *matching = nil;
    for (NSDictionary *registration in OGPluginUIServiceRegistrations)
    {
        NSString *prefix = registration[@"prefix"];
        NSString *suffix = registration[@"suffix"];
        if ([prefix isKindOfClass:[NSString class]] && [text hasPrefix:prefix] &&
            (![suffix isKindOfClass:[NSString class]] || suffix.length == 0 || [text hasSuffix:suffix]))
        {
            matching = registration;
            break;
        }
    }
    if (matching == nil)
    {
        pthread_mutex_unlock(&OGPluginUIServiceLock);
        return nil;
    }
    NSString *key = [[NSString alloc] initWithFormat:@"%lld:%d:%d:%d:%@", (long long)peerId, (int)messageId, outgoing, hasDocument, text];
    NSMutableDictionary *entry = OGPluginUIServiceCache[key];
    if (entry != nil)
    {
        id description = entry[@"description"];
        pthread_mutex_unlock(&OGPluginUIServiceLock);
        return [description isKindOfClass:[NSDictionary class]] ? description : nil;
    }
    if (OGPluginUIServiceCache == nil)
        OGPluginUIServiceCache = [[NSMutableDictionary alloc] init];
    if (OGPluginUIServiceCache.count >= 2048)
        [OGPluginUIServiceCache removeAllObjects];
    NSUInteger generation = OGPluginUIServiceGeneration;
    NSString *version = matching[@"version"];
    entry = [@{ @"peerId": @(peerId), @"messageId": @(messageId), @"version": version ?: @"", @"description": @"pending" } mutableCopy];
    OGPluginUIServiceCache[key] = entry;
    pthread_mutex_unlock(&OGPluginUIServiceLock);
    NSDictionary *message = @{ @"peer_id": @(peerId), @"message_id": @(messageId), @"text": text,
                               @"outgoing": @(outgoing), @"has_document": @(hasDocument) };
    OGPluginUIQueueEvent(@"service_message", @{ @"event": @"resolve", @"message": message }, false, ^(id value)
    {
        pthread_mutex_lock(&OGPluginUIServiceLock);
        if (generation == OGPluginUIServiceGeneration && OGPluginUIServiceCache[key] == entry)
            entry[@"description"] = [value isKindOfClass:[NSDictionary class]] ? value : [NSNull null];
        else
            value = nil;
        pthread_mutex_unlock(&OGPluginUIServiceLock);
        if (value != nil)
            OGPluginUIServiceNotify(peerId, messageId);
    });
    return nil;
}

void OGPluginUIServiceMessageAction(int64_t peerId, int32_t messageId, NSString *text, bool outgoing, bool hasDocument, NSString *identifier)
{
    if (!OGPluginUIWants(OGPluginUIInterestServiceMessages) || identifier.length == 0)
        return;
    NSDictionary *message = @{ @"peer_id": @(peerId), @"message_id": @(messageId), @"text": text ?: @"",
                               @"outgoing": @(outgoing), @"has_document": @(hasDocument) };
    OGPluginUIQueueEvent(@"service_message", @{ @"event": @"action", @"message": message, @"identifier": identifier }, false, nil);
}

static void OGPluginUICancelQueuedBind(UIView *cell)
{
    pthread_mutex_lock(&OGPluginUIQueueLock);
    for (NSInteger index = (NSInteger)OGPluginUIBindEvents.count - 1; index >= 0; index--)
    {
        OGPluginUIWeakReference *reference = OGPluginUIBindEvents[(NSUInteger)index][@"cellReference"];
        if (reference.value == cell)
            [OGPluginUIBindEvents removeObjectAtIndex:(NSUInteger)index];
    }
    pthread_mutex_unlock(&OGPluginUIQueueLock);
}

static void OGPluginUICancelQueuedController(UIViewController *controller)
{
    pthread_mutex_lock(&OGPluginUIQueueLock);
    for (NSInteger index = (NSInteger)OGPluginUIBindEvents.count - 1; index >= 0; index--)
    {
        OGPluginUIWeakReference *reference = OGPluginUIBindEvents[(NSUInteger)index][@"controllerReference"];
        if (reference.value == controller)
            [OGPluginUIBindEvents removeObjectAtIndex:(NSUInteger)index];
    }
    pthread_mutex_unlock(&OGPluginUIQueueLock);
}

void OGPluginUIBrowserLinkAsync(NSString *url, void (^completion)(NSDictionary *result))
{
    if (url.length == 0 || !OGPluginUIWants(OGPluginUIInterestBrowser))
    {
        if (completion != nil)
            completion(nil);
        return;
    }
    OGPluginUIQueueEvent(@"browser", @{ @"url": url }, false, ^(id result)
    {
        if (completion != nil)
            completion([result isKindOfClass:[NSDictionary class]] ? result : nil);
    });
}

static void OGPluginUIDecisionAsync(OGPluginUIInterest interest, NSString *kind, NSDictionary *payload, void (^completion)(NSDictionary *result))
{
    if (!OGPluginUIWants(interest))
    {
        completion(nil);
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __block bool finished = false;
        void (^finish)(NSDictionary *) = ^(NSDictionary *result)
        {
            if (finished)
                return;
            finished = true;
            completion(result);
        };
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(OGPluginUIDecisionTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ finish(nil); });
        OGPluginUIQueueEvent(kind, payload, false, ^(id result)
        {
            finish([result isKindOfClass:[NSDictionary class]] ? result : nil);
        });
    });
}

void OGPluginUIIntentAsync(NSString *url, void (^completion)(NSDictionary *result))
{
    if (url.length == 0)
    {
        completion(nil);
        return;
    }
    OGPluginUIDecisionAsync(OGPluginUIInterestIntent, @"intent", @{ @"url": url }, completion);
}

void OGPluginUIPlaybackStartAsync(int32_t messageId, int64_t peerId, void (^completion)(bool allowed))
{
    OGPluginUIDecisionAsync(OGPluginUIInterestPlayback, @"playback_start", @{ @"messageId": @(messageId), @"peerId": @(peerId) }, ^(NSDictionary *result)
    {
        completion(![result[@"cancelled"] boolValue]);
    });
}

static NSArray *OGPluginUIMenuItems(NSDictionary *result)
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    if ([result[@"items"] isKindOfClass:[NSArray class]])
    {
        for (NSDictionary *item in result[@"items"])
        {
            if ([item isKindOfClass:[NSDictionary class]] && [item[@"id"] isKindOfClass:[NSNumber class]] && [item[@"title"] isKindOfClass:[NSString class]])
                [items addObject:item];
        }
    }
    return items;
}

void OGPluginUIPlayerMenuItemsAsync(void (^completion)(NSArray *items))
{
    OGPluginUIDecisionAsync(OGPluginUIInterestPlayerMenu, @"player_menu", @{}, ^(NSDictionary *result)
    {
        completion(OGPluginUIMenuItems(result));
    });
}

void OGPluginUIPlayerMenuItemPressed(int32_t identifier)
{
    if (OGPluginUIWants(OGPluginUIInterestPlayerMenu))
        OGPluginUIQueueEvent(@"player_menu_click", @{ @"id": @(identifier) }, false, nil);
}

static OGPluginUIWeakReference *OGPluginUIPresentedPreview = nil;

static void OGPluginUIPresentPreviewItems(TGItemMenuSheetPreviewView *previewView, TGDocumentMediaAttachment *gif)
{
    TGDocumentMediaAttachment *document = gif != nil ? gif : (TGDocumentMediaAttachment *)previewView.item;
    if (![document isKindOfClass:[TGDocumentMediaAttachment class]])
        return;
    __weak TGItemMenuSheetPreviewView *weakPreviewView = previewView;
    OGPluginUIDecisionAsync(OGPluginUIInterestPreviewMenu, @"preview_menu", @{ @"document": document, @"gif": @(gif != nil) }, ^(NSDictionary *result)
    {
        __strong TGItemMenuSheetPreviewView *strongPreviewView = weakPreviewView;
        NSArray *items = OGPluginUIMenuItems(result);
        if (strongPreviewView == nil || items.count == 0)
            return;
        OGPluginUIPresentedPreview = [[OGPluginUIWeakReference alloc] init];
        OGPluginUIPresentedPreview.value = strongPreviewView;
        NSMutableArray *itemViews = [[NSMutableArray alloc] init];
        for (NSDictionary *item in items)
        {
            NSNumber *identifier = item[@"id"];
            [itemViews addObject:[[TGMenuSheetButtonItemView alloc] initWithTitle:item[@"title"] type:TGMenuSheetButtonTypeDefault action:^
            {
                OGPluginUIQueueEvent(@"preview_menu_click", @{ @"id": identifier }, false, nil);
            }]];
        }
        [strongPreviewView insertActionItemViews:itemViews];
    });
}

void OGPluginUIAttachPreviewMenu(TGItemMenuSheetPreviewView *previewView, TGDocumentMediaAttachment *gif)
{
    if (!OGPluginUIWants(OGPluginUIInterestPreviewMenu))
        return;
    __weak TGItemMenuSheetPreviewView *weakPreviewView = previewView;
    previewView.actionsWillPresent = ^
    {
        __strong TGItemMenuSheetPreviewView *strongPreviewView = weakPreviewView;
        if (strongPreviewView != nil)
            OGPluginUIPresentPreviewItems(strongPreviewView, gif);
    };
}

void OGPluginUINotificationAsync(id message, void (^completion)(bool allowed))
{
    if (message == nil)
    {
        completion(true);
        return;
    }
    OGPluginUIDecisionAsync(OGPluginUIInterestNotifications, @"notification", @{ @"message": message }, ^(NSDictionary *result)
    {
        completion(![result[@"cancelled"] boolValue]);
    });
}

void OGPluginUICallStartAsync(int64_t peerId, bool video, void (^completion)(bool allowed))
{
    OGPluginUIDecisionAsync(OGPluginUIInterestCalls, @"call_start", @{ @"peerId": @(peerId), @"video": @(video) }, ^(NSDictionary *result)
    {
        completion(![result[@"cancelled"] boolValue]);
    });
}

void OGPluginUIDocumentOpenAsync(NSString *path, NSString *fileName, NSString *mimeType, int32_t messageId, int64_t peerId, void (^completion)(bool allowed))
{
    if (path.length == 0)
    {
        completion(true);
        return;
    }
    NSDictionary *payload = @{ @"path": path, @"fileName": fileName ?: [path lastPathComponent], @"mimeType": mimeType ?: @"", @"messageId": @(messageId), @"peerId": @(peerId) };
    OGPluginUIDecisionAsync(OGPluginUIInterestDocuments, @"document_open", payload, ^(NSDictionary *result)
    {
        completion(![result[@"cancelled"] boolValue]);
    });
}

void OGPluginUIReplyMessageChanged(UIViewController *controller, id message, NSString *quoteText, int32_t quoteOffset)
{
    if (controller == nil || !OGPluginUIWants(OGPluginUIInterestInputPanel))
        return;
    NSMutableDictionary *payload = [[NSMutableDictionary alloc] initWithDictionary:@{ @"controller": controller, @"quoteOffset": @(quoteOffset) }];
    if (message != nil)
        payload[@"message"] = message;
    if (quoteText.length != 0)
        payload[@"quoteText"] = quoteText;
    OGPluginUIQueueEvent(@"reply_message", payload, false, nil);
}

void OGPluginUIMessageSelectionChanged(UIViewController *controller, int32_t messageId, bool selected)
{
    if (controller == nil || messageId == 0 || !OGPluginUIWants(OGPluginUIInterestSelection))
        return;
    OGPluginUIQueueEvent(@"message_selection", @{ @"controller": controller, @"messageId": @(messageId), @"selected": @(selected) }, false, nil);
}

void OGPluginUIMessageSelectionFinished(UIViewController *controller)
{
    if (controller != nil && OGPluginUIWants(OGPluginUIInterestSelection))
        OGPluginUIQueueEvent(@"message_selection_end", @{ @"controller": controller }, false, nil);
}

void OGPluginUIInputLineLimitAsync(UIViewController *controller, int32_t limit, void (^completion)(int32_t limit))
{
    if (controller == nil)
        return;
    OGPluginUIDecisionAsync(OGPluginUIInterestInputLines, @"input_lines", @{ @"controller": controller, @"limit": @(limit) }, ^(NSDictionary *result)
    {
        int32_t updatedLimit = [result[@"limit"] intValue];
        if (updatedLimit > 0)
            completion(updatedLimit);
    });
}

NSString *const OGPluginUIGiftSheetNotification = @"OGPluginUIGiftSheetNotification";

void OGPluginUIGiftRowsAsync(NSDictionary *gift, void (^completion)(NSArray *rows))
{
    OGPluginUIDecisionAsync(OGPluginUIInterestGiftSheets, @"gift_sheet", gift, ^(NSDictionary *result)
    {
        NSMutableArray *rows = [[NSMutableArray alloc] init];
        if ([result[@"rows"] isKindOfClass:[NSArray class]])
        {
            for (NSDictionary *row in result[@"rows"])
            {
                if ([row isKindOfClass:[NSDictionary class]] && [row[@"text"] isKindOfClass:[NSString class]])
                    [rows addObject:row];
            }
        }
        completion(rows);
    });
}

void OGPluginUIGiftRowPressed(int32_t identifier)
{
    if (OGPluginUIWants(OGPluginUIInterestGiftSheets))
        OGPluginUIQueueEvent(@"gift_row", @{ @"id": @(identifier) }, false, nil);
}

static void OGPluginUIFinishTranslation(NSString *token, NSDictionary *result, bool failed)
{
    void (^completion)(NSDictionary *, bool) = OGPluginUITranslations[token];
    if (completion == nil)
        return;
    [OGPluginUITranslations removeObjectForKey:token];
    completion(result, failed);
}

NSString *OGPluginUITranslateMessageAsync(id message, NSString *language, void (^completion)(NSDictionary *result, bool failed))
{
    static volatile int32_t sequence = 0;
    if (message == nil || language.length == 0 || !OGPluginUIWants(OGPluginUIInterestTranslation))
    {
        completion(nil, false);
        return nil;
    }
    NSString *token = [[NSString alloc] initWithFormat:@"%d", __sync_add_and_fetch(&sequence, 1)];
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (OGPluginUITranslations == nil)
            OGPluginUITranslations = [[NSMutableDictionary alloc] init];
        OGPluginUITranslations[token] = [completion copy];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(OGPluginUITranslationTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
        {
            if (OGPluginUITranslations[token] == nil)
                return;
            OGPluginUIQueueEvent(@"translate_cancel", @{ @"token": token }, false, nil);
            OGPluginUIFinishTranslation(token, nil, true);
        });
        OGPluginUIQueueEvent(@"translate_message", @{ @"message": message, @"language": language, @"token": token }, false, ^(id result)
        {
            NSDictionary *outcome = [result isKindOfClass:[NSDictionary class]] ? result : nil;
            if (![outcome[@"pending"] boolValue])
                OGPluginUIFinishTranslation(token, outcome, false);
        });
    });
    return token;
}

void OGPluginUICancelTranslation(NSString *token)
{
    if (token == nil)
        return;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (OGPluginUITranslations[token] == nil)
            return;
        [OGPluginUITranslations removeObjectForKey:token];
        OGPluginUIQueueEvent(@"translate_cancel", @{ @"token": token }, false, nil);
    });
}

static CGFloat OGPluginUIStateNumber(NSDictionary *state, NSString *key, CGFloat fallback)
{
    id value = state[key];
    return [value isKindOfClass:[NSNumber class]] ? (CGFloat)[value doubleValue] : fallback;
}

static OGPluginUIMessageCellState OGPluginUIParseState(NSDictionary *state)
{
    OGPluginUIMessageCellState result;
    result.alpha = MAX(0.0f, MIN(1.0f, OGPluginUIStateNumber(state, @"alpha", 1.0f)));
    result.hidden = [state[@"hidden"] isKindOfClass:[NSNumber class]] && [state[@"hidden"] boolValue];
    result.translationX = OGPluginUIStateNumber(state, @"translationX", 0.0f);
    result.translationY = OGPluginUIStateNumber(state, @"translationY", 0.0f);
    result.scaleX = OGPluginUIStateNumber(state, @"scaleX", 1.0f);
    result.scaleY = OGPluginUIStateNumber(state, @"scaleY", 1.0f);
    result.height = OGPluginUIStateNumber(state, @"height", -1.0f);
    return result;
}

static void OGPluginUIApplyState(UIViewController<OGPluginUIConversationHost> *controller, UIView *cell, int64_t peerId, int32_t messageId, NSDictionary *state)
{
    if (![state isKindOfClass:[NSDictionary class]] || cell == nil)
        return;
    OGPluginUIMessageCellState parsed = OGPluginUIParseState(state);
    [controller pluginUIApplyMessageCellState:parsed toCell:cell];
    [OGPluginSDKDecoration baseMessageStateDidChange:cell controller:controller];
    if (messageId != 0 && OGPluginUISetHeight(peerId, messageId, parsed.height))
        [[OGPluginUIFrameInvalidator shared] invalidateController:controller];
}

static NSArray *OGPluginUIViewport(UIViewController *controller)
{
    CGSize size = controller.view.bounds.size;
    return @[@(size.width), @(size.height)];
}

void OGPluginUIConversationEvent(UIViewController<OGPluginUIConversationHost> *controller, OGPluginUIConversationPhase phase, bool backward)
{
    NSString *name = OGPluginUIPhaseName(phase);
    if (controller == nil || name == nil)
        return;
    NSMutableDictionary *payload = nil;
    if (OGPluginUIConversationsEnabled() || objc_getAssociatedObject(controller, &OGPluginUITrackedConversationKey) != nil)
    {
        payload = [[NSMutableDictionary alloc] initWithDictionary:@{@"controller": controller, @"phase": name, @"backward": @(backward), @"preview": @([controller pluginUIPreviewMode]), @"peerId": @([controller pluginUIPeerId])}];
        if (phase == OGPluginUIConversationPhaseCreate || phase == OGPluginUIConversationPhaseResume || phase == OGPluginUIConversationPhaseVisible)
        {
            CGRect input = [controller pluginUIInputFrame];
            payload[@"viewport"] = OGPluginUIViewport(controller);
            payload[@"scale"] = @([UIScreen mainScreen].scale);
            payload[@"inputFrame"] = @[@(input.origin.x), @(input.origin.y), @(input.size.width), @(input.size.height)];
            payload[@"messages"] = [controller pluginUIMessages] ?: @[];
        }
    }
    bool synchronous = payload != nil && phase == OGPluginUIConversationPhaseCreate && OGPluginUIPerformSynchronously(OGPluginUISynchronousKindConversation, payload, nil);
    if (OGPluginUIWants(OGPluginUIInterestSDKInput))
        OGPluginUIQueueEvent(@"sdk_conversation", @{ @"controller": controller, @"phase": name, @"peerId": @([controller pluginUIPeerId]) }, false, nil);
    if (OGPluginUIWants(OGPluginUIInterestFloating))
        OGPluginUIQueueEvent(@"sdk_floating_conversation", @{ @"controller": controller, @"phase": name, @"peerId": @([controller pluginUIPeerId]) }, false, nil);
    if (payload != nil && !synchronous)
        OGPluginUIQueueEvent(@"conversation", payload, false, nil);
    if (phase == OGPluginUIConversationPhaseDestroy)
    {
        objc_setAssociatedObject(controller, &OGPluginUIControllerEpochKey, @(++OGPluginUIBindingSequence), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        OGPluginUICancelQueuedController(controller);
        objc_setAssociatedObject(controller, &OGPluginUITrackedConversationKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        OGPluginUIClearHeights([controller pluginUIPeerId]);
    }
}

void OGPluginUIInputButtonPressed(UIViewController *controller, NSString *identifier)
{
    if (controller == nil || identifier.length == 0 || !OGPluginUIWants(OGPluginUIInterestSDKInput))
        return;
    UIViewController<OGPluginUIConversationHost> *host = [controller conformsToProtocol:@protocol(OGPluginUIConversationHost)] ? (id)controller : nil;
    OGPluginUIQueueEvent(@"sdk_input", @{ @"id": identifier, @"controller": controller,
                                           @"context": @{ @"peer_id": @([host pluginUIPeerId]) } }, false, nil);
}

void OGPluginUIDialogCellBind(UIView *cell, UIViewController *controller, NSDictionary *dialog)
{
    if (cell == nil || !OGPluginUIWants(OGPluginUIInterestSDKDialog))
        return;
    OGPluginUICancelQueuedBind(cell);
    [OGPluginSDKDecoration resetDialog:cell];
    NSNumber *generation = @(++OGPluginUIBindingSequence);
    objc_setAssociatedObject(cell, &OGPluginUIDialogBindingKey, generation, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableDictionary *event = [NSMutableDictionary dictionaryWithDictionary:@{ @"event": @"bind", @"cell": cell, @"dialog": dialog ?: @{}, @"sdkGeneration": generation }];
    if (controller != nil)
        event[@"controller"] = controller;
    OGPluginUIQueueEvent(@"sdk_dialog", event, true, nil);
}

void OGPluginUIDialogCellUnbind(UIView *cell)
{
    if (cell == nil)
        return;
    objc_setAssociatedObject(cell, &OGPluginUIDialogBindingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    OGPluginUICancelQueuedBind(cell);
    [OGPluginSDKDecoration resetDialog:cell];
    if (OGPluginUIWants(OGPluginUIInterestSDKDialog))
        OGPluginUIQueueEvent(@"sdk_dialog", @{ @"event": @"unbind", @"cell": cell }, false, nil);
}

void OGPluginUIChatTagPressed(NSDictionary *tag)
{
    if (![tag isKindOfClass:[NSDictionary class]])
        return;
    NSNumber *chat = tag[@"chat"];
    NSString *text = tag[@"text"];
    if (![chat isKindOfClass:[NSNumber class]] || ![text isKindOfClass:[NSString class]] ||
        chat.longLongValue <= 0 || text.length > 32)
        return;
    OGPluginUIQueueEvent(@"sdk_chat_tag", @{ @"chat": chat, @"text": text,
                                           @"rank": [tag[@"rank"] isKindOfClass:[NSNumber class]] ? tag[@"rank"] : @0 }, false, nil);
}

static bool OGPluginUIRemovedFromNavigation(UIViewController *controller)
{
    UINavigationController *navigationController = controller.navigationController;
    return navigationController == nil || ![navigationController.viewControllers containsObject:controller];
}

void OGPluginUIProfileAction(UIViewController *controller, NSString *identifier, NSString *gesture, BOOL button)
{
    if (![NSThread isMainThread] || !OGPluginUIWants(OGPluginUIInterestSDKProfileAction) ||
        ![controller conformsToProtocol:@protocol(OGPluginUIProfileHost)] || identifier.length == 0)
        return;
    NSNumber *generation = objc_getAssociatedObject(controller, &OGPluginUIProfileBindingKey);
    if (generation == nil)
        return;
    int64_t peer = [(UIViewController<OGPluginUIProfileHost> *)controller pluginUIProfilePeerId];
    if (peer <= 0)
        return;
    OGPluginUIQueueEvent(@"sdk_profile_action", @{ @"peer": @(peer), @"id": identifier,
                                            @"gesture": gesture ?: @"tap", @"button": @(button),
                                            @"sdkGeneration": generation }, false, nil);
}

void OGPluginUIProfileEditEvent(UIViewController *controller, NSDictionary *event)
{
    if (![NSThread isMainThread] || !OGPluginUIWants(OGPluginUIInterestSDKProfileEdit) ||
        ![controller conformsToProtocol:@protocol(OGPluginUIProfileHost)] || ![event isKindOfClass:[NSDictionary class]])
        return;
    NSNumber *generation = objc_getAssociatedObject(controller, &OGPluginUIProfileBindingKey);
    if (generation == nil)
        return;
    int64_t peer = [(UIViewController<OGPluginUIProfileHost> *)controller pluginUIProfilePeerId];
    if (peer <= 0)
        return;
    NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:@{ @"peer": @(peer), @"sdkGeneration": generation }];
    for (NSString *key in @[@"target", @"id", @"gesture", @"to_index", @"height"])
    {
        id value = event[key];
        if (([key isEqualToString:@"target"] || [key isEqualToString:@"id"] || [key isEqualToString:@"gesture"]) ?
            [value isKindOfClass:[NSString class]] && [value length] <= 128 : [value isKindOfClass:[NSNumber class]])
            payload[key] = value;
    }
    OGPluginUIQueueEvent(@"sdk_profile_edit", payload, false, nil);
}

void OGPluginUIProfileEvent(UIViewController *controller, OGPluginUIConversationPhase phase)
{
    NSString *name = OGPluginUIPhaseName(phase);
    if (name == nil || ![controller conformsToProtocol:@protocol(OGPluginUIProfileHost)])
        return;
    bool removed = (phase == OGPluginUIConversationPhasePause || phase == OGPluginUIConversationPhaseHidden) && OGPluginUIRemovedFromNavigation(controller);
    int64_t peerId = [(UIViewController<OGPluginUIProfileHost> *)controller pluginUIProfilePeerId];
    if (OGPluginUIWants(OGPluginUIInterestProfile))
    {
        NSDictionary *payload = @{@"controller": controller, @"phase": name, @"backward": @(removed), @"peer": @(peerId), @"viewport": OGPluginUIViewport(controller), @"scale": @([UIScreen mainScreen].scale)};
        if (phase != OGPluginUIConversationPhaseCreate || !OGPluginUIPerformSynchronously(OGPluginUISynchronousKindProfile, payload, nil))
            OGPluginUIQueueEvent(@"profile", payload, false, nil);
        if (phase == OGPluginUIConversationPhaseHidden && removed)
            OGPluginUIQueueEvent(@"profile", @{@"controller": controller, @"phase": OGPluginUIPhaseName(OGPluginUIConversationPhaseDestroy), @"backward": @true, @"peer": @(peerId)}, false, nil);
    }
    if (OGPluginUIWants(OGPluginUIInterestSDKProfile))
    {
        if (phase == OGPluginUIConversationPhaseHidden || phase == OGPluginUIConversationPhaseDestroy)
        {
            objc_setAssociatedObject(controller, &OGPluginUIProfileBindingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [OGPluginSDKDecoration resetProfile:controller];
        }
        else if (phase == OGPluginUIConversationPhaseResume || phase == OGPluginUIConversationPhaseVisible)
        {
            NSNumber *generation = @(++OGPluginUIBindingSequence);
            objc_setAssociatedObject(controller, &OGPluginUIProfileBindingKey, generation, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            OGPluginUIQueueEvent(@"sdk_profile", @{ @"controller": controller, @"phase": name, @"peer": @(peerId), @"sdkGeneration": generation }, false, nil);
        }
        if (phase == OGPluginUIConversationPhaseHidden || phase == OGPluginUIConversationPhaseDestroy)
            OGPluginUIQueueEvent(@"sdk_profile", @{ @"controller": controller, @"phase": @"destroy", @"peer": @(peerId) }, false, nil);
    }
}

void OGPluginUISettingsEvent(UIViewController *controller, OGPluginUIConversationPhase phase)
{
    NSString *name = OGPluginUIPhaseName(phase);
    if (name == nil || ![controller conformsToProtocol:@protocol(OGPluginUISettingsHost)] || !OGPluginUIWants(OGPluginUIInterestSettings))
        return;
    bool removed = (phase == OGPluginUIConversationPhasePause || phase == OGPluginUIConversationPhaseHidden) && OGPluginUIRemovedFromNavigation(controller);
    NSDictionary *payload = @{@"controller": controller, @"phase": name, @"backward": @(removed), @"viewport": OGPluginUIViewport(controller), @"scale": @([UIScreen mainScreen].scale), @"hasMainTabs": @(controller.tabBarController != nil)};
    if (phase != OGPluginUIConversationPhaseCreate || !OGPluginUIPerformSynchronously(OGPluginUISynchronousKindSettings, payload, nil))
        OGPluginUIQueueEvent(@"settings", payload, false, nil);
    if (phase == OGPluginUIConversationPhaseHidden && removed)
        OGPluginUIQueueEvent(@"settings", @{@"controller": controller, @"phase": OGPluginUIPhaseName(OGPluginUIConversationPhaseDestroy), @"backward": @true}, false, nil);
}

static bool OGPluginUIDetachedFromNavigation(UIViewController *controller)
{
    UINavigationController *navigationController = controller.navigationController;
    if (navigationController == nil)
        return true;
    UIViewController *child = controller;
    while (child != nil && child.parentViewController != navigationController)
        child = child.parentViewController;
    return child == nil || ![navigationController.viewControllers containsObject:child];
}

void OGPluginUIDialogsEvent(UIViewController *controller, OGPluginUIConversationPhase phase)
{
    NSString *name = OGPluginUIPhaseName(phase);
    if (name == nil || ![controller conformsToProtocol:@protocol(OGPluginUIDialogsHost)] || !OGPluginUIWants(OGPluginUIInterestDialogs))
        return;
    bool removed = (phase == OGPluginUIConversationPhasePause || phase == OGPluginUIConversationPhaseHidden) && OGPluginUIDetachedFromNavigation(controller);
    bool onlySelect = [(UIViewController<OGPluginUIDialogsHost> *)controller pluginUIDialogsOnlySelect];
    NSDictionary *payload = @{@"controller": controller, @"phase": name, @"backward": @(removed), @"viewport": OGPluginUIViewport(controller), @"scale": @([UIScreen mainScreen].scale), @"hasMainTabs": @(controller.tabBarController != nil), @"onlySelect": @(onlySelect)};
    if (phase != OGPluginUIConversationPhaseCreate || !OGPluginUIPerformSynchronously(OGPluginUISynchronousKindDialogs, payload, nil))
        OGPluginUIQueueEvent(@"dialogs", payload, false, nil);
    if (phase == OGPluginUIConversationPhaseHidden && removed)
        OGPluginUIQueueEvent(@"dialogs", @{@"controller": controller, @"phase": OGPluginUIPhaseName(OGPluginUIConversationPhaseDestroy), @"backward": @true}, false, nil);
}

static void OGPluginUIApplyHeaderSubtitle(UIViewController<OGPluginUIChatHeaderHost> *controller, NSString *subtitle)
{
    if (subtitle != nil)
    {
        if (OGPluginUIHeaderHosts == nil)
            OGPluginUIHeaderHosts = TGWeakObjectHashTable();
        [OGPluginUIHeaderHosts addObject:controller];
    }
    else
        [OGPluginUIHeaderHosts removeObject:controller];
    [controller pluginUIApplyHeaderSubtitle:subtitle];
}

void OGPluginUIChatHeaderUpdated(UIViewController<OGPluginUIChatHeaderHost> *controller)
{
    if (controller == nil || ![controller isViewLoaded])
        return;
    if (!OGPluginUIWants(OGPluginUIInterestChatHeader))
    {
        if (objc_getAssociatedObject(controller, &OGPluginUIHeaderBindingKey) != nil)
            objc_setAssociatedObject(controller, &OGPluginUIHeaderBindingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if ([OGPluginUIHeaderHosts containsObject:controller])
            OGPluginUIApplyHeaderSubtitle(controller, nil);
        return;
    }
    NSNumber *generation = @(++OGPluginUIBindingSequence);
    objc_setAssociatedObject(controller, &OGPluginUIHeaderBindingKey, generation, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSDictionary *payload = @{@"controller": controller, @"event": @"subtitle", @"peerId": @([controller pluginUIPeerId]), @"status": [controller pluginUIHeaderStatus] ?: @"", @"typing": [controller pluginUIHeaderTypingStatus] ?: @""};
    __weak UIViewController<OGPluginUIChatHeaderHost> *weakController = controller;
    void (^apply)(id) = ^(id result)
    {
        UIViewController<OGPluginUIChatHeaderHost> *currentController = weakController;
        if (currentController == nil || objc_getAssociatedObject(currentController, &OGPluginUIHeaderBindingKey) != generation)
            return;
        id subtitle = [result isKindOfClass:[NSDictionary class]] ? result[@"subtitle"] : nil;
        OGPluginUIApplyHeaderSubtitle(currentController, [subtitle isKindOfClass:[NSString class]] ? subtitle : nil);
    };
    if (!OGPluginUIPerformSynchronously(OGPluginUISynchronousKindChatHeader, payload, apply))
        OGPluginUIQueueEvent(@"chat_header", payload, false, apply);
}

bool OGPluginUIChatHeaderAvatarPressed(UIViewController<OGPluginUIChatHeaderHost> *controller)
{
    if (controller == nil || !OGPluginUIWants(OGPluginUIInterestChatHeader))
        return false;
    if (objc_getAssociatedObject(controller, &OGPluginUIHeaderClickKey) != nil)
        return true;
    objc_setAssociatedObject(controller, &OGPluginUIHeaderClickKey, @true, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSDictionary *payload = @{@"controller": controller, @"event": @"avatar", @"peerId": @([controller pluginUIPeerId])};
    __weak UIViewController<OGPluginUIChatHeaderHost> *weakController = controller;
    void (^complete)(id) = ^(id result)
    {
        UIViewController<OGPluginUIChatHeaderHost> *currentController = weakController;
        if (currentController == nil)
            return;
        objc_setAssociatedObject(currentController, &OGPluginUIHeaderClickKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![currentController isViewLoaded] || currentController.view.window == nil)
            return;
        id cancelled = [result isKindOfClass:[NSDictionary class]] ? result[@"cancelled"] : nil;
        if ([cancelled isKindOfClass:[NSNumber class]] && [cancelled boolValue])
            return;
        [currentController pluginUIOpenProfile];
    };
    if (!OGPluginUIPerformSynchronously(OGPluginUISynchronousKindChatHeader, payload, complete))
        OGPluginUIQueueEvent(@"chat_header", payload, false, complete);
    return true;
}

void OGPluginUIMessageCellBind(UIViewController<OGPluginUIConversationHost> *controller, NSDictionary *payload)
{
    UIView *cell = payload[OGPluginUIPayloadCellKey];
    id message = payload[OGPluginUIPayloadMessageKey];
    int32_t messageId = (int32_t)[payload[OGPluginUIPayloadMessageIdKey] intValue];
    if (controller == nil || cell == nil || message == nil || messageId == 0 || !OGPluginUIWants(OGPluginUIInterestMessageCells))
        return;
    OGPluginUICancelQueuedBind(cell);
    NSNumber *token = @(++OGPluginUIBindingSequence);
    objc_setAssociatedObject(cell, &OGPluginUIBindingKey, token, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [OGPluginSDKDecoration resetMessage:cell controller:controller];
    NSNumber *epoch = objc_getAssociatedObject(controller, &OGPluginUIControllerEpochKey);
    int64_t peerId = [controller pluginUIPeerId];
    OGPluginUIMessageCellState identity = {1.0f, false, 0.0f, 0.0f, 1.0f, 1.0f, -1.0f};
    [controller pluginUIApplyMessageCellState:identity toCell:cell];
    NSDictionary *cached = OGPluginUIStateCache[OGPluginUIHeightKey(peerId, messageId)];
    if (cached != nil)
        OGPluginUIApplyState(controller, cell, peerId, messageId, cached);
    NSMutableDictionary *event = [[NSMutableDictionary alloc] initWithDictionary:payload];
    event[@"event"] = @"bind";
    event[@"controller"] = controller;
    event[@"bindingToken"] = token;
    event[@"sdkGeneration"] = token;
    event[@"peerId"] = @(peerId);
    __weak UIView *weakCell = cell;
    __weak UIViewController<OGPluginUIConversationHost> *weakController = controller;
    void (^apply)(id) = ^(id state)
    {
        UIView *currentCell = weakCell;
        UIViewController<OGPluginUIConversationHost> *currentController = weakController;
        if (currentCell == nil || currentController == nil || objc_getAssociatedObject(currentCell, &OGPluginUIBindingKey) != token || objc_getAssociatedObject(currentController, &OGPluginUIControllerEpochKey) != epoch || [currentController pluginUIMessageIdForCell:currentCell] != messageId || [currentController pluginUIPeerId] != peerId || ![state isKindOfClass:[NSDictionary class]])
            return;
        NSString *key = OGPluginUIHeightKey(peerId, messageId);
        if (OGPluginUIStateCache == nil)
            OGPluginUIStateCache = [[NSMutableDictionary alloc] init];
        if (OGPluginUIStateCache.count >= 2048 && OGPluginUIStateCache[key] == nil)
            [OGPluginUIStateCache removeAllObjects];
        OGPluginUIStateCache[key] = state;
        OGPluginUIApplyState(currentController, currentCell, peerId, messageId, state);
    };
    if (!OGPluginUIPerformSynchronously(OGPluginUISynchronousKindMessageCell, event, apply))
        OGPluginUIQueueEvent(@"message_cell", event, true, apply);
}

void OGPluginUIMessageCellUnbind(UIViewController<OGPluginUIConversationHost> *controller, UIView *cell)
{
    if (controller == nil || cell == nil)
        return;
    objc_setAssociatedObject(cell, &OGPluginUIBindingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [OGPluginSDKDecoration resetMessage:cell controller:controller];
    OGPluginUICancelQueuedBind(cell);
    if (OGPluginUIWants(OGPluginUIInterestMessageCells))
        OGPluginUIQueueEvent(@"message_cell", @{@"event": @"unbind", @"controller": controller, @"cell": cell}, false, nil);
    OGPluginUIMessageCellState identity = {1.0f, false, 0.0f, 0.0f, 1.0f, 1.0f, -1.0f};
    [controller pluginUIApplyMessageCellState:identity toCell:cell];
}

static UIViewController<OGPluginUIConversationHost> *OGPluginUIHost(UIViewController *controller)
{
    return [controller conformsToProtocol:@protocol(OGPluginUIConversationHost)] ? (UIViewController<OGPluginUIConversationHost> *)controller : nil;
}

static UIViewController *OGPluginUITopController(void)
{
    UIWindow *window = [UIApplication sharedApplication].keyWindow;
    UIViewController *controller = [window respondsToSelector:@selector(rootViewController)] ? window.rootViewController : nil;
    if (controller == nil)
    {
        for (UIView *view in window.subviews)
        {
            UIResponder *responder = view.nextResponder;
            if ([responder isKindOfClass:[UIViewController class]])
                controller = (UIViewController *)responder;
        }
    }
    while (controller != nil)
    {
        UIViewController *presented = [controller respondsToSelector:@selector(presentedViewController)] ? controller.presentedViewController : controller.modalViewController;
        if (presented != nil)
            controller = presented;
        else if ([controller isKindOfClass:[UINavigationController class]])
            controller = [(UINavigationController *)controller topViewController];
        else if ([controller isKindOfClass:[UITabBarController class]])
            controller = [(UITabBarController *)controller selectedViewController];
        else
            return controller;
    }
    return nil;
}

@interface OGPluginUIFloatingView : UIView

@property (nonatomic, strong) UIView *item;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic) CGFloat side;
@property (nonatomic) CGFloat offsetX;
@property (nonatomic) CGFloat offsetY;

- (instancetype)initWithDescription:(NSDictionary *)description identifier:(NSString *)identifier size:(CGFloat)size offsetX:(CGFloat)x offsetY:(CGFloat)y;

@end

@implementation OGPluginUIFloatingView

- (instancetype)initWithDescription:(NSDictionary *)description identifier:(NSString *)identifier size:(CGFloat)size offsetX:(CGFloat)x offsetY:(CGFloat)y
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _identifier = [identifier copy];
        _side = MAX(48, MIN(128, size));
        _offsetX = x;
        _offsetY = y;
        _item = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _side, _side)];
        _item.backgroundColor = [UIColor clearColor];
        UIView *scene = [OGPluginSDKDecoration sceneViewWithDescription:description];
        if (scene != nil)
        {
            scene.frame = _item.bounds;
            scene.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [_item addSubview:scene];
        }
        [self addSubview:_item];
        [_item addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
        [_item addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)]];
        _item.accessibilityLabel = @"Streak pet";
        _item.isAccessibilityElement = YES;
    }
    return self;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event
{
    return CGRectContainsPoint(_item.frame, point);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _offsetX = MIN(MAX(0, _offsetX), MAX(0, self.bounds.size.width - _side));
    _offsetY = MIN(MAX(0, _offsetY), MAX(0, self.bounds.size.height - _side));
    _item.frame = CGRectMake(self.bounds.size.width - _side - _offsetX, _offsetY, _side, _side);
}

- (void)tapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized)
        OGPluginUIQueueEvent(@"sdk_floating_tap", @{ @"id": _identifier }, false, nil);
}

- (void)panned:(UIPanGestureRecognizer *)recognizer
{
    CGPoint movement = [recognizer translationInView:self];
    _offsetX -= movement.x;
    _offsetY += movement.y;
    [recognizer setTranslation:CGPointZero inView:self];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    if (recognizer.state == UIGestureRecognizerStateEnded)
        OGPluginUIQueueEvent(@"sdk_floating_position", @{ @"id": _identifier, @"x": @(_offsetX), @"y": @(_offsetY) }, false, nil);
}

- (void)removeFromSuperview
{
    for (UIView *view in [_item.subviews copy])
        if ([view respondsToSelector:@selector(stop)])
            [(id)view performSelector:@selector(stop)];
    [super removeFromSuperview];
}

@end

@interface OGPluginUIPresentedScene : UIView

@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) UIView *scene;
@property (nonatomic) BOOL dismissible;

- (instancetype)initWithDescription:(NSDictionary *)description identifier:(NSString *)identifier hint:(NSString *)hint;
- (void)close;

@end

@implementation OGPluginUIPresentedScene

- (instancetype)initWithDescription:(NSDictionary *)description identifier:(NSString *)identifier hint:(NSString *)hint
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _identifier = [identifier copy];
        self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.95];
        _scene = [OGPluginSDKDecoration sceneViewWithDescription:description];
        if (_scene != nil)
        {
            _scene.frame = self.bounds;
            _scene.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [self addSubview:_scene];
        }
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, 0, 30)];
        label.text = hint;
        label.textColor = [UIColor colorWithWhite:1 alpha:0.75];
        label.backgroundColor = [UIColor clearColor];
        label.font = [UIFont systemFontOfSize:13];
        label.textAlignment = NSTextAlignmentCenter;
        label.tag = 41;
        label.hidden = YES;
        label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
        [self addSubview:label];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
        __weak OGPluginUIPresentedScene *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            OGPluginUIPresentedScene *strongSelf = weakSelf;
            if (strongSelf.superview != nil)
            {
                strongSelf.dismissible = YES;
                [strongSelf viewWithTag:41].hidden = NO;
            }
        });
    }
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    UIView *label = [self viewWithTag:41];
    label.frame = CGRectMake(12, self.bounds.size.height - 64, self.bounds.size.width - 24, 30);
}

- (void)tapped:(UITapGestureRecognizer *)recognizer
{
    if (_dismissible && recognizer.state == UIGestureRecognizerStateRecognized)
        [self close];
}

- (void)close
{
    if (self.superview == nil)
        return;
    [self removeFromSuperview];
    OGPluginUIQueueEvent(@"sdk_scene_dismiss", @{ @"id": _identifier }, false, nil);
}

- (void)removeFromSuperview
{
    if ([_scene respondsToSelector:@selector(stop)])
        [(id)_scene performSelector:@selector(stop)];
    [super removeFromSuperview];
}

@end

@implementation OGPluginUIBridge

+ (void)setChatListSurfaces:(NSArray *)surfaces
{
    if (![NSThread isMainThread])
    {
        NSArray *copy = [surfaces copy];
        dispatch_async(dispatch_get_main_queue(), ^{ [self setChatListSurfaces:copy]; });
        return;
    }
    NSMutableArray *valid = [[NSMutableArray alloc] init];
    for (id item in surfaces)
    {
        if (![item isKindOfClass:[NSDictionary class]])
            continue;
        NSDictionary *entry = item;
        if (![entry[@"id"] isKindOfClass:[NSString class]] || ![entry[@"kind"] isKindOfClass:[NSString class]])
            continue;
        [valid addObject:entry];
    }
    NSArray *snapshot = [valid copy];
    if ([snapshot isEqualToArray:OGPluginUIChatListSurfaceDescriptions])
        return;
    OGPluginUIChatListSurfaceDescriptions = snapshot;
    for (OGPluginUIChatListSurfaceHost *host in [OGPluginUIChatListSurfaceHosts allObjects])
    {
        [host refresh];
        if ([host.controller respondsToSelector:@selector(onegramRefreshChatListSurfaceHeader)])
            [host.controller performSelector:@selector(onegramRefreshChatListSurfaceHeader)];
        if (host.tableView.window != nil)
            [host.tableView reloadData];
    }
}

+ (void)trackConversationController:(UIViewController *)controller
{
    if (controller != nil)
        objc_setAssociatedObject(controller, &OGPluginUITrackedConversationKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

+ (void)untrackConversationController:(UIViewController *)controller
{
    if (controller != nil)
        objc_setAssociatedObject(controller, &OGPluginUITrackedConversationKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

+ (void)setInterestMask:(uint32_t)mask
{
    uint32_t previous = __sync_lock_test_and_set(&OGPluginUIInterestMask, mask);
    OGPluginMusicSpectrumSetActive((mask & OGPluginUIInterestSDKPlayerSpectrum) != 0);
    if (((mask & OGPluginUIInterestConversation) != 0 && (previous & OGPluginUIInterestConversation) == 0) ||
        ((mask & OGPluginUIInterestFloating) != 0 && (previous & OGPluginUIInterestFloating) == 0))
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController *controller = OGPluginUITopController();
            if ([controller conformsToProtocol:@protocol(OGPluginUIConversationHost)])
            {
                OGPluginUIConversationEvent((UIViewController<OGPluginUIConversationHost> *)controller, OGPluginUIConversationPhaseResume, false);
                OGPluginUIConversationEvent((UIViewController<OGPluginUIConversationHost> *)controller, OGPluginUIConversationPhaseVisible, false);
            }
        });
    }
    if ((mask & OGPluginUIInterestMessageCells) != 0 && (previous & OGPluginUIInterestMessageCells) == 0)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController *controller = OGPluginUITopController();
            UIViewController<OGPluginUIConversationHost> *host = OGPluginUIHost(controller);
            for (NSDictionary *payload in [host pluginUIVisibleMessageCells])
                OGPluginUIMessageCellBind(host, payload);
        });
    }
    if ((mask & OGPluginUIInterestMessageCells) == 0 && (previous & OGPluginUIInterestMessageCells) != 0)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController<OGPluginUIConversationHost> *host = OGPluginUIHost(OGPluginUITopController());
            for (NSDictionary *payload in [host pluginUIVisibleMessageCells])
                OGPluginUIMessageCellUnbind(host, payload[OGPluginUIPayloadCellKey]);
            [OGPluginUIStateCache removeAllObjects];
            if (host != nil)
            {
                OGPluginUIClearHeights([host pluginUIPeerId]);
                [host pluginUIInvalidateItemLayout];
            }
        });
    }
    if ((mask & OGPluginUIInterestSettings) != 0 && (previous & OGPluginUIInterestSettings) == 0)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController *controller = OGPluginUITopController();
            OGPluginUISettingsEvent(controller, OGPluginUIConversationPhaseResume);
            OGPluginUISettingsEvent(controller, OGPluginUIConversationPhaseVisible);
        });
    }
    if ((mask & OGPluginUIInterestProfile) != 0 && (previous & OGPluginUIInterestProfile) == 0)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController *controller = OGPluginUITopController();
            OGPluginUIProfileEvent(controller, OGPluginUIConversationPhaseResume);
            OGPluginUIProfileEvent(controller, OGPluginUIConversationPhaseVisible);
        });
    }
    if ((mask & OGPluginUIInterestSDKProfile) != 0 && (previous & OGPluginUIInterestSDKProfile) == 0)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController *controller = OGPluginUITopController();
            OGPluginUIProfileEvent(controller, OGPluginUIConversationPhaseResume);
            OGPluginUIProfileEvent(controller, OGPluginUIConversationPhaseVisible);
        });
    }
    if ((mask & OGPluginUIInterestSDKInput) != 0 && (previous & OGPluginUIInterestSDKInput) == 0)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController<OGPluginUIConversationHost> *host = OGPluginUIHost(OGPluginUITopController());
            if (host != nil)
            {
                OGPluginUIConversationEvent(host, OGPluginUIConversationPhaseResume, false);
                OGPluginUIConversationEvent(host, OGPluginUIConversationPhaseVisible, false);
            }
        });
    }
    if ((mask & OGPluginUIInterestSDKDialog) != 0 && (previous & OGPluginUIInterestSDKDialog) == 0)
        dispatch_async(dispatch_get_main_queue(), ^{ [OGPluginSDKDecoration installDialogBindings]; });
    if ((mask & OGPluginUIInterestDialogs) != 0 && (previous & OGPluginUIInterestDialogs) == 0)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController *controller = OGPluginUITopController();
            OGPluginUIDialogsEvent(controller, OGPluginUIConversationPhaseResume);
            OGPluginUIDialogsEvent(controller, OGPluginUIConversationPhaseVisible);
        });
    }
    if ((mask & OGPluginUIInterestChatHeader) != (previous & OGPluginUIInterestChatHeader))
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIViewController *controller = OGPluginUITopController();
            if ([controller conformsToProtocol:@protocol(OGPluginUIChatHeaderHost)])
                OGPluginUIChatHeaderUpdated((UIViewController<OGPluginUIChatHeaderHost> *)controller);
            for (UIViewController<OGPluginUIChatHeaderHost> *host in [OGPluginUIHeaderHosts allObjects])
            {
                if (host != controller)
                    OGPluginUIChatHeaderUpdated(host);
            }
        });
    }
}

+ (void)setSynchronousMask:(uint32_t)mask changed:(uint32_t)changed
{
    for (NSUInteger kind = 0; kind < OGPluginUISynchronousKindCount; kind++)
    {
        if ((changed & OGPluginUISynchronousInterests[kind]) != 0)
            __sync_fetch_and_add(&OGPluginUISynchronousRevisions[kind], 1);
    }
    __sync_lock_test_and_set(&OGPluginUISynchronousMask, mask);
}

+ (bool)validateMessageCell:(UIView *)cell controller:(UIViewController *)controller generation:(NSNumber *)generation messageId:(int32_t)messageId
{
    UIViewController<OGPluginUIConversationHost> *host = OGPluginUIHost(controller);
    return [NSThread isMainThread] && generation != nil && [generation isEqual:objc_getAssociatedObject(cell, &OGPluginUIBindingKey)] && host != nil && [host pluginUIMessageIdForCell:cell] == messageId;
}

+ (bool)validateDialogCell:(UIView *)cell generation:(NSNumber *)generation
{
    return [NSThread isMainThread] && generation != nil && [generation isEqual:objc_getAssociatedObject(cell, &OGPluginUIDialogBindingKey)];
}

+ (bool)validateProfileController:(UIViewController *)controller generation:(NSNumber *)generation
{
    return [NSThread isMainThread] && generation != nil && [generation isEqual:objc_getAssociatedObject(controller, &OGPluginUIProfileBindingKey)];
}

+ (int64_t)peerIdForConversationController:(UIViewController *)controller
{
    return [OGPluginUIHost(controller) pluginUIPeerId];
}

+ (NSArray *)messagesForConversationController:(UIViewController *)controller
{
    return [OGPluginUIHost(controller) pluginUIMessages] ?: @[];
}

+ (NSArray *)visibleMessageCellsForConversationController:(UIViewController *)controller
{
    return [OGPluginUIHost(controller) pluginUIVisibleMessageCells] ?: @[];
}

+ (NSArray *)inputFrameForConversationController:(UIViewController *)controller
{
    UIViewController<OGPluginUIConversationHost> *host = OGPluginUIHost(controller);
    CGRect frame = host != nil ? [host pluginUIInputFrame] : CGRectZero;
    return @[@(frame.origin.x), @(frame.origin.y), @(frame.size.width), @(frame.size.height)];
}

+ (void)updateInputText:(NSString *)text controller:(UIViewController *)controller
{
    if (controller != nil)
    {
        objc_setAssociatedObject(controller, &OGPluginUIInputTextKey, [text copy] ?: @"", OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (OGPluginUIWants(OGPluginUIInterestCompatInput))
            OGPluginUIQueueEvent(@"compat_input_text", @{ @"controller": controller, @"text": text ?: @"" }, false, nil);
    }
}

+ (NSString *)inputTextSnapshotForController:(UIViewController *)controller
{
    return objc_getAssociatedObject(controller, &OGPluginUIInputTextKey) ?: @"";
}

+ (void)applyMessageCellState:(NSDictionary *)state toCell:(UIView *)cell controller:(UIViewController *)controller
{
    if (![NSThread isMainThread])
    {
        __weak UIView *weakCell = cell;
        __weak UIViewController *weakController = controller;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            if (weakCell != nil && weakController != nil)
                [self applyMessageCellState:state toCell:weakCell controller:weakController];
        });
        return;
    }
    UIViewController<OGPluginUIConversationHost> *host = OGPluginUIHost(controller);
    if (host == nil || objc_getAssociatedObject(cell, &OGPluginUIBindingKey) == nil)
        return;
    OGPluginUIApplyState(host, cell, [host pluginUIPeerId], [host pluginUIMessageIdForCell:cell], state);
}

+ (void)scrollConversationController:(UIViewController *)controller byX:(CGFloat)dx y:(CGFloat)dy animated:(bool)animated
{
    [OGPluginUIHost(controller) pluginUIScrollByX:dx y:dy animated:animated];
}

+ (void)setMessage:(int32_t)messageId peerId:(int64_t)peerId selected:(bool)selected inConversationController:(UIViewController *)controller
{
    [OGPluginUIHost(controller) pluginUISetMessage:messageId peerId:peerId selected:selected];
}

+ (void)leaveSelectionInConversationController:(UIViewController *)controller
{
    [OGPluginUIHost(controller) pluginUILeaveSelection];
}

+ (void)searchText:(NSString *)text inConversationController:(UIViewController *)controller
{
    [OGPluginUIHost(controller) pluginUISearchText:text];
}

+ (void)updateGiftSheet:(NSString *)token rows:(NSArray *)rows
{
    [[NSNotificationCenter defaultCenter] postNotificationName:OGPluginUIGiftSheetNotification object:nil userInfo:@{ @"token": token, @"rows": rows }];
}

+ (void)dismissGiftSheet:(NSString *)token
{
    [[NSNotificationCenter defaultCenter] postNotificationName:OGPluginUIGiftSheetNotification object:nil userInfo:@{ @"token": token }];
}

+ (void)dismissPreviewMenu
{
    TGItemMenuSheetPreviewView *previewView = OGPluginUIPresentedPreview.value;
    OGPluginUIPresentedPreview = nil;
    [previewView performDismissal];
}

+ (bool)openMemberRightsForPeerId:(int64_t)peerId userId:(int64_t)userId banned:(bool)banned
{
    return OGPluginPresentMemberRights(OGPluginUITopController(), peerId, userId, banned);
}

+ (void)setInputLineLimit:(int32_t)limit inConversationController:(UIViewController *)controller
{
    [OGPluginUIHost(controller) pluginUISetInputLineLimit:limit];
}

+ (void)applyHeaderSubtitle:(NSString *)subtitle controller:(UIViewController *)controller
{
    if (![NSThread isMainThread] || ![controller conformsToProtocol:@protocol(OGPluginUIChatHeaderHost)] || ![controller isViewLoaded])
        return;
    OGPluginUIApplyHeaderSubtitle((UIViewController<OGPluginUIChatHeaderHost> *)controller, [subtitle isKindOfClass:[NSString class]] ? subtitle : nil);
}

+ (void)openProfileForConversationController:(UIViewController *)controller
{
    if (![NSThread isMainThread] || ![controller conformsToProtocol:@protocol(OGPluginUIChatHeaderHost)] || ![controller isViewLoaded] || controller.view.window == nil)
        return;
    [(UIViewController<OGPluginUIChatHeaderHost> *)controller pluginUIOpenProfile];
}

+ (int64_t)peerIdForProfileController:(UIViewController *)controller
{
    return [controller conformsToProtocol:@protocol(OGPluginUIProfileHost)] ? [(UIViewController<OGPluginUIProfileHost> *)controller pluginUIProfilePeerId] : 0;
}

+ (void)finishTranslation:(NSString *)token result:(NSDictionary *)result
{
    dispatch_async(dispatch_get_main_queue(), ^{ OGPluginUIFinishTranslation(token, result, false); });
}

+ (void)showQRCodeForText:(NSString *)text title:(NSString *)title inController:(UIViewController *)controller
{
    if (text.length == 0 || controller.navigationController == nil)
        return;
    static const char source[] =
#include "../thirdparty/RMIntro/platform/ios/TGIOS6QRCodeJavaScript.inc"
    ;
    NSString *script = [[NSString alloc] initWithBytes:source length:sizeof(source) - 1 encoding:NSUTF8StringEncoding];
    NSMutableString *payload = [[NSMutableString alloc] initWithString:@"['"];
    for (NSUInteger index = 0; index < text.length; index++)
    {
        unichar character = [text characterAtIndex:index];
        if (character < 32 || character == 39 || character == 92 || character == 60 || character == 0x2028 || character == 0x2029)
            [payload appendFormat:@"\\u%04x", character];
        else
            [payload appendFormat:@"%C", character];
    }
    [payload appendString:@"']"];
    UIViewController *screen = [[UIViewController alloc] init];
    screen.title = title;
    UIWebView *webView = [[UIWebView alloc] initWithFrame:controller.view.bounds];
    webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    screen.view = webView;
    NSString *html = [NSString stringWithFormat:@"<html><head><meta name='viewport' content='width=device-width,initial-scale=1'></head><body style='margin:0;background:white'><canvas id='qr'></canvas><script>%@;var q=new QRCode(0,QRErrorCorrectLevel.M);q.addData((%@)[0]);q.make();var n=q.getModuleCount(),s=Math.max(1,Math.floor((innerWidth-48)/(n+8))),c=document.getElementById('qr'),z=(n+8)*s;c.width=z;c.height=z;c.style.position='absolute';c.style.left=((innerWidth-z)/2)+'px';c.style.top=Math.max(24,(innerHeight-z)/2)+'px';var x=c.getContext('2d');x.fillStyle='white';x.fillRect(0,0,z,z);x.fillStyle='black';for(var r=0;r<n;r++)for(var k=0;k<n;k++)if(q.isDark(r,k))x.fillRect((k+4)*s,(r+4)*s,s,s);</script></body></html>", script, payload];
    [webView loadHTMLString:html baseURL:nil];
    [controller.navigationController pushViewController:screen animated:true];
}

+ (void)installOverlayView:(UIView *)view inController:(UIViewController *)controller
{
    if (![controller conformsToProtocol:@protocol(OGPluginUIOverlayHost)] || view == nil)
        return;
    UIView *container = [(UIViewController<OGPluginUIOverlayHost> *)controller pluginUIOverlayContainer];
    if (container == nil)
        return;
    CGRect frame = container.bounds;
    if ([controller conformsToProtocol:@protocol(OGPluginUIProfileHost)] || [controller conformsToProtocol:@protocol(OGPluginUISettingsHost)] || [controller conformsToProtocol:@protocol(OGPluginUIDialogsHost)])
    {
        UINavigationController *navigation = controller.navigationController;
        if (navigation != nil && !navigation.navigationBarHidden)
        {
            CGRect bar = [navigation.navigationBar convertRect:navigation.navigationBar.bounds toView:container];
            CGFloat top = MIN(CGRectGetMaxY(frame), MAX(CGRectGetMinY(frame), CGRectGetMaxY(bar)));
            frame.size.height = MAX(0.0f, CGRectGetMaxY(frame) - top);
            frame.origin.y = top;
        }
    }
    view.frame = frame;
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [container addSubview:view];
}

+ (UIView *)installFloatingScene:(NSDictionary *)description identifier:(NSString *)identifier size:(CGFloat)size offsetX:(CGFloat)x offsetY:(CGFloat)y inController:(UIViewController *)controller
{
    if (identifier.length == 0 || ![controller conformsToProtocol:@protocol(OGPluginUIConversationHost)])
        return nil;
    OGPluginUIFloatingView *view = [[OGPluginUIFloatingView alloc] initWithDescription:description identifier:identifier size:size offsetX:x offsetY:y];
    [self installOverlayView:view inController:controller];
    return view.superview != nil ? view : nil;
}

+ (UIView *)presentScene:(NSDictionary *)description identifier:(NSString *)identifier hint:(NSString *)hint inController:(UIViewController *)controller
{
    UIWindow *window = controller.view.window;
    if (window == nil || identifier.length == 0 || ![controller conformsToProtocol:@protocol(OGPluginUIConversationHost)])
        return nil;
    OGPluginUIPresentedScene *view = [[OGPluginUIPresentedScene alloc] initWithDescription:description identifier:identifier hint:hint];
    view.frame = window.bounds;
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [window addSubview:view];
    return view;
}

@end

#endif
