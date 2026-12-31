#import <Foundation/Foundation.h>

extern NSString *const TGFormattedDateLinkPrefix;

@interface TGFormattedDate : NSObject

+ (NSString *)stringForDate:(int32_t)date formatFlags:(int32_t)formatFlags;
+ (NSString *)fullStringForDate:(int32_t)date;
+ (NSArray *)entitiesByRenderingDatesInText:(NSString **)text entities:(NSArray *)entities;

@end
