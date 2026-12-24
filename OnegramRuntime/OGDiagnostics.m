#import "OGDiagnostics.h"

#import <Foundation/Foundation.h>
#import <notify.h>

#import "../OnegramHelper/OGHelperProtocol.h"
#import "../OnegramLauncher/OGSystemApplication.h"

bool OGDiagnosticsActive = false;

static NSString *OGDiagnosticsKey(OGDiagnosticsComponent component)
{
    switch (component)
    {
        case OGDiagnosticsComponentOnegram:
            return @OGHelperDiagnosticsOnegramKey;
        case OGDiagnosticsComponentHelper:
            return @OGHelperDiagnosticsHelperKey;
    }
    return nil;
}

static NSString *OGDiagnosticsApplicationHelperDirectory(NSString *documentsPath)
{
    return [documentsPath stringByAppendingPathComponent:@OGHelperAuthInfoDirectoryName];
}

static bool OGDiagnosticsContainerHasApplicationBundle(NSString *containerPath)
{
    NSFileManager *fileManager = [NSFileManager defaultManager];
    for (NSString *name in [fileManager contentsOfDirectoryAtPath:containerPath error:NULL])
    {
        if (![[name pathExtension] isEqualToString:@"app"])
            continue;
        NSDictionary *info = [[NSDictionary alloc] initWithContentsOfFile:[[containerPath stringByAppendingPathComponent:name] stringByAppendingPathComponent:@"Info.plist"]];
        if ([[info objectForKey:@"CFBundleIdentifier"] isEqual:@OGHelperApplicationBundleIdentifier])
            return true;
    }
    return false;
}

static NSString *OGDiagnosticsApplicationDocumentsPath(void)
{
    if ([[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@OGHelperApplicationBundleIdentifier])
    {
        NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, true);
        return paths.count == 0 ? nil : [paths objectAtIndex:0];
    }

    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSMutableArray *candidates = [[NSMutableArray alloc] initWithObjects:@OGSystemApplicationMobileHomePath "/" OGSystemApplicationHomeRelativePath "/Documents", nil];
    NSString *legacyContainerDocuments = nil;
    for (NSString *root in [NSArray arrayWithObjects:@"/var/mobile/Containers/Data/Application", @"/var/mobile/Applications", nil])
    {
        bool legacyLayout = [root isEqualToString:@"/var/mobile/Applications"];
        for (NSString *entry in [fileManager contentsOfDirectoryAtPath:root error:NULL])
        {
            NSString *containerPath = [root stringByAppendingPathComponent:entry];
            NSString *documentsPath = [containerPath stringByAppendingPathComponent:@"Documents"];
            [candidates addObject:documentsPath];
            if (legacyLayout && legacyContainerDocuments == nil && OGDiagnosticsContainerHasApplicationBundle(containerPath))
                legacyContainerDocuments = documentsPath;
        }
    }

    NSString *discoveredPath = nil;
    NSDate *discoveredDate = nil;
    for (NSString *documentsPath in candidates)
    {
        NSString *statePath = [OGDiagnosticsApplicationHelperDirectory(documentsPath) stringByAppendingPathComponent:@OGHelperAppStateFileName];
        NSDate *modified = [[fileManager attributesOfItemAtPath:statePath error:NULL] fileModificationDate];
        if (modified != nil && (discoveredDate == nil || [modified compare:discoveredDate] == NSOrderedDescending))
        {
            discoveredPath = documentsPath;
            discoveredDate = modified;
        }
    }
    return discoveredPath ?: legacyContainerDocuments;
}

static NSString *OGDiagnosticsSettingsPath(OGDiagnosticsComponent component)
{
    if (component == OGDiagnosticsComponentHelper)
        return @OGHelperDiagnosticsSettingsPath;
    NSString *documentsPath = OGDiagnosticsApplicationDocumentsPath();
    if (documentsPath == nil)
        return nil;
    return [OGDiagnosticsApplicationHelperDirectory(documentsPath) stringByAppendingPathComponent:@OGHelperDiagnosticsFileName];
}

static NSDictionary *OGDiagnosticsReadSettings(NSString *path)
{
    if (path == nil)
        return nil;
    NSDictionary *settings = [[NSDictionary alloc] initWithContentsOfFile:path];
    return [settings isKindOfClass:[NSDictionary class]] ? settings : nil;
}

bool OGDiagnosticsOverride(OGDiagnosticsComponent component, bool *value)
{
    @autoreleasepool
    {
        NSString *key = OGDiagnosticsKey(component);
        id stored = key == nil ? nil : [OGDiagnosticsReadSettings(OGDiagnosticsSettingsPath(component)) objectForKey:key];
        if (![stored isKindOfClass:[NSNumber class]])
            return false;
        if (value != NULL)
            *value = [stored boolValue];
        return true;
    }
}

bool OGDiagnosticsSetOverride(OGDiagnosticsComponent component, bool value)
{
    @autoreleasepool
    {
        NSString *key = OGDiagnosticsKey(component);
        NSString *path = OGDiagnosticsSettingsPath(component);
        if (key == nil || path == nil)
            return false;
        NSFileManager *fileManager = [NSFileManager defaultManager];
        if (![fileManager createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:true attributes:nil error:NULL])
            return false;
        NSMutableDictionary *settings = [[NSMutableDictionary alloc] initWithDictionary:OGDiagnosticsReadSettings(path) ?: @{}];
        [settings setObject:[NSNumber numberWithBool:value] forKey:key];
        if (![settings writeToFile:path atomically:true])
            return false;
        notify_post(OGHelperDiagnosticsChangedNotification);
        return true;
    }
}

bool OGDiagnosticsResolve(OGDiagnosticsComponent component, bool buildDefault)
{
    bool value = buildDefault;
    OGDiagnosticsOverride(component, &value);
    return value;
}

void OGDiagnosticsActivate(OGDiagnosticsComponent component, bool buildDefault)
{
    OGDiagnosticsActive = OGDiagnosticsResolve(component, buildDefault);
}
