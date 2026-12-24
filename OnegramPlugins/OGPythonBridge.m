#import "OGPythonBridge.h"

#if OG_PLUGINS_AVAILABLE

#import "OGPluginHooks.h"
#import "OGPluginHost.h"
#import "OGGraphicsPresentation.h"
#import "OGPythonRuntime.h"
#import "OGPythonObjC.h"
#import "OGPythonAudit.h"

#include <pthread.h>

NSString *const OGPluginsEventNotification = @"OGPluginsEventNotification";
NSString *const OGPluginsEventNameKey = @"name";
NSString *const OGPluginsEventPayloadKey = @"payload";

static PyObject *OGPythonHandlerObject = NULL;
static PyObject *OGPythonHandlerNames = NULL;
static id<OGPluginHost> OGPythonHost = nil;
static pthread_mutex_t OGPythonRequestsLock = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary *OGPythonRequests = nil;
static long long OGPythonNextRequest = 1;
static pthread_mutex_t OGPythonDownloadsLock = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary *OGPythonDownloads = nil;
static long long OGPythonNextDownload = 1;

static dispatch_queue_t OGPythonDownloadQueue(void)
{
    static dispatch_once_t onceToken;
    static dispatch_queue_t queue;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("com.onegram.plugins.download-callbacks", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

static dispatch_queue_t OGPythonRequestCallbackQueue(void)
{
    static dispatch_once_t onceToken;
    static dispatch_queue_t queue;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("com.onegram.plugins.request-callbacks", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

@interface OGPythonPendingRequest : NSObject
{
@public
    PyObject *_callback;
    id _token;
    bool _finished;
}

@end

@implementation OGPythonPendingRequest

@end

@interface OGPythonPendingDownload : NSObject
{
@public
    PyObject *_progress;
    PyObject *_completion;
    id _token;
    int64_t _progressLoaded;
    int64_t _progressTotal;
    bool _progressScheduled;
}
@end

@implementation OGPythonPendingDownload
@end

void OGPluginsSetHost(id<OGPluginHost> host)
{
    pthread_mutex_lock(&OGPythonRequestsLock);
    OGPythonHost = host;
    pthread_mutex_unlock(&OGPythonRequestsLock);
}

id<OGPluginHost> OGPluginsHost(void)
{
    pthread_mutex_lock(&OGPythonRequestsLock);
    id<OGPluginHost> host = OGPythonHost;
    pthread_mutex_unlock(&OGPythonRequestsLock);
    return host;
}
static pthread_mutex_t OGPythonQueuesLock = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary *OGPythonQueues = nil;

static NSString *OGPythonStringFromObject(PyObject *object)
{
    if (object == NULL)
        return nil;
    PyObject *text = PyObject_Str(object);
    if (text == NULL)
    {
        PyErr_Clear();
        return nil;
    }
    const char *utf8 = PyUnicode_AsUTF8(text);
    NSString *result = utf8 != NULL ? [[NSString alloc] initWithUTF8String:utf8] : nil;
    if (utf8 == NULL)
        PyErr_Clear();
    Py_DECREF(text);
    return result;
}

void OGPythonLog(NSInteger priority, NSString *tag, NSString *text)
{
    static const char levels[] = "??VDIWEA";
    char level = priority >= 0 && priority < (NSInteger)(sizeof(levels) - 1) ? levels[priority] : 'I';
    NSLog(@"%c %@: %@", level, tag ?: @"pysdk", text ?: @"");
}

static PyObject *OGPythonNativeType(void)
{
    static PyObject *type = NULL;
    if (type == NULL)
    {
        PyObject *module = PyImport_ImportModule("onegram.objc.runtime");
        type = module != NULL ? PyObject_GetAttrString(module, "ObjCInstance") : NULL;
        Py_XDECREF(module);
        if (type == NULL)
            PyErr_Clear();
    }
    return type;
}

PyObject *OGPythonStringFromNSString(NSString *string)
{
    if (string == nil)
        Py_RETURN_NONE;
    NSUInteger length = string.length;
    if (length == 0)
        return PyUnicode_FromStringAndSize("", 0);
    if (length > PY_SSIZE_T_MAX / sizeof(unichar))
        return PyErr_NoMemory();
    Py_ssize_t byteCount = (Py_ssize_t)length * sizeof(unichar);
    unichar *characters = PyMem_Malloc((size_t)byteCount);
    if (characters == NULL)
        return PyErr_NoMemory();
    [string getCharacters:characters range:NSMakeRange(0, length)];
    int byteorder = -1;
    PyObject *result = PyUnicode_DecodeUTF16((const char *)characters, byteCount, "surrogatepass", &byteorder);
    PyMem_Free(characters);
    return result;
}

static PyObject *OGPythonNativeObject(id object)
{
    PyObject *type = OGPythonNativeType();
    if (type == NULL)
        return OGPythonStringFromNSString([object description]);
    PyObject *pointer = PyLong_FromVoidPtr((__bridge void *)object);
    if (pointer == NULL)
        return NULL;
    PyObject *result = PyObject_CallFunctionObjArgs(type, pointer, NULL);
    Py_DECREF(pointer);
    return result;
}

static id OGPythonForeignObject(PyObject *object)
{
    PyObject *type = OGPythonNativeType();
    if (type != NULL && PyObject_TypeCheck(object, (PyTypeObject *)type))
    {
        PyObject *pointer = PyObject_GetAttrString(object, "pointer");
        void *address = pointer != NULL ? PyLong_AsVoidPtr(pointer) : NULL;
        Py_XDECREF(pointer);
        if (PyErr_Occurred())
        {
            PyErr_Clear();
            return nil;
        }
        return (__bridge id)address;
    }
    return OGPythonStringFromObject(object);
}

static const unsigned int OGPythonBridgeMaximumDepth = 256;

static PyObject *OGPythonFromFoundationAtDepth(id object, unsigned int depth)
{
    if (object == nil || object == [NSNull null])
        Py_RETURN_NONE;
    if ([object isKindOfClass:[NSString class]])
        return OGPythonStringFromNSString((NSString *)object);
    if ([object isKindOfClass:[NSNumber class]])
    {
        NSNumber *number = object;
        if (CFGetTypeID((__bridge CFTypeRef)number) == CFBooleanGetTypeID())
            return PyBool_FromLong([number boolValue]);
        const char *type = [number objCType];
        if (strcmp(type, @encode(float)) == 0 || strcmp(type, @encode(double)) == 0)
            return PyFloat_FromDouble([number doubleValue]);
        if (strcmp(type, @encode(unsigned long long)) == 0 || strcmp(type, @encode(unsigned long)) == 0)
            return PyLong_FromUnsignedLongLong([number unsignedLongLongValue]);
        return PyLong_FromLongLong([number longLongValue]);
    }
    if ([object isKindOfClass:[NSData class]])
    {
        NSData *data = object;
        return PyBytes_FromStringAndSize(data.bytes, (Py_ssize_t)data.length);
    }
    if (depth >= OGPythonBridgeMaximumDepth && ([object isKindOfClass:[NSArray class]] || [object isKindOfClass:[NSDictionary class]]))
    {
        PyErr_SetString(PyExc_RecursionError, "Foundation value is nested too deeply");
        return NULL;
    }
    if ([object isKindOfClass:[NSArray class]])
    {
        NSArray *array = object;
        PyObject *list = PyList_New((Py_ssize_t)array.count);
        if (list == NULL)
            return NULL;
        Py_ssize_t index = 0;
        for (id item in array)
        {
            PyObject *value = OGPythonFromFoundationAtDepth(item, depth + 1);
            if (value == NULL)
            {
                Py_DECREF(list);
                return NULL;
            }
            PyList_SET_ITEM(list, index++, value);
        }
        return list;
    }
    if ([object isKindOfClass:[NSDictionary class]])
    {
        NSDictionary *dictionary = object;
        PyObject *result = PyDict_New();
        if (result == NULL)
            return NULL;
        for (id key in dictionary)
        {
            PyObject *pythonKey = OGPythonFromFoundationAtDepth(key, depth + 1);
            PyObject *pythonValue = pythonKey != NULL ? OGPythonFromFoundationAtDepth(dictionary[key], depth + 1) : NULL;
            if (pythonValue == NULL || PyDict_SetItem(result, pythonKey, pythonValue) != 0)
            {
                Py_XDECREF(pythonKey);
                Py_XDECREF(pythonValue);
                Py_DECREF(result);
                return NULL;
            }
            Py_DECREF(pythonKey);
            Py_DECREF(pythonValue);
        }
        return result;
    }
    return OGPythonNativeObject(object);
}

PyObject *OGPythonFromFoundation(id object)
{
    return OGPythonFromFoundationAtDepth(object, 0);
}

static id OGPythonToFoundationAtDepth(PyObject *object, unsigned int depth, BOOL *exceeded)
{
    if (object == NULL || object == Py_None)
        return nil;
    if (PyBool_Check(object))
        return @(object == Py_True);
    if (PyLong_Check(object))
    {
        int overflow = 0;
        long long value = PyLong_AsLongLongAndOverflow(object, &overflow);
        if (overflow > 0)
        {
            unsigned long long unsignedValue = PyLong_AsUnsignedLongLong(object);
            if (PyErr_Occurred())
            {
                PyErr_Clear();
                return nil;
            }
            return @(unsignedValue);
        }
        if (overflow < 0 || (value == -1 && PyErr_Occurred()))
        {
            PyErr_Clear();
            return nil;
        }
        return @(value);
    }
    if (PyFloat_Check(object))
        return @(PyFloat_AsDouble(object));
    if (PyUnicode_Check(object))
    {
        Py_ssize_t length = 0;
        const char *utf8 = PyUnicode_AsUTF8AndSize(object, &length);
        if (utf8 != NULL)
            return [[NSString alloc] initWithBytes:utf8 length:(NSUInteger)length encoding:NSUTF8StringEncoding];
        PyErr_Clear();
        PyObject *encoded = PyUnicode_AsEncodedString(object, "utf-16-le", "surrogatepass");
        if (encoded == NULL)
        {
            PyErr_Clear();
            return nil;
        }
        NSString *result = [[NSString alloc] initWithCharacters:(const unichar *)PyBytes_AS_STRING(encoded) length:(NSUInteger)(PyBytes_GET_SIZE(encoded) / sizeof(unichar))];
        Py_DECREF(encoded);
        return result;
    }
    if (PyBytes_Check(object))
        return [[NSData alloc] initWithBytes:PyBytes_AS_STRING(object) length:(NSUInteger)PyBytes_GET_SIZE(object)];
    if (PyByteArray_Check(object))
        return [[NSData alloc] initWithBytes:PyByteArray_AS_STRING(object) length:(NSUInteger)PyByteArray_GET_SIZE(object)];
    if ((PyDict_Check(object) || PyList_Check(object) || PyTuple_Check(object)) && depth >= OGPythonBridgeMaximumDepth)
    {
        *exceeded = YES;
        return nil;
    }
    if (PyDict_Check(object))
    {
        NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
        PyObject *key = NULL;
        PyObject *value = NULL;
        Py_ssize_t position = 0;
        while (PyDict_Next(object, &position, &key, &value))
        {
            id foundationKey = OGPythonToFoundationAtDepth(key, depth + 1, exceeded);
            if (*exceeded)
                return nil;
            if (foundationKey == nil)
                continue;
            id foundationValue = OGPythonToFoundationAtDepth(value, depth + 1, exceeded);
            if (*exceeded)
                return nil;
            result[foundationKey] = foundationValue ?: [NSNull null];
        }
        return result;
    }
    if (PyList_Check(object) || PyTuple_Check(object))
    {
        PyObject *sequence = PySequence_Fast(object, "sequence expected");
        if (sequence == NULL)
        {
            PyErr_Clear();
            return nil;
        }
        Py_ssize_t count = PySequence_Fast_GET_SIZE(sequence);
        NSMutableArray *result = [[NSMutableArray alloc] initWithCapacity:(NSUInteger)count];
        for (Py_ssize_t index = 0; index < count; index++)
        {
            id item = OGPythonToFoundationAtDepth(PySequence_Fast_GET_ITEM(sequence, index), depth + 1, exceeded);
            if (*exceeded)
            {
                Py_DECREF(sequence);
                return nil;
            }
            [result addObject:item ?: [NSNull null]];
        }
        Py_DECREF(sequence);
        return result;
    }
    return OGPythonForeignObject(object);
}

id OGPythonToFoundation(PyObject *object)
{
    BOOL exceeded = NO;
    id result = OGPythonToFoundationAtDepth(object, 0, &exceeded);
    return exceeded ? nil : result;
}

NSString *OGPythonTakeExceptionDescription(void)
{
    if (!PyErr_Occurred())
        return nil;
    PyObject *type = NULL;
    PyObject *value = NULL;
    PyObject *traceback = NULL;
    PyErr_Fetch(&type, &value, &traceback);
    PyErr_NormalizeException(&type, &value, &traceback);
    if (traceback != NULL && value != NULL)
        PyException_SetTraceback(value, traceback);
    NSString *description = nil;
    PyObject *module = PyImport_ImportModule("traceback");
    if (module != NULL)
    {
        PyObject *lines = PyObject_CallMethod(module, "format_exception", "OOO", type ?: Py_None, value ?: Py_None, traceback ?: Py_None);
        if (lines != NULL)
        {
            PyObject *separator = PyUnicode_FromString("");
            PyObject *joined = separator != NULL ? PyUnicode_Join(separator, lines) : NULL;
            description = OGPythonStringFromObject(joined);
            Py_XDECREF(joined);
            Py_XDECREF(separator);
            Py_DECREF(lines);
        }
        Py_DECREF(module);
    }
    if (description == nil)
        description = OGPythonStringFromObject(value) ?: @"unknown Python exception";
    PyErr_Clear();
    Py_XDECREF(type);
    Py_XDECREF(value);
    Py_XDECREF(traceback);
    return description;
}

void OGPythonReportException(NSString *context)
{
    if (!PyErr_Occurred())
        return;
    if (OGPythonHandlerObject != NULL)
    {
        PyObject *type = NULL;
        PyObject *value = NULL;
        PyObject *traceback = NULL;
        PyErr_Fetch(&type, &value, &traceback);
        PyErr_NormalizeException(&type, &value, &traceback);
        if (traceback != NULL && value != NULL)
            PyException_SetTraceback(value, traceback);
        PyObject *result = PyObject_CallMethod(OGPythonHandlerObject, "report_exception", "sO", [context UTF8String] ?: "", value ?: Py_None);
        Py_XDECREF(type);
        Py_XDECREF(value);
        Py_XDECREF(traceback);
        if (result != NULL)
        {
            Py_DECREF(result);
            return;
        }
    }
    OGPythonLog(6, @"pysdk", [NSString stringWithFormat:@"%@: %@", context, OGPythonTakeExceptionDescription()]);
}

PyObject *OGPythonCallHandler(const char *name, PyObject *arguments)
{
    if (arguments == NULL)
    {
        OGPythonReportException([NSString stringWithUTF8String:name]);
        return NULL;
    }
    if (OGPythonHandlerObject == NULL)
    {
        Py_DECREF(arguments);
        return NULL;
    }
    if (OGPythonHandlerNames == NULL)
        OGPythonHandlerNames = PyDict_New();
    if (OGPythonHandlerNames == NULL)
    {
        Py_DECREF(arguments);
        return NULL;
    }
    PyObject *methodName = PyDict_GetItemString(OGPythonHandlerNames, name);
    if (methodName == NULL)
    {
        methodName = PyUnicode_InternFromString(name);
        if (methodName == NULL)
        {
            Py_DECREF(arguments);
            return NULL;
        }
        int inserted = PyDict_SetItemString(OGPythonHandlerNames, name, methodName);
        Py_DECREF(methodName);
        if (inserted < 0)
        {
            Py_DECREF(arguments);
            return NULL;
        }
    }
    Py_ssize_t count = PyTuple_Size(arguments);
    PyObject *result = NULL;
    if (count >= 0)
    {
        PyObject *local[9];
        PyObject **values = count < 9 ? local : PyMem_Malloc(((size_t)count + 1) * sizeof(PyObject *));
        if (values != NULL)
        {
            PyObject *handler = Py_NewRef(OGPythonHandlerObject);
            Py_INCREF(methodName);
            values[0] = handler;
            for (Py_ssize_t i = 0; i < count; i++)
                values[i + 1] = PyTuple_GET_ITEM(arguments, i);
            result = PyObject_VectorcallMethod(methodName, values, (size_t)count + 1, NULL);
            Py_DECREF(methodName);
            Py_DECREF(handler);
            if (values != local)
                PyMem_Free(values);
        }
        else
            PyErr_NoMemory();
    }
    Py_DECREF(arguments);
    if (result == NULL)
        OGPythonReportException([NSString stringWithUTF8String:name]);
    return result;
}

static void OGPythonInvokeCallable(PyObject *callable)
{
    @autoreleasepool
    {
        int state = OGPythonRuntimeEnterKind("scheduled_callback");
        PyObject *result = PyObject_CallNoArgs(callable);
        if (result == NULL)
            OGPythonReportException(@"queued callback");
        else
            Py_DECREF(result);
        Py_DECREF(callable);
        OGPythonRuntimeLeave(state);
    }
}

static void OGPythonSchedule(dispatch_queue_t queue, PyObject *callable, double delay)
{
    Py_INCREF(callable);
    bool counted = queue != dispatch_get_main_queue();
    bool immediate = delay <= 0.0;
    dispatch_block_t block = ^
    {
        if (counted && !immediate)
            OGPythonRuntimeWorkBegin();
        OGPythonInvokeCallable(callable);
        if (counted)
            OGPythonRuntimeWorkEnd();
    };
    if (immediate)
    {
        if (counted)
            OGPythonRuntimeWorkBegin();
        dispatch_async(queue, block);
    }
    else
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * (double)NSEC_PER_SEC)), queue, block);
}

@interface OGPythonQueue : NSObject
{
@public
    dispatch_queue_t _queue;
}

@end

@implementation OGPythonQueue

- (void)dealloc
{
#if !OS_OBJECT_USE_OBJC
    if (_queue != NULL)
        dispatch_release(_queue);
#endif
}

@end

static dispatch_queue_t OGPythonQueueNamed(NSString *name)
{
    pthread_mutex_lock(&OGPythonQueuesLock);
    if (OGPythonQueues == nil)
        OGPythonQueues = [[NSMutableDictionary alloc] init];
    OGPythonQueue *entry = OGPythonQueues[name];
    if (entry == nil)
    {
        entry = [[OGPythonQueue alloc] init];
        NSString *label = [@"org.onegram.plugins." stringByAppendingString:name];
        entry->_queue = dispatch_queue_create([label UTF8String], DISPATCH_QUEUE_SERIAL);
        OGPythonQueues[name] = entry;
    }
    dispatch_queue_t queue = entry->_queue;
    pthread_mutex_unlock(&OGPythonQueuesLock);
    return queue;
}

static PyObject *OGPythonModuleLog(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        int priority = 4;
        const char *tag = NULL;
        const char *text = NULL;
        if (!PyArg_ParseTuple(arguments, "iss", &priority, &tag, &text))
            return NULL;
        NSString *tagString = [[NSString alloc] initWithUTF8String:tag];
        NSString *textString = [[NSString alloc] initWithUTF8String:text];
        Py_BEGIN_ALLOW_THREADS
        OGPythonLog(priority, tagString, textString);
        Py_END_ALLOW_THREADS
        Py_RETURN_NONE;
    }
}

static PyObject *OGPythonModuleRunOnMain(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        PyObject *callable = NULL;
        double delay = 0.0;
        if (!PyArg_ParseTuple(arguments, "O|d", &callable, &delay))
            return NULL;
        if (!PyCallable_Check(callable))
        {
            PyErr_SetString(PyExc_TypeError, "callable expected");
            return NULL;
        }
        OGPythonSchedule(dispatch_get_main_queue(), callable, delay);
        Py_RETURN_NONE;
    }
}

static PyObject *OGPythonModuleRunOnQueue(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        const char *name = NULL;
        PyObject *callable = NULL;
        double delay = 0.0;
        if (!PyArg_ParseTuple(arguments, "sO|d", &name, &callable, &delay))
            return NULL;
        if (!PyCallable_Check(callable))
        {
            PyErr_SetString(PyExc_TypeError, "callable expected");
            return NULL;
        }
        OGPythonSchedule(OGPythonQueueNamed([[NSString alloc] initWithUTF8String:name]), callable, delay);
        Py_RETURN_NONE;
    }
}

static PyObject *OGPythonModuleIsMainThread(PyObject *__unused module, PyObject *__unused arguments)
{
    @autoreleasepool
    {
        return PyBool_FromLong([NSThread isMainThread]);
    }
}

static PyObject *OGPythonModuleSetHandler(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        PyObject *handler = NULL;
        if (!PyArg_ParseTuple(arguments, "O", &handler))
            return NULL;
        if (handler == OGPythonHandlerObject || (handler == Py_None && OGPythonHandlerObject == NULL))
            Py_RETURN_NONE;
        if (OGPythonHandlerObject != NULL)
        {
            PyErr_SetString(PyExc_PermissionError, "The plugin runtime handler has already been installed");
            return NULL;
        }
        Py_INCREF(handler);
        OGPythonHandlerObject = handler;
        Py_RETURN_NONE;
    }
}

static PyObject *OGPythonModuleSetHookFilter(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        int kind = 0;
        PyObject *constructors = NULL;
        if (!PyArg_ParseTuple(arguments, "iO", &kind, &constructors))
            return NULL;
        if (kind < 0 || kind >= OGPluginHookKindCount)
        {
            PyErr_SetString(PyExc_ValueError, "unknown hook kind");
            return NULL;
        }
        if (constructors == Py_None)
        {
            if (!OGPluginHooksSetFilter((OGPluginHookKind)kind, NULL, 0))
                return PyErr_NoMemory();
            Py_RETURN_NONE;
        }
        PyObject *sequence = PySequence_Fast(constructors, "sequence of constructor identifiers expected");
        if (sequence == NULL)
            return NULL;
        Py_ssize_t count = PySequence_Fast_GET_SIZE(sequence);
        if ((size_t)count > SIZE_MAX / sizeof(int32_t))
        {
            Py_DECREF(sequence);
            return PyErr_NoMemory();
        }
        int32_t *values = count > 0 ? malloc(sizeof(int32_t) * (size_t)count) : NULL;
        if (count > 0 && values == NULL)
        {
            Py_DECREF(sequence);
            return PyErr_NoMemory();
        }
        for (Py_ssize_t index = 0; index < count; index++)
        {
            long long value = PyLong_AsLongLong(PySequence_Fast_GET_ITEM(sequence, index));
            if (value == -1 && PyErr_Occurred())
            {
                free(values);
                Py_DECREF(sequence);
                return NULL;
            }
            values[index] = (int32_t)(uint32_t)(value & 0xffffffffLL);
        }
        Py_DECREF(sequence);
        bool updated = OGPluginHooksSetFilter((OGPluginHookKind)kind, values, (NSUInteger)count);
        free(values);
        if (!updated)
            return PyErr_NoMemory();
        Py_RETURN_NONE;
    }
}

static PyObject *OGPythonModuleSetLinkInterception(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        int enabled = 0;
        if (!PyArg_ParseTuple(arguments, "p", &enabled))
            return NULL;
        OGPluginHooksSetLinkInterception(enabled != 0);
        Py_RETURN_NONE;
    }
}

static NSArray *OGPythonStringArray(PyObject *object, const char *message)
{
    PyObject *sequence = PySequence_Fast(object, message);
    if (sequence == NULL)
        return nil;
    Py_ssize_t count = PySequence_Fast_GET_SIZE(sequence);
    NSMutableArray *values = [[NSMutableArray alloc] initWithCapacity:(NSUInteger)count];
    for (Py_ssize_t index = 0; index < count; index++)
    {
        PyObject *item = PySequence_Fast_GET_ITEM(sequence, index);
        const char *text = PyUnicode_Check(item) ? PyUnicode_AsUTF8(item) : NULL;
        if (text == NULL)
        {
            Py_DECREF(sequence);
            if (!PyErr_Occurred())
                PyErr_SetString(PyExc_TypeError, message);
            return nil;
        }
        [values addObject:[[NSString alloc] initWithUTF8String:text]];
    }
    Py_DECREF(sequence);
    return values;
}

static PyObject *OGPythonModuleSetDocumentExtensions(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        PyObject *extensions = NULL;
        if (!PyArg_ParseTuple(arguments, "O", &extensions))
            return NULL;
        NSArray *values = OGPythonStringArray(extensions, "sequence of extension strings expected");
        if (values == nil)
            return NULL;
        OGPluginHooksSetDocumentExtensions(values);
        Py_RETURN_NONE;
    }
}

static PyObject *OGPythonModuleSetMenuTypes(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        PyObject *types = NULL;
        if (!PyArg_ParseTuple(arguments, "O", &types))
            return NULL;
        NSArray *values = OGPythonStringArray(types, "sequence of menu type strings expected");
        if (values == nil)
            return NULL;
        OGPluginHooksSetMenuTypes(values);
        Py_RETURN_NONE;
    }
}

static OGPythonPendingRequest *OGPythonTakeRequest(NSNumber *identifier)
{
    pthread_mutex_lock(&OGPythonRequestsLock);
    OGPythonPendingRequest *request = OGPythonRequests[identifier];
    if (request != nil)
    {
        [OGPythonRequests removeObjectForKey:identifier];
        if (request->_finished)
            request = nil;
        else
            request->_finished = true;
    }
    pthread_mutex_unlock(&OGPythonRequestsLock);
    return request;
}

static PyObject *OGPythonModuleSendRequest(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        Py_ssize_t account = 0;
        const char *bytes = NULL;
        Py_ssize_t length = 0;
        PyObject *callback = NULL;
        int flags = 0;
        if (!PyArg_ParseTuple(arguments, "ny#O|i", &account, &bytes, &length, &callback, &flags))
            return NULL;
        if (callback != Py_None && !PyCallable_Check(callback))
        {
            PyErr_SetString(PyExc_TypeError, "callback must be callable or None");
            return NULL;
        }
        id<OGPluginHost> host = OGPluginsHost();
        if (host == nil)
        {
            PyErr_SetString(PyExc_RuntimeError, "The Telegram connection is not available");
            return NULL;
        }
        NSData *payload = [[NSData alloc] initWithBytes:bytes length:(NSUInteger)length];
        OGPythonPendingRequest *request = [[OGPythonPendingRequest alloc] init];
        Py_INCREF(callback);
        request->_callback = callback;
        pthread_mutex_lock(&OGPythonRequestsLock);
        if (OGPythonRequests == nil)
            OGPythonRequests = [[NSMutableDictionary alloc] init];
        NSNumber *identifier = @(OGPythonNextRequest++);
        OGPythonRequests[identifier] = request;
        pthread_mutex_unlock(&OGPythonRequestsLock);
        id token = nil;
        Py_BEGIN_ALLOW_THREADS
        token = [host pluginHostPerformRequest:payload account:(NSInteger)account flags:flags completion:^(NSData *response, int32_t errorCode, NSString *errorDescription)
        {
            OGPythonPendingRequest *pending = OGPythonTakeRequest(identifier);
            if (pending == nil)
                return;
            OGPythonRuntimeWorkBegin();
            dispatch_async(OGPythonRequestCallbackQueue(), ^
            {
                @autoreleasepool
                {
                    PyGILState_STATE state = PyGILState_Ensure();
                    PyObject *target = pending->_callback;
                    pending->_callback = NULL;
                    if (target != Py_None)
                    {
                        PyObject *data = response != nil ? PyBytes_FromStringAndSize(response.bytes, (Py_ssize_t)response.length) : (Py_INCREF(Py_None), Py_None);
                        PyObject *text = OGPythonStringFromNSString(errorDescription);
                        PyObject *result = data != NULL && text != NULL ? PyObject_CallFunction(target, "OiO", data, (int)errorCode, text) : NULL;
                        Py_XDECREF(data);
                        Py_XDECREF(text);
                        if (result == NULL)
                            OGPythonReportException(@"request callback");
                        else
                            Py_DECREF(result);
                    }
                    Py_DECREF(target);
                    PyGILState_Release(state);
                    OGPythonRuntimeWorkEnd();
                }
            });
        }];
        Py_END_ALLOW_THREADS
        pthread_mutex_lock(&OGPythonRequestsLock);
        request->_token = token;
        pthread_mutex_unlock(&OGPythonRequestsLock);
        return PyLong_FromLongLong([identifier longLongValue]);
    }
}

static PyObject *OGPythonModuleCancelRequest(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        long long value = 0;
        if (!PyArg_ParseTuple(arguments, "L", &value))
            return NULL;
        OGPythonPendingRequest *request = OGPythonTakeRequest(@(value));
        if (request == nil)
            Py_RETURN_FALSE;
        id token = request->_token;
        PyObject *callback = request->_callback;
        request->_callback = NULL;
        Py_XDECREF(callback);
        id<OGPluginHost> host = OGPluginsHost();
        Py_BEGIN_ALLOW_THREADS
        if (token != nil)
            [host pluginHostCancelRequest:token];
        Py_END_ALLOW_THREADS
        Py_RETURN_TRUE;
    }
}

static PyObject *OGPythonModulePostNotification(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        const char *name = NULL;
        PyObject *payload = Py_None;
        if (!PyArg_ParseTuple(arguments, "s|O", &name, &payload))
            return NULL;
        NSString *eventName = [[NSString alloc] initWithUTF8String:name];
        if ([eventName isEqualToString:@"menus"] || [eventName isEqualToString:@"ready"] || [eventName isEqualToString:@"changed"])
            OGPluginHooksInvalidateMenus();
        id eventPayload = OGPythonToFoundation(payload);
        NSMutableDictionary *userInfo = [[NSMutableDictionary alloc] init];
        userInfo[OGPluginsEventNameKey] = eventName;
        if (eventPayload != nil)
            userInfo[OGPluginsEventPayloadKey] = eventPayload;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [[NSNotificationCenter defaultCenter] postNotificationName:OGPluginsEventNotification object:nil userInfo:userInfo];
        });
        Py_RETURN_NONE;
    }
}

static PyObject *OGPythonModuleAccounts(PyObject *__unused module, PyObject *__unused arguments)
{
    @autoreleasepool
    {
        id<OGPluginHost> host = OGPluginsHost();
        NSArray *accounts = nil;
        Py_BEGIN_ALLOW_THREADS
        accounts = host != nil ? [host pluginHostAccounts] : @[];
        Py_END_ALLOW_THREADS
        return OGPythonFromFoundation(accounts ?: @[]);
    }
}

static PyObject *OGPythonModuleCachedPeer(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        long long dialogId = 0;
        if (!PyArg_ParseTuple(arguments, "L", &dialogId))
            return NULL;
        id<OGPluginHost> host = OGPluginsHost();
        NSDictionary *result = nil;
        Py_BEGIN_ALLOW_THREADS
        result = host != nil ? [host pluginHostCachedPeer:dialogId] : nil;
        Py_END_ALLOW_THREADS
        return OGPythonFromFoundation(result);
    }
}

static PyObject *OGPythonModuleCachedMessage(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        long long dialogId = 0;
        int messageId = 0;
        if (!PyArg_ParseTuple(arguments, "iL", &messageId, &dialogId))
            return NULL;
        id<OGPluginHost> host = OGPluginsHost();
        NSDictionary *result = nil;
        Py_BEGIN_ALLOW_THREADS
        result = host != nil ? [host pluginHostCachedMessage:messageId dialogId:dialogId] : nil;
        Py_END_ALLOW_THREADS
        return OGPythonFromFoundation(result);
    }
}

static PyObject *OGPythonModuleCachedDialogs(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        int limit = 0;
        int folderId = 0;
        if (!PyArg_ParseTuple(arguments, "ii", &limit, &folderId))
            return NULL;
        if (limit < 1 || limit > 1000)
        {
            PyErr_SetString(PyExc_ValueError, "The dialog limit must be between 1 and 1000");
            return NULL;
        }
        id<OGPluginHost> host = OGPluginsHost();
        NSArray *result = nil;
        Py_BEGIN_ALLOW_THREADS
        result = host != nil ? [host pluginHostCachedDialogsWithLimit:limit folderId:folderId] : nil;
        Py_END_ALLOW_THREADS
        return OGPythonFromFoundation(result);
    }
}

static OGPythonPendingDownload *OGPythonFindDownload(NSNumber *identifier, bool remove)
{
    pthread_mutex_lock(&OGPythonDownloadsLock);
    OGPythonPendingDownload *pending = OGPythonDownloads[identifier];
    if (remove && pending != nil)
        [OGPythonDownloads removeObjectForKey:identifier];
    pthread_mutex_unlock(&OGPythonDownloadsLock);
    return pending;
}

static PyObject *OGPythonModuleDownloadFile(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        PyObject *location = NULL;
        const char *filePath = NULL;
        PyObject *progress = NULL;
        PyObject *completion = NULL;
        if (!PyArg_ParseTuple(arguments, "OsOO", &location, &filePath, &progress, &completion))
            return NULL;
        if (!PyDict_Check(location) || !PyCallable_Check(completion) || (progress != Py_None && !PyCallable_Check(progress)))
        {
            PyErr_SetString(PyExc_TypeError, "download_file requires location, path, progress and completion callbacks");
            return NULL;
        }
        NSDictionary *nativeLocation = OGPythonToFoundation(location);
        NSString *path = OGPythonAuditWritablePath([[NSString alloc] initWithUTF8String:filePath]);
        id<OGPluginHost> host = OGPluginsHost();
        if (![nativeLocation isKindOfClass:[NSDictionary class]] || path.length == 0 || host == nil)
        {
            PyErr_SetString(PyExc_ValueError, "Invalid native download location or host");
            return NULL;
        }
        OGPythonPendingDownload *pending = [[OGPythonPendingDownload alloc] init];
        Py_INCREF(progress);
        Py_INCREF(completion);
        pending->_progress = progress;
        pending->_completion = completion;
        pthread_mutex_lock(&OGPythonDownloadsLock);
        if (OGPythonDownloads == nil)
            OGPythonDownloads = [[NSMutableDictionary alloc] init];
        NSNumber *identifier = @(OGPythonNextDownload++);
        OGPythonDownloads[identifier] = pending;
        pthread_mutex_unlock(&OGPythonDownloadsLock);
        id token = nil;
        Py_BEGIN_ALLOW_THREADS
        token = [host pluginHostDownload:nativeLocation toPath:path progress:^(int64_t loaded, int64_t total)
        {
            bool schedule = false;
            pthread_mutex_lock(&OGPythonDownloadsLock);
            OGPythonPendingDownload *current = OGPythonDownloads[identifier];
            if (current != nil && current->_progress != Py_None)
            {
                current->_progressLoaded = loaded;
                current->_progressTotal = total;
                if (!current->_progressScheduled)
                {
                    current->_progressScheduled = true;
                    schedule = true;
                }
            }
            pthread_mutex_unlock(&OGPythonDownloadsLock);
            if (!schedule)
                return;
            OGPythonRuntimeWorkBegin();
            dispatch_async(OGPythonDownloadQueue(), ^
            {
                @autoreleasepool
                {
                    PyGILState_STATE state = PyGILState_Ensure();
                    pthread_mutex_lock(&OGPythonDownloadsLock);
                    OGPythonPendingDownload *entry = OGPythonDownloads[identifier];
                    int64_t reportedLoaded = entry != nil ? entry->_progressLoaded : 0;
                    int64_t reportedTotal = entry != nil ? entry->_progressTotal : 0;
                    PyObject *callback = entry != nil ? entry->_progress : NULL;
                    if (entry != nil)
                        entry->_progressScheduled = false;
                    Py_XINCREF(callback);
                    pthread_mutex_unlock(&OGPythonDownloadsLock);
                    if (callback != NULL && callback != Py_None)
                    {
                        PyObject *result = PyObject_CallFunction(callback, "LL", (long long)reportedLoaded, (long long)reportedTotal);
                        if (result == NULL)
                            OGPythonReportException(@"download progress callback");
                        else
                            Py_DECREF(result);
                    }
                    Py_XDECREF(callback);
                    PyGILState_Release(state);
                    OGPythonRuntimeWorkEnd();
                }
            });
        } completion:^(NSString *resultPath, NSString *error)
        {
            OGPythonRuntimeWorkBegin();
            dispatch_async(OGPythonDownloadQueue(), ^
            {
                @autoreleasepool
                {
                    PyGILState_STATE state = PyGILState_Ensure();
                    OGPythonPendingDownload *current = OGPythonFindDownload(identifier, true);
                    if (current != nil)
                    {
                        PyObject *resultPathObject = OGPythonStringFromNSString(resultPath);
                        PyObject *errorObject = OGPythonStringFromNSString(error);
                        PyObject *result = resultPathObject != NULL && errorObject != NULL ? PyObject_CallFunction(current->_completion, "OO", resultPathObject, errorObject) : NULL;
                        Py_XDECREF(resultPathObject);
                        Py_XDECREF(errorObject);
                        if (result == NULL)
                            OGPythonReportException(@"download completion callback");
                        else
                            Py_DECREF(result);
                        Py_DECREF(current->_progress);
                        Py_DECREF(current->_completion);
                        current->_progress = NULL;
                        current->_completion = NULL;
                    }
                    PyGILState_Release(state);
                    OGPythonRuntimeWorkEnd();
                }
            });
        }];
        Py_END_ALLOW_THREADS
        pthread_mutex_lock(&OGPythonDownloadsLock);
        if (OGPythonDownloads[identifier] == pending)
            pending->_token = token;
        pthread_mutex_unlock(&OGPythonDownloadsLock);
        return PyLong_FromLongLong([identifier longLongValue]);
    }
}

static PyObject *OGPythonModuleCancelDownload(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        long long value = 0;
        if (!PyArg_ParseTuple(arguments, "L", &value))
            return NULL;
        OGPythonPendingDownload *pending = OGPythonFindDownload(@(value), true);
        if (pending == nil)
            Py_RETURN_FALSE;
        Py_XDECREF(pending->_progress);
        Py_XDECREF(pending->_completion);
        pending->_progress = NULL;
        pending->_completion = NULL;
        id<OGPluginHost> host = OGPluginsHost();
        id token = pending->_token;
        Py_BEGIN_ALLOW_THREADS
        if (token != nil)
            [host pluginHostCancelDownload:token];
        Py_END_ALLOW_THREADS
        Py_RETURN_TRUE;
    }
}

static PyObject *OGPythonModuleInterruptThread(PyObject *__unused module, PyObject *arguments)
{
    @autoreleasepool
    {
        unsigned long threadID = 0;
        PyObject *exception = NULL;
        if (!PyArg_ParseTuple(arguments, "kO", &threadID, &exception))
            return NULL;
        if (exception != Py_None && !PyExceptionClass_Check(exception))
        {
            PyErr_SetString(PyExc_TypeError, "exception must be an exception class or None");
            return NULL;
        }
        int affected = PyThreadState_SetAsyncExc(threadID, exception == Py_None ? NULL : exception);
        if (affected > 1)
        {
            PyThreadState_SetAsyncExc(threadID, NULL);
            PyErr_SetString(PyExc_SystemError, "PyThreadState_SetAsyncExc affected multiple threads");
            return NULL;
        }
        return PyLong_FromLong(affected);
    }
}

static PyMethodDef OGPythonModuleMethods[] = {
    {"draw_pixels", OGGraphicsDrawPixels, METH_VARARGS, NULL},
    {"accounts", OGPythonModuleAccounts, METH_NOARGS, NULL},
    {"cached_peer", OGPythonModuleCachedPeer, METH_VARARGS, NULL},
    {"cached_message", OGPythonModuleCachedMessage, METH_VARARGS, NULL},
    {"cached_dialogs", OGPythonModuleCachedDialogs, METH_VARARGS, NULL},
    {"download_file", OGPythonModuleDownloadFile, METH_VARARGS, NULL},
    {"cancel_download", OGPythonModuleCancelDownload, METH_VARARGS, NULL},
    {"interrupt_thread", OGPythonModuleInterruptThread, METH_VARARGS, NULL},
    {"send_request", OGPythonModuleSendRequest, METH_VARARGS, NULL},
    {"cancel_request", OGPythonModuleCancelRequest, METH_VARARGS, NULL},
    {"post_notification", OGPythonModulePostNotification, METH_VARARGS, NULL},
    {"log", OGPythonModuleLog, METH_VARARGS, NULL},
    {"run_on_main", OGPythonModuleRunOnMain, METH_VARARGS, NULL},
    {"run_on_queue", OGPythonModuleRunOnQueue, METH_VARARGS, NULL},
    {"is_main_thread", OGPythonModuleIsMainThread, METH_NOARGS, NULL},
    {"set_handler", OGPythonModuleSetHandler, METH_VARARGS, NULL},
    {"set_hook_filter", OGPythonModuleSetHookFilter, METH_VARARGS, NULL},
    {"set_link_interception", OGPythonModuleSetLinkInterception, METH_VARARGS, NULL},
    {"set_document_extensions", OGPythonModuleSetDocumentExtensions, METH_VARARGS, NULL},
    {"set_menu_types", OGPythonModuleSetMenuTypes, METH_VARARGS, NULL},
    {"objc_signature", OGPythonObjCSignature, METH_VARARGS, NULL},
    {"objc_invoke", OGPythonObjCInvoke, METH_VARARGS, NULL},
    {"objc_set_exception", OGPythonObjCSetExceptionType, METH_O, NULL},
    {"set_capability_gate", OGPythonAuditSetGate, METH_O, NULL},
    {NULL, NULL, 0, NULL}
};

static struct PyModuleDef OGPythonModuleDefinition = {
    PyModuleDef_HEAD_INIT,
    "_onegram",
    NULL,
    -1,
    OGPythonModuleMethods,
    NULL,
    NULL,
    NULL,
    NULL
};

PyObject *OGPythonModuleInit(void)
{
    PyObject *module = PyModule_Create(&OGPythonModuleDefinition);
    if (module == NULL)
        return NULL;
    if (PyModule_AddIntConstant(module, "HOOK_REQUEST", OGPluginHookKindRequest) != 0 ||
        PyModule_AddIntConstant(module, "HOOK_UPDATE", OGPluginHookKindUpdate) != 0 ||
        PyModule_AddIntConstant(module, "HOOK_UPDATES", OGPluginHookKindUpdates) != 0 ||
        PyModule_AddIntConstant(module, "HOOK_SEND_MESSAGE", OGPluginHookKindSendMessage) != 0 ||
        PyModule_AddIntConstant(module, "ACTION_CONTINUE", OGPluginHookActionContinue) != 0 ||
        PyModule_AddIntConstant(module, "ACTION_CANCEL", OGPluginHookActionCancel) != 0 ||
        PyModule_AddIntConstant(module, "ACTION_REPLACE", OGPluginHookActionReplace) != 0)
    {
        Py_DECREF(module);
        return NULL;
    }
    return module;
}

#endif
