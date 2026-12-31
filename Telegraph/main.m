#include <mach/mach_time.h>
#import "../OnegramRuntime/OGStartupDiagnostics.h"
#import <UIKit/UIKit.h>

#import "TGAppDelegate.h"
#import "TGApplication.h"

#import "TGDatabase.h"
#import "TGAccountManager.h"
#import "../OnegramRuntime/OGRuntime.h"
#import "../OnegramRuntime/OGDiagnostics.h"
#import "../OnegramRuntime/OGRelauncher.h"
#import "../OnegramCore/OGCoreJSON.h"

@interface NSObject (TGMatterhornHost)

+ (void)setTracingEnabled:(BOOL)enabled;
+ (void)setFallbackJsonReader:(id (*)(NSData *, NSError **))reader writer:(NSData *(*)(id, NSError **))writer;

@end

int main(int argc, char *argv[])
{
    @autoreleasepool
    {
        if ([OGRelauncher isRequestedByArguments:argv count:argc])
            return [OGRelauncher runWithArguments:argv];
    }
    uint64_t startupTicks = mach_absolute_time();
    NSTimeInterval startupUnixTime = CFAbsoluteTimeGetCurrent() + kCFAbsoluteTimeIntervalSince1970;
    @autoreleasepool
    {
        OGDiagnosticsActivate(OGDiagnosticsComponentOnegram, [[[NSBundle mainBundle] objectForInfoDictionaryKey:@"OGOnegramBuildDiagnostics"] boolValue]);
        Class matterhorn = NSClassFromString(@"MHBrowserController");
        [matterhorn setTracingEnabled:OGDiagnosticsEnabled()];
        [matterhorn setFallbackJsonReader:OGCoreJSONObjectWithData writer:OGCoreJSONDataWithObject];
        OGDiagnosticsTimingBegin("cold_start");
    }
    OGRuntimeConfigureMainThread();
    mainLaunchTimestamp = CFAbsoluteTimeGetCurrent();
    applicationStartupTimestamp = mainLaunchTimestamp;
    @autoreleasepool
    {
        if (OGDiagnosticsEnabled())
            OGStartupDiagnosticsInitialize(startupTicks, startupUnixTime);
        [TGAccountManager performLaunchRecovery];
        [TGDatabase setDatabaseName:@"tgdata"];
        
        return UIApplicationMain(argc, argv, @"TGApplication", @"TGAppDelegate");
    }
}
