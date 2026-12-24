#import "TGMaterialBundle.h"

#import <UIKit/UIKit.h>

#include <fcntl.h>
#include <libkern/OSAtomic.h>
#include <unistd.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static NSBundle *TGMaterialBundleInstance(void)
{
    static NSBundle *bundle = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSString *path = [[NSBundle mainBundle] pathForResource:@"OnegramMaterial" ofType:@"bundle"];
        if (path == nil)
            return;
        NSBundle *candidate = [NSBundle bundleWithPath:path];
        NSString *minimumVersion = [candidate objectForInfoDictionaryKey:@"MinimumOSVersion"];
        if (![minimumVersion isKindOfClass:[NSString class]])
            return;
        NSString *systemVersion = [[UIDevice currentDevice] systemVersion];
        if ([systemVersion compare:minimumVersion options:NSNumericSearch] == NSOrderedAscending)
            return;
        bundle = candidate;
    });
    return bundle;
}

static int TGMaterialBundleRedirectStandardError(void)
{
    NSString *documents = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, true) lastObject];
    if (documents == nil)
        return -1;
    int file = open([[documents stringByAppendingPathComponent:@"material-load.log"] fileSystemRepresentation], O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (file < 0)
        return -1;
    int saved = dup(STDERR_FILENO);
    if (saved >= 0)
        dup2(file, STDERR_FILENO);
    close(file);
    return saved;
}

static void TGMaterialBundleRestoreStandardError(int saved)
{
    if (saved < 0)
        return;
    dup2(saved, STDERR_FILENO);
    close(saved);
}

static Class<OGMaterialRuntime> TGMaterialBundleRuntime = nil;
static volatile bool TGMaterialBundleLoaded = false;
static volatile bool TGMaterialBundleTextPrepared = false;

@implementation TGMaterialBundle

+ (bool)available
{
    return TGMaterialBundleInstance() != nil;
}

+ (Class<OGMaterialRuntime>)runtime
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSBundle *bundle = TGMaterialBundleInstance();
        if (bundle == nil)
        {
            TGMaterialBundleLoaded = true;
            return;
        }
        NSLog(@"MATERIAL bundle.load.begin");
        int savedStandardError = TGMaterialBundleRedirectStandardError();
        NSError *error = nil;
        bool loaded = [bundle loadAndReturnError:&error];
        TGMaterialBundleRestoreStandardError(savedStandardError);
        if (!loaded)
        {
            NSLog(@"MATERIAL bundle.load.failed %@", error);
            TGLog(@"[TGMaterialBundle] loading failed: %@", error);
            TGMaterialBundleLoaded = true;
            return;
        }
        Class principalClass = [bundle principalClass];
        if (![principalClass conformsToProtocol:@protocol(OGMaterialRuntime)])
        {
            TGLog(@"[TGMaterialBundle] unexpected principal class %@", principalClass);
            TGMaterialBundleLoaded = true;
            return;
        }
        TGMaterialBundleRuntime = principalClass;
        OSMemoryBarrier();
        TGMaterialBundleLoaded = true;
        NSLog(@"MATERIAL bundle.load.end");
    });
    return TGMaterialBundleRuntime;
}

+ (Class<OGMaterialRuntime>)loadedRuntime
{
    return TGMaterialBundleLoaded ? TGMaterialBundleRuntime : nil;
}

+ (void)loadInBackground:(void (^)(void))completion
{
    if (TGMaterialBundleTextPrepared)
    {
        if (completion != nil)
            completion();
        return;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        static dispatch_once_t textOnceToken;
        Class<OGMaterialRuntime> runtime = [self runtime];
        dispatch_once(&textOnceToken, ^
        {
            [runtime prepareTextRendering];
            OSMemoryBarrier();
            TGMaterialBundleTextPrepared = true;
        });
        if (completion != nil)
            dispatch_async(dispatch_get_main_queue(), completion);
    });
}

@end
