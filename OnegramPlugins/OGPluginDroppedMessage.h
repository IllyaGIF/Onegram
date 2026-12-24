#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Foundation/Foundation.h>

@interface OGPluginDroppedMessage : NSObject

+ (OGPluginDroppedMessage *)droppedMessage;

@end

#endif
