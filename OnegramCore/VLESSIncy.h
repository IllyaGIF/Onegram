#import "OGCoreSupport.h"

@interface VLESSIncy : NSObject

+ (BOOL)isLink:(NSString *)text;
+ (NSString *)sourceOfLink:(NSString *)link name:(NSString **)name;

@end
