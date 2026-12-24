#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

@interface OGPluginMediaCapture : NSObject

+ (id)captureDescription:(NSDictionary *)description options:(NSDictionary *)options completion:(void (^)(NSString *, NSString *))completion;
+ (id)captureView:(UIView *)view options:(NSDictionary *)options completion:(void (^)(NSString *, NSString *))completion;
+ (BOOL)saveToPhotos:(NSString *)path completion:(void (^)(NSString *))completion;

@end

#endif
