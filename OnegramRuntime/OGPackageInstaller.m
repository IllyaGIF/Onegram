#import "OGPackageInstaller.h"
#import "OGProcessEntitlements.h"

#include <dispatch/dispatch.h>
#include <dlfcn.h>

NSString *const OGPackageInstallerErrorDomain = @"OGPackageInstallerErrorDomain";
NSString *const OGPackageInstallerErrorReasonKey = @"Error";
NSString *const OGPackageInstallerErrorDescriptionKey = @"ErrorDescription";

static NSString *const OGPackageInstallerEntitlement = @"com.apple.private.mobileinstall.allowedSPI";
static NSString *const OGPackageInstallerDetailKey = @"ErrorDetail";
static const char *const OGPackageInstallerFrameworkPath = "/System/Library/PrivateFrameworks/MobileInstallation.framework/MobileInstallation";
static const double OGPackageInstallerDaemonCoreFoundationVersion = 478.23;

typedef void (*OGPackageInstallerCallback)(CFDictionaryRef information, void *context);
typedef int (*OGPackageInstallerInstall)(CFStringRef path, CFDictionaryRef options, OGPackageInstallerCallback callback, void *context);

typedef enum {
    OGPackageInstallerPermissionUnsupported = 0,
    OGPackageInstallerPermissionDenied,
    OGPackageInstallerPermissionGranted
} OGPackageInstallerPermission;

static OGPackageInstallerPermission OGPackageInstallerPermissionForCommand(NSString *command)
{
    if (!OGProcessEntitlementsReadable())
        return OGPackageInstallerPermissionUnsupported;
    id value = OGProcessEntitlement(OGPackageInstallerEntitlement);
    bool allowed = [value isKindOfClass:[NSArray class]] && [(NSArray *)value containsObject:command];
    return allowed ? OGPackageInstallerPermissionGranted : OGPackageInstallerPermissionDenied;
}

static id OGPackageInstallerWorkspace(void)
{
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    SEL defaultSelector = NSSelectorFromString(@"defaultWorkspace");
    if (workspaceClass == nil || ![workspaceClass respondsToSelector:defaultSelector] || ![workspaceClass instancesRespondToSelector:NSSelectorFromString(@"installApplication:withOptions:error:")])
        return nil;
    id (*defaultWorkspace)(id, SEL) = (id (*)(id, SEL))[workspaceClass methodForSelector:defaultSelector];
    return defaultWorkspace == NULL ? nil : defaultWorkspace(workspaceClass, defaultSelector);
}

static OGPackageInstallerInstall OGPackageInstallerDaemonInstall(void)
{
    static OGPackageInstallerInstall install = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (kCFCoreFoundationVersionNumber < OGPackageInstallerDaemonCoreFoundationVersion)
            return;
        void *framework = dlopen(OGPackageInstallerFrameworkPath, RTLD_LAZY);
        if (framework != NULL)
            install = (OGPackageInstallerInstall)dlsym(framework, "MobileInstallationInstall");
    });
    return install;
}

@interface OGPackageInstallerObserver : NSObject

@property (nonatomic, strong, readonly) NSMutableDictionary *failure;
@property (nonatomic, copy) void (^progress)(float fraction);

@end

@implementation OGPackageInstallerObserver

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _failure = [[NSMutableDictionary alloc] init];
    return self;
}

- (void)receiveInformation:(NSDictionary *)information
{
    if (![information isKindOfClass:[NSDictionary class]])
        return;
    
    id percent = [information objectForKey:@"PercentComplete"];
    if (_progress != nil && [percent isKindOfClass:[NSNumber class]])
        _progress(MAX(0.0f, MIN(1.0f, [percent floatValue] / 100.0f)));
    
    id reason = [information objectForKey:OGPackageInstallerErrorReasonKey];
    if (reason == nil)
        return;
    [_failure setObject:[reason description] forKey:OGPackageInstallerErrorReasonKey];
    id detail = [information objectForKey:OGPackageInstallerErrorDescriptionKey] ?: [information objectForKey:OGPackageInstallerDetailKey];
    if (detail != nil)
        [_failure setObject:[detail description] forKey:OGPackageInstallerErrorDescriptionKey];
}

@end

static void OGPackageInstallerReceive(CFDictionaryRef information, void *context)
{
    [(__bridge OGPackageInstallerObserver *)context receiveInformation:(__bridge NSDictionary *)information];
}

@implementation OGPackageInstaller

+ (bool)isAvailable
{
    static bool available = false;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (OGPackageInstallerWorkspace() != nil)
            available = OGPackageInstallerPermissionForCommand(@"InstallForLaunchServices") == OGPackageInstallerPermissionGranted;
        else if (OGPackageInstallerDaemonInstall() != NULL)
            available = OGPackageInstallerPermissionForCommand(@"Install") != OGPackageInstallerPermissionDenied;
    });
    return available;
}

+ (bool)installPackageAtPath:(NSString *)packagePath bundleIdentifier:(NSString *)bundleIdentifier progress:(void (^)(float fraction))progress error:(NSError **)error
{
    if (![self isAvailable] || packagePath.length == 0 || bundleIdentifier.length == 0)
    {
        if (error != NULL)
            *error = [NSError errorWithDomain:OGPackageInstallerErrorDomain code:-1 userInfo:nil];
        return false;
    }

    OGPackageInstallerObserver *observer = [[OGPackageInstallerObserver alloc] init];
    observer.progress = progress;

    id workspace = OGPackageInstallerWorkspace();
    if (workspace != nil)
    {
        NSURL *packageURL = [NSURL fileURLWithPath:packagePath];
        NSDictionary *options = @{@"CFBundleIdentifier": bundleIdentifier};
        SEL observedSelector = NSSelectorFromString(@"installApplication:withOptions:error:usingBlock:");
        if ([workspace respondsToSelector:observedSelector])
        {
            BOOL (*observedInstall)(id, SEL, NSURL *, NSDictionary *, NSError **, void (^)(NSDictionary *)) = (BOOL (*)(id, SEL, NSURL *, NSDictionary *, NSError **, void (^)(NSDictionary *)))[workspace methodForSelector:observedSelector];
            return observedInstall(workspace, observedSelector, packageURL, options, error, ^(NSDictionary *information)
            {
                [observer receiveInformation:information];
            });
        }
        SEL selector = NSSelectorFromString(@"installApplication:withOptions:error:");
        BOOL (*install)(id, SEL, NSURL *, NSDictionary *, NSError **) = (BOOL (*)(id, SEL, NSURL *, NSDictionary *, NSError **))[workspace methodForSelector:selector];
        return install(workspace, selector, packageURL, options, error);
    }

    int status = OGPackageInstallerDaemonInstall()((__bridge CFStringRef)packagePath, (__bridge CFDictionaryRef)@{@"ApplicationType": @"User"}, &OGPackageInstallerReceive, (__bridge void *)observer);
    if (status == 0)
        return true;
    if (error != NULL)
        *error = [NSError errorWithDomain:OGPackageInstallerErrorDomain code:status userInfo:observer.failure];
    return false;
}

@end
