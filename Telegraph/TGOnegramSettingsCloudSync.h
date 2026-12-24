#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGOnegramSettingsCloudSync : NSObject

+ (SSignal *)uploadSettings;
+ (SSignal *)latestCloudSettings;

@end
