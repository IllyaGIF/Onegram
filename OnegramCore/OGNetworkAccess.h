#import "OGCoreSupport.h"

typedef NS_ENUM(NSInteger, OGNetworkAccess) {
    OGNetworkAccessUnknown,
    OGNetworkAccessOpen,
    OGNetworkAccessRestricted
};

@interface OGNetworkAccessCheck : NSObject
+ (OGNetworkAccess)currentAccess;
@end
