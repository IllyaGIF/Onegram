#import <Foundation/Foundation.h>

#import "../OnegramRuntime/OGPluginAvailability.h"

#if OG_PLUGINS_AVAILABLE
FOUNDATION_EXPORT NSString *OGPythonAuditReadablePath(NSString *path);
FOUNDATION_EXPORT NSString *OGPythonAuditWritablePath(NSString *path);
#endif
