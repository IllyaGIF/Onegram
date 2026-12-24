#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGBusinessTimezones : NSObject

+ (void)refreshIfNeeded;
+ (SSignal *)updates;
+ (NSInteger)utcOffsetForTimezoneId:(NSString *)timezoneId;
+ (NSInteger)localUtcOffset;

@end
