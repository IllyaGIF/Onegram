#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGProxyItem;

@interface TGOnegramProxyTools : NSObject

+ (NSArray *)proxiesFromText:(NSString *)text;
+ (NSUInteger)importProxies:(NSArray *)proxies;
+ (SSignal *)availabilityForProxies:(NSArray *)proxies;
+ (SSignal *)removeUnavailableProxiesKeeping:(TGProxyItem *)keptProxy;

+ (void)startAutoSwitch;

+ (NSString *)nameForProxy:(TGProxyItem *)proxy;
+ (void)setName:(NSString *)name forProxy:(TGProxyItem *)proxy;
+ (SSignal *)addressInfoForServer:(NSString *)server;

@end
