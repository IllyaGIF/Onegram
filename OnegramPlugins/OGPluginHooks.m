#import "OGPluginHooks.h"

#if OG_PLUGINS_AVAILABLE

#import "OGPythonBridge.h"
#import "OGPythonRuntime.h"
#import "OGPluginUI.h"
#import "OGPluginHost.h"

#include <pthread.h>
#include <stdlib.h>
#include <string.h>

typedef struct
{
    int32_t *values;
    NSUInteger count;
} OGPluginHookFilter;

static OGPluginHookFilter OGPluginHookFilters[OGPluginHookKindCount];
static pthread_rwlock_t OGPluginHookFiltersLock = PTHREAD_RWLOCK_INITIALIZER;
static volatile NSInteger OGPluginHooksAccount = 0;
static volatile int32_t OGPluginHooksLinkInterception = 0;
static NSSet *OGPluginHooksDocumentExtensions = nil;
static pthread_mutex_t OGPluginHooksDocumentExtensionsLock = PTHREAD_MUTEX_INITIALIZER;
static NSSet *OGPluginHooksMenuTypes = nil;
static pthread_mutex_t OGPluginHooksMenuTypesLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t OGPluginHooksMenuCacheLock = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary *OGPluginHooksMenuCache = nil;
static NSMutableSet *OGPluginHooksMenuPending = nil;
static NSUInteger OGPluginHooksMenuGeneration = 0;

static dispatch_queue_t OGPluginHooksMenuQueue(void)
{
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("com.onegram.plugins.menu-items", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

static NSString *OGPluginHooksMenuKey(NSString *menuType, NSDictionary *context)
{
    NSMutableString *key = [[NSMutableString alloc] initWithString:menuType];
    NSArray *names = [[context allKeys] sortedArrayUsingComparator:^NSComparisonResult(id left, id right)
    {
        return [[left description] compare:[right description]];
    }];
    for (id name in names)
    {
        id value = context[name];
        [key appendFormat:@"|%@=%@", name, value];
    }
    return key;
}

NSString *const OGPluginMenuTypeMessageContext = @"MESSAGE_CONTEXT_MENU";
NSString *const OGPluginMenuTypeDrawer = @"DRAWER_MENU";
NSString *const OGPluginMenuTypeMain = @"MAIN_MENU";
NSString *const OGPluginMenuTypeChatAction = @"CHAT_ACTION_MENU";
NSString *const OGPluginMenuTypeProfileAction = @"PROFILE_ACTION_MENU";

@interface OGPluginHookOutcome ()

- (instancetype)initWithAction:(OGPluginHookAction)action data:(NSData *)data parameters:(NSDictionary *)parameters errorCode:(int32_t)errorCode errorDescription:(NSString *)errorDescription;

@end

@implementation OGPluginHookOutcome

- (instancetype)initWithAction:(OGPluginHookAction)action data:(NSData *)data parameters:(NSDictionary *)parameters errorCode:(int32_t)errorCode errorDescription:(NSString *)errorDescription
{
    self = [super init];
    if (self != nil)
    {
        _action = action;
        _data = data;
        _parameters = parameters;
        _errorCode = errorCode;
        _errorDescription = errorDescription;
    }
    return self;
}

+ (OGPluginHookOutcome *)continueOutcome
{
    static OGPluginHookOutcome *outcome = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        outcome = [[OGPluginHookOutcome alloc] initWithAction:OGPluginHookActionContinue data:nil parameters:nil errorCode:0 errorDescription:nil];
    });
    return outcome;
}

@end

@interface OGPluginHooksBoundedCall : NSObject
{
@public
    dispatch_semaphore_t _semaphore;
    OGPluginHookOutcome *_outcome;
    bool _finished;
    bool _abandoned;
}

@end

@implementation OGPluginHooksBoundedCall

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _semaphore = dispatch_semaphore_create(0);
    return self;
}

- (void)dealloc
{
#if !OS_OBJECT_USE_OBJC
    if (_semaphore != NULL)
        dispatch_release(_semaphore);
#endif
}

@end

static const NSTimeInterval OGPluginHooksNetworkBudget = 1.5;
static pthread_mutex_t OGPluginHooksBoundedLock = PTHREAD_MUTEX_INITIALIZER;
static NSUInteger OGPluginHooksBoundedStalled = 0;

static dispatch_queue_t OGPluginHooksNetworkQueue(void)
{
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("com.onegram.plugins.network-hooks", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

static OGPluginHookOutcome *OGPluginHooksRunBounded(const char *kind, OGPluginHookOutcome *(^work)(void))
{
    if ([NSThread isMainThread])
        return work();
    pthread_mutex_lock(&OGPluginHooksBoundedLock);
    bool stalled = OGPluginHooksBoundedStalled != 0;
    pthread_mutex_unlock(&OGPluginHooksBoundedLock);
    if (stalled)
        return [OGPluginHookOutcome continueOutcome];
    OGPluginHooksBoundedCall *call = [[OGPluginHooksBoundedCall alloc] init];
    dispatch_async(OGPluginHooksNetworkQueue(), ^
    {
        OGPluginHookOutcome *outcome = work();
        pthread_mutex_lock(&OGPluginHooksBoundedLock);
        call->_outcome = outcome;
        call->_finished = true;
        if (call->_abandoned)
            OGPluginHooksBoundedStalled--;
        pthread_mutex_unlock(&OGPluginHooksBoundedLock);
        dispatch_semaphore_signal(call->_semaphore);
    });
    dispatch_semaphore_wait(call->_semaphore, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(OGPluginHooksNetworkBudget * NSEC_PER_SEC)));
    pthread_mutex_lock(&OGPluginHooksBoundedLock);
    OGPluginHookOutcome *outcome = call->_outcome;
    bool finished = call->_finished;
    if (!finished)
    {
        call->_abandoned = true;
        OGPluginHooksBoundedStalled++;
    }
    pthread_mutex_unlock(&OGPluginHooksBoundedLock);
    if (!finished)
    {
        OGPythonLog(6, @"pysdk", [NSString stringWithFormat:@"A %s hook exceeded %.1f s; network hooks are bypassed until it returns", kind, OGPluginHooksNetworkBudget]);
        return [OGPluginHookOutcome continueOutcome];
    }
    return outcome ?: [OGPluginHookOutcome continueOutcome];
}

static int OGPluginHooksCompare(const void *left, const void *right)
{
    int32_t a = *(const int32_t *)left;
    int32_t b = *(const int32_t *)right;
    return a < b ? -1 : (a > b ? 1 : 0);
}

bool OGPluginHooksSetFilter(OGPluginHookKind kind, const int32_t *constructors, NSUInteger count)
{
    if (kind < 0 || kind >= OGPluginHookKindCount)
        return true;
    int32_t *values = NULL;
    if (count != 0)
    {
        if (count > SIZE_MAX / sizeof(int32_t))
            return false;
        values = malloc(sizeof(int32_t) * count);
        if (values == NULL)
            return false;
        memcpy(values, constructors, sizeof(int32_t) * count);
        qsort(values, count, sizeof(int32_t), OGPluginHooksCompare);
    }
    pthread_rwlock_wrlock(&OGPluginHookFiltersLock);
    int32_t *previous = OGPluginHookFilters[kind].values;
    OGPluginHookFilters[kind].values = values;
    OGPluginHookFilters[kind].count = count;
    pthread_rwlock_unlock(&OGPluginHookFiltersLock);
    free(previous);
    return true;
}

bool OGPluginHooksWantsKind(OGPluginHookKind kind)
{
    if (kind < 0 || kind >= OGPluginHookKindCount)
        return false;
    pthread_rwlock_rdlock(&OGPluginHookFiltersLock);
    bool result = OGPluginHookFilters[kind].count != 0;
    pthread_rwlock_unlock(&OGPluginHookFiltersLock);
    return result;
}

bool OGPluginHooksWantsConstructor(OGPluginHookKind kind, int32_t constructor)
{
    if (kind < 0 || kind >= OGPluginHookKindCount)
        return false;
    pthread_rwlock_rdlock(&OGPluginHookFiltersLock);
    OGPluginHookFilter filter = OGPluginHookFilters[kind];
    bool result = filter.count != 0 && bsearch(&constructor, filter.values, filter.count, sizeof(int32_t), OGPluginHooksCompare) != NULL;
    pthread_rwlock_unlock(&OGPluginHookFiltersLock);
    return result;
}

bool OGPluginHooksWantsPayload(OGPluginHookKind kind, NSData *payload)
{
    if (payload.length < sizeof(int32_t))
        return false;
    int32_t constructor = 0;
    memcpy(&constructor, payload.bytes, sizeof(int32_t));
    return OGPluginHooksWantsConstructor(kind, constructor);
}

void OGPluginHooksSetSelectedAccount(NSInteger account)
{
    OGPluginHooksAccount = account;
    __sync_synchronize();
}

void OGPluginHooksNotifyAccountChanged(NSInteger account)
{
    if (!OGPythonRuntimeIsRunning())
        return;
    [[OGPythonRuntime sharedRuntime] performInteractiveBlock:^
    {
        @autoreleasepool
        {
            PyObject *result = OGPythonCallHandler("account_changed", Py_BuildValue("(n)", (Py_ssize_t)account));
            Py_XDECREF(result);
        }
    }];
}

NSInteger OGPluginHooksSelectedAccount(void)
{
    __sync_synchronize();
    return OGPluginHooksAccount;
}

static PyObject *OGPluginHooksBytes(NSData *data)
{
    if (data == nil)
        Py_RETURN_NONE;
    return PyBytes_FromStringAndSize(data.bytes, (Py_ssize_t)data.length);
}

static bool OGPluginHooksParseAction(PyObject *result, OGPluginHookAction *action)
{
    if (result == NULL || result == Py_None)
        return false;
    if (!PyTuple_Check(result) || PyTuple_GET_SIZE(result) < 1)
    {
        PyErr_SetString(PyExc_TypeError, "hook dispatcher returned an invalid result");
        OGPythonReportException(@"hook dispatcher");
        return false;
    }
    long value = PyLong_AsLong(PyTuple_GET_ITEM(result, 0));
    if (value == -1 && PyErr_Occurred())
    {
        OGPythonReportException(@"hook dispatcher");
        return false;
    }
    if (value != OGPluginHookActionCancel && value != OGPluginHookActionReplace)
        return false;
    *action = (OGPluginHookAction)value;
    return true;
}

static NSData *OGPluginHooksTupleData(PyObject *result, Py_ssize_t index)
{
    if (PyTuple_GET_SIZE(result) <= index)
        return nil;
    PyObject *item = PyTuple_GET_ITEM(result, index);
    if (!PyBytes_Check(item))
        return nil;
    return [[NSData alloc] initWithBytes:PyBytes_AS_STRING(item) length:(NSUInteger)PyBytes_GET_SIZE(item)];
}

static OGPluginHookOutcome *OGPluginHooksDataOutcome(const char *handler, PyObject *arguments)
{
    PyObject *result = OGPythonCallHandler(handler, arguments);
    OGPluginHookOutcome *outcome = [OGPluginHookOutcome continueOutcome];
    OGPluginHookAction action = OGPluginHookActionContinue;
    if (OGPluginHooksParseAction(result, &action))
    {
        NSData *data = action == OGPluginHookActionReplace ? OGPluginHooksTupleData(result, 1) : nil;
        if (action == OGPluginHookActionCancel || data != nil)
            outcome = [[OGPluginHookOutcome alloc] initWithAction:action data:data parameters:nil errorCode:0 errorDescription:nil];
    }
    Py_XDECREF(result);
    return outcome;
}

OGPluginHookOutcome *OGPluginHooksProcessRequest(NSInteger account, NSData *payload)
{
    if (!OGPythonRuntimeIsRunning() || !OGPluginHooksWantsPayload(OGPluginHookKindRequest, payload))
        return [OGPluginHookOutcome continueOutcome];
    return OGPluginHooksRunBounded("request", ^OGPluginHookOutcome *
    {
        int state = OGPythonRuntimeEnterKind("request");
        OGPluginHookOutcome *outcome = nil;
        @autoreleasepool
        {
            outcome = OGPluginHooksDataOutcome("request", Py_BuildValue("(nN)", (Py_ssize_t)account, OGPluginHooksBytes(payload)));
        }
        OGPythonRuntimeLeave(state);
        return outcome;
    });
}

OGPluginHookOutcome *OGPluginHooksProcessUpdates(NSInteger account, NSData *updates)
{
    if (!OGPythonRuntimeIsRunning() || !OGPluginHooksWantsPayload(OGPluginHookKindUpdates, updates))
        return [OGPluginHookOutcome continueOutcome];
    return OGPluginHooksRunBounded("updates", ^OGPluginHookOutcome *
    {
        int state = OGPythonRuntimeEnterKind("updates");
        OGPluginHookOutcome *outcome = nil;
        @autoreleasepool
        {
            outcome = OGPluginHooksDataOutcome("updates", Py_BuildValue("(nN)", (Py_ssize_t)account, OGPluginHooksBytes(updates)));
        }
        OGPythonRuntimeLeave(state);
        return outcome;
    });
}

OGPluginHookOutcome *OGPluginHooksProcessResponse(NSInteger account, NSData *request, NSData *response, int32_t errorCode, NSString *errorDescription)
{
    if (!OGPythonRuntimeIsRunning() || request == nil)
        return [OGPluginHookOutcome continueOutcome];
    if (!OGPluginHooksWantsPayload(OGPluginHookKindRequest, request) && !OGPluginHooksWantsKind(OGPluginHookKindUpdates))
        return [OGPluginHookOutcome continueOutcome];
    return OGPluginHooksRunBounded("response", ^OGPluginHookOutcome *
    {
        int state = OGPythonRuntimeEnterKind("response");
        OGPluginHookOutcome *outcome = nil;
        @autoreleasepool
        {
            PyObject *description = OGPythonStringFromNSString(errorDescription);
            PyObject *result = OGPythonCallHandler("response", Py_BuildValue("(nNNiN)", (Py_ssize_t)account, OGPluginHooksBytes(request), OGPluginHooksBytes(response), (int)errorCode, description));
            outcome = [OGPluginHookOutcome continueOutcome];
            OGPluginHookAction action = OGPluginHookActionContinue;
            if (OGPluginHooksParseAction(result, &action))
            {
                if (action == OGPluginHookActionCancel)
                    outcome = [[OGPluginHookOutcome alloc] initWithAction:action data:nil parameters:nil errorCode:0 errorDescription:nil];
                else
                {
                    NSData *data = OGPluginHooksTupleData(result, 1);
                    int32_t code = 0;
                    NSString *text = nil;
                    if (data == nil && PyTuple_GET_SIZE(result) >= 4)
                    {
                        code = (int32_t)PyLong_AsLong(PyTuple_GET_ITEM(result, 2));
                        if (PyErr_Occurred())
                            OGPythonReportException(@"response hook");
                        PyObject *item = PyTuple_GET_ITEM(result, 3);
                        if (PyUnicode_Check(item))
                            text = OGPythonToFoundation(item);
                    }
                    if (data != nil || text != nil)
                        outcome = [[OGPluginHookOutcome alloc] initWithAction:action data:data parameters:nil errorCode:code errorDescription:text];
                }
            }
            Py_XDECREF(result);
        }
        OGPythonRuntimeLeave(state);
        return outcome;
    });
}

OGPluginHookOutcome *OGPluginHooksProcessSendMessage(NSInteger account, NSDictionary *parameters)
{
    if (!OGPythonRuntimeIsRunning() || parameters == nil || (!OGPluginHooksWantsKind(OGPluginHookKindSendMessage) && !OGPluginUIWants(OGPluginUIInterestSendMessages)))
        return [OGPluginHookOutcome continueOutcome];
    int state = OGPythonRuntimeEnterKind("send_message");
    OGPluginHookOutcome *outcome = nil;
    @autoreleasepool
    {
        PyObject *result = OGPythonCallHandler("send_message", Py_BuildValue("(nN)", (Py_ssize_t)account, OGPythonFromFoundation(parameters)));
        outcome = [OGPluginHookOutcome continueOutcome];
        OGPluginHookAction action = OGPluginHookActionContinue;
        if (OGPluginHooksParseAction(result, &action))
        {
            if (action == OGPluginHookActionCancel)
                outcome = [[OGPluginHookOutcome alloc] initWithAction:action data:nil parameters:nil errorCode:0 errorDescription:nil];
            else if (PyTuple_GET_SIZE(result) >= 2 && PyDict_Check(PyTuple_GET_ITEM(result, 1)))
                outcome = [[OGPluginHookOutcome alloc] initWithAction:action data:nil parameters:OGPythonToFoundation(PyTuple_GET_ITEM(result, 1)) errorCode:0 errorDescription:nil];
        }
        Py_XDECREF(result);
    }
    OGPythonRuntimeLeave(state);
    return outcome;
}

void OGPluginHooksProcessSendMessageAsync(NSInteger account, NSDictionary *parameters, void (^completion)(OGPluginHookOutcome *outcome))
{
    if (!OGPythonRuntimeIsRunning() || parameters == nil || (!OGPluginHooksWantsKind(OGPluginHookKindSendMessage) && !OGPluginUIWants(OGPluginUIInterestSendMessages)))
    {
        if (completion != nil)
            completion([OGPluginHookOutcome continueOutcome]);
        return;
    }
    [[OGPythonRuntime sharedRuntime] performInteractiveBlock:^
    {
        OGPluginHookOutcome *outcome = OGPluginHooksProcessSendMessage(account, parameters);
        if (completion != nil)
            dispatch_async(dispatch_get_main_queue(), ^{ completion(outcome); });
    }];
}

void OGPluginHooksSetLinkInterception(bool enabled)
{
    OGPluginHooksLinkInterception = enabled ? 1 : 0;
    __sync_synchronize();
}

bool OGPluginHooksWantsLinks(void)
{
    __sync_synchronize();
    return OGPluginHooksLinkInterception != 0;
}

static bool OGPluginHooksTruth(PyObject *result, NSString *context)
{
    if (result == NULL)
        return false;
    int value = PyObject_IsTrue(result);
    Py_DECREF(result);
    if (value < 0)
    {
        OGPythonReportException(context);
        return false;
    }
    return value != 0;
}

bool OGPluginHooksProcessOpenLink(NSString *url, OGPluginLinkPhase phase)
{
    if (url.length == 0 || !OGPluginHooksWantsLinks() || !OGPythonRuntimeIsRunning())
        return false;
    int state = OGPythonRuntimeEnterKind("open_link");
    bool handled = false;
    @autoreleasepool
    {
        PyObject *result = OGPythonCallHandler("open_link", Py_BuildValue("(NN)", OGPythonStringFromNSString(url), PyUnicode_FromString(phase == OGPluginLinkPhaseAfter ? "after" : "before")));
        handled = OGPluginHooksTruth(result, @"open_link");
    }
    OGPythonRuntimeLeave(state);
    return handled && phase == OGPluginLinkPhaseBefore;
}

void OGPluginHooksProcessOpenLinkAsync(NSString *url, OGPluginLinkPhase phase, void (^completion)(bool handled))
{
    if (url.length == 0 || !OGPluginHooksWantsLinks() || !OGPythonRuntimeIsRunning())
    {
        if (completion != nil)
            completion(false);
        return;
    }
    [[OGPythonRuntime sharedRuntime] performInteractiveBlock:^
    {
        bool handled = OGPluginHooksProcessOpenLink(url, phase);
        if (completion != nil)
            dispatch_async(dispatch_get_main_queue(), ^{ completion(handled); });
    }];
}

void OGPluginHooksSetDocumentExtensions(NSArray *extensions)
{
    NSMutableSet *values = [[NSMutableSet alloc] init];
    for (id extension in extensions)
    {
        if ([extension isKindOfClass:[NSString class]] && [extension length] != 0)
            [values addObject:[extension lowercaseString]];
    }
    NSSet *result = values.count != 0 ? [values copy] : nil;
    pthread_mutex_lock(&OGPluginHooksDocumentExtensionsLock);
    OGPluginHooksDocumentExtensions = result;
    pthread_mutex_unlock(&OGPluginHooksDocumentExtensionsLock);
}

bool OGPluginHooksWantsDocument(NSString *fileName)
{
    NSString *extension = [[fileName pathExtension] lowercaseString];
    if (extension.length == 0)
        return false;
    pthread_mutex_lock(&OGPluginHooksDocumentExtensionsLock);
    bool result = [OGPluginHooksDocumentExtensions containsObject:extension];
    pthread_mutex_unlock(&OGPluginHooksDocumentExtensionsLock);
    return result;
}

bool OGPluginHooksProcessOpenDocument(NSInteger account, NSString *place, NSString *path, NSString *fileName, int64_t peerId, int32_t messageId)
{
    NSString *name = fileName.length != 0 ? fileName : [path lastPathComponent];
    if (path.length == 0 || !OGPluginHooksWantsDocument(name) || !OGPythonRuntimeIsRunning())
        return false;
    int state = OGPythonRuntimeEnterKind("open_document");
    bool handled = false;
    @autoreleasepool
    {
        PyObject *result = OGPythonCallHandler("open_document", Py_BuildValue("(nNNNLi)", (Py_ssize_t)account, OGPythonStringFromNSString(place.length != 0 ? place : @"UNKNOWN"), OGPythonStringFromNSString(path), OGPythonStringFromNSString(name), (long long)peerId, (int)messageId));
        handled = OGPluginHooksTruth(result, @"open_document");
    }
    OGPythonRuntimeLeave(state);
    return handled;
}

void OGPluginHooksSetMenuTypes(NSArray *types)
{
    NSSet *result = types.count != 0 ? [[NSSet alloc] initWithArray:types] : nil;
    pthread_mutex_lock(&OGPluginHooksMenuTypesLock);
    OGPluginHooksMenuTypes = result;
    pthread_mutex_unlock(&OGPluginHooksMenuTypesLock);
    OGPluginHooksInvalidateMenus();
}

void OGPluginHooksInvalidateMenus(void)
{
    pthread_mutex_lock(&OGPluginHooksMenuCacheLock);
    OGPluginHooksMenuGeneration++;
    [OGPluginHooksMenuCache removeAllObjects];
    [OGPluginHooksMenuPending removeAllObjects];
    pthread_mutex_unlock(&OGPluginHooksMenuCacheLock);
}

bool OGPluginHooksWantsMenu(NSString *menuType)
{
    if (menuType.length == 0)
        return false;
    pthread_mutex_lock(&OGPluginHooksMenuTypesLock);
    bool result = [OGPluginHooksMenuTypes containsObject:menuType];
    pthread_mutex_unlock(&OGPluginHooksMenuTypesLock);
    return result;
}

NSArray *OGPluginHooksMenuItems(NSString *menuType, NSDictionary *context)
{
    if (!OGPluginHooksWantsMenu(menuType) || !OGPythonRuntimeIsRunning())
        return @[];
    NSDictionary *snapshot = [context copy] ?: @{};
    NSString *key = OGPluginHooksMenuKey(menuType, snapshot);
    pthread_mutex_lock(&OGPluginHooksMenuCacheLock);
    NSArray *cached = OGPluginHooksMenuCache[key];
    bool pending = [OGPluginHooksMenuPending containsObject:key];
    NSUInteger generation = OGPluginHooksMenuGeneration;
    if (!pending && cached == nil)
    {
        if (OGPluginHooksMenuPending == nil)
            OGPluginHooksMenuPending = [[NSMutableSet alloc] init];
        [OGPluginHooksMenuPending addObject:key];
    }
    pthread_mutex_unlock(&OGPluginHooksMenuCacheLock);
    if (!pending && cached == nil)
    {
        dispatch_async(OGPluginHooksMenuQueue(), ^
        {
            @autoreleasepool
            {
                NSMutableArray *items = [[NSMutableArray alloc] init];
                if (OGPythonRuntimeIsRunning())
                {
                    int state = OGPythonRuntimeEnterKind("menu_items");
                    PyObject *result = OGPythonCallHandler("menu_items", Py_BuildValue("(NN)", OGPythonStringFromNSString(menuType), OGPythonFromFoundation(snapshot)));
                    id value = result != NULL ? OGPythonToFoundation(result) : nil;
                    Py_XDECREF(result);
                    if ([value isKindOfClass:[NSArray class]])
                        for (id item in value)
                            if ([item isKindOfClass:[NSDictionary class]] && [item[@"id"] isKindOfClass:[NSString class]] && [item[@"plugin"] isKindOfClass:[NSString class]] && [item[@"text"] isKindOfClass:[NSString class]])
                                [items addObject:item];
                    OGPythonRuntimeLeave(state);
                }
                pthread_mutex_lock(&OGPluginHooksMenuCacheLock);
                bool current = generation == OGPluginHooksMenuGeneration;
                if (current)
                {
                    if (OGPluginHooksMenuCache == nil)
                        OGPluginHooksMenuCache = [[NSMutableDictionary alloc] init];
                    if (OGPluginHooksMenuCache.count >= 64)
                        [OGPluginHooksMenuCache removeAllObjects];
                    OGPluginHooksMenuCache[key] = [items copy];
                    [OGPluginHooksMenuPending removeObject:key];
                }
                pthread_mutex_unlock(&OGPluginHooksMenuCacheLock);
                if (current)
                    dispatch_async(dispatch_get_main_queue(), ^
                    {
                        [[NSNotificationCenter defaultCenter] postNotificationName:OGPluginsEventNotification object:nil userInfo:@{ OGPluginsEventNameKey: @"menu_snapshot" }];
                    });
            }
        });
    }
    return cached ?: @[];
}

bool OGPluginHooksPerformMenuItem(NSString *menuType, NSString *pluginId, NSString *itemId, NSDictionary *context, bool longPress)
{
    if (menuType.length == 0 || pluginId.length == 0 || itemId.length == 0 || !OGPythonRuntimeIsRunning())
        return false;
    NSString *type = [menuType copy];
    NSString *plugin = [pluginId copy];
    NSString *identifier = [itemId copy];
    NSDictionary *snapshot = [context copy] ?: @{};
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (!OGPythonRuntimeIsRunning())
            return;
        int state = OGPythonRuntimeEnterKind("menu_click");
        @autoreleasepool
        {
            PyObject *result = OGPythonCallHandler("menu_click", Py_BuildValue("(NNNNN)", OGPythonStringFromNSString(type), OGPythonStringFromNSString(plugin), OGPythonStringFromNSString(identifier), OGPythonFromFoundation(snapshot), PyBool_FromLong(longPress)));
            OGPluginHooksTruth(result, @"menu_click");
        }
        OGPythonRuntimeLeave(state);
    });
    return true;
}

#endif
