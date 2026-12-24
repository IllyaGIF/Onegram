#import "OGPythonRuntime.h"

#if OG_PLUGINS_AVAILABLE

#import <UIKit/UIKit.h>

#import "OGPythonBridge.h"
#import "OGPythonAudit.h"
#import "OGGraphicsPipeline.h"
#import "OGImaging.h"
#import "OGDexRuntime.h"
#include "onegram_frozen.h"
#include <fcntl.h>
#include <unistd.h>
#import "../OnegramRuntime/OGCrashSections.h"
#import "../OnegramRuntime/OGCPUProfiler.h"
#import "../OnegramRuntime/OGDiagnosticsLogging.h"
#include <stdint.h>

extern const char *_Py_DumpTracebackThreads(int fd, PyInterpreterState *interp, PyThreadState *current_tstate);
extern Py_ssize_t _Py_GetAllocatedBlocks(void);

static void OGPythonWriteCrashTracebacks(int fd)
{
    _Py_DumpTracebackThreads(fd, NULL, NULL);
}

void OGPythonRuntimeLogThreadStacks(NSString *reason)
{
    if (!OGPythonRuntimeIsRunning())
        return;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"python-stacks-%u.txt", (unsigned int)arc4random()]];
    int fd = open(path.fileSystemRepresentation, O_CREAT | O_TRUNC | O_RDWR, 0600);
    if (fd < 0)
        return;
    _Py_DumpTracebackThreads(fd, PyInterpreterState_Main(), NULL);
    close(fd);
    NSString *text = [[NSString alloc] initWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    NSLog(@"PYHANG begin reason=%@", reason ?: @"");
    for (NSString *line in [text componentsSeparatedByString:@"\n"])
    {
        if (line.length != 0)
            NSLog(@"PYHANG %@", line);
    }
    NSLog(@"PYHANG end");
}

NSString *const OGPythonRuntimeErrorDomain = @"OGPythonRuntimeErrorDomain";

static volatile int OGPythonRuntimeRunningFlag = 0;
static volatile int32_t OGPythonRuntimeQueuedWork = 0;
static volatile int32_t OGPythonMemoryBlocks = 0;
static CFAbsoluteTime OGPythonMemoryLastSample = 0;
static CFAbsoluteTime OGPythonMainWindowStart = 0;
static CFAbsoluteTime OGPythonMainEntryStart = 0;
static NSUInteger OGPythonMainDepth = 0;
static NSUInteger OGPythonMainEntries = 0;
static double OGPythonMainMilliseconds = 0;
static double OGPythonMainGILWaitMilliseconds = 0;
static double OGPythonMainMaximum = 0;
static NSMutableDictionary *OGPythonMainKinds = nil;
static NSString *OGPythonMainCurrentKind = nil;
static bool OGPythonMainTimerArmed = false;

static void OGPythonMainFlush(void)
{
    OGPythonMainTimerArmed = false;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (OGPythonMainEntries != 0)
    {
        NSArray *names = [OGPythonMainKinds keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *left, NSNumber *right)
        {
            return [right compare:left];
        }];
        NSMutableArray *top = [[NSMutableArray alloc] init];
        for (NSString *name in names)
        {
            if (top.count >= 3)
                break;
            [top addObject:[NSString stringWithFormat:@"%@:%.1f", name, [OGPythonMainKinds[name] doubleValue]]];
        }
        OGPythonLog(4, @"pysdk", [NSString stringWithFormat:@"MAINPY window_ms=%.0f python_ms=%.1f gil_wait_ms=%.1f entries=%lu max_ms=%.1f top=%@", (now - OGPythonMainWindowStart) * 1000.0, OGPythonMainMilliseconds, OGPythonMainGILWaitMilliseconds, (unsigned long)OGPythonMainEntries, OGPythonMainMaximum, [top componentsJoinedByString:@","]]);
    }
    OGPythonMainWindowStart = now;
    OGPythonMainEntries = 0;
    OGPythonMainMilliseconds = 0;
    OGPythonMainGILWaitMilliseconds = 0;
    OGPythonMainMaximum = 0;
    [OGPythonMainKinds removeAllObjects];
    if (OGPythonMainDepth != 0)
    {
        OGPythonMainEntryStart = now;
        OGPythonMainTimerArmed = true;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ OGPythonMainFlush(); });
    }
}

int OGPythonRuntimeEnterKind(const char *kind)
{
    bool main = [NSThread isMainThread];
    CFAbsoluteTime requested = 0;
    if (main)
    {
        requested = CFAbsoluteTimeGetCurrent();
        if (OGPythonMainWindowStart == 0)
            OGPythonMainWindowStart = requested;
        if (OGPythonMainDepth++ == 0)
        {
            OGPythonMainCurrentKind = [[NSString alloc] initWithUTF8String:kind ?: "unknown"];
        }
        OGPythonMainEntries++;
        if (!OGPythonMainTimerArmed)
        {
            OGPythonMainTimerArmed = true;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ OGPythonMainFlush(); });
        }
    }
    PyGILState_STATE state = PyGILState_Ensure();
    if (main)
    {
        CFAbsoluteTime acquired = CFAbsoluteTimeGetCurrent();
        OGPythonMainGILWaitMilliseconds += MAX(0.0, (acquired - requested) * 1000.0);
        if (OGPythonMainDepth == 1)
            OGPythonMainEntryStart = acquired;
    }
    return (int)state;
}

bool OGPythonRuntimeIsRunning(void)
{
    __sync_synchronize();
    return OGPythonRuntimeRunningFlag != 0;
}

bool OGPythonRuntimeHasQueuedWork(void)
{
    return __sync_fetch_and_add(&OGPythonRuntimeQueuedWork, 0) != 0;
}

void OGPythonRuntimeWorkBegin(void)
{
    __sync_fetch_and_add(&OGPythonRuntimeQueuedWork, 1);
}

void OGPythonRuntimeWorkEnd(void)
{
    __sync_fetch_and_sub(&OGPythonRuntimeQueuedWork, 1);
}

int OGPythonRuntimeEnter(void)
{
    return OGPythonRuntimeEnterKind("other");
}

void OGPythonRuntimeLeave(int state)
{
    CFAbsoluteTime memoryNow = CFAbsoluteTimeGetCurrent();
    if (memoryNow - OGPythonMemoryLastSample >= 5.0)
    {
        OGPythonMemoryLastSample = memoryNow;
        Py_ssize_t blocks = _Py_GetAllocatedBlocks();
        __sync_lock_test_and_set(&OGPythonMemoryBlocks, (int32_t)MIN(blocks, (Py_ssize_t)INT32_MAX));
    }
    PyGILState_Release((PyGILState_STATE)state);
    if ([NSThread isMainThread] && OGPythonMainDepth != 0 && --OGPythonMainDepth == 0)
    {
        double duration = (CFAbsoluteTimeGetCurrent() - OGPythonMainEntryStart) * 1000.0;
        OGPythonMainMilliseconds += duration;
        OGPythonMainMaximum = MAX(OGPythonMainMaximum, duration);
        NSString *kind = OGPythonMainCurrentKind ?: @"other";
        OGPythonMainKinds = OGPythonMainKinds ?: [[NSMutableDictionary alloc] init];
        OGPythonMainKinds[kind] = @([OGPythonMainKinds[kind] doubleValue] + duration);
        OGPythonMainCurrentKind = nil;
    }
}

static NSError *OGPythonRuntimeError(NSString *description)
{
    return [NSError errorWithDomain:OGPythonRuntimeErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: description ?: @"Python runtime failure"}];
}

static NSError *OGPythonRuntimeStatusError(PyStatus status)
{
    NSString *function = status.func != NULL ? [[NSString alloc] initWithUTF8String:status.func] : nil;
    NSString *message = status.err_msg != NULL ? [[NSString alloc] initWithUTF8String:status.err_msg] : @"initialization failed";
    return OGPythonRuntimeError(function != nil ? [NSString stringWithFormat:@"%@: %@", function, message] : message);
}

static id OGPythonRuntimeFirstObject(NSArray *array)
{
    return array.count != 0 ? [array objectAtIndex:0] : nil;
}

static NSString *OGPythonRuntimeArchitecture(void)
{
#if defined(__arm64__)
    return @"arm64";
#else
    return @"armv7";
#endif
}

@interface OGPythonRuntime ()
{
    dispatch_queue_t _queue;
    dispatch_queue_t _interactiveQueue;
    NSMutableArray *_completions;
    bool _starting;
    bool _preinitializationAttempted;
    bool _frozenRegistered;
    bool _auditInstalled;
    NSUInteger _registeredModules;
    bool _interpreterInitialized;
    bool _threadStateSaved;
    bool _permanentFailure;
}

@end

@implementation OGPythonRuntime

+ (OGPythonRuntime *)sharedRuntime
{
    static OGPythonRuntime *runtime = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        runtime = [[OGPythonRuntime alloc] init];
    });
    return runtime;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _queue = dispatch_queue_create("org.onegram.python", DISPATCH_QUEUE_SERIAL);
        _interactiveQueue = dispatch_queue_create("org.onegram.python.interactive", DISPATCH_QUEUE_SERIAL);
        _completions = [[NSMutableArray alloc] init];
        NSString *library = OGPythonRuntimeFirstObject(NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, true));
        _dataPath = [library stringByAppendingPathComponent:@"OnegramPlugins"];
        OGCPUProfilerRegisterMemoryCounter(@"python", ^uint64_t
        {
            return (uint64_t)__sync_fetch_and_add(&OGPythonMemoryBlocks, 0) * 64;
        });
        OGCPUProfilerRegisterMemoryCounter(@"count.python_blocks", ^uint64_t
        {
            return (uint64_t)__sync_fetch_and_add(&OGPythonMemoryBlocks, 0);
        });
    }
    return self;
}

- (bool)running
{
    return OGPythonRuntimeIsRunning();
}

- (void)startWithCompletion:(void (^)(NSError *error))completion
{
    bool launch = false;
    NSError *finishedError = nil;
    bool finished = false;
    @synchronized (self)
    {
        if (OGPythonRuntimeIsRunning() || (!_starting && _permanentFailure))
        {
            finished = true;
            finishedError = _startupError;
        }
        else
        {
            if (completion != nil)
                [_completions addObject:[completion copy]];
            if (!_starting)
            {
                _starting = true;
                launch = true;
            }
        }
    }
    if (finished)
    {
        if (completion != nil)
        {
            dispatch_async(dispatch_get_main_queue(), ^
            {
                completion(finishedError);
            });
        }
        return;
    }
    if (!launch)
        return;
    OGDiagnosticsTimingBeginOnce("python_start");
    OGDiagnosticsTimingBeginOnce("plugins_load");
    NSDictionary *configuration = [self configuration];
    dispatch_async(_queue, ^
    {
        bool permanentFailure = false;
        NSError *error = [self launchWithConfiguration:configuration permanentFailure:&permanentFailure];
        OGDiagnosticsTimingEnd("python_start");
        if (error != nil)
            OGDiagnosticsTimingEnd("plugins_load");
        NSArray *completions = nil;
        @synchronized (self)
        {
            _startupError = error;
            _permanentFailure = permanentFailure;
            _starting = false;
            completions = [_completions copy];
            [_completions removeAllObjects];
        }
        dispatch_async(dispatch_get_main_queue(), ^
        {
            for (void (^item)(NSError *) in completions)
                item(error);
        });
    });
}

- (void)performBlock:(void (^)(void))block
{
    [self performBlock:block onQueue:_queue];
}

- (void)performInteractiveBlock:(void (^)(void))block
{
    [self performBlock:block onQueue:_interactiveQueue];
}

- (void)performBlock:(void (^)(void))block onQueue:(dispatch_queue_t)queue
{
    if (block == nil)
        return;
    OGPythonRuntimeWorkBegin();
    dispatch_async(queue, ^
    {
        if (OGPythonRuntimeIsRunning())
        {
            @autoreleasepool
            {
                int state = OGPythonRuntimeEnter();
                block();
                OGPythonRuntimeLeave(state);
            }
        }
        OGPythonRuntimeWorkEnd();
    });
}

- (NSDictionary *)configuration
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *home = [[bundle bundlePath] stringByAppendingPathComponent:@"Python"];
    NSString *caches = [OGPythonRuntimeFirstObject(NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, true)) stringByAppendingPathComponent:@"OnegramPlugins"];
    NSString *documents = OGPythonRuntimeFirstObject(NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, true));
    UIDevice *device = [UIDevice currentDevice];
    return @{
        @"home": home,
        @"resources": [bundle resourcePath] ?: [bundle bundlePath],
        @"stdlib": [home stringByAppendingPathComponent:@"python311.zip"],
        @"runtime": [home stringByAppendingPathComponent:@"onegram.zip"],
        @"packages": [home stringByAppendingPathComponent:@"packages.zip"],
        @"data": _dataPath,
        @"plugins": [_dataPath stringByAppendingPathComponent:@"plugins"],
        @"settings": [_dataPath stringByAppendingPathComponent:@"settings"],
        @"site_packages": [_dataPath stringByAppendingPathComponent:@"site-packages"],
        @"files": [_dataPath stringByAppendingPathComponent:@"files"],
        @"logs": [_dataPath stringByAppendingPathComponent:@"logs"],
        @"bytecode": [_dataPath stringByAppendingPathComponent:@"bytecode"],
        @"cache": caches,
        @"documents": documents ?: _dataPath,
        @"app_version": [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"",
        @"app_build": [bundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"",
        @"bundle_identifier": [bundle bundleIdentifier] ?: @"",
        @"language": OGPythonRuntimeFirstObject([NSLocale preferredLanguages]) ?: @"en",
        @"system_version": [device systemVersion] ?: @"",
        @"device_model": [device model] ?: @"",
        @"architecture": OGPythonRuntimeArchitecture()
    };
}

- (NSError *)prepareDirectories:(NSDictionary *)configuration
{
    NSFileManager *fileManager = [[NSFileManager alloc] init];
    for (NSString *key in @[@"data", @"plugins", @"settings", @"site_packages", @"files", @"logs", @"bytecode", @"cache"])
    {
        __autoreleasing NSError *error = nil;
        if (![fileManager createDirectoryAtPath:configuration[key] withIntermediateDirectories:true attributes:nil error:&error])
            return error;
    }
    if (&NSURLIsExcludedFromBackupKey != NULL)
        [[NSURL fileURLWithPath:configuration[@"bytecode"] isDirectory:true] setResourceValue:@true forKey:NSURLIsExcludedFromBackupKey error:NULL];
    for (NSString *key in @[@"stdlib", @"runtime", @"packages"])
    {
        if (![fileManager fileExistsAtPath:configuration[key]])
            return OGPythonRuntimeError([@"Missing Python archive: " stringByAppendingString:configuration[key]]);
    }
    return nil;
}

- (NSError *)launchWithConfiguration:(NSDictionary *)configuration permanentFailure:(bool *)permanentFailure
{
    *permanentFailure = false;
    if (!_interpreterInitialized)
    {
        NSError *directoryError = [self prepareDirectories:configuration];
        if (directoryError != nil)
            return directoryError;

        if (!_preinitializationAttempted)
        {
            _preinitializationAttempted = true;
            PyPreConfig preconfig;
            PyPreConfig_InitIsolatedConfig(&preconfig);
            preconfig.utf8_mode = 1;
            PyStatus status = Py_PreInitialize(&preconfig);
            if (PyStatus_Exception(status))
            {
                *permanentFailure = true;
                return OGPythonRuntimeStatusError(status);
            }
        }

        PyConfig config;
        PyConfig_InitIsolatedConfig(&config);
        config.install_signal_handlers = 0;
        config.site_import = 0;
        config.user_site_directory = 0;
        config.buffered_stdio = 0;
        config.parse_argv = 0;
        config.write_bytecode = 1;

        NSString *home = configuration[@"home"];
        NSString *pycache = configuration[@"bytecode"];
        wchar_t **fields[] = {&config.program_name, &config.home, &config.prefix, &config.exec_prefix, &config.base_prefix, &config.base_exec_prefix, &config.pycache_prefix};
        NSArray *values = @[@"Onegram", home, home, home, home, home, pycache];
        PyStatus status;
        for (NSUInteger index = 0; index < values.count; index++)
        {
            status = PyConfig_SetBytesString(&config, fields[index], [[values objectAtIndex:index] fileSystemRepresentation]);
            if (PyStatus_Exception(status))
            {
                PyConfig_Clear(&config);
                return OGPythonRuntimeStatusError(status);
            }
        }

        config.module_search_paths_set = 1;
        for (NSString *path in @[configuration[@"stdlib"], configuration[@"runtime"], configuration[@"site_packages"], configuration[@"packages"]])
        {
            wchar_t *wide = Py_DecodeLocale([path fileSystemRepresentation], NULL);
            if (wide == NULL)
            {
                PyConfig_Clear(&config);
                return OGPythonRuntimeError([@"Unable to decode path " stringByAppendingString:path]);
            }
            status = PyWideStringList_Append(&config.module_search_paths, wide);
            PyMem_RawFree(wide);
            if (PyStatus_Exception(status))
            {
                PyConfig_Clear(&config);
                return OGPythonRuntimeStatusError(status);
            }
        }

        if (!_frozenRegistered)
        {
            PyImport_FrozenModules = OnegramFrozenModules;
            _frozenRegistered = true;
        }
        if (!_auditInstalled)
        {
            NSString *importDirectory = [NSTemporaryDirectory() stringByAppendingPathComponent:@"plugin-install"];
            NSArray *readOnlyRoots = @[configuration[@"resources"], importDirectory];
            NSArray *writeRoots = @[configuration[@"data"], configuration[@"cache"]];
            if (!OGPythonAuditInstall(readOnlyRoots, writeRoots))
            {
                PyConfig_Clear(&config);
                return OGPythonRuntimeError(@"Unable to install the capability audit hook");
            }
            _auditInstalled = true;
        }
        if (_registeredModules == 0)
        {
            if (PyImport_AppendInittab("_onegram", OGPythonModuleInit) != 0)
            {
                PyConfig_Clear(&config);
                return OGPythonRuntimeError(@"Unable to register the _onegram module");
            }
            _registeredModules = 1;
        }
        if (_registeredModules == 1)
        {
            if (PyImport_AppendInittab("_onegram_graphics", OGGraphicsModuleInit) != 0)
            {
                PyConfig_Clear(&config);
                return OGPythonRuntimeError(@"Unable to register the _onegram_graphics module");
            }
            _registeredModules = 2;
        }
        if (_registeredModules == 2)
        {
            if (PyImport_AppendInittab("_onegram_dex", OGDexModuleInit) != 0)
            {
                PyConfig_Clear(&config);
                return OGPythonRuntimeError(@"Unable to register the _onegram_dex module");
            }
            _registeredModules = 3;
        }
        if (_registeredModules == 3)
        {
            if (PyImport_AppendInittab("_onegram_imaging", OGImagingModuleInit) != 0)
            {
                PyConfig_Clear(&config);
                return OGPythonRuntimeError(@"Unable to register the _onegram_imaging module");
            }
            _registeredModules = 4;
        }

        status = Py_InitializeFromConfig(&config);
        PyConfig_Clear(&config);
        if (PyStatus_Exception(status))
        {
            *permanentFailure = true;
            return OGPythonRuntimeStatusError(status);
        }
        _interpreterInitialized = true;
        OGCrashSectionsSetPythonWriter(OGPythonWriteCrashTracebacks);
    }

    PyGILState_STATE state = _threadStateSaved ? PyGILState_Ensure() : PyGILState_LOCKED;
    NSError *error = nil;
    PyObject *module = PyImport_ImportModule("onegram.runtime");
    PyObject *result = NULL;
    if (module != NULL)
    {
        PyObject *settings = OGPythonFromFoundation(configuration);
        if (settings != NULL)
        {
            result = PyObject_CallMethod(module, "start", "O", settings);
            Py_DECREF(settings);
        }
        Py_DECREF(module);
    }
    if (result == NULL)
        error = OGPythonRuntimeError(OGPythonTakeExceptionDescription());
    Py_XDECREF(result);

    if (_threadStateSaved)
        PyGILState_Release(state);
    else
    {
        PyEval_SaveThread();
        _threadStateSaved = true;
    }
    if (error == nil)
    {
        __sync_synchronize();
        OGPythonRuntimeRunningFlag = 1;
        __sync_synchronize();
    }
    return error;
}

@end

#endif
