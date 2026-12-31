#import <Foundation/Foundation.h>

@class TGBusinessWorkHours;

@interface TGBusinessIntervalDraft : NSObject <NSCopying>

@property (nonatomic) NSInteger startMinute;
@property (nonatomic) NSInteger endMinute;

- (instancetype)initWithStartMinute:(NSInteger)startMinute endMinute:(NSInteger)endMinute;
- (NSString *)startTitle;
- (NSString *)endTitle;

@end

@interface TGBusinessDayDraft : NSObject <NSCopying>

@property (nonatomic) bool isOpen;
@property (nonatomic, strong) NSArray *intervals;

- (NSArray *)effectiveIntervals;
- (NSString *)summary;
- (void)sortIntervals;
- (bool)canAppendInterval;
- (void)appendInterval;
- (NSIndexSet *)overlappingIntervalIndexes;

+ (NSArray *)weekdayTitles;
+ (NSArray *)alwaysOpenWeek;
+ (NSArray *)weekWithWorkHours:(TGBusinessWorkHours *)workHours;
+ (NSIndexSet *)overlappingDaysInWeek:(NSArray *)week;
+ (TGBusinessWorkHours *)workHoursWithWeek:(NSArray *)week timezoneId:(NSString *)timezoneId;

@end
