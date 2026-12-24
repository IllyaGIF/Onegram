#import "OGProcessEntitlements.h"

#include <dlfcn.h>

typedef void *(*OGProcessTaskCreate)(CFAllocatorRef allocator);
typedef CFTypeRef (*OGProcessTaskCopyEntitlement)(void *task, CFStringRef entitlement, CFErrorRef *error);

static OGProcessTaskCreate OGProcessTaskCreateFunction(void)
{
    return (OGProcessTaskCreate)dlsym(RTLD_DEFAULT, "SecTaskCreateFromSelf");
}

static OGProcessTaskCopyEntitlement OGProcessTaskCopyEntitlementFunction(void)
{
    return (OGProcessTaskCopyEntitlement)dlsym(RTLD_DEFAULT, "SecTaskCopyValueForEntitlement");
}

bool OGProcessEntitlementsReadable(void)
{
    return OGProcessTaskCreateFunction() != NULL && OGProcessTaskCopyEntitlementFunction() != NULL;
}

id OGProcessEntitlement(NSString *name)
{
    if (name.length == 0 || !OGProcessEntitlementsReadable())
        return nil;
    void *task = OGProcessTaskCreateFunction()(kCFAllocatorDefault);
    if (task == NULL)
        return nil;
    CFTypeRef value = OGProcessTaskCopyEntitlementFunction()(task, (__bridge CFStringRef)name, NULL);
    CFRelease(task);
    return (__bridge_transfer id)value;
}
