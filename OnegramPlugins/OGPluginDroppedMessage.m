#import "OGPluginDroppedMessage.h"

#if OG_PLUGINS_AVAILABLE

@implementation OGPluginDroppedMessage

+ (OGPluginDroppedMessage *)droppedMessage
{
    static OGPluginDroppedMessage *message = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        message = [[OGPluginDroppedMessage alloc] init];
    });
    return message;
}

@end

#endif
