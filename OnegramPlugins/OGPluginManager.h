#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Foundation/Foundation.h>

@interface OGPluginManager : NSObject

+ (OGPluginManager *)sharedManager;

- (bool)shouldStartAtLaunch;
- (bool)isRuntimeReady;
- (void)ensureStarted:(void (^)(NSError *error))completion;
- (void)callFunction:(NSString *)function arguments:(NSArray *)arguments completion:(void (^)(id result, NSError *error))completion;

@end

#endif
