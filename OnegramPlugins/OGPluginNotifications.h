#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE
#import <Foundation/Foundation.h>

@interface OGPluginNotifications : NSObject

+ (instancetype)sharedInstance;
- (NSInteger)authorizationStatus;
- (void)requestAuthorization:(void (^)(BOOL))completion;
- (void)postNotification:(NSString *)identifier payload:(NSDictionary *)payload;
- (void)cancelNotification:(NSString *)identifier;
- (void)cancelPackage:(NSString *)package;

@end
#endif
