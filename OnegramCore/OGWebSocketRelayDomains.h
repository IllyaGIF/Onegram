#import "OGCoreSupport.h"

extern NSString * const OGWebSocketRelayDomainsDidChangeNotification;

@interface OGWebSocketRelayDomains : NSObject

+ (OGWebSocketRelayDomains *)shared;

- (NSArray *)domains;
- (void)refreshIfStale;

@end
