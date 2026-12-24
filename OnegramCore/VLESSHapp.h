#import "OGCoreSupport.h"

typedef NS_ENUM(NSInteger, VLHappContent) {
    VLHappContentNone = 0,
    VLHappContentSubscription,
    VLHappContentConfigurations,
    VLHappContentRouting
};

@interface VLESSHapp : NSObject

+ (BOOL)isLink:(NSString *)text;
+ (VLHappContent)resolveLink:(NSString *)link text:(NSString **)text;
+ (NSString *)userAgent;
+ (NSDictionary *)profileFieldsInText:(NSString *)text;

@end
