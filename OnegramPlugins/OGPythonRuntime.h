#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString *const OGPythonRuntimeErrorDomain;

@interface OGPythonRuntime : NSObject

+ (OGPythonRuntime *)sharedRuntime;

@property (nonatomic, readonly) bool running;
@property (nonatomic, strong, readonly) NSString *dataPath;
@property (nonatomic, strong, readonly) NSError *startupError;

- (void)startWithCompletion:(void (^)(NSError *error))completion;
- (void)performBlock:(void (^)(void))block;
- (void)performInteractiveBlock:(void (^)(void))block;

@end

FOUNDATION_EXPORT bool OGPythonRuntimeIsRunning(void);
FOUNDATION_EXPORT bool OGPythonRuntimeHasQueuedWork(void);
FOUNDATION_EXPORT void OGPythonRuntimeWorkBegin(void);
FOUNDATION_EXPORT void OGPythonRuntimeWorkEnd(void);
FOUNDATION_EXPORT int OGPythonRuntimeEnter(void);
FOUNDATION_EXPORT int OGPythonRuntimeEnterKind(const char *kind);
FOUNDATION_EXPORT void OGPythonRuntimeLeave(int state);
FOUNDATION_EXPORT void OGPythonRuntimeLogThreadStacks(NSString *reason);

#endif
