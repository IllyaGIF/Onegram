#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGAppConfiguration : NSObject

+ (NSDictionary *)currentConfiguration;
+ (SSignal *)configuration;
+ (void)refresh;

@end

#ifdef __cplusplus
extern "C" {
#endif

bool TGAppConfigurationBool(NSDictionary *configuration, NSString *key, bool defaultValue);
double TGAppConfigurationDouble(NSDictionary *configuration, NSString *key, double defaultValue);
NSString *TGAppConfigurationString(NSDictionary *configuration, NSString *key);

#ifdef __cplusplus
}
#endif
