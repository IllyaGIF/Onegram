#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGOnegramLastFM : NSObject

+ (instancetype)instance;

+ (NSString *)apiKey;
+ (NSString *)apiSecret;
+ (void)setApiKey:(NSString *)apiKey secret:(NSString *)secret;
+ (NSString *)username;
+ (bool)isLoggedIn;
+ (SSignal *)loginWithUsername:(NSString *)username password:(NSString *)password;
+ (void)logout;
+ (NSUInteger)pendingScrobbleCount;

- (void)start;

@end
