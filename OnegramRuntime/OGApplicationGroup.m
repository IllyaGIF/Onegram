#import "OGApplicationGroup.h"
#import "OGProcessEntitlements.h"

#include <dispatch/dispatch.h>

static NSString *const OGApplicationGroupEntitlement = @"com.apple.security.application-groups";

static NSString *OGApplicationGroupDefaultIdentifier(void)
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *identifier = [bundle bundleIdentifier];
    if ([[[bundle bundlePath] pathExtension] isEqualToString:@"appex"])
        identifier = [identifier stringByDeletingPathExtension];
    return identifier.length == 0 ? nil : [@"group." stringByAppendingString:identifier];
}

static NSURL *OGApplicationGroupContainerURL(NSString *identifier)
{
    SEL selector = NSSelectorFromString(@"containerURLForSecurityApplicationGroupIdentifier:");
    NSFileManager *fileManager = [NSFileManager defaultManager];
    if (identifier == nil || NSClassFromString(@"NSExtensionContext") == Nil || ![fileManager respondsToSelector:selector])
        return nil;
    NSURL *(*container)(id, SEL, NSString *) = (NSURL *(*)(id, SEL, NSString *))[fileManager methodForSelector:selector];
    return container(fileManager, selector, identifier);
}

static NSString *OGApplicationGroupResolvedIdentifier(void)
{
    NSString *defaultIdentifier = OGApplicationGroupDefaultIdentifier();
    if (OGApplicationGroupContainerURL(defaultIdentifier) != nil)
        return defaultIdentifier;
    id granted = OGProcessEntitlement(OGApplicationGroupEntitlement);
    if (![granted isKindOfClass:[NSArray class]])
        return nil;
    for (id identifier in (NSArray *)granted)
    {
        if ([identifier isKindOfClass:[NSString class]] && OGApplicationGroupContainerURL(identifier) != nil)
            return identifier;
    }
    return nil;
}

NSString *OGApplicationGroupIdentifier(void)
{
    static NSString *identifier = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        identifier = [OGApplicationGroupResolvedIdentifier() copy];
    });
    return identifier;
}

NSURL *OGApplicationGroupURL(void)
{
    return OGApplicationGroupContainerURL(OGApplicationGroupIdentifier());
}

NSURL *OGApplicationGroupDataURL(void)
{
    static NSURL *url = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSURL *container = OGApplicationGroupContainerURL(OGApplicationGroupDefaultIdentifier());
        NSString *documentsPath = [[container path] stringByAppendingPathComponent:@"Documents"];
        BOOL isDirectory = NO;
        if (documentsPath != nil && [[NSFileManager defaultManager] fileExistsAtPath:documentsPath isDirectory:&isDirectory] && isDirectory)
            url = container;
    });
    return url;
}

NSString *OGApplicationDataPath(NSSearchPathDirectory directory)
{
    NSURL *dataURL = OGApplicationGroupDataURL();
    if (dataURL == nil)
    {
        NSArray *paths = NSSearchPathForDirectoriesInDomains(directory, NSUserDomainMask, YES);
        return paths.count == 0 ? nil : [paths objectAtIndex:0];
    }
    NSString *path = [[dataURL path] stringByAppendingPathComponent:directory == NSCachesDirectory ? @"Caches" : @"Documents"];
    [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:NULL];
    return path;
}
