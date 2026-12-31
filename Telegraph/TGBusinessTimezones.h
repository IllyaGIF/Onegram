#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGBusinessTimezones : NSObject

+ (void)refreshIfNeeded;
+ (SSignal *)updates;
+ (NSInteger)utcOffsetForTimezoneId:(NSString *)timezoneId;
+ (NSInteger)localUtcOffset;
+ (NSArray *)sortedTimezoneIds;
+ (NSString *)titleForTimezoneId:(NSString *)timezoneId;
+ (NSString *)offsetTitleForTimezoneId:(NSString *)timezoneId;

@end
