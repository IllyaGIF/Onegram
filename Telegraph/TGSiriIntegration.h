#import <Foundation/Foundation.h>

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 100000

@interface TGSiriIntegration : NSObject

+ (void)requestAuthorizationIfNeeded;
+ (void)updateContactNamesFromSnapshot:(NSDictionary *)snapshot;
+ (bool)continueUserActivity:(NSUserActivity *)userActivity;

@end

#endif
